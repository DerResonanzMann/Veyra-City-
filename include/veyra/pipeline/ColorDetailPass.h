#pragma once
#include <algorithm>
#include <cmath>
#include "veyra/engine/ColorSettings.h"
#include "veyra/pipeline/GpuPassUtils.h"

namespace veyra::pipeline {
// The colour panel's 效果 group: 纹理 (texture), 清晰度 (clarity) and 去朦胧
// (dehaze). They need the neighbourhood of a pixel, which the per-pixel grade
// (ColorGrade.hlsli, fused into input conversion or ColorGradePass) cannot see,
// so they run as a separate in-place pass right after the grade. Until
// 2026-10-02 the three sliders were stored but nothing read them.
//
// Clarity and positive dehaze use downsampled block statistics and a separable
// blur. Texture and negative dehaze can run the full-size apply directly from
// a copy of the grade. The first non-zero value prepares the resources so
// switching between these modes needs no graph rebuild.
class ColorDetailPass {
public:
    // Veyra City: effects switched off in the GTA VI tab (groupBypassMask bits) count as zero.
    //   8 texture, 9 clarity, 10 dehaze, 11 sharpen, 12 bloom; 13 = whole Effekte group,
    //   14 = whole Schärfe & Kamera group (sharpen), 15 = Linse & Lichter (bloom). The values themselves stay stored.
    static engine::ColorSettings effective(const engine::ColorSettings& in) {
        auto s = in;
        const auto off = [&](unsigned bit) { return (in.groupBypassMask & (1u << bit)) != 0; };
        if (off(13) || off(8)) s.texture = 0;
        if (off(13) || off(9)) s.clarity = 0;
        if (off(13) || off(10)) s.dehaze = 0;
        if (off(14) || off(11)) s.sharpen = 0;
        if (off(15) || off(12)) s.bloom = 0;   // Veyra City: Bloom gehört jetzt zu Linse & Lichter (15)
        // Veyra City: Look-Stärke multipliziert alle Effekte; die Grundwerte bleiben gespeichert.
        const float k = std::isfinite(in.effectScale) ? std::max(0.0f, in.effectScale) : 1.0f;
        s.texture = std::clamp(s.texture * k, -100.0f, 100.0f);
        s.clarity = std::clamp(s.clarity * k, -100.0f, 100.0f);
        s.dehaze = std::clamp(s.dehaze * k, -100.0f, 100.0f);
        s.sharpen *= k;
        s.bloom *= k;
        // Veyra City [152]: Explosionslicht gehört zu Linse & Lichter (15) und hat einen eigenen Haken; nicht mit k skaliert.
        auto& fire = s.lens[std::size_t(engine::LensFireLight)];
        if (off(15) || s.lens[std::size_t(engine::LensFireOn)] < 0.5f || !std::isfinite(fire)) fire = 0;
        fire = std::clamp(fire, 0.0f, 100.0f);
        return s;
    }
    static bool wanted(const engine::ColorSettings& in) {
        const auto settings = effective(in);
        return settings.enabled && (settings.texture != 0 || settings.clarity != 0 || settings.dehaze != 0 ||
                                    settings.sharpen != 0 || settings.bloom != 0 ||
                                    settings.lens[std::size_t(engine::LensFireLight)] > 0);   // Veyra City
    }
    // `target` is an RGBA16F texture the grade just wrote; it is read and
    // rewritten in place. `hdrWorking` selects scRGB working units.
    bool run(ID3D12GraphicsCommandList* list, StateTracker& tracker, ID3D12Resource* target,
             const engine::ColorSettings& settings, bool hdrWorking);
    void close();

private:
    bool prepare(ID3D12Device* device, ID3D12Resource* target);
    ComputePass reduce_, blur_, apply_;
    ComPtr<ID3D12Resource> copy_, lowA_, lowB_;
    ComPtr<ID3D12Resource> glowA_, glowB_;   // Veyra City [152]: Farbe des Bloom-Lichts (rgb) und Explosionslicht (a)
    ID3D12Resource* target_ = nullptr;
    uint32_t width_ = 0, height_ = 0, lowWidth_ = 0, lowHeight_ = 0, block_ = 8;
    bool failed_ = false;   // one log line, then no retries until close()
};
}
