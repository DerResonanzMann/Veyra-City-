// Veyra City: GIF aus der Sofortwiederholung.
// Nimmt das Ende einer Videodatei (die gespeicherte Wiederholung), verkleinert es, rechnet eine
// gemeinsame 256-Farben-Palette fuer alle Bilder (geordnetes Dithering - flimmert im Loop nicht)
// und schreibt ein endlos laufendes GIF. Laeuft auf einem eigenen Thread, nie im Bildpfad.
#pragma once

#include <atomic>
#include <cstdint>
#include <memory>
#include <string>

namespace veyra::engine {

struct GifSettings {
    double seconds=5.0;   // so viele Sekunden vom Ende des Videos
    int height=480;       // Bildhoehe (nie groesser als das Video selbst)
    int fps=15;           // Bildrate des GIFs
    bool vertical=false;  // Hochformat 9:16: Streifen um center; height ist dann die kurze Seite (Breite)
    float center=0.5f;    // Mitte des Streifens als Anteil der Bildbreite
};

struct GifResult {
    bool ok=false;
    std::wstring path,error;
    int width=0,height=0,frames=0;
    double seconds=0;
    uint64_t bytes=0;
    int64_t ms=0;
};

// Blockiert, bis das GIF fertig ist (oder cancel gesetzt wird).
GifResult makeGifFromVideo(const std::wstring& video,const std::wstring& gif,const GifSettings& settings,
                           const std::atomic<bool>* cancel=nullptr);

// Dasselbe im Hintergrund. Der Thread haelt seinen eigenen Zustand: wird der Auftrag vorher
// zerstoert (Programmende), bricht er ab, ohne dass jemand auf ihn wartet.
class GifJob {
public:
    GifJob(std::wstring video,std::wstring gif,GifSettings settings,bool removeVideo);
    ~GifJob();
    GifJob(const GifJob&)=delete;
    GifJob& operator=(const GifJob&)=delete;
    bool done() const;
    GifResult result() const;
private:
    struct Shared;
    std::shared_ptr<Shared> s_;
};

}
