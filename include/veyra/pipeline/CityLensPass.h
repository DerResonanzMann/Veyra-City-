#pragma once
#include "veyra/engine/ColorSettings.h"
#include "veyra/engine/EnhancementSettings.h"
#include "veyra/pipeline/GpuPassUtils.h"

#include <array>

namespace veyra::pipeline {
// Veyra City: Linse & Lichter (Linsenreflexe, Halo-Flare, Lichtsterne) und die experimentellen
// Effekte (anamorphe Streifen, Halation, chromatische Aberration, Vignette, Filmkorn, Lichtstrahlen,
// Linsenschmutz, Auto-Belichtung). Läuft in place auf dem farbkorrigierten RGBA16F-Bild direkt nach
// ColorDetailPass. Eigener Code, nichts aus ReShade übernommen.
//
// Ablauf: Kopie des Bilds -> Viertel-Auflösung (HUD-Schutz-Bereiche geleert) -> Punktlichter (nur
// Lampen, die sich von ihrer Umgebung abheben) -> daraus mit CityLensStreak: anamorphe Streifen,
// weiches Licht (Quelle für Linsenreflexe und Halo-Flare) und die Strahlen der Lichtsterne ->
// Bildstatistik (Belichtung, Lichtschwerpunkt; nur wenn gebraucht) -> alle Lichteffekte in
// Viertel-Auflösung -> zusammensetzen in voller Größe (plus Aberration, Belichtung, Vignette, Korn).
//
// Fahndungs-Look: CityWanted liest Fahndungssterne und Kompassleiste aus der Kopie und führt einen
// kleinen Zustand (Stufe, Verfolgung, rote Sterne, weiche Übergänge); das Zusammensetzen legt daraus
// Blaulicht am Rand und den roten Schimmer an (und auf Wunsch eine Testanzeige).
class CityLensPass {
public:
    // Ausgeschaltete Effekte (groupBypassMask) zählen als 0, die Werte bleiben gespeichert:
    //   15 Gruppe Linse & Lichter, 16 Linsenreflexe, 17 Halo-Flare, 18 Lichtsterne,
    //   14 Gruppe Licht & Schärfe (dort: Aberration 22, Vignette 23, Filmkorn 24, Auto-Belichtung 27),
    //   19 Gruppe Experimentell (in Licht & Schärfe: Streifen 20, Halation 21, Lichtstrahlen 25, Schmutz 26),
    //   30 Gruppe Fahndungs-Look (Blaulicht 28, Suchgebiet 29; Testanzeige, Messpunkte, Einsatzlicht und Ampel folgen der Gruppe).
    //   Einsatzlicht, Ampel und die Kampf-FX haben eigene Haken als Werte (elsOn, ampelOn, shotPunchOn ...);
    //   combatOn = 0 schaltet alle Kampf-FX aus.
    static std::array<float,engine::kColorLensCount> effective(const engine::ColorSettings& in);
    static bool wanted(const engine::ColorSettings& in);
    bool run(ID3D12GraphicsCommandList* list, StateTracker& tracker, ID3D12Resource* target,
             const engine::ColorSettings& settings, bool hdrWorking, const engine::HudProtectRegions& hud);
    void close();

private:
    bool prepare(ID3D12Device* device, ID3D12Resource* target);
    ComputePass down_, point_, stat_, flare_, compose_, blur_, wanted_, els_;
    ComPtr<ID3D12Resource> copy_, quarter_, points_, light_, statTex_, streakA_, streakB_, glowA_, glowB_, starTmp_, starAcc_, ghost_, wantedTex_;
    // Einsatzlicht (ELS-Stil) und Ampel-Licht: Verläufe (letztes / neues Bild), Lichtquelle, Zwischenstufe,
    // naher Schein, weites und sehr weites Licht.
    ComPtr<ID3D12Resource> elsHistPrev_, elsHistCur_, elsHist2Prev_, elsHist2Cur_, elsSrc_, elsTmp_, elsNear_, elsWide_, elsHuge_;
    ID3D12Resource* target_ = nullptr;
    uint32_t width_ = 0, height_ = 0, qWidth_ = 0, qHeight_ = 0, frame_ = 0;
    bool statValid_ = false;
    bool wantedValid_ = false;   // Fahndungs-Zustand gefüllt (sonst beim nächsten Lauf zurücksetzen)
    bool elsValid_ = false;      // Einsatzlicht-Verlauf gefüllt
    int64_t lastRunTicks_ = 0;   // für die Zeit zwischen zwei Bildern (Blaulicht-Takt in Sekunden)
    bool failed_ = false;   // eine Logzeile, dann bis close() kein neuer Versuch
};
}
