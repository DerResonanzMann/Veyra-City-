#include "veyra/pipeline/CityLensPass.h"
#include <algorithm>
#include <bit>
#include <chrono>
#include <cmath>
#include <memory>

namespace veyra::pipeline {
namespace {
constexpr DXGI_FORMAT kFormat = DXGI_FORMAT_R16G16B16A16_FLOAT;
float asFloat(uint32_t v) { return std::bit_cast<float>(v); }
}

std::array<float,engine::kColorLensCount> CityLensPass::effective(const engine::ColorSettings& in)
{
    using namespace engine;
    auto v = in.lens;
    const auto off = [&](unsigned bit) { return (in.groupBypassMask & (1u << bit)) != 0; };
    // Veyra City: Linsenreflexe, Halo-Flare und Lichtsterne liegen jetzt in Experimentell (19), das unten
    // in Linse & Lichter (15) sitzt - beide Schalter schalten sie mit aus.
    const bool experimentalOff = off(15) || off(19);
    if (experimentalOff || off(16)) v[LensGhosts] = 0;
    if (experimentalOff || off(17)) v[LensHalo] = 0;
    if (experimentalOff || off(18)) v[LensStar] = 0;
    // Gruppen: 14 Schärfe & Kamera (Aberration, Vignette, Filmkorn), 15 Linse & Lichter (Auto-Belichtung,
    // anamorphe Streifen, Lichtstrahlen), 19 Experimentell (Halation). Linsenschmutz ist entfernt und bleibt 0.
    for (int i = LensAnamorphic; i <= LensAutoExposure; ++i) {
        const unsigned group = (i == LensChroma || i == LensVignette || i == LensGrain) ? 14u
                             : (i == LensAutoExposure || i == LensAnamorphic || i == LensGodRays) ? 15u : 19u;
        // Experimentell sitzt in Linse & Lichter: dessen Schalter (15) schaltet es mit aus.
        const bool parentOff = group == 19u && off(15);
        if (i == LensDirt || parentOff || off(group) || off(unsigned(20 + i - LensAnamorphic))) v[std::size_t(i)] = 0;
    }
    // Veyra City: Fahndungs-Look - Gruppe 30, Blaulicht 28, roter Schimmer 29. Nicht mit der Look-Stärke
    // multipliziert (unten nicht in der Liste): er gehört zu keinem Look.
    if (off(30) || off(28)) v[LensPoliceLights] = 0;
    if (off(30) || off(29)) v[LensWantedGlow] = 0;
    // Testanzeige, Messpunkte, Test-Blaulicht, Einsatzlicht und Ampel-Licht gehören zum Fahndungs-Look.
    if (off(30)) v[LensWantedTest] = v[LensDebugPoints] = v[LensPoliceForce] = v[LensElsGlow] = v[LensAmpelGlow] = 0;
    // Haken der einzelnen Effekte (Werte bleiben gespeichert, 0 = aus).
    if (v[LensElsOn] < 0.5f) v[LensElsGlow] = 0;
    v[LensAmpelGlow] = 0;   // Ampel & farbiges Licht ist entfernt (Einsatzlicht nimmt nur Blaulichter); der Platz bleibt fürs Format
    if (v[LensFovOn] < 0.5f || off(14)) v[LensFovZoom] = 0;   // FOV gehört zu Schärfe & Kamera
    if (v[LensShotPunchOn] < 0.5f) v[LensShotPunch] = 0;
    if (v[LensCombatLookOn] < 0.5f) v[LensCombatLook] = 0;
    if (v[LensHitFxOn] < 0.5f) v[LensHitFx] = 0;
    if (v[LensMarkerFxOn] < 0.5f) v[LensMarkerFx] = 0;
    if (v[LensPoliceLights] <= 0) v[LensPoliceForce] = 0;
    // Test-Schalter wirken nur, wenn ihr Effekt an ist.
    if (v[LensWantedGlow] <= 0) v[LensTestSearch] = 0;
    if (v[LensElsGlow] <= 0) v[LensTestEls] = 0;
    if (v[LensCombatLook] <= 0) v[LensTestCombat] = 0;
    // Kampf-FX: eigener Schalter (combatOn), 0 = Effekt aus.
    if (v[LensCombatOn] < 0.5f) v[LensShotPunch] = v[LensCombatLook] = v[LensHitFx] = v[LensMarkerFx] = 0;
    // Veyra City [147]: Comic sitzt unter Experimentell (in Linse & Lichter) - deren Schalter, der eigene
    // Gruppen-Haken (comicOn) und die Haken je Effekt schalten aus.
    const bool comicOff = experimentalOff || v[LensComicOn] < 0.5f;
    if (comicOff || v[LensInkOn] < 0.5f) v[LensInk] = 0;
    if (comicOff || v[LensPaintOn] < 0.5f) v[LensPaint] = 0;
    if (comicOff || v[LensPosterOn] < 0.5f) v[LensPoster] = 0;
    // Veyra City: Look-Stärke multipliziert alle Effekt-Stärken (Feinregler bleiben).
    const float k = std::isfinite(in.effectScale) ? std::max(0.0f, in.effectScale) : 1.0f;
    for (int i : {LensGhosts, LensHalo, LensStar, LensAnamorphic, LensHalation, LensChroma, LensVignette,
                  LensGrain, LensGodRays, LensAutoExposure, LensInk, LensPaint, LensPoster})
        v[std::size_t(i)] *= k;
    return v;
}

bool CityLensPass::wanted(const engine::ColorSettings& in)
{
    using namespace engine;
    if (!in.enabled) return false;
    const auto v = effective(in);
    for (int i : {LensGhosts, LensHalo, LensStar, LensAnamorphic, LensHalation, LensChroma, LensVignette,
                  LensGrain, LensGodRays, LensAutoExposure, LensPoliceLights, LensWantedGlow, LensWantedTest,
                  LensElsGlow, LensAmpelGlow, LensShotPunch, LensCombatLook, LensHitFx, LensMarkerFx, LensDebugPoints, LensFovZoom,
                  LensInk, LensPaint, LensPoster})
        if (v[std::size_t(i)] > 0) return true;
    return false;
}

bool CityLensPass::prepare(ID3D12Device* device, ID3D12Resource* target)
{
    const auto desc = target->GetDesc();
    if (target == target_ && copy_ && uint32_t(desc.Width) == width_ && desc.Height == height_) return true;
    close();
    if (desc.Format != kFormat) {
        veyra::log::warn("city-lens", std::format("target format {} is not RGBA16F; lens effects skipped", unsigned(desc.Format)));
        return false;
    }
    width_ = uint32_t(desc.Width);
    height_ = desc.Height;
    qWidth_ = (width_ + 3) / 4;
    qHeight_ = (height_ + 3) / 4;
    copy_ = makeTexture(device, width_, height_, kFormat, false);
    statTex_ = makeTexture(device, 1, 1, kFormat, true);
    wantedTex_ = makeTexture(device, 96, 1, kFormat, true);
    for (ComPtr<ID3D12Resource>* t : {std::addressof(quarter_), std::addressof(points_), std::addressof(light_), std::addressof(streakA_), std::addressof(streakB_), std::addressof(glowA_), std::addressof(glowB_), std::addressof(starTmp_), std::addressof(starAcc_), std::addressof(ghost_),
                                      std::addressof(elsHistPrev_), std::addressof(elsHistCur_), std::addressof(elsHist2Prev_), std::addressof(elsHist2Cur_),
                                      std::addressof(elsSrc_), std::addressof(elsTmp_), std::addressof(elsNear_), std::addressof(elsWide_), std::addressof(elsHuge_)})
        *t = makeTexture(device, qWidth_, qHeight_, kFormat, true);
    for (ComPtr<ID3D12Resource>* t : {std::addressof(elsHistPrev_), std::addressof(elsHistCur_), std::addressof(elsHist2Prev_), std::addressof(elsHist2Cur_),
                                      std::addressof(elsSrc_), std::addressof(elsTmp_), std::addressof(elsNear_), std::addressof(elsWide_), std::addressof(elsHuge_)})
        if (!*t) { close(); return false; }
    for (ComPtr<ID3D12Resource>* t : {std::addressof(copy_), std::addressof(statTex_), std::addressof(wantedTex_), std::addressof(quarter_), std::addressof(points_), std::addressof(light_), std::addressof(streakA_), std::addressof(streakB_), std::addressof(glowA_), std::addressof(glowB_), std::addressof(starTmp_), std::addressof(starAcc_), std::addressof(ghost_)})
        if (!*t) { close(); return false; }
    std::vector<uint8_t> cs;
    // down: t0 copy, u0 quarter. point: (t0 quarter, u0 points) und (t0 quarter, u0 glowB).
    // stat: t0 quarter, u0 stat. flare: t0 quarter, t1 points, t2 stat, t3 streak, t4 glow, t5 stars, u0 light.
    // compose: t0 copy, t1 light, t2 stat, t3 wanted, t4 elsNear, t5 elsWide, t6 elsHuge, u0 target. blur: eine Quelle, ein Ziel je Paar.
    // wanted (Fahndungs-Look, Kampf-FX): t0 copy, u0 wanted. els (Einsatzlicht, Ampel): t0 quarter, t1 Verlauf alt,
    // t2 Verlauf 2 alt, t3 wanted, t4 Kopie (volles Bild), u0 Verlauf neu, u1 Verlauf 2 neu, u2 Licht.
    if (!down_.loadShader("CityLensDown.dxil", cs) || !down_.create(device, cs, 2, 1, 1, 28, 0, true) ||
        !point_.loadShader("CityLensPoint.dxil", cs) || !point_.create(device, cs, 6, 1, 1, 8, 0, true) ||
        !stat_.loadShader("CityLensStat.dxil", cs) || !stat_.create(device, cs, 2, 1, 1, 8, 0, true) ||
        !flare_.loadShader("CityLensFlare.dxil", cs) || !flare_.create(device, cs, 8, 7, 1, 24, 0, true) ||
        !blur_.loadShader("CityLensStreak.dxil", cs) || !blur_.create(device, cs, 30, 1, 1, 8, 0, true) ||
        !compose_.loadShader("CityLensCompose.dxil", cs) || !compose_.create(device, cs, 8, 7, 1, 56, 0, true) ||
        !els_.loadShader("CityEls.dxil", cs) || !els_.create(device, cs, 8, 5, 3, 12, 0, false) ||
        !wanted_.loadShader("CityWanted.dxil", cs) || !wanted_.create(device, cs, 2, 1, 1, 16, 0, false)) {
        close();
        return false;
    }
    DescriptorStager stager;
    if (!stager.initialize(device, 64)) { close(); return false; }
    D3D12_SHADER_RESOURCE_VIEW_DESC srv{};
    srv.Format = kFormat;
    srv.ViewDimension = D3D12_SRV_DIMENSION_TEXTURE2D;
    srv.Shader4ComponentMapping = D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING;
    srv.Texture2D.MipLevels = 1;
    stager.stageSrv(copy_.Get(), &srv, down_.heap.Get(), 0);
    makeUav(device, quarter_.Get(), kFormat, cpuHandleOf(down_, 1));
    stager.stageSrv(quarter_.Get(), &srv, point_.heap.Get(), 0);
    makeUav(device, points_.Get(), kFormat, cpuHandleOf(point_, 1));
    stager.stageSrv(quarter_.Get(), &srv, point_.heap.Get(), 2);
    makeUav(device, glowB_.Get(), kFormat, cpuHandleOf(point_, 3));
    // Veyra City: Punktlichter der anamorphen Streifen mit eigener Schwelle (t0 quarter, u0 streakB).
    stager.stageSrv(quarter_.Get(), &srv, point_.heap.Get(), 4);
    makeUav(device, streakB_.Get(), kFormat, cpuHandleOf(point_, 5));
    stager.stageSrv(quarter_.Get(), &srv, stat_.heap.Get(), 0);
    makeUav(device, statTex_.Get(), kFormat, cpuHandleOf(stat_, 1));
    // t6 = ghost_: nur leicht verwischte Lampen, Quelle der Linsenreflexe (klein und klar wie in ReShade).
    ID3D12Resource* const flareSrv[7] = {quarter_.Get(), points_.Get(), statTex_.Get(), streakA_.Get(), glowB_.Get(), starAcc_.Get(), ghost_.Get()};
    for (UINT i = 0; i < 7; ++i) stager.stageSrv(flareSrv[i], &srv, flare_.heap.Get(), i);
    makeUav(device, light_.Get(), kFormat, cpuHandleOf(flare_, 7));
    // Unschärfe-Paare (Quelle -> Ziel): 0-2 Streifen, 3-4 weiches Licht, 5-6 Sternstrahlen, 7 Reflex-Quelle (Kopie),
    // 8-11 Einsatzlicht: Quelle -> naher Schein (waagerecht, senkrecht), naher Schein -> weites Licht,
    // 12-14 weites Licht -> sehr weites Licht. Die weiten Stufen laufen in mehreren Schritten (Ziel -> tmp -> Ziel).
    ID3D12Resource* const pairs[15][2] = {{points_.Get(), streakA_.Get()}, {streakA_.Get(), streakB_.Get()}, {streakB_.Get(), streakA_.Get()},
                                         {glowB_.Get(), glowA_.Get()}, {glowA_.Get(), glowB_.Get()},
                                         {points_.Get(), starTmp_.Get()}, {starTmp_.Get(), starAcc_.Get()},
                                         {glowB_.Get(), ghost_.Get()},
                                         {elsSrc_.Get(), elsTmp_.Get()}, {elsTmp_.Get(), elsNear_.Get()},
                                         {elsNear_.Get(), elsTmp_.Get()}, {elsTmp_.Get(), elsWide_.Get()},
                                         {elsWide_.Get(), elsTmp_.Get()}, {elsTmp_.Get(), elsHuge_.Get()},
                                         {elsHuge_.Get(), elsTmp_.Get()}};
    for (UINT i = 0; i < 15; ++i) {
        stager.stageSrv(pairs[i][0], &srv, blur_.heap.Get(), i * 2);
        makeUav(device, pairs[i][1], kFormat, cpuHandleOf(blur_, i * 2 + 1));
    }
    stager.stageSrv(copy_.Get(), &srv, compose_.heap.Get(), 0);
    stager.stageSrv(light_.Get(), &srv, compose_.heap.Get(), 1);
    stager.stageSrv(statTex_.Get(), &srv, compose_.heap.Get(), 2);
    stager.stageSrv(wantedTex_.Get(), &srv, compose_.heap.Get(), 3);
    stager.stageSrv(elsNear_.Get(), &srv, compose_.heap.Get(), 4);
    stager.stageSrv(elsWide_.Get(), &srv, compose_.heap.Get(), 5);
    stager.stageSrv(elsHuge_.Get(), &srv, compose_.heap.Get(), 6);
    makeUav(device, target, kFormat, cpuHandleOf(compose_, 7));
    stager.stageSrv(quarter_.Get(), &srv, els_.heap.Get(), 0);
    stager.stageSrv(elsHistPrev_.Get(), &srv, els_.heap.Get(), 1);
    stager.stageSrv(elsHist2Prev_.Get(), &srv, els_.heap.Get(), 2);
    stager.stageSrv(wantedTex_.Get(), &srv, els_.heap.Get(), 3);
    stager.stageSrv(copy_.Get(), &srv, els_.heap.Get(), 4);   // volles Bild: kleine, weit entfernte Blaulichter
    makeUav(device, elsHistCur_.Get(), kFormat, cpuHandleOf(els_, 5));
    makeUav(device, elsHist2Cur_.Get(), kFormat, cpuHandleOf(els_, 6));
    makeUav(device, elsSrc_.Get(), kFormat, cpuHandleOf(els_, 7));
    stager.stageSrv(copy_.Get(), &srv, wanted_.heap.Get(), 0);
    makeUav(device, wantedTex_.Get(), kFormat, cpuHandleOf(wanted_, 1));
    target_ = target;
    statValid_ = false;
    wantedValid_ = false;
    elsValid_ = false;
    veyra::log::info("city-lens", std::format("lens pass {}x{} quarter={}x{}", width_, height_, qWidth_, qHeight_));
    return true;
}

bool CityLensPass::run(ID3D12GraphicsCommandList* list, StateTracker& tracker, ID3D12Resource* target,
                       const engine::ColorSettings& settings, bool hdrWorking, const engine::HudProtectRegions& hud)
{
    using namespace engine;
    if (!wanted(settings) || !list || !target || failed_) return true;
    ComPtr<ID3D12Device> device;
    if (FAILED(list->GetDevice(IID_PPV_ARGS(&device))) || !prepare(device.Get(), target)) {
        failed_ = true;
        veyra::log::error("city-lens", "lens pass unavailable; continuing without it");
        return false;
    }
    const auto v = effective(settings);
    const auto at = [&](int i) { return v[std::size_t(i)]; };
    const float workingToScene = hdrWorking ? 80.0f / 203.0f : 1.0f;
    const float aspect = float(width_) / float(std::max(1u, height_));
    const bool ghosts = at(LensGhosts) > 0, halo = at(LensHalo) > 0, star = at(LensStar) > 0;
    const bool streaks = at(LensAnamorphic) > 0, halation = at(LensHalation) > 0, rays = at(LensGodRays) > 0;
    const bool exposure = at(LensAutoExposure) > 0;   // Linsenschmutz (LensDirt) ist entfernt, sein Platz bleibt fürs Format
    const bool light = ghosts || halo || star || streaks || halation || rays;
    const bool needStat = rays || exposure || at(LensElsGlow) > 0 || at(LensAmpelGlow) > 0;   // Einsatzlicht: Tag oder Nacht
    const bool needPoints = star;   // Veyra City: die Streifen haben eigene Punktlichter (eigene Schwelle)
    const bool needGlow = ghosts || halo;
    const bool els = at(LensElsGlow) > 0 || at(LensAmpelGlow) > 0;
    const float elsStrength = std::max(at(LensElsGlow), at(LensAmpelGlow));   // größte Stärke; die Quelle trägt das Verhältnis
    const bool combat = at(LensShotPunch) > 0 || at(LensCombatLook) > 0 || at(LensHitFx) > 0 || at(LensMarkerFx) > 0;
    // Die Erkennung (Sterne, Kompass, Munition, Lebensleiste, Hitmarker) läuft, sobald einer dieser Effekte an ist.
    const bool police = at(LensPoliceLights) > 0 || at(LensWantedGlow) > 0 || at(LensWantedTest) > 0 || at(LensDebugPoints) > 0 || els || combat;
    ++frame_;
    // Zeit seit dem letzten Bild (Sekunden) für Blaulicht-Takt und Übergänge; nach einer Pause höchstens 0,1 s.
    const int64_t nowTicks = std::chrono::steady_clock::now().time_since_epoch().count();
    float dt = lastRunTicks_ != 0
        ? float(double(nowTicks - lastRunTicks_) * double(std::chrono::steady_clock::period::num) / double(std::chrono::steady_clock::period::den))
        : 1.0f / 60.0f;
    if (!std::isfinite(dt) || dt < 0.0f) dt = 0.0f;
    dt = std::min(dt, 0.1f);
    lastRunTicks_ = nowTicks;
    const auto readable = [&]() {
        for (auto* r : {quarter_.Get(), points_.Get(), light_.Get(), statTex_.Get(), streakA_.Get(), glowB_.Get(), starAcc_.Get(), ghost_.Get(), wantedTex_.Get(),
                        elsNear_.Get(), elsWide_.Get(), elsHuge_.Get()})
            tracker.queueTransition(list, r, D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);
    };
    const UINT qx = (qWidth_ + 7) / 8, qy = (qHeight_ + 7) / 8;
    // Veyra City: alle Abstände in Pixeln sind auf 4K (Viertel = 540 Zeilen) abgestimmt. In anderen
    // Größen (z. B. 1440p nach dem Verkleinern) mitskalieren, damit die Effekte gleich aussehen.
    const float px = float(qHeight_) / 540.0f;
    // Eine Unschärfe in Richtung (dx, dy) Pixel pro Abtastung; pair = Quelle/Ziel aus prepare().
    const auto blur = [&](UINT pair, ID3D12Resource* from, ID3D12Resource* to, float dx, float dy,
                          float falloff, bool accumulate, float chroma) {
        tracker.queueTransition(list, from, D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);
        tracker.queueTransition(list, to, D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
        tracker.flushBarriers(list);
        if (accumulate) tracker.uavBarrier(list, to);
        const float c[8] = {asFloat(qWidth_), asFloat(qHeight_), dx, dy, falloff, accumulate ? 1.0f : 0.0f, chroma, 0};
        blur_.bind(list, c, gpuHandleOf(blur_, pair * 2).ptr, gpuHandleOf(blur_, pair * 2 + 1).ptr);
        list->Dispatch(qx, qy, 1);
    };

    tracker.queueTransition(list, target, D3D12_RESOURCE_STATE_COPY_SOURCE);
    tracker.queueTransition(list, copy_.Get(), D3D12_RESOURCE_STATE_COPY_DEST);
    tracker.flushBarriers(list);
    list->CopyResource(copy_.Get(), target);
    tracker.queueTransition(list, copy_.Get(), D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);

    if (light || needStat || els) {
        tracker.queueTransition(list, quarter_.Get(), D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
        tracker.flushBarriers(list);
        float c[28]{};
        c[0] = asFloat(width_); c[1] = asFloat(height_); c[2] = asFloat(qWidth_); c[3] = asFloat(qHeight_);
        c[4] = workingToScene; c[5] = 0.012f;   // weicher Rand der HUD-Bereiche (Bildanteil)
        for (std::size_t i = 0; i < hud.size() && i < 5; ++i) {
            c[8 + i * 4] = hud[i].left; c[9 + i * 4] = hud[i].top; c[10 + i * 4] = hud[i].right; c[11 + i * 4] = hud[i].bottom;
        }
        down_.bind(list, c, gpuHandleOf(down_, 0).ptr, gpuHandleOf(down_, 1).ptr);
        list->Dispatch(qx, qy, 1);
        tracker.queueTransition(list, quarter_.Get(), D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);
    }
    // Punktlichter: einmal mit der Schwelle der Sterne (Sterne, Streifen), einmal mit der Schwelle der
    // Reflexe (Linsenreflexe, Halo-Flare - das Ergebnis wird danach weich verwischt).
    // strict: 0 Streifen, 1 Reflexe/Halo (begrenzt hell), 2 Lichtsterne (nur kleine Lampen) - Veyra City [136]/[137].
    const auto points = [&](UINT slot, ID3D12Resource* to, float threshold, float strict) {
        tracker.queueTransition(list, to, D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
        tracker.flushBarriers(list);
        const float c[8] = {asFloat(qWidth_), asFloat(qHeight_), threshold, px, strict, 0, 0, 0};
        point_.bind(list, c, gpuHandleOf(point_, slot).ptr, gpuHandleOf(point_, slot + 1).ptr);
        list->Dispatch(qx, qy, 1);
    };
    if (needPoints) points(0, points_.Get(), at(LensStarThreshold), 2.0f);
    if (needGlow) {
        const float threshold = ghosts && halo ? std::min(at(LensGhostThreshold), at(LensHaloThreshold))
                                               : ghosts ? at(LensGhostThreshold) : at(LensHaloThreshold);
        points(2, glowB_.Get(), threshold, 1.0f);
        // Weich verwischen: waagerecht und senkrecht, erst fein, dann gröber (Ergebnis in glowB).
        blur(3, glowB_.Get(), glowA_.Get(), 2.0f * px, 0.0f, 3.5f, false, 0.0f);
        blur(4, glowA_.Get(), glowB_.Get(), 0.0f, 2.0f * px, 3.5f, false, 0.0f);
        // Veyra City: Quelle der Linsenreflexe = dieser mittlere Stand (weich, aber nicht verwaschen),
        // nach ghost_ kopiert (Abstand 0 = Kopie). Danach wird nur das Halo-Licht weiter verwischt.
        if (ghosts) blur(7, glowB_.Get(), ghost_.Get(), 0.0f, 0.0f, 3.5f, false, 0.0f);
        blur(3, glowB_.Get(), glowA_.Get(), 5.0f * px, 0.0f, 3.5f, false, 0.0f);
        blur(4, glowA_.Get(), glowB_.Get(), 0.0f, 5.0f * px, 3.5f, false, 0.0f);
    }
    if (streaks) {
        // Veyra City: Punktlichter mit der Streifen-Schwelle (0..2, Standard 0,8 wie bisher) nach B, dann
        // drei waagerechte Durchgänge mit wachsendem Abstand: B -> A -> B -> A.
        points(4, streakB_.Get(), std::clamp(at(LensAnamorphicThreshold), 0.0f, 2.0f), 0.0f);
        blur(2, streakB_.Get(), streakA_.Get(), 1.0f * px, 0.0f, 3.5f, false, 0.0f);
        blur(1, streakA_.Get(), streakB_.Get(), 6.0f * px, 0.0f, 3.5f, false, 0.0f);
        blur(2, streakB_.Get(), streakA_.Get(), 36.0f * px, 0.0f, 3.5f, false, 0.0f);
    }
    if (star) {
        // Jede Linie durch den Stern (zwei Strahlen) einzeln: erst fein, dann lang verwischt und in
        // starAcc aufaddiert. Strahlen 4/6/8 -> 2/3/4 Linien. Pixel sind quadratisch, daher kein Seitenverhältnis.
        const int lines = std::clamp(int(std::lround(at(LensStarRays) / 2.0f)), 2, 4);
        const float len = std::max(0.2f, at(LensStarLength)) * px;
        const float rotation = at(LensStarRotation) * 3.14159265f / 180.0f;
        for (int k = 0; k < lines; ++k) {
            const float a = rotation + 3.14159265f * float(k) / float(lines);
            const float dx = std::cos(a), dy = std::sin(a);
            // Veyra City [134]: erster Durchgang flach (fast gleiche Gewichte), damit er die Lücken zwischen den
            // Abtastungen des langen zweiten Durchgangs (6 x Abstand) füllt - vorher entstanden "Leitern"
            // aus vielen Kopien des Lichts entlang der Strahlen.
            blur(5, points_.Get(), starTmp_.Get(), dx * len, dy * len, 1000.0f, false, 0.0f);
            blur(6, starTmp_.Get(), starAcc_.Get(), dx * 6.0f * len, dy * 6.0f * len, 4.0f, k > 0, at(LensStarChroma));
        }
    }
    if (needStat) {
        tracker.queueTransition(list, statTex_.Get(), D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
        tracker.flushBarriers(list);
        // Belichtung passt sich in etwa einer Sekunde an. Der Lichtschwerpunkt (Ziel der Lichtstrahlen)
        // wird stärker geglättet (Halbwertszeit gut eine halbe Sekunde), sonst wackeln die Strahlen.
        // Glättung der Lichtstrahlen (Regler 0..10, etwa Sekunden bei 30 Quellbildern/s): 0 = der Schwerpunkt
        // folgt sofort, 2 = Standard (wie bisher), 10 = sehr ruhig.
        const float smooth = std::clamp(at(LensGodRaysSmooth), 0.0f, 10.0f);
        const float raysRate = smooth < 0.01f ? 1.0f : 1.0f - std::exp(-1.0f / (30.0f * smooth));
        // Welche Lichter die Strahlen auslösen: etwas unter der Strahlen-Schwelle, damit der Schwerpunkt ruhig bleibt.
        const float statThreshold = std::clamp(at(LensGodRaysThreshold) - 0.15f, 0.0f, 2.0f);   // Schwelle jetzt bis 2
        const float c[8] = {asFloat(qWidth_), asFloat(qHeight_), statValid_ ? 0.0f : 1.0f, 0.04f, raysRate, statThreshold, 0, 0};
        stat_.bind(list, c, gpuHandleOf(stat_, 0).ptr, gpuHandleOf(stat_, 1).ptr);
        list->Dispatch(1, 1, 1);
        statValid_ = true;
    }
    if (police) {
        // Fahndungs-Look: Sterne und Kompass aus der Kopie lesen, Zustand fortschreiben (ein Thread).
        tracker.queueTransition(list, wantedTex_.Get(), D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
        tracker.flushBarriers(list);
        // Test-Schalter als Bits: 0 Suchgebiet, 2 Gefecht, 6 Einsatzlicht. Schuss, Treffer, Hitmarker und
        // tödlich sind Zähler der Test-Knöpfe (je Klick +1 = einmal auslösen).
        unsigned tests = 0;
        if (at(LensTestSearch) > 0.5f) tests |= 1u;
        if (at(LensTestCombat) > 0.5f) tests |= 4u;
        if (at(LensTestEls) > 0.5f) tests |= 64u;
        const float c[16] = {asFloat(width_), asFloat(height_), workingToScene, dt, wantedValid_ ? 0.0f : 1.0f,
                             at(LensPoliceSpeed), at(LensPoliceRegular), at(LensPoliceForce) > 0.5f ? 1.0f : 0.0f,
                             float(tests), std::round(at(LensTestShot)), std::round(at(LensTestHit)), std::round(at(LensTestMarker)),
                             std::round(at(LensTestKill)), 0, 0, 0};
        wanted_.bind(list, c, gpuHandleOf(wanted_, 0).ptr, gpuHandleOf(wanted_, 1).ptr);
        list->Dispatch(1, 1, 1);
        tracker.uavBarrier(list, wantedTex_.Get());
        wantedValid_ = true;
    } else {
        wantedValid_ = false;   // beim Wiedereinschalten frisch anfangen
    }
    if (els) {
        // Einsatzlicht und Ampel-Licht: Lampen in Viertel-Auflösung finden (Verläufe alt -> neu), dann weich
        // machen: naher Schein (etwa 6 Viertel-Pixel bei 4K), weites Licht (etwa 38) und sehr weites Licht
        // (etwa 120, ein gutes Fünftel der Bildhöhe) - die beiden weiten mal Reichweite.
        tracker.queueTransition(list, quarter_.Get(), D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);
        tracker.queueTransition(list, elsHistPrev_.Get(), D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);
        tracker.queueTransition(list, elsHist2Prev_.Get(), D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);
        tracker.queueTransition(list, wantedTex_.Get(), D3D12_RESOURCE_STATE_NON_PIXEL_SHADER_RESOURCE);
        tracker.queueTransition(list, elsHistCur_.Get(), D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
        tracker.queueTransition(list, elsHist2Cur_.Get(), D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
        tracker.queueTransition(list, elsSrc_.Get(), D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
        tracker.flushBarriers(list);
        const float wPolice = elsStrength > 0 ? at(LensElsGlow) / elsStrength : 0.0f;
        const float wAmpel = elsStrength > 0 ? at(LensAmpelGlow) / elsStrength : 0.0f;
        // Schwelle 0,6: ein Licht zählt ab halber Schwelle (0,3) und voll ab 0,6 - Blaulichter sind sehr hell.
        const float c[12] = {asFloat(qWidth_), asFloat(qHeight_), dt, 0.6f, elsValid_ ? 0.0f : 1.0f,
                             wPolice, wAmpel, at(LensElsWantedOnly) > 0.5f ? 1.0f : 0.0f,
                             workingToScene, asFloat(width_), asFloat(height_), 0};
        els_.bind(list, c, gpuHandleOf(els_, 0).ptr, gpuHandleOf(els_, 5).ptr);
        list->Dispatch(qx, qy, 1);
        // Neue Verläufe werden zu den alten für das nächste Bild.
        tracker.queueTransition(list, elsHistCur_.Get(), D3D12_RESOURCE_STATE_COPY_SOURCE);
        tracker.queueTransition(list, elsHistPrev_.Get(), D3D12_RESOURCE_STATE_COPY_DEST);
        tracker.queueTransition(list, elsHist2Cur_.Get(), D3D12_RESOURCE_STATE_COPY_SOURCE);
        tracker.queueTransition(list, elsHist2Prev_.Get(), D3D12_RESOURCE_STATE_COPY_DEST);
        tracker.flushBarriers(list);
        list->CopyResource(elsHistPrev_.Get(), elsHistCur_.Get());
        list->CopyResource(elsHist2Prev_.Get(), elsHist2Cur_.Get());
        elsValid_ = true;
        // Weich machen in Stufen: naher Schein (etwa 6 Viertel-Pixel bei 4K), weites Licht (38 x Reichweite) und
        // sehr weites Licht (120 x Reichweite). Jeder Schritt tastet höchstens so weit wie die bisherige Weichheit -
        // sonst entsteht ein Gitter aus Punkten (das war bei großer Reichweite zu sehen).
        const float reach = std::clamp(at(LensElsReach), 0.3f, 6.0f);
        constexpr float kTapSigma = 3.42f;   // Weichheit eines CityLensStreak-Durchgangs in Abtast-Abständen
        const float maxSigma = 1.5f * float(qHeight_);
        const auto grow = [&](UINT pairFirst, UINT pairV, UINT pairAgain, ID3D12Resource* from, ID3D12Resource* to,
                              float sigma, float target) {
            target = std::min(target, maxSigma);
            bool first = true;
            for (int guard = 0; guard < 8 && (first || sigma < 0.98f * target); ++guard) {
                const float need = std::sqrt(std::max(target * target - sigma * sigma, 0.0f)) / kTapSigma;
                const float step = std::min(need, std::max(sigma, 1.7f));
                blur(first ? pairFirst : pairAgain, first ? from : to, elsTmp_.Get(), step, 0.0f, 3.5f, false, 0.0f);
                blur(pairV, elsTmp_.Get(), to, 0.0f, step, 3.5f, false, 0.0f);
                sigma = std::sqrt(sigma * sigma + kTapSigma * kTapSigma * step * step);
                first = false;
            }
            return sigma;
        };
        float sigma = grow(8, 9, 10, elsSrc_.Get(), elsNear_.Get(), 0.5f, 6.0f * px);
        sigma = grow(10, 11, 12, elsNear_.Get(), elsWide_.Get(), sigma, 38.0f * px * reach);
        grow(12, 13, 14, elsWide_.Get(), elsHuge_.Get(), sigma, 120.0f * px * reach);
    } else {
        elsValid_ = false;
    }
    if (light) {
        readable();
        tracker.queueTransition(list, light_.Get(), D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
        tracker.flushBarriers(list);
        // Veyra City [151]: Lichtsterne unter 1 quadratisch (0,5 -> 0,25, 0,1 -> 0,01, 0,01 -> 0,0001) - das Licht
        // wird linear addiert, und in dunklen Bildern war selbst 0,01 noch deutlich zu sehen. 1 und darüber unverändert.
        const float starIn = std::max(0.0f, at(LensStar));
        const float starAmount = starIn < 1.0f ? starIn * starIn : starIn;
        const float c[24] = {asFloat(qWidth_), asFloat(qHeight_), aspect, float(frame_ % 4096),
            at(LensGhosts), at(LensGhostThreshold), at(LensHalo), at(LensHaloThreshold),
            std::round(at(LensHaloCount)), at(LensHaloDispersal), at(LensHaloSize), at(LensCaR),
            at(LensCaG), at(LensCaB), starAmount, std::round(at(LensStarRays)),
            at(LensStarLength), at(LensStarRotation) * 3.14159265f / 180.0f, at(LensStarChroma), at(LensAnamorphic),
            at(LensHalation), at(LensGodRays), at(LensGodRaysThreshold), at(LensGodRaysLength)};
        flare_.bind(list, c, gpuHandleOf(flare_, 0).ptr, gpuHandleOf(flare_, 7).ptr);
        list->Dispatch(qx, qy, 1);
    }
    readable();
    tracker.queueTransition(list, target, D3D12_RESOURCE_STATE_UNORDERED_ACCESS);
    tracker.flushBarriers(list);
    const float c[56] = {asFloat(width_), asFloat(height_), workingToScene, aspect,
        light ? 1.0f : 0.0f, at(LensChroma), at(LensVignette), at(LensGrain),
        at(LensAutoExposure), float(frame_ % 4096),
        police ? at(LensPoliceLights) : 0.0f, police ? at(LensWantedGlow) : 0.0f,
        police && at(LensWantedTest) > 0.5f ? 1.0f : 0.0f, std::round(at(LensPoliceMode)), at(LensPoliceRegular), at(LensPoliceReach),
        els ? elsStrength : 0.0f, std::clamp(at(LensElsReach), 0.3f, 6.0f), police ? at(LensShotPunch) : 0.0f, police ? at(LensCombatLook) : 0.0f,
        police ? at(LensHitFx) : 0.0f, at(LensPunchBright), at(LensPunchContrast), at(LensPunchShake),
        at(LensPunchChroma), at(LensPunchZoom), police ? at(LensMarkerFx) : 0.0f, police && at(LensDebugPoints) > 0.5f ? 1.0f : 0.0f,
        at(LensCombatTint), at(LensCombatContrast), at(LensCombatDesat), at(LensCombatVignette),
        at(LensCombatGrain), at(LensHitRed), at(LensHitDesat), at(LensHitBlur),
        at(LensHitChroma), at(LensMarkerKick), at(LensKillDesat), at(LensKillVignette),
        at(LensMarkerZoom), at(LensFovZoom), at(LensSearchSpot), at(LensSearchGrade),
        at(LensSearchVignette), at(LensMarkerTint), at(LensHitBlood),
        // Veyra City [147]: Comic - Konturen, gemalte Flächen, Farbstufen.
        at(LensInk), at(LensInkWidth), at(LensInkThreshold), at(LensInkTint), at(LensPaint),
        at(LensPaintSize), at(LensPoster), std::round(at(LensPosterLevels)), at(LensPosterSoft)};
    compose_.bind(list, c, gpuHandleOf(compose_, 0).ptr, gpuHandleOf(compose_, 7).ptr);
    list->Dispatch((width_ + 15) / 16, (height_ + 15) / 16, 1);
    tracker.uavBarrier(list, target);
    return true;
}

void CityLensPass::close()
{
    down_ = {};
    point_ = {};
    stat_ = {};
    flare_ = {};
    compose_ = {};
    blur_ = {};
    wanted_ = {};
    els_ = {};
    for (ComPtr<ID3D12Resource>* t : {std::addressof(elsHistPrev_), std::addressof(elsHistCur_), std::addressof(elsHist2Prev_), std::addressof(elsHist2Cur_),
                                      std::addressof(elsSrc_), std::addressof(elsTmp_), std::addressof(elsNear_), std::addressof(elsWide_), std::addressof(elsHuge_)})
        t->Reset();
    for (ComPtr<ID3D12Resource>* t : {std::addressof(copy_), std::addressof(wantedTex_), std::addressof(quarter_), std::addressof(points_), std::addressof(light_), std::addressof(statTex_), std::addressof(streakA_), std::addressof(streakB_), std::addressof(glowA_), std::addressof(glowB_), std::addressof(starTmp_), std::addressof(starAcc_), std::addressof(ghost_)})
        t->Reset();
    target_ = nullptr;
    width_ = height_ = qWidth_ = qHeight_ = 0;
    statValid_ = false;
    wantedValid_ = false;
    elsValid_ = false;
    lastRunTicks_ = 0;
    failed_ = false;
}

} // namespace veyra::pipeline
