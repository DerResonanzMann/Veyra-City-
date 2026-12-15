#include "veyra/pipeline/ColorDetailPass.h"
#include <algorithm>
#include <bit>

namespace veyra::pipeline {
namespace {
constexpr DXGI_FORMAT kFormat = DXGI_FORMAT_R16G16B16A16_FLOAT;
}

bool ColorDetailPass::prepare(ID3D12Device* device, ID3D12Resource* target)
{
    const auto desc = target->GetDesc();
    if (target == target_ && copy_ && uint32_t(desc.Width) == width_ && desc.Height == height_) return true;
    close();
    if (desc.Format != kFormat) {
        veyra::log::warn("color-detail", std::format("target format {} is not RGBA16F; texture/clarity/dehaze skipped", unsigned(desc.Format)));
        return false;
    }
    width_ = uint32_t(desc.Width);
    height_ = desc.Height;
    // About 135 block rows whatever the extent, so the clarity radius is a
    // fixed share of the picture (8 px blocks at 1080p, 16 px at 2160p).
    block_ = std::clamp<uint32_t>(height_ / 135u, 4u, 32u);
    lowWidth_ = (width_ + block_ - 1) / block_;
    lowHeight_ = (height_ + block_ - 1) / block_;
    copy_ = makeTexture(device, width_, height_, kFormat, false);
    lowA_ = makeTexture(device, lowWidth_, lowHeight_, kFormat, true);
    lowB_ = makeTexture(device, lowWidth_, lowHeight_, kFormat, true);
    glowA_ = makeTexture(device, lowWidth_, lowHeight_, kFormat, true);
    glowB_ = makeTexture(device, lowWidth_, lowHeight_, kFormat, true);
    if (!copy_ || !lowA_ || !lowB_ || !glowA_ || !glowB_) { close(); return false; }
    std::vector<uint8_t> cs;
    // reduce: t0 copy, u0 lowA, u1 glowA. blur: (t0 lowA, u0 lowB) then (t0 lowB, u0 lowA),
    // the same for glow: (t0 glowA, u0 glowB) then (t0 glowB, u0 glowA).
    // apply: t0 copy, t1 lowA, t2 glowA (bilinear sampler s1), u0 target.
    if (!reduce_.loadShader("ColorDetailReduce.dxil", cs) || !reduce_.create(device, cs, 3, 1, 2) ||
        !blur_.loadShader("ColorDetailBlur.dxil", cs) || !blur_.create(device, cs, 8, 1, 1) ||
        !apply_.loadShader("ColorDetailApply.dxil", cs) || !apply_.create(device, cs, 4, 3, 1, 16, 0, true)) {
        close();
        return false;
    }
    // SRVs through a non-visible staging heap (GpuPassUtils.h driver note), copied
    // now; UAVs stay direct, as elsewhere.
    DescriptorStager stager;
    if (!stager.initialize(device, 8)) { close(); return false; }
    D3D12_SHADER_RESOURCE_VIEW_DESC srv{};
    srv.Format = kFormat;
    srv.ViewDimension = D3D12_SRV_DIMENSION_TEXTURE2D;
    srv.Shader4ComponentMapping = D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING;
    srv.Texture2D.MipLevels = 1;
    stager.stageSrv(copy_.Get(), &srv, reduce_.heap.Get(), 0);
    makeUav(device, lowA_.Get(), kFormat, cpuHandleOf(reduce_, 1));
    makeUav(device, glowA_.Get(), kFormat, cpuHandleOf(reduce_, 2));
    stager.stageSrv(lowA_.Get(), &srv, blur_.heap.Get(), 0);
    makeUav(device, lowB_.Get(), kFormat, cpuHandleOf(blur_, 1));
    stager.stageSrv(lowB_.Get(), &srv, blur_.heap.Get(), 2);
    makeUav(device, lowA_.Get(), kFormat, cpuHandleOf(blur_, 3));
    stager.stageSrv(glowA_.Get(), &srv, blur_.heap.Get(), 4);
    makeUav(device, glowB_.Get(), kFormat, cpuHandleOf(blur_, 5));
    stager.stageSrv(glowB_.Get(), &srv, blur_.heap.Get(), 6);
    makeUav(device, glowA_.Get(), kFormat, cpuHandleOf(blur_, 7));
    stager.stageSrv(copy_.Get(), &srv, apply_.heap.Get(), 0);
    stager.stageSrv(lowA_.Get(), &srv, apply_.heap.Get(), 1);
    stager.stageSrv(glowA_.Get(), &srv, apply_.heap.Get(), 2);
    makeUav(device, target, kFormat, cpuHandleOf(apply_, 3));
    target_ = target;
    veyra::log::info("color-detail", std::format("texture/clarity/dehaze pass {}x{} block={} low={}x{}",
        width_, height_, block_, lowWidth_, lowHeight_));
    return true;
}

bool ColorDetailPass::run(ID3D12GraphicsCommandList* list, StateTracker& tracker, ID3D12Resource* target,
                          const engine::ColorSettings& requested, bool hdrWorking)
{
    const engine::ColorSettings settings = effective(requested);   // Veyra City: switched-off effects = 0
    if (!wanted(settings) || !list || !target || failed_) return true;
    ComPtr<ID3D12Device> device;
    if (FAILED(list->GetDevice(IID_PPV_ARGS(&device))) || !prepare(device.Get(), target)) {
        // The grade itself is already written; the picture continues without the effects.
        failed_ = true;
        veyra::log::error("color-detail", "texture/clarity/dehaze pass unavailable; continuing without it");
        return false;
    }
    const float workingToScene = hdrWorking ? 80.0f / 203.0f : 1.0f;

    tracker.queueTransition(list, target, D3D12_RESOURCE_STATE_COPY_SOURCE);
    tracker.queueTransition(list, copy_.Get(), D3D12_RESOURCE_STATE_COPY_DEST);
    tracker.flushBarriers(list);
    list->CopyResource(copy_.Get(), target);
    tracker.queueTransition(list, copy_.Get(), D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);

    const float fire = settings.lens[std::size_t(engine::LensFireLight)];   // Veyra City [152]: 0 = aus (effective())
    const bool glow = settings.bloom != 0 || fire > 0;
    if (settings.clarity != 0 || settings.dehaze > 0 || glow) {
        tracker.queueTransition(list, lowA_.Get(), D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
        tracker.queueTransition(list, glowA_.Get(), D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
        tracker.flushBarriers(list);
        const float reduce[8] = {std::bit_cast<float>(width_), std::bit_cast<float>(height_),
            std::bit_cast<float>(lowWidth_), std::bit_cast<float>(lowHeight_), std::bit_cast<float>(block_), workingToScene,
            // Veyra City: bloom threshold in scene units (0..1 -> 0.2..1.0 of diffuse white).
            0.2f + 0.8f * std::clamp(settings.bloomThreshold, 0.0f, 1.0f),
            // Veyra City [152]: Explosionslicht-Schwelle 0..1 -> 0.5..1.0 of diffuse white.
            0.5f + 0.5f * std::clamp(settings.lens[std::size_t(engine::LensFireThreshold)], 0.0f, 1.0f)};
        reduce_.bind(list, reduce, gpuHandleOf(reduce_, 0).ptr, gpuHandleOf(reduce_, 1).ptr);
        list->Dispatch((lowWidth_ + 7) / 8, (lowHeight_ + 7) / 8, 1);

        // Block statistics (lowA) and, when bloom or the explosion light is on, the light colour (glowA).
        for (int pass = 0; pass < (glow ? 4 : 2); ++pass) {
            ID3D12Resource* const chain[4] = {lowA_.Get(), lowB_.Get(), glowA_.Get(), glowB_.Get()};
            const int set = pass / 2, dir = pass % 2;
            auto* from = chain[set * 2 + dir];
            auto* to = chain[set * 2 + 1 - dir];
            tracker.queueTransition(list, from, D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);
            tracker.queueTransition(list, to, D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
            tracker.flushBarriers(list);
            const float blur[8] = {std::bit_cast<float>(lowWidth_), std::bit_cast<float>(lowHeight_),
                std::bit_cast<float>(dir == 0 ? 1 : 0), std::bit_cast<float>(dir == 0 ? 0 : 1), 0, 0, 0, 0};
            blur_.bind(list, blur, gpuHandleOf(blur_, UINT(pass * 2)).ptr, gpuHandleOf(blur_, UINT(pass * 2 + 1)).ptr);
            list->Dispatch((lowWidth_ + 7) / 8, (lowHeight_ + 7) / 8, 1);
        }
    }

    tracker.queueTransition(list, lowA_.Get(), D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);
    tracker.queueTransition(list, glowA_.Get(), D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);
    tracker.queueTransition(list, target, D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
    tracker.flushBarriers(list);
    const float ring = float(std::max(1u, (height_ + 540u) / 1080u)) * 2.0f;
    // Veyra City: Rauschschutz 0..100 -> 0..1 (Schärfe und Textur schonen Rauschen, Schatten und die Ferne).
    const float noise = std::clamp(settings.lens[std::size_t(engine::LensSharpenNoise)] / 100.0f, 0.0f, 1.0f);
    const float apply[16] = {std::bit_cast<float>(width_), std::bit_cast<float>(height_),
        std::bit_cast<float>(lowWidth_), std::bit_cast<float>(lowHeight_), float(block_), workingToScene,
        std::clamp(settings.texture / 100.0f, -1.0f, 1.0f), std::clamp(settings.clarity / 100.0f, -1.0f, 1.0f),
        std::clamp(settings.dehaze / 100.0f, -1.0f, 1.0f), ring,
        std::clamp(settings.sharpen, 0.0f, 100.0f), std::clamp(settings.bloom, 0.0f, 100.0f),   // Veyra City: 1 = standard
        std::isfinite(noise) ? noise : 0.0f,
        // Veyra City [152]: Bloom-Farbe 0..1, Explosionslicht-Stärke, -Radius.
        std::clamp(settings.lens[std::size_t(engine::LensBloomColor)], 0.0f, 1.0f), fire,
        std::clamp(settings.lens[std::size_t(engine::LensFireRadius)], 0.3f, 3.0f)};
    apply_.bind(list, apply, gpuHandleOf(apply_, 0).ptr, gpuHandleOf(apply_, 3).ptr);
    list->Dispatch((width_ + 15) / 16, (height_ + 15) / 16, 1);
    tracker.uavBarrier(list, target);
    return true;
}

void ColorDetailPass::close()
{
    reduce_ = {};
    blur_ = {};
    apply_ = {};
    copy_.Reset();
    lowA_.Reset();
    lowB_.Reset();
    glowA_.Reset();
    glowB_.Reset();
    target_ = nullptr;
    width_ = height_ = lowWidth_ = lowHeight_ = 0;
    failed_ = false;
}

} // namespace veyra::pipeline
