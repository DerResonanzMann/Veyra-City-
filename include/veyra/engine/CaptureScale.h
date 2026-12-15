#pragma once
// Veyra City: gewählte Auflösung der Screenshots (Einstellungen -> Aufnahme / Pro-Leiste).
// 0 = so groß wie das gezeigte Bild, sonst die Bildhöhe (1080, 1440, 2160); die Breite folgt
// dem Seitenverhältnis. Die Oberfläche setzt den Wert vor jedem Screenshot, LiveScreenshot liest ihn.
#include <atomic>
#include <cstdint>

namespace veyra::engine {
inline std::atomic<uint32_t>& screenshotTargetHeight() {
    static std::atomic<uint32_t> height{0};
    return height;
}
// Veyra City: Hochformat 9:16 (Shorts / TikTok / Reels). Aus dem Bild wird ein Streifen mit dem
// Seitenverhaeltnis 9:16 geschnitten; verticalCropCenter ist seine Mitte als Anteil der Bildbreite
// (0.5 = Mitte, wird beim Schneiden an den Rand begrenzt). Die Oberflaeche setzt beides, Aufnahme,
// Sofortwiederholung und Screenshot lesen es (die Mitte auch waehrend einer laufenden Aufnahme).
inline std::atomic<float>& verticalCropCenter() {
    static std::atomic<float> center{0.5f};
    return center;
}
inline std::atomic<bool>& screenshotVertical() {
    static std::atomic<bool> vertical{false};
    return vertical;
}
// Veyra City: Vergleich "Nur im Hochformat-Bereich" (Hochformat bei Aufnahme, Screenshot oder GIF aktiv):
// die Beschriftung Vorher/Nachher bleibt im 9:16-Streifen. Die Oberflaeche setzt es, VideoPresenter liest es.
inline std::atomic<bool>& compareLabelsInVertical() {
    static std::atomic<bool> inside{false};
    return inside;
}
// Linker Rand und Breite des 9:16-Streifens in einem Bild w x h (in Pixeln, Breite gerade).
// Ist das Bild schon so schmal oder schmaler, bleibt es ganz.
inline void verticalCropSpan(uint32_t w, uint32_t h, float center, uint32_t& left, uint32_t& width) {
    const uint32_t want = (uint32_t((double(h) * 9.0 / 16.0) + 0.5) + 1u) & ~1u;
    if (want >= w || h == 0) { left = 0; width = w; return; }
    width = want;
    const double c = (center >= 0.0f && center <= 1.0f) ? double(center) : 0.5;
    const double l = c * double(w) - double(width) * 0.5;
    const double maxLeft = double(w - width);
    left = uint32_t(l < 0.0 ? 0.0 : (l > maxLeft ? maxLeft : l)) & ~1u;
}
} // namespace veyra::engine
