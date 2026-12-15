// SPDX-License-Identifier: GPL-3.0-only
#include "veyra/engine/LiveScreenshot.h"
#include "veyra/engine/CaptureScale.h"
#include "veyra/Log.h"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <vector>

#include <chrono>
#include <cwctype>
#include <filesystem>
#include <format>
#include <objbase.h>
#include <utility>

namespace veyra::engine {
namespace {
bool isJpegExtension(const std::wstring& path) {
    auto ext = std::filesystem::path(path).extension().wstring();
    for (auto& c : ext) c = std::towlower(c);
    return ext == L".jpg" || ext == L".jpeg";
}
// Veyra City: Screenshot-Auflösung. Pixel als float4 lesen/schreiben (RGBA8, RGBA16F oder RGB10A2).
float halfToFloat(uint16_t h) {
    const uint32_t sign = uint32_t(h & 0x8000u) << 16, exp = (h >> 10) & 0x1Fu, man = h & 0x3FFu;
    uint32_t bits;
    if (exp == 0) {
        if (man == 0) bits = sign;
        else { int e = -1; uint32_t m = man; do { ++e; m <<= 1; } while ((m & 0x400u) == 0); bits = sign | uint32_t(127 - 15 - e) << 23 | (m & 0x3FFu) << 13; }
    } else if (exp == 31) bits = sign | 0x7F800000u | man << 13;
    else bits = sign | (exp + 112u) << 23 | man << 13;
    float f; std::memcpy(&f, &bits, 4); return f;
}
uint16_t floatToHalf(float f) {
    uint32_t bits; std::memcpy(&bits, &f, 4);
    const uint16_t sign = uint16_t((bits >> 16) & 0x8000u);
    const int exp = int((bits >> 23) & 0xFFu) - 127 + 15;
    const uint32_t man = bits & 0x7FFFFFu;
    if (((bits >> 23) & 0xFFu) == 0xFFu) return uint16_t(sign | 0x7C00u | (man ? 0x200u : 0u));
    if (exp >= 31) return uint16_t(sign | 0x7C00u);
    if (exp <= 0) {
        if (exp < -10) return sign;
        const uint32_t m = (man | 0x800000u) >> (1 - exp);
        return uint16_t(sign | ((m + 0x1000u) >> 13));
    }
    return uint16_t(sign | (uint32_t(exp) << 10) | ((man + 0x1000u) >> 13));
}
void readPixel(const uint8_t* p, DXGI_FORMAT format, float out[4]) {
    if (format == DXGI_FORMAT_R16G16B16A16_FLOAT) {
        uint16_t h[4]; std::memcpy(h, p, 8);
        for (int i = 0; i < 4; ++i) out[i] = halfToFloat(h[i]);
    } else if (format == DXGI_FORMAT_R10G10B10A2_UNORM) {
        uint32_t v; std::memcpy(&v, p, 4);
        out[0] = float(v & 1023u); out[1] = float((v >> 10) & 1023u); out[2] = float((v >> 20) & 1023u); out[3] = float(v >> 30);
    } else {
        for (int i = 0; i < 4; ++i) out[i] = float(p[i]);
    }
}
void writePixel(uint8_t* p, DXGI_FORMAT format, const float in[4]) {
    if (format == DXGI_FORMAT_R16G16B16A16_FLOAT) {
        uint16_t h[4];
        for (int i = 0; i < 4; ++i) h[i] = floatToHalf(in[i]);
        std::memcpy(p, h, 8);
    } else if (format == DXGI_FORMAT_R10G10B10A2_UNORM) {
        const auto q = [](float x, float hi) { return uint32_t(std::clamp(std::lround(x), 0L, long(hi))); };
        const uint32_t v = q(in[0], 1023) | q(in[1], 1023) << 10 | q(in[2], 1023) << 20 | q(in[3], 3) << 30;
        std::memcpy(p, &v, 4);
    } else {
        for (int i = 0; i < 4; ++i) p[i] = uint8_t(std::clamp(std::lround(in[i]), 0L, 255L));
    }
}
// Auf die gewählte Höhe bringen: verkleinern mittelt alle Quellpixel im Bereich, vergrößern ist bilinear.
bool resizeImage(sink::RgbaImage& image, DXGI_FORMAT format, uint32_t targetHeight) {
    if (targetHeight < 240 || image.width == 0 || image.height == 0 || targetHeight == image.height) return false;
    if (format != DXGI_FORMAT_R8G8B8A8_UNORM && format != DXGI_FORMAT_R16G16B16A16_FLOAT && format != DXGI_FORMAT_R10G10B10A2_UNORM) return false;
    const size_t pixels = size_t(image.width) * image.height;
    if (image.pixels.size() % pixels != 0) return false;
    const size_t bpp = image.pixels.size() / pixels;
    if (bpp != (format == DXGI_FORMAT_R16G16B16A16_FLOAT ? 8u : 4u)) return false;
    const uint32_t outH = targetHeight;
    const uint32_t outW = std::max<uint32_t>(1, uint32_t(std::lround(double(image.width) * outH / image.height)));
    const double sx = double(image.width) / outW, sy = double(image.height) / outH;
    std::vector<uint8_t> out(size_t(outW) * outH * bpp);
    const auto at = [&](uint32_t x, uint32_t y, float px[4]) {
        readPixel(image.pixels.data() + (size_t(y) * image.width + x) * bpp, format, px);
    };
    for (uint32_t y = 0; y < outH; ++y) {
        for (uint32_t x = 0; x < outW; ++x) {
            float acc[4]{};
            if (sx <= 1.0 && sy <= 1.0) {
                const double fx = std::max(0.0, (x + 0.5) * sx - 0.5), fy = std::max(0.0, (y + 0.5) * sy - 0.5);
                const uint32_t x0 = std::min<uint32_t>(uint32_t(fx), image.width - 1), y0 = std::min<uint32_t>(uint32_t(fy), image.height - 1);
                const uint32_t x1 = std::min(x0 + 1, image.width - 1), y1 = std::min(y0 + 1, image.height - 1);
                const float tx = float(fx - x0), ty = float(fy - y0);
                float a[4], b[4], c[4], d[4];
                at(x0, y0, a); at(x1, y0, b); at(x0, y1, c); at(x1, y1, d);
                for (int i = 0; i < 4; ++i)
                    acc[i] = (a[i] * (1 - tx) + b[i] * tx) * (1 - ty) + (c[i] * (1 - tx) + d[i] * tx) * ty;
            } else {
                const uint32_t xa = uint32_t(x * sx), xb = std::max(xa + 1, std::min(image.width, uint32_t(std::ceil((x + 1) * sx))));
                const uint32_t ya = uint32_t(y * sy), yb = std::max(ya + 1, std::min(image.height, uint32_t(std::ceil((y + 1) * sy))));
                float n = 0;
                for (uint32_t yy = ya; yy < yb && yy < image.height; ++yy)
                    for (uint32_t xx = xa; xx < xb && xx < image.width; ++xx) {
                        float px[4]; at(xx, yy, px);
                        for (int i = 0; i < 4; ++i) acc[i] += px[i];
                        n += 1;
                    }
                for (int i = 0; i < 4; ++i) acc[i] /= std::max(n, 1.0f);
            }
            writePixel(out.data() + (size_t(y) * outW + x) * bpp, format, acc);
        }
    }
    log::info("image-save", std::format("screenshot scaled {}x{} -> {}x{}", image.width, image.height, outW, outH));
    image.width = outW;
    image.height = outH;
    image.pixels = std::move(out);
    return true;
}

// Veyra City: Hochformat 9:16 - den Streifen um verticalCropCenter() ausschneiden (gleich wie in der Aufnahme).
bool cropVertical(sink::RgbaImage& image) {
    if (image.width == 0 || image.height == 0) return false;
    const size_t pixels = size_t(image.width) * image.height;
    if (image.pixels.size() % pixels != 0) return false;
    const size_t bpp = image.pixels.size() / pixels;
    uint32_t left = 0, width = image.width;
    verticalCropSpan(image.width, image.height, verticalCropCenter().load(), left, width);
    if (width >= image.width) return false;
    std::vector<uint8_t> out(size_t(width) * image.height * bpp);
    for (uint32_t y = 0; y < image.height; ++y)
        std::memcpy(out.data() + size_t(y) * width * bpp, image.pixels.data() + (size_t(y) * image.width + left) * bpp, size_t(width) * bpp);
    log::info("image-save", std::format("screenshot vertical crop {}x{} -> {}x{} left={}", image.width, image.height, width, image.height, left));
    image.width = width;
    image.pixels = std::move(out);
    return true;
}

LiveScreenshot::Result writeScreenshot(std::wstring path, sink::ImageReadback readback,
                                       sink::HdrScreenshotMode hdrMode, float hdrSourcePeakNits) {
    const bool vertical = screenshotVertical().load();
    // Hochformat: die gewählte Auflösung ist die kurze Seite (1080p = 1080 x 1920, 4K = 2160 x 3840);
    // "Original" behält den Streifen in voller Schärfe.
    const uint32_t chosen = screenshotTargetHeight().load();
    const uint32_t targetHeight = !vertical ? chosen
        : chosen >= 240 ? ((uint32_t(std::lround(double(chosen) * 16.0 / 9.0)) + 1u) & ~1u) : 0u;
    const bool hdr = readback.format != DXGI_FORMAT_R8G8B8A8_UNORM;
    const auto result = CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    if (FAILED(result)) {
        log::warn("image-save", std::format("live screenshot COM initialization failed hr=0x{:08X}", unsigned(result)));
        return {std::move(path), {}, hdr, false, false};
    }
    struct ComScope { ~ComScope() { CoUninitialize(); } } com;
    try {
        sink::RgbaImage raw;
        if (!sink::readImagePixels(readback, raw)) return {std::move(path), {}, hdr, false, false};
        const DXGI_FORMAT pixelFormat = readback.format;
        readback.buffer.Reset();
        if (vertical) cropVertical(raw);
        resizeImage(raw, pixelFormat, targetHeight);
        if (hdr) {
            auto saved = sink::saveHdrFrame(path, raw, readback.format, hdrMode, hdrSourcePeakNits);
            if (saved.saved) {
                log::info("image-save", std::format("live HDR screenshot saved extent={}x{} mode={} convertedToSdr={} dual={}",
                    raw.width, raw.height, int(hdrMode), saved.convertedToSdr, !saved.secondaryPath.empty()));
            }
            return {std::move(saved.primaryPath), std::move(saved.secondaryPath), true, saved.convertedToSdr, saved.saved};
        }
        const bool saved = sink::saveImage(path, raw, isJpegExtension(path), sink::ImageAlpha::Opaque);
        if (saved) log::info("image-save", std::format("live screenshot saved extent={}x{} hdr=false", raw.width, raw.height));
        return {std::move(path), {}, false, false, saved};
    } catch (const std::exception& e) {
        log::warn("image-save", std::format("live screenshot write error: {}", e.what()));
        return {std::move(path), {}, hdr, false, false};
    }
}
}

void LiveScreenshot::request(std::wstring path, sink::HdrScreenshotMode hdrMode, float hdrSourcePeakNits) {
    path_ = std::move(path);
    hdrMode_ = hdrMode;
    hdrSourcePeakNits_ = hdrSourcePeakNits;
}

bool LiveScreenshot::active() const {
    return !path_.empty() || writer_.valid() || failed_.has_value();
}

bool LiveScreenshot::needsFrame() const {
    return !path_.empty() && !readback_.buffer;
}

bool LiveScreenshot::record(ID3D12GraphicsCommandList* list, const Frame& frame) {
    if (!needsFrame() || frame.generated) return false;
    Microsoft::WRL::ComPtr<ID3D12Device> device;
    if (!frame.texture || FAILED(frame.texture->GetDevice(IID_PPV_ARGS(&device))) ||
        !sink::prepareImageReadback(device.Get(), frame.texture, readback_)) {
        failed_ = Result{std::exchange(path_, {}), {}, frame.hdrMode != 0, false, false};
        return false;
    }
    sink::recordImageReadback(list, frame.texture, readback_);
    return true;
}

void LiveScreenshot::submitted(ID3D12Fence* fence, uint64_t value) {
    if (readback_.buffer && !fence_) {
        fence_ = fence;
        fenceValue_ = value;
    }
}

void LiveScreenshot::discarded() {
    if (!fence_) readback_ = {};
}

std::optional<LiveScreenshot::Result> LiveScreenshot::poll() {
    if (failed_) return std::exchange(failed_, std::nullopt);
    if (fence_) {
        const auto completed = fence_->GetCompletedValue();
        if (completed == UINT64_MAX) {
            const bool hdr = readback_.format != DXGI_FORMAT_R8G8B8A8_UNORM;
            readback_ = {};
            fence_.Reset();
            return Result{std::exchange(path_, {}), {}, hdr, false, false};
        }
        if (completed >= fenceValue_) {
            fence_.Reset();
            const bool hdr = readback_.format != DXGI_FORMAT_R8G8B8A8_UNORM;
            auto captured = std::exchange(readback_, {});
            auto path = std::exchange(path_, {});
            const auto mode = hdrMode_;
            const float peak = hdrSourcePeakNits_;
            try {
                writer_ = std::async(std::launch::async, writeScreenshot, std::move(path), std::move(captured), mode, peak);
            } catch (const std::exception& e) {
                log::warn("image-save", std::format("live screenshot writer start failed: {}", e.what()));
                return Result{{}, {}, hdr, false, false};
            }
        }
    }
    if (writer_.valid() && writer_.wait_for(std::chrono::seconds(0)) == std::future_status::ready) {
        return writer_.get();
    }
    return {};
}

std::optional<LiveScreenshot::Result> LiveScreenshot::finish() {
    if (auto result = poll()) return result;
    if (writer_.valid()) return writer_.get();
    return {};
}

} // namespace veyra::engine
