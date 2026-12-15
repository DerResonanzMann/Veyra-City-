// Veyra City - Linse & Lichter, Schritt 5: in voller Größe zusammensetzen. Reihenfolge:
// FOV-Zoom und Schuss-Zucken, chromatische Aberration, Licht dazu, Einsatzlicht, Auto-Belichtung,
// Gefechts-Look, Vignette, Fahndungs-Look (Blaulicht am Rand, Suchgebiet), Treffer, Kill-Moment,
// Schuss-Punch, Filmkorn, Testanzeige und Messpunkte.
cbuffer Params : register(b0) {
    uint width; uint height; float workingToScene; float aspect;
    float lightOn; float chroma; float vignette; float grain;
    float autoExposure; float frame; float police; float wantedGlow;               // wantedGlow = Suchgebiet (rote Sterne)
    float wantedTest; float policeMode; float policeRegular; float policeReach;   // Position 0..4, Gleichmäßigkeit, Reichweite
    float els; float elsReach; float shotPunch; float combatLook;                 // Einsatzlicht (größte Stärke ELS/Ampel), Kampf-FX
    float hitFx; float punchBright; float punchContrast; float punchShake;       // Schuss-Punch einzeln (1 = Standard)
    float punchChroma; float punchZoom; float markerFx; float debugPoints;       // FOV-Zoom, Hitmarker-Effekt, Messpunkte
    float combatTint; float combatContrast; float combatDesat; float combatVignette;   // Gefechts-Look einzeln (1 = Standard)
    float combatGrain; float hitRed; float hitDesat; float hitBlur;                     // Treffer-Effekt einzeln
    float hitChroma; float markerKick; float killDesat; float killVignette;             // Hitmarker-Effekt einzeln
    float markerZoom; float fovZoom; float searchSpot; float searchGrade;              // FOV (Prozent), Suchgebiet einzeln
    float searchVignette; float markerTint; float hitBlood; float inkAmount;              // markerTint: Rand gelb/rot statt dunkel; hitBlood: Blutspritzer
    float inkWidth; float inkThreshold; float inkTint; float paintAmount;                  // Veyra City [147]: Comic - Konturen und gemalte Flächen
    float paintSize; float posterAmount; float posterLevels; float posterSoft;               // und Farbstufen
};
Texture2D<float4> source : register(t0);
Texture2D<float4> light : register(t1);
Texture2D<float4> stat : register(t2);
Texture2D<float4> wanted : register(t3);   // Zustand aus CityWanted (96 x 1): Fahndung und Kampf
Texture2D<float4> elsNear : register(t4);  // Einsatzlicht: naher Schein (Viertel-Auflösung, weich)
Texture2D<float4> elsWide : register(t5);  // Einsatzlicht: weites Licht auf die Umgebung
Texture2D<float4> elsHuge : register(t6);  // Einsatzlicht: sehr weites Licht (färbt die ganze Umgebung)
RWTexture2D<float4> target : register(u0);
SamplerState pointClamp : register(s0);
SamplerState linearClamp : register(s1);

float luma(float3 c) { return dot(max(c, 0.0), float3(0.2126, 0.7152, 0.0722)); }

// Veyra City [147]: Comic (GTA-Artwork-Stil). Alle Abstände in Pixeln bei 1080p, mitskaliert.
// Helligkeit für Kanten und Stufen wahrnehmungsnah (Wurzel), damit dunkle und helle Bereiche gleich reagieren.
float comicLuma(float2 suv) { return sqrt(luma(source.SampleLevel(linearClamp, suv, 0).rgb * workingToScene)); }

// Gemalte Flächen [149]: kantenerhaltender Weichzeichner (bilateral, 5 x 5 Abtastungen) - ähnliche Helligkeit
// wird zu glatten Flächen verrieben, Kanten mit großem Helligkeitssprung bleiben. Vorher (Kuwahara mit wenigen
// Abtastungen) entstanden bei größeren Pinseln eckige Flecken. Über 1 wird der Pinsel größer.
float3 comicPaint(float2 suv, float3 c) {
    const float sp = 1.5 * paintSize * max(1.0, paintAmount) * float(height) / 1080.0;
    const float2 texel = sp / float2(width, height);
    const float lc = sqrt(luma(c * workingToScene));
    float3 acc = 0.0;
    float weights = 0.0;
    [unroll] for (int y = -2; y <= 2; ++y) {
        [unroll] for (int x = -2; x <= 2; ++x) {
            const float3 s = source.SampleLevel(linearClamp, suv + float2(x, y) * texel, 0).rgb;
            const float dl = sqrt(luma(s * workingToScene)) - lc;
            const float w = exp(-float(x * x + y * y) / 4.5) * exp(-dl * dl / (2.0 * 0.06 * 0.06));
            acc += s * w;
            weights += w;
        }
    }
    return lerp(c, acc / max(weights, 1e-6), saturate(paintAmount));
}

// Farbstufen: die Helligkeit springt in wenigen Stufen (Cel-Shading), die Farbe bleibt.
float3 comicPoster(float3 c) {
    const float l = luma(c * workingToScene);
    const float lp = sqrt(l);
    const float x = lp * posterLevels;
    const float w = max(posterSoft, 0.02);
    const float q = (floor(x) + smoothstep(0.5 - 0.5 * w, 0.5 + 0.5 * w, frac(x))) / posterLevels;
    const float ratio = clamp((q * q + 1e-4) / (l + 1e-4), 0.0, 4.0);
    return lerp(c, c * ratio, min(posterAmount, 2.0));
}

// Konturen [149]: Differenz zweier Weichzeichnungen (DoG) statt Sobel - Linien an echten Kanten, auf der
// dunklen Seite, ohne die schwarzen Punkte auf Rauschen und feiner Textur. Schwelle = wie deutlich eine Kante
// sein muss; Farbton 0 = schwarz, 1 = dunkle Farbe des Bilds; über 1 werden es mehr und kräftigere Linien.
float comicBlur(float2 suv, float2 d) {
    float acc = 0.0;
    [unroll] for (int y = -1; y <= 1; ++y) {
        [unroll] for (int x = -1; x <= 1; ++x) {
            const float w = (x == 0 ? 0.5 : 0.25) * (y == 0 ? 0.5 : 0.25);
            acc += w * comicLuma(suv + float2(x, y) * d);
        }
    }
    return acc;
}
float3 comicInk(float2 suv, float3 c) {
    const float2 d = inkWidth * float(height) / 1080.0 / float2(width, height);
    const float dog = comicBlur(suv, d) - comicBlur(suv, 2.0 * d);
    const float th = max(inkThreshold, 0.001);
    const float stroke = saturate(smoothstep(th, 2.0 * th, -dog) * inkAmount);
    const float3 tint = lerp(float3(0.0, 0.0, 0.0), c * 0.28, saturate(inkTint));
    return lerp(c, tint, stroke);
}

float random(uint2 p, uint seed) {
    uint h = p.x * 1973u + p.y * 9277u + seed * 26699u;
    h = (h ^ 61u) ^ (h >> 16);
    h *= 9u;
    h ^= h >> 4;
    h *= 0x27d4eb2du;
    h ^= h >> 15;
    return float(h & 0x00FFFFFFu) / 16777215.0;
}

// Zufallszahl 0..1 aus einer Zahl (gleiche Formel wie in CityWanted, Ganzzahl-Hash).
float hash1(float n) {
    uint x = uint(int(floor(n * 97.0 + 0.5)) + 1000000);
    x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu; x ^= x >> 16;
    return float(x & 0x00FFFFFFu) / 16777215.0;
}

// Blaulicht an einer Stelle des Rands: 0 links, 1 rechts, 2 oben, 3 unten, 4 oben links, 5 oben rechts,
// 6 unten links, 7 unten rechts. Weiche, runde Lichtflecken (Ellipsen von außerhalb des Bildes), keine
// geraden Kanten. reach = wie weit das Licht Richtung Mitte reicht, in Bildhöhen.
float edgeMask(uint edge, float2 uv, float reach) {
    const float2 anchors[8] = { float2(0.0, 0.42), float2(1.0, 0.42), float2(0.5, 0.0), float2(0.5, 1.0),
                                float2(0.0, 0.0), float2(1.0, 0.0), float2(0.0, 1.0), float2(1.0, 1.0) };
    const float2 radii[8] = { float2(1.0, 1.9), float2(1.0, 1.9), float2(2.6, 0.9), float2(2.6, 0.9),
                              float2(1.35, 1.35), float2(1.35, 1.35), float2(1.35, 1.35), float2(1.35, 1.35) };
    const uint e = min(edge, 7u);
    const float2 d = (uv - anchors[e]) * float2(aspect, 1.0) / (radii[e] * max(reach, 0.05));
    const float m = 1.0 - smoothstep(0.0, 1.0, length(d));
    return m * m;
}

// Ein weicher Blitz zwischen a und b (0..1 innerhalb eines halben Zyklus).
float flash(float h, float a, float b) {
    const float x = saturate((h - a) / (b - a));
    const float v = sin(3.14159265 * x);
    return v * v;
}

bool inRect(float2 p, float x, float y, float w, float h) {
    return p.x >= x && p.x < x + w && p.y >= y && p.y < y + h;
}
// Balken: gefüllter Teil in der Farbe, Rest dunkel.
float3 meter(float2 p, float x, float w, float v, float3 on) {
    return (p.x - x) < w * saturate(v) ? on : on * 0.12 + 0.015;
}
uint packedWord(uint pixel) {
    const float4 v = wanted.Load(int3(int(pixel), 0, 0));
    return uint(v.x) | (uint(v.y) << 8) | (uint(v.z) << 16) | (uint(v.w) << 24);
}
float3 stateColour(uint code) {
    // 0 keine Fahndung, 1 graue Sterne, 2 weiße Sterne, 3 blinkende Sterne, 4 rote Sterne (Suchgebiet)
    if (code == 1u) return float3(0.45, 0.45, 0.48);
    if (code == 2u) return float3(0.95, 0.95, 0.95);
    if (code == 3u) return float3(1.0, 0.82, 0.15);
    if (code == 4u) return float3(0.62, 0.3, 1.0);
    return float3(0.06, 0.06, 0.07);
}

// Mini-Schrift 3 x 5 (A-Z) für die Beschriftung der Testanzeige.
static const uint kFont[26] = {11245u, 27566u, 14627u, 27502u, 31143u, 31140u, 14699u, 23533u, 29847u, 4714u, 23469u, 18727u, 24557u, 27501u, 11114u, 27556u, 11123u, 27565u, 14478u, 29842u, 23407u, 23402u, 23549u, 23213u, 23186u, 29351u};
// Beschriftungen: 0 KOMPASS, 1 STERNE, 2 ZUSTAND, 3 SCHUSS, 4 TREFFER, 5 HIT, 6 KILL, 7 BLAULICHT, 8 SUCHGEBIET, 9 GEFECHT, 10 LEBEN, 11 MUNITION, 12 FELD, 13 HITMARKER, 14 MAGAZIN, 15 RESERVE
static const uint kText[106] = {10u, 14u, 12u, 15u, 0u, 18u, 18u, 18u, 19u, 4u, 17u, 13u, 4u, 25u, 20u, 18u, 19u, 0u, 13u, 3u, 18u, 2u, 7u, 20u, 18u, 18u, 19u, 17u, 4u, 5u, 5u, 4u, 17u, 7u, 8u, 19u, 10u, 8u, 11u, 11u, 1u, 11u, 0u, 20u, 11u, 8u, 2u, 7u, 19u, 18u, 20u, 2u, 7u, 6u, 4u, 1u, 8u, 4u, 19u, 6u, 4u, 5u, 4u, 2u, 7u, 19u, 11u, 4u, 1u, 4u, 13u, 12u, 20u, 13u, 8u, 19u, 8u, 14u, 13u, 5u, 4u, 11u, 3u, 7u, 8u, 19u, 12u, 0u, 17u, 10u, 4u, 17u, 12u, 0u, 6u, 0u, 25u, 8u, 13u, 17u, 4u, 18u, 4u, 17u, 21u, 4u};
static const uint kLabelStart[16] = {0u, 7u, 13u, 20u, 26u, 33u, 36u, 40u, 49u, 59u, 66u, 71u, 79u, 83u, 92u, 99u};
static const uint kLabelLen[16] = {7u, 6u, 7u, 6u, 7u, 3u, 4u, 9u, 10u, 7u, 5u, 8u, 4u, 9u, 7u, 7u};
// Zeichnet Beschriftung id mit der Pixelgröße sc ab (x, y) - true, wenn p ein Schriftpunkt ist.
bool drawLabel(float2 p, float x, float y, float sc, uint id) {
    // Auf ganze Pixel gesetzt, damit jeder Schriftpunkt gleich groß und scharf ist.
    const float lx = (p.x - round(x)) / sc, ly = (p.y - round(y)) / sc;
    if (lx < 0.0 || ly < 0.0 || ly >= 5.0) return false;
    const uint ci = uint(lx) / 4u, col = uint(lx) % 4u, row = uint(ly);
    if (ci >= kLabelLen[id] || col >= 3u) return false;
    const uint ch = kText[kLabelStart[id] + ci];
    if (ch >= 26u) return false;
    return ((kFont[ch] >> ((4u - row) * 3u + (2u - col))) & 1u) != 0u;
}

// Testanzeige oben in der Mitte (unter dem Kompass), aufgebaut wie das GTA-HUD: links Leben, Treffer und
// Gefecht; in der Mitte Kompass, Zustand, Blaulicht, Suchgebiet und eine Lupe auf das Fadenkreuz (Hit, Kill);
// rechts Sterne, Schuss und eine Lupe auf die Munition (darauf grüne Punkte = Magazin, blaue = Reserve, so wie
// sie gelesen werden), darunter dasselbe als Raster. Schrift in ganzen Pixeln, damit sie scharf bleibt.
bool testOverlay(uint2 id, out float3 colour) {
    colour = 0.0;
    const float u = float(height) / 1440.0;
    const float W = float(width), H = float(height);
    const float2 p = float2(id) + 0.5;
    const float panelW = round(640.0 * u), panelH = round(208.0 * u);
    const float x0 = round(0.5 * W - 0.5 * panelW), y0 = round(90.0 * u);
    if (!inRect(p, x0, y0, panelW, panelH)) return false;
    colour = float3(0.015, 0.015, 0.02);
    const float sc = max(1.0, round(2.0 * u));             // Schriftpunkt in ganzen Pixeln
    const float lw = max(1.0, u);
    const float3 ink = float3(0.93, 0.94, 0.97);
    const float4 tim = wanted.Load(int3(0, 0, 0)), lvl = wanted.Load(int3(1, 0, 0)), amt = wanted.Load(int3(2, 0, 0));
    const float4 dbg = wanted.Load(int3(3, 0, 0)), k9 = wanted.Load(int3(9, 0, 0)), k10 = wanted.Load(int3(10, 0, 0));
    const float4 k11 = wanted.Load(int3(11, 0, 0)), k12 = wanted.Load(int3(12, 0, 0)), k13 = wanted.Load(int3(13, 0, 0));
    const float4 k14 = wanted.Load(int3(14, 0, 0)), k82 = wanted.Load(int3(82, 0, 0)), k83 = wanted.Load(int3(83, 0, 0));
    const float lx = x0 + 12.0 * u, cx0 = x0 + 222.0 * u, rx = x0 + 438.0 * u;
    if (abs(p.x - round(x0 + 212.0 * u)) < 0.5 * lw || abs(p.x - round(x0 + 428.0 * u)) < 0.5 * lw) { colour = float3(0.14, 0.14, 0.17); return true; }
    // --- links: Leben (letzter ruhiger Stand; bleibt stehen, wenn die Anzeige im Spiel weg ist), Treffer, Gefecht
    if (drawLabel(p, lx, y0 + 10.0 * u, sc, 10u) || drawLabel(p, lx, y0 + 50.0 * u, sc, 4u) || drawLabel(p, lx, y0 + 80.0 * u, sc, 9u)) { colour = ink; return true; }
    const float hw = 190.0 * u;
    if (inRect(p, lx, y0 + 26.0 * u, hw, 12.0 * u)) {
        const float full = k83.y > 0.5 ? 2.0 : 1.0;
        colour = k10.x < 0.0 ? float3(0.08, 0.05, 0.06) : meter(p, lx, hw, k10.x / full, float3(1.0, 0.55, 0.72));
        if (k83.y > 0.5 && abs(p.x - (lx + 0.5 * hw)) < 0.5 * lw) colour = float3(0.0, 0.0, 0.0);
    }
    if (inRect(p, lx + 72.0 * u, y0 + 48.0 * u, 16.0 * u, 14.0 * u)) colour = k10.w < 0.4 ? float3(1.0, 0.1, 0.08) : float3(0.14, 0.03, 0.03);
    if (inRect(p, lx, y0 + 96.0 * u, hw, 8.0 * u)) colour = meter(p, lx, hw, k9.y, float3(1.0, 0.85, 0.1));
    // --- Mitte: Kompass, Zustand, Blaulicht, Suchgebiet
    if (drawLabel(p, cx0, y0 + 10.0 * u, sc, 0u) || drawLabel(p, cx0 + 112.0 * u, y0 + 10.0 * u, sc, 2u)
        || drawLabel(p, cx0, y0 + 50.0 * u, sc, 7u) || drawLabel(p, cx0, y0 + 76.0 * u, sc, 8u)
        || drawLabel(p, cx0 + 56.0 * u, y0 + 106.0 * u, sc, 13u)
        || drawLabel(p, cx0, y0 + 130.0 * u, sc, 5u) || drawLabel(p, cx0 + 152.0 * u, y0 + 130.0 * u, sc, 6u)) { colour = ink; return true; }
    if (length(p - float2(cx0 + 10.0 * u, y0 + 33.0 * u)) < 6.0 * u) colour = tim.x < 0.3 ? float3(1.0, 0.08, 0.06) : float3(0.14, 0.03, 0.03);
    if (length(p - float2(cx0 + 28.0 * u, y0 + 33.0 * u)) < 6.0 * u) colour = tim.y < 0.3 ? float3(0.05, 0.3, 1.0) : float3(0.02, 0.04, 0.14);
    if (inRect(p, cx0 + 112.0 * u, y0 + 26.0 * u, 76.0 * u, 14.0 * u)) colour = stateColour(uint(k11.z + 0.5));
    if (inRect(p, cx0, y0 + 64.0 * u, 190.0 * u, 7.0 * u)) colour = meter(p, cx0, 190.0 * u, amt.x, float3(0.05, 0.3, 1.0));
    if (inRect(p, cx0, y0 + 90.0 * u, 190.0 * u, 7.0 * u)) colour = meter(p, cx0, 190.0 * u, amt.y, float3(0.62, 0.3, 1.0));
    const uint kind = uint(k12.z + 0.5);
    const float3 hitCol = k83.z > 2.5 ? float3(1.0, 0.9, 0.15) : float3(0.95, 0.95, 0.95);
    if (inRect(p, cx0 + 4.0 * u, y0 + 146.0 * u, 16.0 * u, 14.0 * u)) colour = k12.x < 0.3 ? hitCol : float3(0.1, 0.1, 0.1);
    if (inRect(p, cx0 + 160.0 * u, y0 + 146.0 * u, 16.0 * u, 14.0 * u)) colour = k12.y < 0.6 ? float3(1.0, 0.1, 0.15) : float3(0.14, 0.03, 0.05);
    // Lupe auf das Fadenkreuz: das Suchfenster (60 x 60 px bei 1440p) 1,4-fach, Rahmen in der Farbe des Kreuzes,
    // türkises Kreuz = gefundener Punkt.
    const float mx = cx0 + 56.0 * u, my = y0 + 120.0 * u, ms = 84.0 * u;
    if (inRect(p, mx - lw, my - lw, ms + 2.0 * lw, ms + 2.0 * lw)) {
        if (!inRect(p, mx, my, ms, ms)) {
            colour = kind == 2u ? float3(1.0, 0.1, 0.1) : (kind == 3u ? float3(1.0, 0.9, 0.15) : (kind == 1u ? float3(1.0, 1.0, 1.0) : float3(0.1, 0.9, 1.0)));
            return true;
        }
        const float2 local = (p - float2(mx, my)) / 1.4;                       // Bildpunkte im Suchfenster
        const float2 src = float2(0.5 * W - 30.0 * u, 0.5 * H - 30.0 * u) + local;
        colour = source.Load(int3(int2(clamp(src, float2(0.0, 0.0), float2(W - 1.0, H - 1.0))), 0)).rgb * workingToScene;
        const float2 d = local - k14.xy * 2.0 * u;
        if ((abs(d.x) < 0.6 * lw && abs(d.y) < 4.0 * u) || (abs(d.y) < 0.6 * lw && abs(d.x) < 4.0 * u)) colour = float3(0.1, 0.9, 1.0);
        return true;
    }
    // --- rechts: Sterne, Schuss, Munition (Lupe und Raster)
    if (drawLabel(p, rx, y0 + 10.0 * u, sc, 1u) || drawLabel(p, rx + 112.0 * u, y0 + 50.0 * u, sc, 3u)
        || drawLabel(p, rx, y0 + 50.0 * u, sc, 11u)) { colour = ink; return true; }
    const float box = 16.0 * u, gap = 5.0 * u;
    if (p.y >= y0 + 26.0 * u && p.y < y0 + 26.0 * u + box) {
        const float rel = p.x - rx;
        const int slot = int(floor(rel / (box + gap)));
        const float inBox = rel - float(slot) * (box + gap);
        if (rel >= 0.0 && slot >= 0 && slot < 6 && inBox < box) {
            const uint bit = 1u << uint(slot);
            const bool on = (uint(dbg.x) & bit) != 0, isRed = (uint(dbg.y) & bit) != 0;
            const bool held = slot >= 6 - int(round(lvl.x));
            const float edge = min(min(inBox, box - inBox), min(p.y - (y0 + 26.0 * u), y0 + 26.0 * u + box - p.y));
            colour = on ? (isRed ? float3(1.0, 0.05, 0.04) : float3(0.95, 0.95, 0.95)) : float3(0.06, 0.06, 0.07);
            if (edge < 2.0 * u) colour = held ? float3(1.0, 0.75, 0.1) : float3(0.25, 0.25, 0.28);
        }
    }
    if (inRect(p, rx + 164.0 * u, y0 + 48.0 * u, 16.0 * u, 14.0 * u)) colour = k9.x < 0.15 ? float3(1.0, 0.85, 0.1) : float3(0.14, 0.12, 0.03);
    for (uint wv = 0; wv < 3; ++wv) {
        if (inRect(p, rx + 72.0 * u + float(wv) * 11.0 * u, y0 + 51.0 * u, 8.0 * u, 8.0 * u))
            colour = uint(k14.w + 0.5) == wv ? float3(1.0, 0.85, 0.1) : float3(0.16, 0.16, 0.18);
    }
    // Lupe auf das benutzte Munitions-Feld (136 x 42 px bei 1440p, 1,35-fach), Rahmen: grün = ruhiger Stand
    // gemerkt, gelb = sichtbar, grau = nicht sichtbar.
    const float tops[3] = {35.0, 88.0, 136.0};
    const float top = tops[min(uint(k14.w + 0.5), 2u)];
    const float ax0 = rx, ay0 = y0 + 68.0 * u, aw = 136.0 * 1.35 * u, ah = 42.0 * 1.35 * u;
    if (inRect(p, ax0 - lw, ay0 - lw, aw + 2.0 * lw, ah + 2.0 * lw)) {
        if (!inRect(p, ax0, ay0, aw, ah)) {
            colour = k13.y > 0.5 ? float3(0.1, 0.85, 0.35) : (k13.x > 0.5 ? float3(0.9, 0.8, 0.15) : float3(0.35, 0.35, 0.4));
            return true;
        }
        const float2 local = (p - float2(ax0, ay0)) / 1.35;                    // Bildpunkte im Feld
        const float2 src = float2(W - (2560.0 - 2380.0) * u, top * u) + local;
        colour = source.Load(int3(int2(clamp(src, float2(0.0, 0.0), float2(W - 1.0, H - 1.0))), 0)).rgb * workingToScene;
        const float stepX = 136.0 / 67.0 * u, stepY = 42.0 / 13.0 * u;
        const float gx = round(local.x / stepX), gyy = round(local.y / stepY);
        if (gx >= 0.0 && gx < 68.0 && gyy >= 0.0 && gyy < 14.0 && abs(local.x - gx * stepX) < 0.45 * u && abs(local.y - gyy * stepY) < 0.45 * u) {
            const uint i = uint(gyy) * 68u + uint(gx);
            if ((packedWord(16u + (i >> 5)) & (1u << (i & 31u))) != 0u)
                colour = gx >= k82.y ? float3(0.35, 0.6, 1.0) : (gx >= k82.x ? float3(0.2, 1.0, 0.4) : float3(0.7, 0.7, 0.7));
        }
        return true;
    }
    // darunter: das Raster, wie es gelesen wird (68 x 14)
    const float gx0 = rx, gy0 = y0 + 132.0 * u, cw = 2.7 * u, ch = 4.6 * u;
    if (inRect(p, gx0, gy0, 68.0 * cw, 14.0 * ch)) {
        const uint gx = min(uint((p.x - gx0) / cw), 67u), gyy = min(uint((p.y - gy0) / ch), 13u);
        const uint i = gyy * 68u + gx;
        const bool isSet = (packedWord(16u + (i >> 5)) & (1u << (i & 31u))) != 0u;
        const bool isRes = float(gx) >= k82.y, isMag = !isRes && float(gx) >= k82.x;
        const float3 on = isMag ? float3(0.3, 1.0, 0.45) : (isRes ? float3(0.35, 0.6, 1.0) : float3(0.7, 0.7, 0.7));
        colour = isSet ? on : (isMag ? float3(0.03, 0.08, 0.04) : (isRes ? float3(0.03, 0.05, 0.1) : float3(0.05, 0.05, 0.06)));
    }
    return true;
}

// Ein Messpunkt: kleines Quadrat (halbe Kantenlänge r) um q.
bool dotAt(float2 p, float2 q, float r) {
    return abs(p.x - q.x) <= r && abs(p.y - q.y) <= r;
}

// Messpunkte: zeigt direkt im Bild, wo gemessen wird. Grün = erkannt / weiß gelesen, magenta = nicht.
//   Sterne: je Platz die 10 Punkte auf den Zacken und die 15 Punkte in den Kerben (dort muss der schwarze Rand sein).
//   Kompass: Linie unter der Leiste. Munition: die drei möglichen Felder (gelb = benutzt), im benutzten Feld
//   jeder weiß gelesene Punkt grün/blau. Lebensleiste: Suchlinie (türkis = Leiste gefunden), 16 bzw. 32 Punkte
//   (grün = gefüllt), Teilstrich-Fenster gelb.
//   Fadenkreuz: türkises Suchfenster, Kreuz = gefundener Punkt (weiß/rot = Hitmarker erkannt).
bool measurePoints(uint2 id, out float3 colour) {
    colour = 0.0;
    const float u = float(height) / 1440.0;
    const float W = float(width), H = float(height);
    const float2 p = float2(id) + 0.5;
    const float4 tim = wanted.Load(int3(0, 0, 0)), dbg = wanted.Load(int3(3, 0, 0));
    const float pr = max(1.0, 1.0 * u);
    const float lw = max(1.0, u);   // Linienbreite: mindestens 1 Pixel (sonst fehlen Linien bei 1080p)
    // Sterne (Mitten bei x 2256..2497, y 59; rechts verankert)
    if (p.y < 80.0 * u && p.y > 38.0 * u && p.x > W - 330.0 * u) {
        const float starX[6] = {2256.0, 2304.0, 2352.0, 2401.0, 2449.0, 2497.0};
        for (uint i = 0; i < 6; ++i) {
            const float2 centre = float2(W - (2560.0 - starX[i]) * u, 59.0 * u);
            if (length(p - centre) > 14.0 * u) continue;
            const bool on = (uint(dbg.x) & (1u << i)) != 0, isRed = (uint(dbg.y) & (1u << i)) != 0;
            for (uint z = 0; z < 5; ++z) {
                const float a = radians(-90.0 + 72.0 * float(z));
                const float n = a + radians(36.0);
                const float2 da = float2(cos(a), sin(a)), dn = float2(cos(n), sin(n));
                if (dotAt(p, centre + da * 8.0 * u, pr) || dotAt(p, centre + da * 11.0 * u, pr)) {
                    colour = on ? (isRed ? float3(1.0, 0.15, 0.1) : float3(0.2, 1.0, 0.4)) : float3(1.0, 0.2, 0.9);
                    return true;
                }
                if (dotAt(p, centre + dn * 7.5 * u, 0.6 * pr) || dotAt(p, centre + dn * 8.5 * u, 0.6 * pr) || dotAt(p, centre + dn * 9.5 * u, 0.6 * pr)) {
                    colour = float3(0.1, 0.9, 1.0);
                    return true;
                }
            }
        }
    }
    // Kompass (y 45..47, x 930..1600 um die Mitte)
    const float kx = p.x - (0.5 * W - 350.0 * u);
    if (kx >= 0.0 && kx < 670.0 * u && abs(p.y - 51.0 * u) < lw) {
        colour = tim.x < 0.3 ? float3(1.0, 0.1, 0.1) : (tim.y < 0.3 ? float3(0.1, 0.4, 1.0) : float3(0.5, 0.5, 0.5));
        return true;
    }
    // Munition: drei mögliche Felder (x 2380..2516; y 35/88/136, je 42 hoch)
    const float ax = p.x - (W - (2560.0 - 2380.0) * u);
    if (ax > -4.0 * u && ax < 140.0 * u && p.y > 30.0 * u && p.y < 182.0 * u) {
        const float4 k14 = wanted.Load(int3(14, 0, 0)), k13 = wanted.Load(int3(13, 0, 0));
        const uint used = uint(k14.w + 0.5);
        const float tops[3] = {35.0, 88.0, 136.0};
        for (uint wv = 0; wv < 3; ++wv) {
            const float ay = p.y - tops[wv] * u;
            if (ay < -3.0 * u || ay > 45.0 * u) continue;
            if (ax < -2.0 * u - lw || ax > 138.0 * u + lw || ay < -2.0 * u - lw || ay > 44.0 * u + lw) continue;
            const bool frame = (ax < -2.0 * u || ax > 138.0 * u || ay < -2.0 * u || ay > 44.0 * u);
            if (frame) {
                colour = wv == used ? (k13.y > 0.5 ? float3(0.2, 1.0, 0.4) : float3(1.0, 0.85, 0.1)) : float3(0.45, 0.45, 0.5);
                return true;
            }
            if (wv == used) {
                const float stepX = 136.0 / 67.0 * u, stepY = 42.0 / 13.0 * u;
                const float gx = round(ax / stepX), gyy = round(ay / stepY);
                if (gx >= 0.0 && gx < 68.0 && gyy >= 0.0 && gyy < 14.0 && dotAt(p, float2(gx * stepX, gyy * stepY), 0.75 * u) ) {
                    const uint i = uint(gyy) * 68u + uint(gx);
                    if ((packedWord(16u + (i >> 5)) & (1u << (i & 31u))) != 0u) {
                        // Magazin grün, Reserve blau (nur das Magazin zählt für Schüsse)
                        const float4 k82 = wanted.Load(int3(82, 0, 0));
                        colour = gx >= k82.y ? float3(0.35, 0.6, 1.0) : (gx >= k82.x ? float3(0.2, 1.0, 0.4) : float3(0.7, 0.7, 0.7));
                        return true;
                    }
                }
            }
        }
    }
    // Lebensleiste: Suchlinie bei x 100 (y 36..62), dann 16 Punkte links (x 88..164) und - wenn der Teilstrich
    // da ist - 16 rechts (x 184..264) auf drei Zeilen um die gefundene Mitte; Teilstrich-Fenster gelb.
    if (p.x < 280.0 * u && p.y > 33.0 * u && p.y < 66.0 * u) {
        const float4 k10 = wanted.Load(int3(10, 0, 0)), k83 = wanted.Load(int3(83, 0, 0));
        const float yc = k83.x;
        if (abs(p.x - 100.0 * u) < 0.5 * lw && p.y > 36.0 * u && p.y < 63.0 * u) {
            colour = k83.w > 0.5 ? float3(0.1, 0.9, 1.0) : float3(1.0, 0.2, 0.9);
            return true;
        }
        for (uint b = 0; b < 32; ++b) {
            if (b >= 16u && k83.y < 0.5) break;
            const float X = (b < 16u ? 88.0 + float(b) * (76.0 / 15.0) : 184.0 + float(b - 16u) * (80.0 / 15.0)) * u;
            if (dotAt(p, float2(X, (yc - 3.0) * u), pr) || dotAt(p, float2(X, yc * u), pr) || dotAt(p, float2(X, (yc + 3.0) * u), pr)) {
                colour = float(b) < k10.y * 16.0 - 0.5 ? float3(0.2, 1.0, 0.4) : float3(1.0, 0.2, 0.9);
                return true;
            }
        }
        if (p.x > 167.0 * u && p.x < 179.0 * u && (abs(p.y - (yc - 6.0) * u) < 0.5 * lw || abs(p.y - (yc + 6.0) * u) < 0.5 * lw)) {
            colour = k83.y > 0.5 ? float3(1.0, 0.8, 0.1) : float3(0.45, 0.45, 0.5);
            return true;
        }
    }
    // Fadenkreuz: Suchfenster (+-30 px um die Bildmitte) und gefundener Punkt
    const float2 c0 = float2(0.5 * W - 30.0 * u, 0.5 * H - 30.0 * u);
    const float2 r = p - c0;
    const float sz = 60.0 * u;
    if (r.x > -lw && r.y > -lw && r.x < sz + lw && r.y < sz + lw) {
        if (r.x < 0.0 || r.y < 0.0 || r.x > sz || r.y > sz) { colour = float3(0.1, 0.9, 1.0); return true; }
        const float4 k14 = wanted.Load(int3(14, 0, 0)), k12 = wanted.Load(int3(12, 0, 0));
        const float2 d = p - (c0 + k14.xy * 2.0 * u);
        if ((abs(d.x) < 0.5 * lw + 0.25 && abs(d.y) < 5.0 * u) || (abs(d.y) < 0.5 * lw + 0.25 && abs(d.x) < 5.0 * u)) {
            colour = k12.z > 1.5 ? float3(1.0, 0.1, 0.1) : (k12.z > 0.5 ? float3(1.0, 1.0, 1.0) : float3(0.1, 0.9, 1.0));
            return true;
        }
    }
    return false;
}

// Veyra City: Blutspritzer am Bildrand (Treffer). Große Spritzer in einem Raster (in Bildhöhen): ein leicht
// länglicher, gewellter Fleck mit bis zu 5 Tröpfchen in Spritzrichtung, dazu feiner Sprühnebel. Ob in einer
// Zelle etwas liegt, entscheidet eine Zufallszahl - je mehr "amount" und je näher am Rand, desto eher.
float bloodMask(float2 uv, float amount, float seed) {
    if (amount <= 0.01) return 0.0;
    const float2 p = (uv - 0.5) * float2(aspect, 1.0);
    const float rim = 0.5 * length(float2(aspect, 1.0));
    const float am = min(amount, 1.5);
    float m = 0.0;
    {
        const float cell = 0.2;
        const float2 base = floor(p / cell);
        [unroll] for (int oy = -1; oy <= 1; ++oy) {
            [unroll] for (int ox = -1; ox <= 1; ++ox) {
                const float2 cid = base + float2(float(ox), float(oy));
                const float n = cid.x * 37.0 + cid.y * 101.0 + seed * 7.31;
                const float2 centre = (cid + 0.5 + (float2(hash1(n), hash1(n + 0.21)) - 0.5) * 0.7) * cell;
                const float edgeW = smoothstep(0.45, 1.0, length(centre) / rim);
                if (hash1(n + 0.43) >= amount * edgeW * 1.2) continue;
                const float R = cell * (0.1 + 0.16 * hash1(n + 0.65)) * (0.75 + 0.35 * am);
                const float dirA = 6.2832 * hash1(n + 0.87), stretch = 1.0 + 0.7 * hash1(n + 1.09);
                const float2 d = p - centre;
                // Weit weg vom ganzen Spritzer (Fleck und Tröpfchen liegen in 3,3 R x Streckung): nichts rechnen.
                if (dot(d, d) > (3.3 * R * stretch) * (3.3 * R * stretch)) continue;
                const float cs = cos(dirA), sn = sin(dirA);
                const float2 q = float2(d.x * cs + d.y * sn, -d.x * sn + d.y * cs);
                const float ang = atan2(q.y, q.x);
                const float wob = 1.0 + 0.08 * sin(3.0 * ang + 6.28 * hash1(n + 1.31)) + 0.05 * sin(7.0 * ang + 6.28 * hash1(n + 1.53));
                float drop = 1.0 - smoothstep(0.85 * R, R, length(float2(q.x / stretch, q.y)) / wob);
                [unroll] for (int j = 0; j < 5; ++j) {
                    const float hj = n + 2.0 + float(j) * 0.37;
                    const float a = (hash1(hj) - 0.5) * 1.3;
                    const float dist = R * stretch * (1.2 + 1.8 * hash1(hj + 0.11));
                    const float rr = R * (0.08 + 0.22 * hash1(hj + 0.23));
                    drop = max(drop, 1.0 - smoothstep(0.75 * rr, rr, length(q - float2(cos(a), sin(a)) * dist)));
                }
                m = max(m, drop);
            }
        }
    }
    {
        const float cell = 0.045;
        const float2 base = floor(p / cell);
        [unroll] for (int oy = -1; oy <= 1; ++oy) {
            [unroll] for (int ox = -1; ox <= 1; ++ox) {
                const float2 cid = base + float2(float(ox), float(oy));
                const float n = cid.x * 37.0 + cid.y * 101.0 + seed * 7.31 + 503.0;
                const float2 centre = (cid + 0.5 + (float2(hash1(n), hash1(n + 0.21)) - 0.5) * 0.8) * cell;
                const float edgeW = smoothstep(0.55, 1.0, length(centre) / rim);
                if (hash1(n + 0.43) >= amount * edgeW * 0.9) continue;
                const float r = cell * (0.05 + 0.15 * hash1(n + 0.65));
                m = max(m, 1.0 - smoothstep(0.7 * r, r, length(p - centre)));
            }
        }
    }
    return m;
}

[numthreads(16,16,1)]
void main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= width || id.y >= height) return;
    const float2 uv = (float2(id.xy) + 0.5) / float2(width, height);
    const float4 original = source[id.xy];
    float3 c = original.rgb;
    const float radial = length((uv - 0.5) * float2(aspect, 1.0)) / (0.5 * length(float2(aspect, 1.0)));
    // Kampf-FX: Zustand aus CityWanted (9: seit Schuss, Gefecht, Schuss-Zähler; 10: .w seit Treffer;
    // 12: seit Hitmarker, seit tödlichem Hitmarker).
    const bool combat = shotPunch > 0.0 || combatLook > 0.0 || hitFx > 0.0 || markerFx > 0.0;
    const float4 k9 = combat ? wanted.Load(int3(9, 0, 0)) : float4(8.0, 0.0, 0.0, 0.0);
    const float4 k10 = combat ? wanted.Load(int3(10, 0, 0)) : float4(0.0, 0.0, 0.0, 8.0);
    const float4 k12 = combat ? wanted.Load(int3(12, 0, 0)) : float4(8.0, 8.0, 0.0, 0.0);
    const float punch = shotPunch > 0.0 && k9.x < 0.4 ? shotPunch * exp(-k9.x / 0.07) : 0.0;
    const float zoomKick = shotPunch > 0.0 && punchZoom > 0.0 && k9.x < 0.8 ? shotPunch * punchZoom * exp(-k9.x / 0.12) : 0.0;
    const float hit = hitFx > 0.0 && k10.w < 1.5 ? hitFx * exp(-k10.w / 0.35) : 0.0;
    const float marked = markerFx > 0.0 && k12.x < 0.5 ? markerFx * exp(-k12.x / 0.08) : 0.0;   // du triffst
    const float kill = markerFx > 0.0 && k12.y < 2.0 ? markerFx * exp(-k12.y / 0.4) : 0.0;       // tödlich
    // FOV: fester Bildausschnitt (Prozent enger), zur Mitte hin.
    float2 suv = fovZoom > 0.0 ? 0.5 + (uv - 0.5) / (1.0 + 0.01 * fovZoom) : uv;
    // FOV-Zoom: beim Schuss kurz etwas hinein (1,2 % je Stärke 1) und zurück, Hitmarker und Kill etwas mit.
    const float zoom = min(0.012 * zoomKick + (0.004 * marked + 0.012 * kill) * markerZoom, 0.08);
    if (zoom > 0.0001) suv = 0.5 + (suv - 0.5) * (1.0 - zoom);
    float extraChroma = 0.0;
    if (punch > 0.001) {
        // Schuss-Zucken: das Bild springt ein paar Pixel in eine je Schuss andere Richtung und federt zurück.
        const float a = 6.2831853 * hash1(k9.z + 0.5);
        suv += float2(cos(a) / aspect, sin(a)) * (3.0 / 1440.0) * min(punch * punchShake, 20.0);   // 3 px (bei 1440p) je Stärke 1
        extraChroma = 0.8 * punch * punchChroma;
    }
    if (any(suv != uv)) c = source.SampleLevel(linearClamp, suv, 0).rgb;
    if (chroma > 0.0 || extraChroma > 0.0 || hit > 0.01) {
        // Rot nach außen, Blau nach innen - zum Rand hin stärker, wie bei einer echten Linse.
        const float2 d = (uv - 0.5) * (chroma + extraChroma + 1.2 * hit * hitChroma) * 0.0056;
        c.r = source.SampleLevel(linearClamp, suv + d, 0).r;
        c.b = source.SampleLevel(linearClamp, suv - d, 0).b;
    }
    if (hit > 0.05 && hitBlur > 0.0) {
        // Treffer: kurz leicht verschwommen (vier Abtastungen etwas daneben).
        const float2 o = float2(3.0, 3.0) / float2(width, height) * min(hit * hitBlur, 4.0);
        const float3 blur = 0.25 * (source.SampleLevel(linearClamp, suv + o, 0).rgb + source.SampleLevel(linearClamp, suv - o, 0).rgb
                          + source.SampleLevel(linearClamp, suv + float2(o.x, -o.y), 0).rgb + source.SampleLevel(linearClamp, suv - float2(o.x, -o.y), 0).rgb);
        c = lerp(c, blur, saturate(0.6 * hit));
    }
    // Veyra City [147]: Comic - zuerst gemalte Flächen, dann Farbstufen, zuletzt die Konturen darüber.
    if (paintAmount > 0.0) c = comicPaint(suv, c);
    if (posterAmount > 0.0) c = comicPoster(c);
    if (inkAmount > 0.0) c = comicInk(suv, c);
    c *= workingToScene;
    if (lightOn > 0.0) c += light.SampleLevel(linearClamp, uv, 0).rgb;
    if (els > 0.0) {
        // Einsatzlicht (ELS-Stil) und Ampel-Licht: Schein um die Lampe (nah) und ihr Licht auf Boden, Wände
        // und Autos im Umkreis (weit und sehr weit). Das Licht färbt ein (hell beleuchtete Flächen mehr), wird
        // aber nicht beliebig hell: mehr Lampen oder näher dran = kräftiger, bis zu einer Grenze. Stärke und
        // "Nur bei Fahndung" stecken schon in der Quelle (CityEls); els = größte Stärke.
        const float3 nearLight = elsNear.SampleLevel(linearClamp, uv, 0).rgb;
        const float3 wideLight = elsWide.SampleLevel(linearClamp, uv, 0).rgb;
        const float3 hugeLight = elsHuge.SampleLevel(linearClamp, uv, 0).rgb;
        const float rc = clamp(elsReach, 0.3, 6.0);
        const float r2 = rc * rc;
        // Stärke macht das Licht weiter und kräftiger, aber nie mehr als eine feste Grenze (kein Schleier
        // über dem ganzen Bild).
        const float3 spill = 0.6 * (1.0 - exp(-300.0 * els * r2 * wideLight)) + 0.4 * (1.0 - exp(-2500.0 * els * r2 * hugeLight));
        // Tag oder Nacht (mittlere Bildhelligkeit aus der Bildstatistik, log2): bei Sonne färbt Blaulicht die
        // Umgebung kaum (wie echt), in der Dämmerung mehr, nachts voll.
        const float sceneLog = stat.Load(int3(0, 0, 0)).x;
        const float night = isfinite(sceneLog) ? lerp(0.12, 1.0, saturate((-1.8 - sceneLog) / 3.0)) : 1.0;
        // Schein um die Lampe (kräftiger, farbiger Kern), dazu ein leichter Lichtnebel und das Licht auf den Flächen.
        // Schein um die Lampe: kräftiger, farbiger Kern, der weich sättigt (je Farbkanal höchstens +1,4).
        c += 1.4 * (1.0 - exp(-1.2 * els * nearLight * (0.2 + 0.8 * night)));
        // Helle Flächen (Himmel, Sonnenlicht) bekommen kaum Farbe ab - Blaulicht färbt den Himmel nicht ein.
        const float sky = 1.0 - smoothstep(0.3, 0.9, luma(c));
        c += night * sky * spill * (0.012 + 0.5 * c);
    }
    if (autoExposure > 0.0) {
        // Ziel: mittleres Grau. Höchstens 1,5 Blenden heller oder dunkler.
        const float4 st = stat.Load(int3(0, 0, 0));
        const float ev = clamp((-2.47 - st.x) * 0.3 * autoExposure, -1.5, 1.5);
        c *= exp2(ev);
    }
    const float fight = combatLook > 0.0 ? combatLook * k9.y : 0.0;
    if (fight > 0.001) {
        // Gefechts-Look: kälter, kontrastreicher, etwas entsättigt, dunklerer Rand.
        const float l = luma(c);
        float3 graded = lerp(float3(l, l, l), c, saturate(1.0 - 0.2 * combatDesat)) * lerp(float3(1.0, 1.0, 1.0), float3(0.94, 1.0, 1.08), min(combatTint, 4.0));
        graded = 0.18 * pow(max(graded / 0.18, 0.0), 1.0 + 0.18 * min(combatContrast, 10.0));
        graded *= 1.0 - saturate(0.35 * combatVignette) * smoothstep(0.45, 1.1, radial);
        c = lerp(c, graded, saturate(0.5 * fight));   // 1 = halb, ab 2 = ganz
    }
    if (vignette > 0.0) {
        // 1 = volle Vignette; darüber wächst der dunkle Rand weiter nach innen.
        const float inner = 0.35 - 0.3 * saturate(vignette - 1.0);
        c *= lerp(1.0, 1.0 - smoothstep(inner, 1.1, radial), saturate(vignette));
    }
    if (police > 0.0 || wantedGlow > 0.0) {
        const float4 lvl = wanted.Load(int3(1, 0, 0));
        const float4 amt = wanted.Load(int3(2, 0, 0));
        if (police > 0.0 && amt.x > 0.001) {
            // Blaulicht im Augenwinkel wie ein echter Lichtbalken: erste Hälfte rot, zweite blau, je drei
            // kurze Blitze. Gleichmäßigkeit 1 = immer gleich. Weniger = wie mehrere echte Streifenwagen
            // durcheinander: 1 bis 4 Blitze je Hälfte, verschobene Zeitpunkte, jeder Blitz eigene Stärke,
            // manchmal blitzt gleichzeitig ein zweiter Wagen in der anderen Farbe auf der Gegenseite (das
            // Tempo je Zyklus schwankt zusätzlich, siehe CityWanted). Mehr Sterne = etwas stärker.
            const float phase = lvl.z;
            const float cycle = wanted.Load(int3(4, 0, 0)).y;
            const uint second = phase < 0.5 ? 0u : 1u;
            const float seed = cycle * 2.0 + float(second);
            const float h = frac(phase * 2.0);
            const float irregular = 1.0 - saturate(policeRegular);
            // Anzahl der Blitze in dieser Hälfte: 3, unregelmäßig 1..4.
            const uint count = hash1(seed + 5.9) < irregular ? 1u + min(uint(hash1(seed + 2.3) * 4.0), 3u) : 3u;
            const float slot = 0.8 / float(count);
            float env = 0.0;
            for (uint f = 0; f < 4u; ++f) {
                if (f >= count) break;
                const float fs = seed * 4.0 + float(f);
                const float centre = (float(f) + 0.5) * slot + irregular * 0.5 * slot * (hash1(fs + 1.7) - 0.5);
                const float spread = 0.32 * slot * lerp(1.0, 0.6 + 0.8 * hash1(fs + 4.4), irregular);
                env += lerp(1.0, 0.25 + 1.25 * hash1(fs + 9.1), irregular) * flash(h, centre - spread, centre + spread);
            }
            // Position: 0 links/rechts, 1 oben/unten, 2 abwechselnd, 3 zufällig (Seiten und Ecken),
            // 4 Ecken (rot oben links + unten rechts, blau oben rechts + unten links).
            const uint mode = uint(clamp(policeMode, 0.0, 4.0) + 0.5);
            uint edge, edge2 = 99u;
            if (mode == 3u) edge = min(uint(hash1(seed + 11.7) * 8.0), 7u);
            else if (mode == 4u) { edge = second == 0u ? 4u : 5u; edge2 = second == 0u ? 7u : 6u; }
            else {
                const bool vertical = mode == 1u || (mode == 2u && fmod(cycle, 2.0) >= 1.0);
                edge = (vertical ? 2u : 0u) + second;
            }
            const float3 red = float3(1.0, 0.05, 0.035), blue = float3(0.06, 0.28, 1.0);
            const float k = police * amt.x * (0.6 + 0.08 * clamp(lvl.x, 0.0, 6.0)) * 0.45;
            const float base = 0.08 + 0.8 * luma(c);
            const float shape = edgeMask(edge, uv, policeReach) + (edge2 < 8u ? edgeMask(edge2, uv, policeReach) : 0.0);
            float3 lamp = env * shape * (second == 0u ? red : blue);
            // Zweiter Wagen: andere Farbe auf der Gegenseite, eigener Takt.
            if (hash1(seed + 13.3) < 0.6 * irregular) {
                const float other = 0.6 * flash(frac(h + 0.37), 0.1, 0.3) + 0.45 * flash(frac(h + 0.37), 0.45, 0.62);
                const uint opposite = edge < 4u ? (edge ^ 1u) : (11u - edge);   // Gegenseite / gegenüberliegende Ecke
                lamp += other * edgeMask(opposite, uv, policeReach) * (second == 0u ? blue : red);
            }
            c += k * base * lamp;
        }
        if (wantedGlow > 0.0 && amt.y > 0.001) {
            // Suchgebiet (rote Sterne: Verfolgung vorbei, du bist noch im Suchgebiet): leicht entsättigt und
            // kühl, ein dunkler Rand, der langsam atmet, und der Suchscheinwerfer eines Hubschraubers: ein
            // weicher, heller Lichtkegel, der langsam übers Bild wandert und leicht im Rotor-Takt flackert.
            // Bewusst ohne Rot - sonst sieht es aus wie wenig Leben. Feinregler: Scheinwerfer, Farbe, Rand.
            const float m = saturate(wantedGlow * amt.y * 0.6);
            const float l = luma(c);
            float3 g = lerp(float3(l, l, l), c, saturate(1.0 - 0.28 * searchGrade)) * lerp(float3(1.0, 1.0, 1.0), float3(0.94, 0.99, 1.07), saturate(searchGrade));
            const float breathe = 0.5 + 0.5 * sin(6.2831853 * amt.w);
            g *= 1.0 - saturate((0.22 + 0.12 * breathe) * searchVignette) * smoothstep(0.35, 1.15, radial);
            if (searchSpot > 0.0) {
                // Veyra City [133]: Uhr aus ganzen Sekunden + Bruchteil (läuft jetzt dauerhaft weiter). Der Kegel
                // sucht wie ein echter Hubschrauber: langsame Bahn über das ganze Bild, dazu ein kurzes Nachsuchen
                // und leichtes Wackeln des Hubschraubers. Heller Kern, weicher Rand und ein schwacher Hof.
                const float4 clk = wanted.Load(int3(15, 0, 0));
                const float T = clk.w + clk.x;   // Sekunden
                const float2 spotCentre = float2(0.5 + 0.32 * sin(T * 0.47) + 0.08 * sin(T * 1.21 + 0.6) + 0.006 * sin(T * 7.3),
                                                 0.57 + 0.17 * sin(T * 0.33 + 1.7) + 0.05 * sin(T * 0.97) + 0.005 * sin(T * 6.1 + 1.1));
                const float2 sd = (uv - spotCentre) * float2(aspect / 1.25, 1.0);
                const float r = length(sd) / 0.22;
                const float flicker = 0.96 + 0.04 * sin(T * 69.1);
                const float core = (1.0 - smoothstep(0.35, 1.0, r)) * flicker;
                const float halo = 0.25 * (1.0 - smoothstep(0.8, 2.2, r));
                const float spot = saturate(core + halo);
                g *= exp2(0.85 * searchSpot * spot) * (1.0 - 0.12 * saturate(searchSpot) * (1.0 - spot));
                g += 0.012 * searchSpot * core * float3(0.9, 0.97, 1.1);
            }
            c = lerp(c, g, m);
        }
    }
    if (hit > 0.01) {
        // Treffer: roter Puls am Rand, kurz entsättigt und etwas dunkler.
        const float h = saturate(hit);
        const float l = luma(c);
        c = lerp(c, float3(l, l, l), saturate(0.4 * h * hitDesat)) * (1.0 - 0.15 * h * min(hitDesat, 2.0));
        const float m = smoothstep(0.35, 1.05, radial) * saturate(0.9 * hit * hitRed);
        c = lerp(c, c * float3(1.1, 0.55, 0.5) + float3(0.12, 0.005, 0.004), m);
    }
    if (hitFx > 0.0 && hitBlood > 0.0) {
        // Blutspritzer: bei jedem Treffer spritzt Blut an den Bildrand und verblasst in ein paar Sekunden;
        // je weniger Leben (unter gut der Hälfte), desto mehr Blut - bei wenig Leben bleibt es stehen.
        const float fillNow = k10.x;
        const float low = fillNow >= 0.0 ? saturate((0.55 - min(fillNow, 1.0)) / 0.45) : 0.0;
        const float burst = k10.w < 4.0 ? exp(-k10.w / 1.3) : 0.0;
        const float strength = min(hitFx, 3.0) * hitBlood;
        const float persist = strength * 0.8 * low;
        const float splash = strength * burst * (0.45 + 0.6 * low);
        if (persist > 0.01 || splash > 0.01) {
            // Jeder Treffer ein anderes Muster: Zeitpunkt des Treffers (Uhr minus Zeit seit Treffer).
            const float4 clk = wanted.Load(int3(15, 0, 0));
            const float clockNow = clk.w + clk.x;   // Veyra City [133]: ganze Sekunden + Bruchteil
            const float hitSeed = frac(floor((clockNow - k10.w) * 2.0 + 0.5) / 997.0) * 997.0;
            const float m = max(bloodMask(uv, persist, 3.0), bloodMask(uv, splash, hitSeed + 11.0) * saturate(2.5 * burst));
            c = lerp(c, c * float3(0.5, 0.035, 0.035) + float3(0.09, 0.002, 0.002), 0.85 * m);
        }
    }
    if (kill > 0.01) {
        // Kill-Moment (tödlicher Hitmarker): kurz fast schwarzweiß, kontrastreicher, dunkler Rand.
        const float h = saturate(kill);
        const float l = luma(c);
        float3 g = lerp(float3(l, l, l), c, saturate(1.0 - 0.65 * killDesat));
        g = 0.18 * pow(max(g / 0.18, 0.0), 1.15);
        // Rand: dunkel - oder mit "Farbiger Rand" rot wie das Kreuz (dann nicht nur dunkel).
        const float edge = saturate(0.45 * killVignette) * smoothstep(0.3, 1.1, radial);
        const float3 dark = g * (1.0 - edge);
        const float3 red = lerp(g, g * float3(1.1, 0.22, 0.18) + float3(0.09, 0.004, 0.003), saturate(1.6 * edge));
        g = lerp(dark, red, saturate(markerTint));
        c = lerp(c, g, 0.8 * h);
    }
    if (marked > 0.01) {
        // Hitmarker (Treffer gelandet): kurzer heller Kick in der Bildmitte. Gelbes Kreuz: mit "Farbiger Rand"
        // leuchtet der Bildrand kurz gelb auf; weißes Kreuz bleibt ohne Farbe.
        c *= 1.0 + 0.08 * min(marked, 3.0) * markerKick * (1.0 - smoothstep(0.0, 0.6, radial));
        if (markerTint > 0.0 && wanted.Load(int3(83, 0, 0)).z > 2.5) {
            const float m = smoothstep(0.35, 1.1, radial) * saturate(0.9 * marked * markerTint);
            c = lerp(c, c * float3(1.12, 1.04, 0.45) + float3(0.07, 0.055, 0.0), m);
        }
    }
    if (punch > 0.001) {
        // Schuss-Punch: kurzer Kick in Kontrast und Helligkeit (je ein eigener Regler).
        const float k = min(punch, 3.0);
        c = (0.18 * pow(max(c / 0.18, 0.0), 1.0 + 0.12 * k * punchContrast)) * (1.0 + 0.08 * k * punchBright);
    }
    if (grain > 0.0 || fight > 0.001) {
        // Feines Korn, jedes Bild anders; in dunklen Bereichen etwas schwächer.
        const uint seed = uint(frame);
        const float n = random(id.xy, seed) + random(id.xy, seed + 7919u) - 1.0;
        const float l = luma(c);
        c += n * (grain + 0.25 * saturate(fight) * combatGrain) * (0.9 + 2.25 * sqrt(saturate(l))) * max(c, 0.05);   // 1 = früherer Wert 75
    }
    if (debugPoints > 0.0) {
        float3 mark;
        if (measurePoints(id.xy, mark)) c = mark;
    }
    if (wantedTest > 0.0) {
        float3 overlay;
        if (testOverlay(id.xy, overlay)) c = overlay;
    }
    target[id.xy] = float4(max(c, 0.0) / workingToScene, original.a);
}
