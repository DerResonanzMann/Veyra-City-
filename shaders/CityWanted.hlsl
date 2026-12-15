// Veyra City - Fahndungs-Look und Kampf-FX, Erkennung: liest die Fahndungssterne oben rechts, die
// Kompassleiste oben in der Mitte, die Munitionsanzeige, die Lebensleiste und die Hitmarker am Fadenkreuz
// aus dem farbkorrigierten Bild (vor allen Effekten) und führt einen kleinen Zustand über die Zeit.
// Eine Gruppe mit 128 Threads: Munitions-Raster und Fadenkreuz-Suche laufen parallel, den Rest rechnet Thread 0.
//
// GTA VI zeigt immer sechs Stern-Plätze. Ein aktiver Stern ist gefüllt (weiß, grau oder rot) und hat
// einen schwarzen Rand; leere Plätze sind nur dunkel durchscheinend, ohne schwarzen Rand. Geprüft wird
// genau dieser Rand: in allen fünf Kerben zwischen den Zacken muss er sehr dunkel sein, die Zacken klar
// heller. Das gilt auch vor hellem Himmel. Aktive Sterne füllen sich von rechts, gezählt wird von rechts.
// Stern-Zustände (wie im Spiel): weiß = Verfolgung (Polizei weiß, wo du bist), grau = Polizei sucht mit
// Beschreibung, blinkend = Polizei sieht dich nicht, sucht aber, rot = Verfolgung vorbei, du bist noch
// im Suchgebiet. Hohle Sterne (Polizei weiß noch nichts) haben keine gefüllten Zacken und zählen nicht.
// Die Kompassleiste ist blau, bei Fahndung rot, bei einer laufenden Verfolgung wechselt sie rot/blau.
// Maße auf 2560x1440 abgestimmt; das HUD wächst mit der Bildhöhe und hängt am rechten Rand / an der Mitte.
//
// Zustand (state, 96 x 1; 80: Zähler der Test-Knöpfe, 81/82: Magazin-/Reserve-Spalten,
//   83: Lebensleiste Mitte y, Teilstrich da, Farbe des letzten Hitmarkers (1 weiß, 3 gelb), Leiste gefunden):
//   0: seit wann (s) Kompass rot, Kompass blau, Sterne, rote Sterne (bis 8 s)
//   1: Stufe (0..6), seit wann die Stufe niedriger erkannt wird, Phase des Blaulichts (0..1), Fahndung hält (0..1)
//   2: Blaulicht-Menge (0..1, weich), Suchgebiet (rote Sterne, 0..1, weich), Verfolgung (0..1, weich), langsame Phase (0..1)
//   3: Testanzeige: aktive Plätze (Bits), rote Plätze (Bits), Anteil Kompass rot, Anteil Kompass blau
//   4: Sicherheit der Erkennung (0..1), Zyklus-Zähler, Tempo dieses Zyklus
//   9: seit wann (s) der letzte Schuss, Gefecht (0..1, weich), Schuss-Zähler, weiße Punkte der Munition
//   10: Lebensleiste - stabile Füllung, Kandidat, wie lange er steht, seit wann (s) der letzte Treffer
//   11: Suchscheinwerfer-Phase (0..1), seit wann Sterne zuletzt ausgeblinkt sind, Stern-Zustand
//       (0 keine, 1 grau, 2 weiß, 3 blinkend, 4 rot), Helligkeit der Sterne (weich)
//   12: Hitmarker - seit wann (s) Treffer, seit wann tödlich, Art im letzten Bild (0/1/2), Zähler
//   13: Munition - letztes Bild gültig, stabiles Muster gültig, Änderung zum letzten Bild, zum stabilen Muster
//   14: Testanzeige - Fadenkreuz-Punkt (Raster x, y), Hitmarker-Arme (0..4), benutztes Munitions-Feld (0 oben, 1 Mitte, 2 unten)
//   15: Test-Uhr (s), Test-Schalter (Bits, für CityEls), Heat-Symbole zu sehen (0/1)
//   16-45: Munitions-Muster des letzten Bildes (68 x 14 = 952 Punkte, 8 Bit je Wert), 48-77: stabiles Muster
//
// Die Munitionszahl steht je nach HUD an einer von drei Stellen (rechts verankert, x 2380..2516):
// ohne Sterne ganz oben (y 35..77), mit Sternen ohne Heat-Symbole darunter (y 88..130), mit Sternen und
// Heat-Symbolen (rote Kreise) noch tiefer (y 136..178). Alle drei Felder werden gelesen, benutzt wird das passende.
//
// Kampf: Die Munitionszahl wird als 68 x 14 Punkte gelesen (nur der Kern der weißen Ziffern, Ränder
// abgezogen). Ein Schuss zählt erst, wenn die Anzeige zwei Bilder lang ruhig steht und sich dann deutlich
// (mindestens 16 Punkte) vom letzten ruhigen Stand unterscheidet - Wackeln, Farbsaum oder ein Bildwechsel
// hinter der Anzeige (z. B. wenn man getroffen wird) lösen so nichts aus. Treffer: die Lebensleiste
// (normale und Bonus-Gesundheit) wird stabil kürzer. Hitmarker: vier Striche schräg um den Punkt des
// Fadenkreuzes (weiß/gelb = Treffer, rot = tödlich).
cbuffer Params : register(b0) {
    uint width; uint height; float workingToScene; float dt;
    float reset; float speed; float regular; float force;   // Blaulicht: Tempo (1 = Standard), Gleichmäßigkeit (1 = gleich), Test: erzwingen
    float tests; float shotCount; float hitCount; float markerCount;   // Test-Schalter (Bits): 0 Suchgebiet, 2 Gefecht, 6 Einsatzlicht;
    float killCount; float pad1; float pad2; float pad3;               // Test-Knöpfe: Zähler (ein neuer Wert = einmal auslösen)
};
Texture2D<float4> source : register(t0);
RWTexture2D<float4> state : register(u0);

float luma(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }

// Zufallszahl 0..1 aus einer Zahl (gleiche Formel wie im Zusammensetzen). Ganzzahl-Hash statt sin():
// sin() großer Zahlen ist auf Grafikkarten ungenau und lieferte fast immer ähnliche Werte.
float hash1(float n) {
    uint x = uint(int(floor(n * 97.0 + 0.5)) + 1000000);
    x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu; x ^= x >> 16;
    return float(x & 0x00FFFFFFu) / 16777215.0;
}

float3 at(float2 p) {
    const int2 q = clamp(int2(round(p)), int2(0, 0), int2(int(width) - 1, int(height) - 1));
    return max(source[q].rgb * workingToScene, 0.0);
}

// Weicher Übergang zum Ziel: rate = 1 / Sekunden.
float follow(float current, float target, float rate) {
    return lerp(current, target, saturate(dt * rate));
}
// Munitions-Raster: drei mögliche Felder (x 2380..2516, rechts verankert; 68 x 14 Punkte je Feld) und Fadenkreuz-Suche.
// Munitions-Raster (2560x1440: x 2374..2440, y 141..175, rechts verankert) und Fadenkreuz-Suche.
static const uint kAmmoX = 68, kAmmoY = 14, kAmmoN = 952, kAmmoWords = 30, kDotN = 31;
static const float kAmmoTop[3] = {35.0, 88.0, 136.0};
groupshared uint gsBits[90];
groupshared uint gsWhite[3], gsDark[3];
groupshared uint gsDot;
// Veyra City: alle Bildabfragen laufen verteilt auf die 128 Threads; Thread 0 rechnet danach nur noch mit
// diesen Werten (vorher fragte er etwa 600 Bildpunkte nacheinander ab). Die Ergebnisse sind dieselben.
groupshared uint gsOcc[204];          // Munition: belegte Punkte je Spalte (3 Felder x 68)
groupshared uint gsCompass[32];       // Kompass je Spalte: Bit 0 gezählt, Bit 1 rot, Bit 2 blau
groupshared uint gsStarFlags[6];      // Sterne: Bit 0 weiß, Bit 1 rot
groupshared float gsStarLuma[6];      // Helligkeit der Zacken (für weiße Sterne)
groupshared uint gsHeat;              // rote Heat-Symbole
groupshared float gsColv[27];         // Lebensleiste: Helligkeit der Suchspalte (y 36..62)
groupshared float gsDiv[11];          // Teilstrich bei x 168..178
groupshared float gsHealth[96];       // Lebensleiste: 32 Spalten x 3 Zeilen
groupshared float gsCrossV[81];       // Fadenkreuz: 9 x 9 um den hellsten Punkt
groupshared float4 gsDiag[16];        // Fadenkreuz: 4 Diagonalen x 4 Abstände (Farbe, hellste Nachbarachse)

// Gesetzte Bits mit Spalte in [lo, hi) zählen (Bit = Zeile * 68 + Spalte) - statt jedes der 952 Bits einzeln.
uint countColumns(uint x[30], uint lo, uint hi) {
    uint n = 0u;
    if (hi <= lo) return 0u;
    for (uint r = 0; r < kAmmoY; ++r) {
        const uint s0 = r * kAmmoX + lo, e0 = r * kAmmoX + hi;
        for (uint w = s0 >> 5; w <= ((e0 - 1u) >> 5); ++w) {
            const uint a = max(s0, w * 32u) - w * 32u, b = min(e0, w * 32u + 32u) - w * 32u;
            const uint upper = b >= 32u ? 0xFFFFFFFFu : ((1u << b) - 1u);
            n += countbits(x[w] & upper & ~((1u << a) - 1u));
        }
    }
    return n;
}

float2 ammoPoint(uint win, uint i, float s, float W) {
    const uint gx = i % kAmmoX, gy = i / kAmmoX;
    return float2(W - (2560.0 - (2380.0 + float(gx) * (136.0 / 67.0))) * s, (kAmmoTop[win] + float(gy) * (42.0 / 13.0)) * s);
}
// Weiß der Ziffern - etwas Spiel, damit auch ein warmer oder kühler Look sie nicht verliert.
bool pureWhite(float3 c) {
    const float hi = max(c.r, max(c.g, c.b)), lo = min(c.r, min(c.g, c.b));
    return lo > 0.7 && hi - lo < 0.2 * hi;
}
bool blackish(float3 c) { return max(c.r, max(c.g, c.b)) < 0.06; }
// Schwarzer Rand der Ziffern: vom Punkt aus in eine Richtung gehen - erst durch das Weiß der Ziffer,
// dann muss nach höchstens 2 px (bei 1440p) etwas sehr Dunkles kommen. So zählt der Rand egal wie dick
// der Strich ist (bei 1080p liegt er nicht immer genau 4 px daneben); Wolken oder helle Wände haben
// dahinter kein Schwarz.
bool outlineAt(float2 pt, float2 dir, float s) {
    const int steps = int(ceil(9.0 * s));
    const int grace = max(1, int(round(2.0 * s)));
    int miss = 0;
    for (int k = 1; k <= steps; ++k) {
        const float3 c = at(pt + dir * float(k));
        const float hiC = max(c.r, max(c.g, c.b)), loC = min(c.r, min(c.g, c.b));
        if (hiC < 0.1) return true;
        if (loC <= 0.45) { ++miss; if (miss > grace) return false; }
    }
    return false;
}
// Fadenkreuz: Suchfenster +-30 px (2560x1440) um die Bildmitte; Raster in 2-px-Schritten.
float2 dotPoint(uint j, float s, float W, float H) {
    return float2(0.5 * W + (float(j % kDotN) * 2.0 - 30.0) * s, 0.5 * H + (float(j / kDotN) * 2.0 - 30.0) * s);
}
// Test-Uhr: true, wenn zwischen before und after ein Vielfaches von period lag.
bool tick(float before, float after, float period) {
    return floor(before / period) != floor(after / period);
}

[numthreads(128,1,1)]
void main(uint3 id : SV_DispatchThreadID, uint gi : SV_GroupIndex) {
    const float s = float(height) / 1440.0;
    const float W = float(width), H = float(height);

    // --- parallel: Munitions-Raster (Kern der Ziffern: Punkt und seine vier Nachbarn weiß) und hellster
    // weißer Punkt im Fadenkreuz-Fenster ---------------------------------------------------------------
    if (gi < 90) gsBits[gi] = 0u;
    if (gi < 3) { gsWhite[gi] = 0u; gsDark[gi] = 0u; }
    if (gi == 0) { gsDot = 0u; gsHeat = 0u; }
    for (uint oz = gi; oz < 204u; oz += 128u) gsOcc[oz] = 0u;
    GroupMemoryBarrierWithGroupSync();
    const float ero = max(1.0, s);   // Abstand der Nachbarn (1 px bei 1440p)
    for (uint i = gi; i < 3u * kAmmoN; i += 128u) {
        const uint win = i / kAmmoN, k = i % kAmmoN;
        const float2 pt = ammoPoint(win, k, s, W);
        const float3 c = at(pt);
        if (max(c.r, max(c.g, c.b)) < 0.04) InterlockedAdd(gsDark[win], 1u);
        // Weiß, die vier Nachbarn weiß, und in einer Richtung hinter dem Weiß der schwarze Rand der Ziffern -
        // so zählen Wolken, Himmel oder helle Wände hinter der Anzeige nicht.
        if (pureWhite(c) && pureWhite(at(pt + float2(ero, 0.0))) && pureWhite(at(pt - float2(ero, 0.0)))
            && pureWhite(at(pt + float2(0.0, ero))) && pureWhite(at(pt - float2(0.0, ero)))) {
            bool rim = outlineAt(pt, float2(1.0, 0.0), s);
            if (!rim) rim = outlineAt(pt, float2(-1.0, 0.0), s);
            if (!rim) rim = outlineAt(pt, float2(0.0, 1.0), s);
            if (!rim) rim = outlineAt(pt, float2(0.0, -1.0), s);
            if (rim) {
                InterlockedOr(gsBits[win * kAmmoWords + (k >> 5)], 1u << (k & 31u));
                InterlockedAdd(gsWhite[win], 1u);
                InterlockedAdd(gsOcc[win * kAmmoX + k % kAmmoX], 1u);
            }
        }
    }
    for (uint j = gi; j < kDotN * kDotN; j += 128u) {
        const float3 c = at(dotPoint(j, s, W, H));
        const uint q = uint(saturate(min(c.r, min(c.g, c.b))) * 4095.0);
        InterlockedMax(gsDot, (q << 12) | j);
    }
    if (gi < 32u) {
        // Kompassleiste (2560x1440: y 45..47, x 930..1600, die Nadel in der Mitte ausgelassen) - eine Spalte je Thread.
        const uint k = gi;
        const float xs = 930.0 + float(k) * (670.0 / 31.0);
        uint flags = 0u;
        if (!(xs > 1250.0 && xs < 1310.0)) {
            flags = 1u;
            const float x = 0.5 * W + (xs - 1280.0) * s;
            bool red = false, blue = false;
            for (uint r = 0; r < 3; ++r) {
                const float3 c = at(float2(x, (45.0 + float(r)) * s));
                red = red || (c.r > 0.3 && c.g < 0.3 * c.r && c.b < 0.3 * c.r);
                blue = blue || (c.b > 0.35 && c.r < 0.25 * c.b && c.g < 0.6 * c.b);
            }
            // Die Leiste ist nur ein dünner Strich: darüber und darunter muss es anders aussehen. Ein ganz rot
            // gefärbtes Bild (z. B. "Außer Gefecht") zählt so nicht als roter Kompass.
            const float3 above = at(float2(x, 36.0 * s)), below = at(float2(x, 56.0 * s));
            const bool redAround = (above.r > 0.3 && above.g < 0.3 * above.r && above.b < 0.3 * above.r)
                                || (below.r > 0.3 && below.g < 0.3 * below.r && below.b < 0.3 * below.r);
            const bool blueAround = (above.b > 0.35 && above.r < 0.25 * above.b && above.g < 0.6 * above.b)
                                 || (below.b > 0.35 && below.r < 0.25 * below.b && below.g < 0.6 * below.b);
            red = red && !redAround;
            blue = blue && !blueAround;
            if (red) flags |= 2u;
            if (blue && !red) flags |= 4u;
        }
        gsCompass[k] = flags;
    } else if (gi < 38u) {
        // Sterne: Mitten bei x = 2256, 2304, 2352, 2401, 2449, 2497 und y = 59 (2560x1440) - ein Stern je Thread.
        const uint i = gi - 32u;
        const float starX = 2256.0 + 48.0 * float(i) + (i >= 3u ? 1.0 : 0.0);
        const float2 centre = float2(W - (2560.0 - starX) * s, 59.0 * s);
        float minArm = 1e9, minArmR = 1e9, outline = 0.0, outlineR = 0.0;
        float3 arm = 0.0;
        for (uint z = 0; z < 5; ++z) {
            // Zacken (Spitze nach oben) und Kerben 36 Grad daneben.
            const float a = radians(-90.0 + 72.0 * float(z));
            const float n = a + radians(36.0);
            const float2 da = float2(cos(a), sin(a)), dn = float2(cos(n), sin(n));
            const float3 c = 0.5 * (at(centre + da * 8.0 * s) + at(centre + da * 11.0 * s));
            // Der schwarze Rand in der Kerbe: das dunkelste von drei Punkten (gut 1 px Spiel).
            float3 m = at(centre + dn * 7.5 * s);
            const float3 m2 = at(centre + dn * 8.5 * s), m3 = at(centre + dn * 9.5 * s);
            if (luma(m2) < luma(m)) m = m2;
            if (luma(m3) < luma(m)) m = m3;
            minArm = min(minArm, luma(c)); minArmR = min(minArmR, c.r);
            outline += luma(m) / 5.0; outlineR += m.r / 5.0;
            arm += c / 5.0;
        }
        const float hi = max(arm.r, max(arm.g, arm.b)), lo = min(arm.r, min(arm.g, arm.b));
        const bool white = (hi - lo) < 0.4 * hi + 0.02 && minArm > 0.06 && outline < 0.3 * minArm && outline < 0.1;
        const bool red = arm.r > 0.15 && arm.g < 0.35 * arm.r && arm.b < 0.35 * arm.r && outlineR < 0.3 * minArmR && outlineR < 0.1;
        gsStarFlags[i] = (white ? 1u : 0u) | (red ? 2u : 0u);
        gsStarLuma[i] = luma(arm);
    } else if (gi < 67u) {
        // Heat-Symbole (dunkelrote Kreise, y 105).
        const uint hx = gi - 38u;
        const float3 c = at(float2(W - (2560.0 - (2400.0 + float(hx) * 4.0)) * s, 105.0 * s));
        if (c.r > 0.08 && c.g < 0.5 * c.r && c.b < 0.5 * c.r) InterlockedAdd(gsHeat, 1u);
    } else if (gi < 94u) {
        // Lebensleiste: Suchspalte bei x 98/102, y 36..62.
        const uint yy = gi - 67u;
        gsColv[yy] = max(luma(at(float2(98.0 * s, (36.0 + float(yy)) * s))), luma(at(float2(102.0 * s, (36.0 + float(yy)) * s))));
    }
    GroupMemoryBarrierWithGroupSync();

    // --- Lebensleiste finden (alle Threads rechnen dasselbe): bei x 100 von y 36 bis 62 ein heller Streifen
    // (mindestens 6 px) mit dunklem Rand darüber und darunter - die Leiste rutscht, wenn die Ausdauer-Leiste erscheint.
    int barTop = -1, barBot = -1;
    int sy = 1;
    while (sy < 26) {
        if (gsColv[sy] > 0.15 && gsColv[sy - 1] < 0.06) {
            int eRow = sy;
            while (eRow < 25 && gsColv[eRow + 1] > 0.15) ++eRow;
            if (gsColv[min(eRow + 1, 26)] < 0.06 && eRow - sy + 1 >= 6) { barTop = sy; barBot = eRow; }
            sy = eRow + 1;
        } else {
            ++sy;
        }
    }
    const bool barShown = barTop >= 0;
    const float yc = barShown ? 36.0 + 0.5 * float(barTop + barBot) : 47.0;
    // Fadenkreuz: grob gefundener hellster Punkt.
    const uint dotPacked = gsDot;
    const float dotWhite = float(dotPacked >> 12) / 4095.0;
    const uint dotIndex = dotPacked & 4095u;
    const float2 coarse = dotPoint(dotIndex, s, W, H);
    // Zweite Runde verteilt: Teilstrich (11), Lebensleiste (32 Spalten x 3 Zeilen), 9 x 9 um den Fadenkreuz-Punkt.
    for (uint ib = gi; ib < 188u; ib += 128u) {
        if (ib < 11u) {
            gsDiv[ib] = luma(at(float2((168.0 + float(ib)) * s, yc * s)));
        } else if (ib < 107u) {
            const uint b = (ib - 11u) / 3u, row = (ib - 11u) % 3u;
            const float X = (b < 16u ? 88.0 + float(b) * (76.0 / 15.0) : 184.0 + float(b - 16u) * (80.0 / 15.0)) * s;
            const float Y = row == 0u ? (yc - 3.0) * s : (row == 1u ? yc * s : (yc + 3.0) * s);
            gsHealth[ib - 11u] = luma(at(float2(X, Y)));
        } else {
            const uint cv = ib - 107u;
            const int dx = int(cv % 9u) - 4, dy = int(cv / 9u) - 4;
            const float3 c = at(coarse + float2(float(dx), float(dy)) * s);
            gsCrossV[cv] = min(c.r, min(c.g, c.b));
        }
    }
    GroupMemoryBarrierWithGroupSync();
    // Fadenkreuz-Mitte (alle Threads gleich), dann die vier Diagonalen verteilt abfragen.
    float2 crossSum = 0.0; float crossWeight = 0.0;
    for (int cy = -4; cy <= 4; ++cy) {
        for (int cx = -4; cx <= 4; ++cx) {
            const float v = gsCrossV[uint((cy + 4) * 9 + (cx + 4))];
            if (v > 0.6 * dotWhite) { crossSum += float2(float(cx), float(cy)) * v; crossWeight += v; }
        }
    }
    const float2 crossCentre = coarse + (crossWeight > 0.0 ? crossSum / crossWeight : float2(0.0, 0.0)) * s;
    if (gi < 16u) {
        const uint qd = gi / 4u, r = gi % 4u;
        const float a = radians(45.0 + 90.0 * float(qd));
        const float2 da = float2(cos(a), sin(a)), d1 = float2(cos(a + radians(45.0)), sin(a + radians(45.0)));
        const float2 d2 = float2(cos(a - radians(45.0)), sin(a - radians(45.0)));
        const float rad = (8.0 + 2.0 * float(r)) * s;
        const float3 c = at(crossCentre + da * rad), o1 = at(crossCentre + d1 * rad), o2 = at(crossCentre + d2 * rad);
        const float off = max(max(o1.r, max(o1.g, o1.b)), max(o2.r, max(o2.g, o2.b)));
        gsDiag[gi] = float4(c, off);
    }
    GroupMemoryBarrierWithGroupSync();
    if (gi != 0) return;

    // Test-Schalter (lösen die Effekte ohne Erkennung aus) und Test-Uhr.
    const uint testBits = uint(max(tests, 0.0) + 0.5);
    float4 k15 = state[uint2(15, 0)];
    if (reset > 0.5 || !all(isfinite(k15))) k15 = 0.0;
    // Veyra City [133]: Uhr = ganze Sekunden (w, 0..2047) + Bruchteil (x, 0..1). Der Zustand ist FP16 - eine
    // einzige Sekundenzahl blieb ab gut einer Minute stehen (dt kleiner als die halbe Stufe), dann stand auch
    // der Suchscheinwerfer still.
    float clockFrac = k15.x + dt, clockWhole = k15.w;
    if (clockFrac >= 1.0) { clockFrac -= 1.0; clockWhole = clockWhole + 1.0 >= 2048.0 ? 0.0 : clockWhole + 1.0; }

    // Kompassleiste: Spalten aus der verteilten Runde zusammenzählen.
    float redHits = 0.0, blueHits = 0.0, samples = 0.0;
    for (uint k = 0; k < 32; ++k) {
        const uint flags = gsCompass[k];
        samples += (flags & 1u) != 0u ? 1.0 : 0.0;
        redHits += (flags & 2u) != 0u ? 1.0 : 0.0;
        blueHits += (flags & 4u) != 0u ? 1.0 : 0.0;
    }
    const float redFrac = redHits / max(samples, 1.0);
    const float blueFrac = blueHits / max(samples, 1.0);

    // Sterne aus der verteilten Runde.
    uint active = 0, redMask = 0;
    float brightest = 0.0;   // hellster aktiver weißer Stern: weiß gefüllt ab etwa 0,75, grau darunter
    for (uint i = 0; i < 6; ++i) {
        const bool white = (gsStarFlags[i] & 1u) != 0u, red = (gsStarFlags[i] & 2u) != 0u;
        if (white) brightest = max(brightest, gsStarLuma[i]);
        if (white || red) active |= 1u << i;
        if (red) redMask |= 1u << i;
    }
    uint count = 0, reds = 0;
    for (int j = 5; j >= 0; --j) {
        if ((active & (1u << uint(j))) == 0) break;
        ++count;
        if ((redMask & (1u << uint(j))) != 0) ++reds;
    }

    float4 t = state[uint2(0, 0)], p = state[uint2(1, 0)], e = state[uint2(2, 0)];
    float4 q = state[uint2(4, 0)], k11 = state[uint2(11, 0)];
    if (reset > 0.5 || !all(isfinite(t)) || !all(isfinite(p)) || !all(isfinite(e)) || !all(isfinite(q)) || !all(isfinite(k11))) {
        t = float4(8.0, 8.0, 8.0, 8.0); p = 0.0; e = 0.0; q = 0.0; k11 = float4(0.0, 8.0, 0.0, 0.0);
    }
    const float cap = 8.0;
    t.x = redFrac > 0.3 ? 0.0 : min(t.x + dt, cap);
    t.y = blueFrac > 0.3 ? 0.0 : min(t.y + dt, cap);
    t.z = count > 0 ? 0.0 : min(t.z + dt, cap);
    t.w = reds > 0 ? 0.0 : min(t.w + dt, cap);

    // Erst sicher, wenn Sterne gut 0,3 s am Stück erkannt werden (einzelne Fehlbilder lösen nichts aus).
    q.x = count > 0 ? min(q.x + dt / 0.3, 1.0) : max(q.x - dt, 0.0);
    // Fahndung hält: nach sicher erkannten Sternen bleibt sie bis etwa 12 s bestehen, solange Sterne
    // (auch blinkend) oder der rote Kompass zu sehen sind - über hellem Hintergrund sind Sterne schwer lesbar.
    // Blinken: Sterne fehlen für einzelne Bilder, während die Fahndung hält (k11.y = seit wann).
    if (count == 0 && p.w > 0.0) k11.y = 0.0; else k11.y = min(k11.y + dt, cap);
    p.w = (count > 0 && q.x >= 0.999) ? 1.0 : max(p.w - dt / 12.0, 0.0);
    // Blinkende Sterne sind höchstens etwa 0,4 s aus - 1 s überbrückt das sicher.
    const bool wanted = p.w > 0.0 && (t.z < 1.0 || t.x < 0.4);
    // Kein HUD mehr (keine Sterne, kein Kompass: Zwischensequenz, Tod, Ladebild, Menü): Fahndung sofort beenden.
    if (t.z > 0.5 && t.x > 0.5 && t.y > 0.5) p.w = 0.0;
    // Stufe: steigt sofort; sinkt erst, wenn die kleinere Zahl zusammen gut 1,5 s erkannt wurde
    // (Bilder ohne Sterne zählen nicht - blinkende Sterne). Ohne Fahndung 0.
    if (count > 0) {
        if (float(count) >= p.x) { p.x = float(count); p.y = 0.0; }
        else { p.y = min(p.y + dt, cap); if (p.y > 1.5) { p.x = float(count); p.y = 0.0; } }
    } else if (!wanted) {
        p.x = 0.0; p.y = 0.0;
    }
    const bool redStars = (p.w > 0.0 && t.w < 1.5) || (testBits & 1u) != 0u;   // Test: Suchgebiet
    // Helligkeit der weißen Sterne, weich (nur wenn welche zu sehen sind).
    if (count > reds) k11.w = follow(k11.w, brightest, 6.0);
    if (!wanted) k11.w = 0.0;
    const bool flashing = wanted && k11.y < 1.2;            // Sterne blinken: Polizei sieht dich nicht
    const bool solid = wanted && !flashing && k11.w >= 0.75;   // weiß gefüllt: Polizei verfolgt dich
    const bool chase = wanted && t.x < 2.5 && t.y < 2.5;   // Kompass wechselt rot/blau: Polizei ist dran
    k11.z = !wanted && !redStars ? 0.0 : redStars ? 4.0 : flashing ? 3.0 : solid ? 2.0 : 1.0;
    const bool starsVisible = wanted || t.z < 1.0;   // Stern-Zeile zu sehen: die Munition steht tiefer
    const bool forced = force > 0.5;   // Test: Blaulicht am Rand auch ohne Sterne

    // Blaulicht: Verfolgung (weiße Sterne oder rot/blauer Kompass) voll; graue Sterne (Polizei sucht) leiser;
    // blinkende Sterne (Polizei sieht dich nicht) noch leiser und langsamer; rote Sterne aus (Suchgebiet).
    const float blueTarget = forced ? 1.0 : (wanted && !redStars ? (flashing ? 0.4 : (chase || solid) ? 1.0 : 0.55) : 0.0);
    // Ausblenden in gut einer halben Sekunde, unter 2 % ganz aus (bei Stärke 5 bliebe sonst lange ein Rest).
    e.x = follow(e.x, blueTarget, blueTarget > e.x ? 2.5 : 3.0);
    if (blueTarget == 0.0 && e.x < 0.02) e.x = 0.0;
    // Suchgebiet (rote Sterne): kommt in gut einer halben Sekunde, läuft in etwa drei Sekunden aus.
    e.y = follow(e.y, redStars ? 1.0 : 0.0, redStars ? 2.0 : 0.35);
    e.z = follow(e.z, forced || ((chase || solid) && !flashing) ? 1.0 : 0.0, 2.0);
    // Ein Blaulicht-Zyklus (erst rot, dann blau) dauert bei Verfolgung 0,75 s, sonst 1,5 s - geteilt durch
    // das Tempo. Ist das Blinken ungleichmäßig eingestellt, bekommt jeder Zyklus ein eigenes Tempo (q.z);
    // q.y zählt die Zyklen (für zufällige Seiten und Stärken im Zusammensetzen).
    if (q.z <= 0.0) q.z = 1.0;
    p.z += dt * lerp(0.67, 1.33, e.z) * max(speed, 0.05) * q.z;
    if (p.z >= 1.0) {
        p.z = frac(p.z);
        q.y = fmod(q.y + 1.0, 1024.0);
        q.z = lerp(0.4 + 1.4 * hash1(q.y + 0.37), 1.0, saturate(regular));   // unregelmäßig: 0,4- bis 1,8-faches Tempo
    }
    e.w = frac(e.w + dt * 0.5);
    k11.x = frac(k11.x + dt / 7.0);   // Suchscheinwerfer: alle 7 s einmal übers Bild

    state[uint2(0, 0)] = t;
    state[uint2(1, 0)] = p;
    state[uint2(2, 0)] = e;
    state[uint2(3, 0)] = float4(float(active), float(redMask), redFrac, blueFrac);
    state[uint2(4, 0)] = q;
    state[uint2(11, 0)] = k11;

    // --- Kampf-FX: Schüsse ------------------------------------------------------------------------
    float4 k9 = state[uint2(9, 0)], k10 = state[uint2(10, 0)], k12 = state[uint2(12, 0)], k13 = state[uint2(13, 0)];
    if (reset > 0.5 || !all(isfinite(k9)) || !all(isfinite(k10)) || !all(isfinite(k12)) || !all(isfinite(k13))) {
        k9 = float4(cap, 0.0, 0.0, 0.0); k10 = float4(-1.0, -1.0, 0.0, cap); k12 = float4(cap, cap, 0.0, 0.0); k13 = 0.0;
    }
    // Welches Munitions-Feld: ohne Sterne oben (0); mit Sternen Mitte (1) oder - wenn die roten Heat-Symbole
    // (y 105) zu sehen sind - unten (2). Zeigt das gewählte Feld keine Ziffern, wird das andere genommen.
    const bool heat = gsHeat >= 5u;   // dunkelrote Kreise (verteilt gezählt)
    bool shownW[3];
    for (uint sw = 0; sw < 3; ++sw)
        // Sichtbar: die Ziffern haben einen schwarzen Rand (einige sehr dunkle Punkte) und füllen nicht das ganze Feld.
        shownW[sw] = gsDark[sw] >= 4u && gsWhite[sw] >= 4u && gsWhite[sw] <= 660u;
    uint win;
    if (starsVisible) {
        win = heat ? 2u : 1u;
        if (!shownW[win] && shownW[3u - win]) win = 3u - win;
    } else {
        win = 0u;
        if (!shownW[0]) win = shownW[2] ? 2u : (shownW[1] ? 1u : 0u);
    }
    const float4 k14old = state[uint2(14, 0)];
    const bool sameWin = all(isfinite(k14old)) && uint(k14old.w + 0.5) == win;
    const uint white = gsWhite[win];
    const bool shown = shownW[win];
    // Muster dieses Bildes, des letzten Bildes und des letzten ruhigen Stands; Spalten-Belegung.
    uint cur[30], prevW[30], sigW[30];
    uint dPrev = 0u;
    for (uint w = 0; w < kAmmoWords; ++w) {
        const float4 a = state[uint2(16 + w, 0)], b = state[uint2(48 + w, 0)];
        prevW[w] = all(isfinite(a)) ? (uint(a.x) | (uint(a.y) << 8) | (uint(a.z) << 16) | (uint(a.w) << 24)) : 0u;
        sigW[w] = all(isfinite(b)) ? (uint(b.x) | (uint(b.y) << 8) | (uint(b.z) << 16) | (uint(b.w) << 24)) : 0u;
        cur[w] = gsBits[win * kAmmoWords + w];
        dPrev += countbits(cur[w] ^ prevW[w]);
    }
    // Magazin und Reserve trennen: die Anzeige ist "Magazin  Reserve". Zwischen den beiden Zahlen liegt die
    // breiteste Lücke ohne weiße Punkte (mindestens 3 Spalten = 6 px). Ein Schuss ändert nur das Magazin;
    // beim Nachladen ändert sich auch die Reserve - das zählt nicht.
    // Belegung je Spalte wurde verteilt gezählt (gsOcc).
    const uint occBase = win * kAmmoX;
    int first = -1, last = -1;
    for (int cc = 0; cc < int(kAmmoX); ++cc) if (gsOcc[occBase + uint(cc)] > 0u) { if (first < 0) first = cc; last = cc; }
    int gapBest = 0, gapStart = -1, gapRun = 0;
    for (int cg = max(first, 0); cg <= last; ++cg) {
        if (gsOcc[occBase + uint(cg)] == 0u) { ++gapRun; if (gapRun > gapBest) { gapBest = gapRun; gapStart = cg - gapRun + 1; } }
        else gapRun = 0;
    }
    const bool split = first >= 0 && gapBest >= 3;
    // Grenzen dieses Bildes: Magazin ab magLo, Reserve ab resLo (ohne Lücke: alles ist "Magazin").
    const float magLoNow = float(max(first, 0)), resLoNow = split ? float(gapStart + gapBest) : 68.0;
    float4 k81 = state[uint2(81, 0)];   // Grenzen des ruhigen Stands
    if (!all(isfinite(k81))) k81 = float4(0.0, 68.0, 0.0, 0.0);
    const uint magLo = uint(min(magLoNow, k81.x)), resLo = uint(min(resLoNow, k81.y));
    // Unterschiede zum ruhigen Stand: Reserve = Spalten ab resLo, Magazin = Spalten magLo bis vor resLo.
    uint diffW[30];
    for (uint dw = 0; dw < kAmmoWords; ++dw) diffW[dw] = cur[dw] ^ sigW[dw];
    const uint dRes = countColumns(diffW, resLo, kAmmoX);
    const uint dMag = countColumns(diffW, magLo, resLo);
    // Veyra City [149]: Änderung gegenüber dem letzten Bild, getrennt nach Magazin und Reserve.
    uint stepW[30];
    for (uint sw = 0; sw < kAmmoWords; ++sw) stepW[sw] = cur[sw] ^ prevW[sw];
    const uint pMag = countColumns(stepW, magLo, resLo), pRes = countColumns(stepW, resLo, kAmmoX);
    // Geld-Anzeige ($ 29,925 oben rechts): die Zahl reicht bis an den linken Rand des Feldes - die Munition
    // ist rechts verankert und kommt dort nie hin. Solange die Geld-Anzeige da ist und 0,6 s danach (sie
    // fährt hinaus) zählt nichts als Schuss.
    const bool money = first >= 0 && first <= 5;
    float4 k84 = state[uint2(84, 0)];
    if (reset > 0.5 || !all(isfinite(k84))) k84 = float4(9.0, 0.0, 0.0, 0.0);
    k84.x = money ? 0.0 : min(k84.x + dt, 9.0);
    state[uint2(84, 0)] = k84;
    const bool ammoShown = shown && k84.x > 0.6;
    const bool prevValid = k13.x > 0.5 && sameWin, sigValid = k13.y > 0.5 && sameWin;
    // Ruhig = höchstens 2 Punkte anders als im letzten Bild. Dann: das Magazin mindestens 5 Punkte anders als
    // beim letzten ruhigen Stand und die Reserve gleich (höchstens 3 Punkte) -> Schuss. Jeder ruhige Stand wird
    // gemerkt - langsame Änderungen sammeln sich so nicht zu einem falschen Schuss.
    // Veyra City [149]: zuverlässiger bei Einzel- und Dauerfeuer:
    // - "ruhig" darf bis zu 4 Punkte Rauschen haben (Aufnahme-Rauschen ließ ruhige Bilder sonst ausfallen),
    // - springt das Magazin direkt von einem Bild zum nächsten (Reserve gleich), zählt der Schuss sofort -
    //   bei Dauerfeuer gibt es zwischen den Schüssen oft kein ruhiges Bild,
    // - höchstens ein Schuss alle 0,07 s, damit ein Ziffernwechsel über zwei Bilder nicht doppelt zählt.
    bool shot = false, takeSig = false;
    const bool shotReady = k9.x > 0.07;
    if (ammoShown && prevValid && dPrev <= 4u) {
        takeSig = true;
        if (sigValid && dMag >= 5u && dRes <= 3u && shotReady) shot = true;
    } else if (ammoShown && prevValid && sigValid && pMag >= 5u && pRes <= 3u && dMag >= 5u && dRes <= 3u && shotReady) {
        shot = true;
        takeSig = true;
    }
    for (uint w2 = 0; w2 < kAmmoWords; ++w2) {
        const uint v = cur[w2];
        const float4 packed = float4(float(v & 255u), float((v >> 8) & 255u), float((v >> 16) & 255u), float(v >> 24));
        state[uint2(16 + w2, 0)] = packed;
        if (takeSig) state[uint2(48 + w2, 0)] = packed;
    }
    if (takeSig) state[uint2(81, 0)] = float4(magLoNow, resLoNow, split ? 1.0 : 0.0, 0.0);
    k13 = float4(ammoShown ? 1.0 : 0.0, ammoShown && (sigValid || takeSig) ? 1.0 : 0.0, float(dMag), float(dRes));
    // Test-Knöpfe: jeder Klick zählt einen Zähler hoch - ein neuer Wert löst den Effekt einmal aus.
    float4 k80 = state[uint2(80, 0)];
    if (reset > 0.5 || !all(isfinite(k80))) k80 = float4(shotCount, hitCount, markerCount, killCount);
    if (abs(shotCount - k80.x) > 0.5) shot = true;
    k9.x = shot ? 0.0 : min(k9.x + dt, cap);
    if (shot) k9.z = fmod(k9.z + 1.0, 1024.0);
    k9.w = float(white);
    // Spalten für die Messpunkte: Magazin von magLo bis vor resLo, Reserve ab resLo.
    state[uint2(82, 0)] = float4(magLoNow, resLoNow, split ? 1.0 : 0.0, float(win));

    // --- Hitmarker am Fadenkreuz --------------------------------------------------------------------
    // Punkt des Fadenkreuzes = hellster weißer Punkt im Fenster; um ihn herum müssen alle vier Diagonalen
    // (45, 135, 225, 315 Grad) einen hellen Strich zeigen, die Achsen daneben deutlich dunkler.
    // (dotPacked, dotWhite, dotIndex und die Mitte stehen schon oben; die Abfragen kamen aus der verteilten Runde.)
    uint kind = 0u, arms = 0u;
    if (dotWhite > 0.5) {
        float3 colour = 0.0;
        for (uint qd = 0; qd < 4; ++qd) {
            uint on = 0u;
            for (uint r = 0; r < 4; ++r) {
                const float4 dg = gsDiag[qd * 4u + r];
                const float3 c = dg.rgb;
                const float hi = max(c.r, max(c.g, c.b));
                const float off = dg.a;
                if (hi > 0.25 && hi > 2.5 * off + 0.02) { ++on; colour += c; }
            }
            if (on >= 3u) ++arms;
        }
        // Art: rot (tödlich) = 2, gelb = 3, weiß = 1.
        if (arms == 4u) kind = colour.g < 0.45 * colour.r ? 2u : (colour.b < 0.6 * min(colour.r, colour.g) ? 3u : 1u);
    }
    const uint lastKind = uint(k12.z + 0.5);
    k12.x = min(k12.x + dt, cap);
    k12.y = min(k12.y + dt, cap);
    float4 k83 = state[uint2(83, 0)];   // Lebensleiste (Mitte y, Teilstrich, Leiste gefunden), Farbe des letzten Treffers
    if (reset > 0.5 || !all(isfinite(k83))) k83 = float4(47.0, 0.0, 1.0, 0.0);
    if ((kind == 1u || kind == 3u) && lastKind == 0u) { k12.x = 0.0; k12.w = fmod(k12.w + 1.0, 1024.0); k83.z = float(kind); }
    // Das Kreuz blitzt oft erst weiß auf und wird dann gelb: wird es während der Anzeige gelb, gilt gelb.
    if (kind == 3u && k12.x < 0.5) k83.z = 3.0;
    if (kind == 2u && lastKind != 2u) { k12.y = 0.0; k12.w = fmod(k12.w + 1.0, 1024.0); }
    k12.z = float(kind);
    // Test-Knopf: Hitmarker - abwechselnd weiß und gelb (gerade / ungerade Zahl).
    if (abs(markerCount - k80.z) > 0.5) { k12.x = 0.0; k83.z = fmod(round(markerCount), 2.0) > 0.5 ? 3.0 : 1.0; }
    if (abs(killCount - k80.w) > 0.5) k12.y = 0.0;     // Test-Knopf: tödlich
    state[uint2(14, 0)] = float4(float(dotIndex % kDotN), float(dotIndex / kDotN), float(arms), float(win));

    // Gefecht: solange geschossen oder getroffen wird und gut 3 s danach, dann weich zurück.
    const bool fighting = k9.x < 3.0 || k12.x < 3.0 || k12.y < 3.0 || (testBits & 4u) != 0u;   // Test: Gefecht
    k9.y = follow(k9.y, fighting ? 1.0 : 0.0, fighting ? 4.0 : 0.6);
    if (k9.y < 0.01 && !fighting) k9.y = 0.0;

    // --- Lebensleiste (2560x1440: x 86..268, links verankert): Lage (barShown, yc) steht schon oben ---
    // Weißer Teilstrich bei x 168..178: rechts davon liegt die Bonus-Gesundheit (nur wenn es ihn gibt).
    float divHi = 0.0, divLo = 1e9;
    for (uint dx2 = 0; dx2 <= 10; ++dx2) {
        const float l = gsDiv[dx2];
        divHi = max(divHi, l); divLo = min(divLo, l);
    }
    const bool hasDiv = divHi > 0.6 && divLo < 0.25 * divHi;
    // 16 Punkte links (normale Gesundheit, x 88..164) und 16 rechts (Bonus, x 184..264), je Spalte der
    // mittlere von drei Zeilen. Gefüllt = mindestens 72 % so hell wie die hellste Spalte (das leere Stück
    // ist nur etwas dunkler, deshalb die hohe Schwelle).
    float cols[32];
    float maxL = 0.0;
    for (uint b = 0; b < 32; ++b) {
        const float l0 = gsHealth[b * 3u], l1 = gsHealth[b * 3u + 1u], l2 = gsHealth[b * 3u + 2u];
        cols[b] = max(min(l0, l1), min(max(l0, l1), l2));   // mittlerer Wert
        if (b < 16u || hasDiv) maxL = max(maxL, cols[b]);
    }
    float filled = 0.0;
    bool run = true;
    for (uint b2 = 0; b2 < 32; ++b2) {
        if (b2 >= 16u && !hasDiv) break;
        run = run && cols[b2] > 0.72 * maxL;
        filled += run ? 1.0 : 0.0;
    }
    const float fill = filled / 16.0;   // 0..1 normale Gesundheit, darüber Bonus (bis 2)
    // Treffer: die Füllung muss gut 0,2 s gleich bleiben und dann mindestens einen Punkt unter dem vorigen
    // stabilen Stand liegen. Auffüllen zählt nicht. k10: stabiler Stand (-1 = noch keiner), Kandidat, wie lange er steht.
    k10.w = min(k10.w + dt, cap);
    if (barShown) {
        if (abs(fill - k10.y) < 0.03) k10.z = min(k10.z + dt, cap);
        else { k10.y = fill; k10.z = 0.0; }
        // Ein leerer Stand (0) wird nie übernommen: ohne Leben ist das HUD weg - meist ist es ein Fehlbild
        // (rot blinkende Leiste bei wenig Leben, HUD blendet aus). So bleibt der letzte Wert stehen.
        if (k10.z >= 0.2 && abs(k10.y - k10.x) >= 0.03 && k10.y > 0.03) {
            if (k10.x >= 0.0 && k10.y < k10.x - 0.05) k10.w = 0.0;
            k10.x = k10.y;
        }
    }
    if (abs(hitCount - k80.y) > 0.5) k10.w = 0.0;   // Test-Knopf: Treffer
    state[uint2(80, 0)] = float4(shotCount, hitCount, markerCount, killCount);
    k15.x = saturate(clockFrac);
    k15.w = clockWhole;
    k15.y = float(testBits);
    k15.z = heat ? 1.0 : 0.0;
    state[uint2(15, 0)] = k15;
    state[uint2(83, 0)] = float4(yc, hasDiv ? 1.0 : 0.0, k83.z, barShown ? 1.0 : 0.0);
    state[uint2(9, 0)] = k9;
    state[uint2(10, 0)] = k10;
    state[uint2(12, 0)] = k12;
    state[uint2(13, 0)] = k13;
}
