#pragma once
#include <array>
#include <cmath>
#include <cstdint>
#include <iomanip>
#include <ios>
#include <istream>
#include <ostream>
#include <string>
namespace veyra::engine {
// Lightroom-aligned colour grade (P1). Every field is neutral at its default
// value, and a default-constructed ColorSettings must leave the frame
// bit-identical: veyra_color_grade_tests asserts that identity path, and the
// graph keeps the stage disabled until something actually changes.
//
// Units follow the Lightroom controls the UI mirrors:
//   temperature/tint, contrast..saturation, mixer, grading, calibration: -100..100
//   exposure: EV (-5..5)     grading hue: 0..360     grading saturation: 0..100
//   curve points: 0..1 normalised input/output
constexpr int kColorMixerBands=8;   // red, orange, yellow, green, aqua, blue, purple, magenta
constexpr int kColorCurveCount=5;   // RGB, red, green, blue, and the parametric helper
constexpr int kColorCurvePoints=8;
constexpr int kColorGradingZones=4; // shadows, midtones, highlights, global

struct ColorCurvePoint { float x=0,y=0; };
struct ColorCurve {
    // Two points are the identity ramp; extra points must stay sorted by x.
    std::array<ColorCurvePoint,kColorCurvePoints> points{};
    int count=2;
    ColorCurve(){points[0]={0,0};points[1]={1,1};}
    bool identity()const{
        return count==2&&points[0].x==0.0f&&points[0].y==0.0f&&points[1].x==1.0f&&points[1].y==1.0f;
    }
    void reset(){*this=ColorCurve{};}
    bool operator==(const ColorCurve& other)const{
        if(count!=other.count)return false;
        for(int i=0;i<count;++i)if(points[i].x!=other.points[i].x||points[i].y!=other.points[i].y)return false;
        return true;
    }
};
struct ColorGradingWheel {
    float hue=0,saturation=0,luminance=0;
    bool operator==(const ColorGradingWheel&)const=default;
};

// Veyra City: Linse & Lichter (Linsenreflexe, Halo-Flare, Lichtsterne) und die experimentellen
// Effekte unter Licht & Schärfe. Alle laufen in CityLensPass direkt nach ColorDetailPass. Stärken
// 0..100 (0 = aus, 1 = Standard); die Reihenfolge ist Teil des Look-Formats (ColorLookStore v4) -
// neue Felder nur hinten anhängen.
enum ColorLens : int {
    LensGhosts, LensGhostThreshold,
    LensHalo, LensHaloThreshold, LensHaloCount, LensHaloDispersal, LensHaloSize, LensCaR, LensCaG, LensCaB,
    LensStar, LensStarThreshold, LensStarRays, LensStarLength, LensStarRotation, LensStarChroma,
    LensAnamorphic, LensHalation, LensChroma, LensVignette, LensGrain, LensGodRays, LensDirt, LensAutoExposure,
    LensGodRaysSmooth,   // Veyra City: Glättung der Lichtstrahlen in etwa Sekunden (0 = folgen sofort)
    LensGodRaysThreshold, LensGodRaysLength,   // Veyra City: Schwelle und Länge der Lichtstrahlen
    LensPoliceLights, LensWantedGlow, LensWantedTest,   // Veyra City: Fahndungs-Look (Blaulicht, roter Schimmer, Testanzeige)
    LensPoliceMode, LensPoliceSpeed, LensPoliceRegular,   // Veyra City: Blaulicht - Position (0 links/rechts, 1 oben/unten,
                                                          // 2 abwechselnd, 3 zufällig = Standard), Tempo (1,2) und
                                                          // Gleichmäßigkeit (0,35) wie echte Streifenwagen
    LensPoliceReach,     // Veyra City: wie weit das Blaulicht zur Bildmitte reicht (Bildhöhen)
    LensElsGlow, LensElsReach, LensElsWantedOnly,   // Veyra City: Einsatzlicht (ELS-Stil) - Stärke, Reichweite, nur bei Fahndung
    LensCombatOn, LensShotPunch, LensCombatLook, LensHitFx,   // Veyra City: Kampf-FX - an/aus, Schuss-Punch, Gefechts-Look, Treffer
    LensElsOn, LensAmpelGlow, LensAmpelOn,   // Veyra City: Einsatzlicht an/aus (Haken), Ampel & farbiges Licht (Stärke, Haken)
    LensShotPunchOn, LensCombatLookOn, LensHitFxOn,   // Veyra City: Haken der Kampf-FX (1 = an)
    LensPunchBright, LensPunchContrast, LensPunchShake, LensPunchChroma, LensPunchZoom,   // Schuss-Punch einzeln (1 = Standard)
    LensMarkerFx, LensMarkerFxOn,   // Veyra City: Hitmarker-Effekt (du triffst: Kick, tödlich: Kill-Moment) und Haken
    LensPoliceForce, LensDebugPoints,   // Veyra City: Test - Blaulicht am Rand erzwingen; Messpunkte im Bild zeigen
    LensCombatTint, LensCombatContrast, LensCombatDesat, LensCombatVignette, LensCombatGrain,   // Gefechts-Look einzeln (1 = Standard)
    LensHitRed, LensHitDesat, LensHitBlur, LensHitChroma,   // Treffer-Effekt einzeln
    LensMarkerKick, LensKillDesat, LensKillVignette, LensMarkerZoom,   // Hitmarker-Effekt einzeln
    LensTestSearch, LensTestEls, LensTestShot, LensTestCombat, LensTestHit, LensTestMarker, LensTestKill,   // Test-Schalter (nicht gespeichert);
                                                                     // Schuss/Treffer/Hitmarker/Kill sind Zähler (je Klick +1)
    LensFovZoom, LensFovOn,   // Veyra City: FOV - fester Bildausschnitt (Prozent enger), Haken
    LensSearchSpot, LensSearchGrade, LensSearchVignette,   // Suchgebiet einzeln: Scheinwerfer, Farbe, dunkler Rand
    LensMarkerTint,   // Hitmarker: Rand bei gelbem Kreuz gelb, beim Kill rot statt nur dunkel (0 = aus)
    LensHitBlood,     // Treffer: Blutspritzer am Bildrand, stärker je weniger Leben (0 = aus)
    LensAnamorphicThreshold,   // Veyra City: Schwelle der anamorphen Streifen 0..2 (höher = nur die hellsten Lichter)
    LensSharpenNoise,          // Veyra City: Rauschschutz der Schärfe und Textur 0..100 (0 = aus); läuft in ColorDetailPass
    // Veyra City [147]: Comic (GTA-Artwork-Stil) - Konturen (Stärke, Dicke, Schwelle "inkEdge" seit [149] als
    // DoG-Wert, Farbton), gemalte Flächen
    // (Stärke, Pinselgröße), Farbstufen (Stärke, Anzahl, Weichheit) und die Haken (Gruppe, je Effekt).
    // Gehören zum Look (ColorLookStore v4); laufen in CityLensCompose vor den Lichteffekten.
    LensInk, LensInkWidth, LensInkThreshold, LensInkTint,
    LensPaint, LensPaintSize,
    LensPoster, LensPosterLevels, LensPosterSoft,
    LensComicOn, LensInkOn, LensPaintOn, LensPosterOn,
    // Veyra City [152]: Bloom in der Farbe des Lichts (0 = weiß wie früher, 1 = Lichtfarbe) und Explosionslicht -
    // große helle Flächen (Explosion, Feuer) werfen farbiges Licht weit ins Bild, vor allem nach unten auf den
    // Boden (Stärke, Radius, Schwelle, Haken). Laufen in ColorDetailPass; gehören zu keinem Look.
    LensBloomColor, LensFireLight, LensFireRadius, LensFireThreshold, LensFireOn,
    kColorLensCount
};
struct ColorLensSpec { const char* name; float minimum, maximum, standard; };
inline constexpr std::array<ColorLensSpec,kColorLensCount> kColorLensSpecs{{
    {"lensGhosts",0,100,0}, {"lensGhostThreshold",0,1,0.7f},
    {"flareHalo",0,100,0}, {"flareThreshold",0,1,0.85f}, {"flareCount",0,16,8}, {"flareDispersal",0,1,0.25f},
    {"flareSize",0,1,0.33f}, {"flareCaR",-0.1f,0.1f,0}, {"flareCaG",-0.1f,0.1f,0.01f}, {"flareCaB",-0.1f,0.1f,0.02f},
    {"starburst",0,100,0}, {"starThreshold",0,1,0.8f}, {"starRays",4,8,6}, {"starLength",0.2f,3,1},
    {"starRotation",0,180,0}, {"starChroma",0,1,0.5f},
    {"anamorphic",0,100,0}, {"halation",0,100,0}, {"chromaShift",0,100,0}, {"vignette",0,100,0},
    {"grain",0,100,0}, {"godRays",0,100,0}, {"lensDirt",0,100,0}, {"autoExposure",0,100,0},
    {"godRaysSmoothing",0,10,2.0f}, {"godRaysThreshold",0,2,0.7f}, {"godRaysLength",0.1f,1,0.6f},
    {"policeLights",0,100,0}, {"wantedGlow",0,100,0}, {"wantedTest",0,1,0},
    {"policeMode",0,4,3}, {"policeSpeed",0.25f,100,1.2f}, {"policeRegular",0,1,0.35f},
    {"policeReach",0.15f,100,0.5f},
    {"elsGlow",0,100,0}, {"elsReach",0.3f,100,1}, {"elsWantedOnly",0,1,0},
    {"combatOn",0,1,1}, {"shotPunch",0,100,0}, {"combatLook",0,100,0}, {"hitFx",0,100,0},
    {"elsOn",0,1,1}, {"ampelGlow",0,100,0}, {"ampelOn",0,1,1},
    {"shotPunchOn",0,1,1}, {"combatLookOn",0,1,1}, {"hitFxOn",0,1,1},
    {"punchBright",0,100,1}, {"punchContrast",0,100,1}, {"punchShake",0,100,1}, {"punchChroma",0,100,1}, {"punchZoom",0,100,1},
    {"markerFx",0,100,0}, {"markerFxOn",0,1,1},
    {"policeForce",0,1,0}, {"debugPoints",0,1,0},
    {"combatTint",0,100,1}, {"combatContrast",0,100,1}, {"combatDesat",0,100,1}, {"combatVignette",0,100,1}, {"combatGrain",0,100,1},
    {"hitRed",0,100,1}, {"hitDesat",0,100,1}, {"hitBlur",0,100,1}, {"hitChroma",0,100,1},
    {"markerKick",0,100,1}, {"killDesat",0,100,1}, {"killVignette",0,100,1}, {"markerZoom",0,100,1},
    {"testSearch",0,1,0}, {"testEls",0,1,0}, {"testShot",0,1000,0}, {"testCombat",0,1,0}, {"testHit",0,1000,0}, {"testMarker",0,1000,0}, {"testKill",0,1000,0},
    {"fovZoom",0,100,0}, {"fovOn",0,1,1},
    {"searchSpot",0,100,1}, {"searchGrade",0,100,1}, {"searchVignette",0,100,1},
    {"markerTint",0,100,1}, {"hitBlood",0,100,1},
    {"anamorphicThreshold",0,2,0.8f}, {"sharpenNoise",0,100,0},
    {"ink",0,100,0}, {"inkWidth",0.5f,4,1}, {"inkEdge",0.005f,0.3f,0.03f}, {"inkTint",0,1,0.3f},
    {"paint",0,100,0}, {"paintSize",0.5f,4,1.5f},
    {"poster",0,100,0}, {"posterLevels",2,12,6}, {"posterSoft",0,1,0.8f},
    {"comicOn",0,1,1}, {"inkOn",0,1,1}, {"paintOn",0,1,1}, {"posterOn",0,1,1},
    {"bloomColor",0,1,1}, {"fireLight",0,100,0}, {"fireRadius",0.3f,3,1}, {"fireThreshold",0,1,0.5f}, {"fireOn",0,1,1}}};
constexpr std::array<float,kColorLensCount> colorLensDefaults(){
    std::array<float,kColorLensCount> out{};
    for(int i=0;i<kColorLensCount;++i)out[std::size_t(i)]=kColorLensSpecs[std::size_t(i)].standard;
    return out;
}

struct ColorSettings {
    // Master switch (v4 plan): when false the colour stage does not exist at all
    // - no pass, no tables, no dispatch - so users who want the absolute lowest
    // latency pay nothing. Toggling it changes the graph shape (like NR/SR),
    // while changing the parameters below stays a live uniform update.
    bool enabled=false;
    // White balance: relative to the source metadata (capture has no as-shot WB,
    // so the UI must label these as relative values - plan section 5).
    float temperature=0,tint=0;
    // Light.
    float exposure=0,contrast=0,highlights=0,shadows=0,whites=0,blacks=0;
    // Presence. texture/clarity/dehaze are spatial and land in P2; they are part
    // of the model now so schema and UI do not need another format bump.
    float texture=0,clarity=0,dehaze=0,vibrance=0,saturation=0;
    // Tone curve: parametric regions plus five point curves (0 RGB, 1 R, 2 G, 3 B,
    // 4 reserved for the luminance helper used by the UI preview).
    float paramHighlights=0,paramLights=0,paramDarks=0,paramShadows=0;
    float splitHighlights=0,splitMidtones=0,splitShadows=0;
    std::array<ColorCurve,kColorCurveCount> curves{};
    // Colour mixer (HSL) and the black & white mixer.
    std::array<float,kColorMixerBands> mixerHue{};
    std::array<float,kColorMixerBands> mixerSaturation{};
    std::array<float,kColorMixerBands> mixerLuminance{};
    bool blackWhite=false;
    std::array<float,kColorMixerBands> blackWhiteMix{};
    // Colour grading: shadows, midtones, highlights, global.
    std::array<ColorGradingWheel,kColorGradingZones> grading{};
    float gradingBlending=50,gradingBalance=0;
    // Calibration.
    float calibrationShadowTint=0;
    std::array<float,3> calibrationHue{};
    std::array<float,3> calibrationSaturation{};
    // 3D LUT (.cube) reference, stored as the file *name* inside
    // runtime_local/luts - the export job runs in a separate process and
    // resolves the same folder, so an absolute path would be wrong there.
    // Fixed-size POD keeps EnhancementSettings trivially copyable for the
    // shared-memory export header (ExportJobManager static_assert).
    static constexpr int kLutNameChars=260;
    std::array<wchar_t,kLutNameChars> lutName{};
    float lutStrength=100;
    // Input space: 0 = Cineon log (default for creative LUTs), 1 = sRGB display
    // reference, 2 = PQ. The plan forbids silently applying a display-referred
    // LUT to HDR content, so the choice is explicit and logged.
    int lutInputSpace=0;
    // Per-section bypass (plan T3 "分组眼睛"): bit per colour page section -
    // 0 亮, 1 颜色, 2 曲线, 3 混色器, 4 颜色分级, 5 校准, 6 LUT. A bypassed section
    // is baked as neutral, so the user can A/B one group without losing its
    // numbers. Lives in the settings (not the UI) because it changes the pixels.
    uint32_t groupBypassMask=0;
    bool afterNr=false; // List placement. Node mode uses the actual connections.
    // Veyra City (GTA VI looks): edge sharpening and bloom as multipliers 0..100 (0 = off,
    // 1 = standard), and the brightness bloom starts at 0..1. Run in ColorDetailPass. Not
    // part of the chain preset stream (the UI re-applies them from its preferences); the
    // colour looks (ColorLookStore v3) carry them.
    float sharpen=0,bloom=0,bloomThreshold=0.6f;
    bool hasDefaultFx()const{return sharpen==0&&bloom==0&&bloomThreshold==0.6f;}
    // Veyra City: Linse & Lichter und Experimentell (siehe ColorLens). Wie Schärfe/Bloom nicht im
    // Ketten-Preset-Strom; die Looks (ColorLookStore v4) tragen sie.
    std::array<float,kColorLensCount> lens=colorLensDefaults();
    bool hasDefaultLens()const{return lens==colorLensDefaults();}
    // Veyra City: Look-Stärke als Multiplikator auf alle Effekt-Stärken (Textur, Klarheit, Dunst, Schärfe,
    // Bloom, Linse & Lichter). Die Werte oben bleiben die Grundwerte, die die Regler anzeigen.
    float effectScale=1;

    bool operator==(const ColorSettings&)const=default;
    // Neutral means "renders exactly like no grading at all", ignoring the
    // master switch: enabled+neutral must be a visual no-op (verified by test),
    // which lets the stage early-out instead of running an identity transform.
    bool neutral()const{
        auto copy=*this;
        copy.enabled=false;
        copy.afterNr=false;
        return copy==ColorSettings{};
    }

    // P1 knows only these two LUT spaces plus "no LUT"; anything else is a bug.
    static constexpr int kLutInputCineon=0,kLutInputSrgb=1,kLutInputPq=2;

    bool hasLut()const{return lutName[0]!=0;}
    std::wstring lutNameString()const{return std::wstring(lutName.data());}
    // Rejects separators and drive letters: only a bare file name is accepted.
    bool setLutName(std::wstring_view name){
        if(name.size()>=kLutNameChars)return false;
        if(name.find_first_of(L"\\/:*?\"<>|")!=std::wstring_view::npos)return false;
        lutName.fill(0);
        for(std::size_t i=0;i<name.size();++i)lutName[i]=name[i];
        return true;
    }
    void clearLut(){lutName.fill(0);}

    std::string validate()const{
        const auto unit=[](float v){return std::isfinite(v)&&v>=-100.0f&&v<=100.0f;};
        for(float v:{temperature,tint,contrast,highlights,shadows,whites,blacks,texture,clarity,dehaze,vibrance,saturation,
                     paramHighlights,paramLights,paramDarks,paramShadows,splitHighlights,splitMidtones,splitShadows,
                     gradingBalance,calibrationShadowTint})if(!unit(v))return "colour slider out of range";
        for(float v:{exposure})if(!std::isfinite(v)||v<-5.0f||v>5.0f)return "colour exposure out of range";
        for(float v:mixerHue)if(!unit(v))return "mixer hue out of range";
        for(float v:mixerSaturation)if(!unit(v))return "mixer saturation out of range";
        for(float v:mixerLuminance)if(!unit(v))return "mixer luminance out of range";
        for(float v:blackWhiteMix)if(!unit(v))return "black and white mix out of range";
        for(float v:calibrationHue)if(!unit(v))return "calibration hue out of range";
        for(float v:calibrationSaturation)if(!unit(v))return "calibration saturation out of range";
        for(const auto& wheel:grading){
            if(!std::isfinite(wheel.hue)||wheel.hue<0||wheel.hue>360)return "grading hue out of range";
            if(!std::isfinite(wheel.saturation)||wheel.saturation<0||wheel.saturation>100)return "grading saturation out of range";
            if(!unit(wheel.luminance))return "grading luminance out of range";
        }
        if(!std::isfinite(gradingBlending)||gradingBlending<0||gradingBlending>100)return "grading blending out of range";
        for(float v:{sharpen,bloom})if(!std::isfinite(v)||v<0||v>100)return "sharpen or bloom out of range";
        if(!std::isfinite(bloomThreshold)||bloomThreshold<0||bloomThreshold>1)return "bloom threshold out of range";
        if(!std::isfinite(effectScale)||effectScale<0||effectScale>100)return "effect scale out of range";
        for(int i=0;i<kColorLensCount;++i){
            const float v=lens[std::size_t(i)];const auto& spec=kColorLensSpecs[std::size_t(i)];
            if(!std::isfinite(v)||v<spec.minimum||v>spec.maximum)return "lens effect out of range";
        }
        for(const auto& curve:curves){
            if(curve.count<2||curve.count>kColorCurvePoints)return "colour curve point count out of range";
            for(int i=0;i<curve.count;++i){
                const auto& p=curve.points[i];
                if(!std::isfinite(p.x)||!std::isfinite(p.y)||p.x<0||p.x>1||p.y<0||p.y>1)return "colour curve point out of range";
                if(i>0&&p.x<=curve.points[i-1].x)return "colour curve points must be sorted by x";
            }
        }
        if(!std::isfinite(lutStrength)||lutStrength<0||lutStrength>100)return "lut strength out of range";
        if(lutInputSpace<kLutInputCineon||lutInputSpace>kLutInputPq)return "lut input space out of range";
        if(lutName.back()!=0)return "lut name missing terminator";
        for(wchar_t c:lutName){if(c==0)break;if(c<32||c==L'\\'||c==L'/'||c==L':')return "lut name contains invalid characters";}
        return {};
    }
};

// PresetStore schema v19: one appended block per entry. The field order is part
// of the on-disk format - never reorder without a new version. The stream is
// narrow UTF-8 (PresetStore owns the wide/UTF-8 conversion of lutPath) so this
// header stays free of platform includes.
inline void writeColorSettings(std::ostream& out,const ColorSettings& c,const std::string& lutPathUtf8,bool placement=false){
    out<<(c.enabled?1:0)<<' '<<c.temperature<<' '<<c.tint<<' '<<c.exposure<<' '<<c.contrast<<' '<<c.highlights<<' '<<c.shadows<<' '<<c.whites<<' '<<c.blacks<<' '
       <<c.texture<<' '<<c.clarity<<' '<<c.dehaze<<' '<<c.vibrance<<' '<<c.saturation<<' '
       <<c.paramHighlights<<' '<<c.paramLights<<' '<<c.paramDarks<<' '<<c.paramShadows<<' '
       <<c.splitHighlights<<' '<<c.splitMidtones<<' '<<c.splitShadows<<' '
       <<(c.blackWhite?1:0)<<' '<<c.gradingBlending<<' '<<c.gradingBalance<<' '<<c.calibrationShadowTint<<' '
       <<c.lutStrength<<' '<<c.lutInputSpace<<' '<<std::quoted(lutPathUtf8);
    // v19 keeps the per-section bypass after the LUT reference, so v18 files stay
    // readable (they simply have no mask) and the curves keep their positions.
    out<<' '<<c.groupBypassMask;
    for(const auto& curve:c.curves){
        out<<' '<<curve.count;
        for(int i=0;i<curve.count;++i)out<<' '<<curve.points[std::size_t(i)].x<<' '<<curve.points[std::size_t(i)].y;
    }
    for(float v:c.mixerHue)out<<' '<<v;
    for(float v:c.mixerSaturation)out<<' '<<v;
    for(float v:c.mixerLuminance)out<<' '<<v;
    for(float v:c.blackWhiteMix)out<<' '<<v;
    for(const auto& wheel:c.grading)out<<' '<<wheel.hue<<' '<<wheel.saturation<<' '<<wheel.luminance;
    for(float v:c.calibrationHue)out<<' '<<v;
    for(float v:c.calibrationSaturation)out<<' '<<v;
    if(placement)out<<' '<<int(c.afterNr);
}
// `schemaVersion` is the *file* version: v18 files stop after the LUT reference,
// v19 adds the per-section bypass mask. Callers pass their file's version so old
// presets keep loading.
inline bool readColorSettings(std::istream& in,ColorSettings& c,std::string& lutPathUtf8,int schemaVersion=19,bool placement=false){
    int blackWhite=0,enabled=0;
    if(!(in>>enabled>>c.temperature>>c.tint>>c.exposure>>c.contrast>>c.highlights>>c.shadows>>c.whites>>c.blacks
        >>c.texture>>c.clarity>>c.dehaze>>c.vibrance>>c.saturation
        >>c.paramHighlights>>c.paramLights>>c.paramDarks>>c.paramShadows
        >>c.splitHighlights>>c.splitMidtones>>c.splitShadows
        >>blackWhite>>c.gradingBlending>>c.gradingBalance>>c.calibrationShadowTint
        >>c.lutStrength>>c.lutInputSpace>>std::quoted(lutPathUtf8))||(blackWhite!=0&&blackWhite!=1)||(enabled!=0&&enabled!=1))return false;
    c.enabled=enabled!=0;
    c.blackWhite=blackWhite!=0;
    if(schemaVersion>=19&&!(in>>c.groupBypassMask))return false;
    for(auto& curve:c.curves){
        if(!(in>>curve.count))return false;
        for(int i=0;i<curve.count&&i<kColorCurvePoints;++i)if(!(in>>curve.points[std::size_t(i)].x>>curve.points[std::size_t(i)].y))return false;
    }
    for(float& v:c.mixerHue)if(!(in>>v))return false;
    for(float& v:c.mixerSaturation)if(!(in>>v))return false;
    for(float& v:c.mixerLuminance)if(!(in>>v))return false;
    for(float& v:c.blackWhiteMix)if(!(in>>v))return false;
    for(auto& wheel:c.grading)if(!(in>>wheel.hue>>wheel.saturation>>wheel.luminance))return false;
    for(float& v:c.calibrationHue)if(!(in>>v))return false;
    for(float& v:c.calibrationSaturation)if(!(in>>v))return false;
    if(placement){int after=0;if(!(in>>after)||after<0||after>1)return false;c.afterNr=after!=0;}
    return c.validate().empty();
}
} // namespace veyra::engine
