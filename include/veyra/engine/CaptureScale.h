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
} // namespace veyra::engine
