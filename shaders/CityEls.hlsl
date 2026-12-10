// Veyra City - Einsatzlicht (ELS-Stil) und Ampel-Licht: findet in Viertel-Auflösung die Lichter, die
// Licht in die Umgebung werfen sollen, und liefert ihr Licht als Quelle (danach weich verwischt: naher
// Schein, weites Licht, sehr weites Licht - das färbt Boden, Wände und Autos im Umkreis ein).
//
// Blaulicht: ein heller, stark gesättigter roter oder blauer Punkt, der
//   - eine Lampe ist (deutlich heller als seine Umgebung - Personen, Autos, Wände zählen so nicht),
//   - in dessen Nähe in den letzten gut 0,7 s sowohl Rot als auch Blau aufgeleuchtet haben (Lichtbalken),
//   - und der blinkt (An/Aus gegenüber dem letzten Bild). Stehendes Licht (Rücklichter, Laternen,
//     Scheinwerfer, Neon) zählt so nicht als Blaulicht.
// Ampel & farbiges Licht: eine stark gesättigte Lampe (rot, gelb, grün ...) in dunkler Umgebung (Abend,
// Nacht, Tunnel), die gut eine halbe Sekunde ruhig an derselben Stelle leuchtet und kein Blaulicht ist.
// Bei Tag zählt nichts davon - sonnige Flächen sind keine Lampen.
// Test (Schalter "Einsatzlicht testen"): ein gedachter Lichtbalken unten in der Bildmitte blinkt rot/blau.
// HUD-Bereiche (Kompass, Sterne, Minimap) blinken selbst rot/blau und werden ausgelassen.
//
// history (rgba): rot zuletzt, blau zuletzt, Blinken, Licht des letzten Bildes.
// history2 (r): wie lange ein farbiges Licht schon ruhig steht (0..1).
cbuffer Params : register(b0) {
    uint qWidth; uint qHeight; float dt; float threshold;
    float reset; float wPolice; float wAmpel; float wantedOnly;   // Gewichte (Stärke / größte Stärke), nur bei Fahndung
    float workingToScene; uint fullWidth; uint fullHeight; float pad0;   // volles Bild (für kleine, weit entfernte Lampen)
};
Texture2D<float4> quarter : register(t0);
Texture2D<float4> history : register(t1);
Texture2D<float4> history2 : register(t2);
Texture2D<float4> wanted : register(t3);   // Zustand aus CityWanted (1.w = Fahndung hält)
Texture2D<float4> fullImage : register(t4);     // volles Bild vor den Effekten
RWTexture2D<float4> historyOut : register(u0);
RWTexture2D<float4> history2Out : register(u1);
RWTexture2D<float4> glow : register(u2);

float lum(float3 c) { return dot(max(c, 0.0), float3(0.2126, 0.7152, 0.0722)); }

float2 keys(float3 c) {
    // Blaulichter sind sehr hell und sehr satt: Rot ohne Gelbanteil (Fahrbahnlinien, Orange, Haut zählen nicht),
    // Blau deutlich vor Grün (Himmel ist eher türkis).
    const float kr = saturate((c.r - max(c.g, c.b) * 2.4) * 2.0) * saturate((c.r - threshold * 0.5) / (threshold * 0.5));
    const float kb = saturate((c.b - max(c.r, c.g) * 1.6) * 2.0) * saturate((c.b - threshold * 0.5) / (threshold * 0.5));
    return float2(kr, kb);
}

bool hud(float2 uv) {
    return uv.y < 0.08 || (uv.x < 0.19 && uv.y > 0.8) || (uv.x > 0.86 && uv.y < 0.2);
}

[numthreads(8,8,1)]
void main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= qWidth || id.y >= qHeight) return;
    const int2 p = int2(id.xy);
    const float2 uv = (float2(id.xy) + 0.5) / float2(qWidth, qHeight);
    const int2 hi = int2(int(qWidth) - 1, int(qHeight) - 1);
    const bool inHud = hud(uv);
    // Kleine, weit entfernte Blaulichter verschwinden im Viertel-Bild (gemittelt): deshalb in den 4 x 4 Punkten
    // des vollen Bildes nach dem stärksten roten oder blauen Licht suchen.
    float3 c = quarter[p].rgb;
    float2 k = inHud ? float2(0.0, 0.0) : keys(c);
    // Eine Lampe besteht aus mehreren Bildpunkten: ein einzelner heller Punkt (Funke, Rauschen, Kante) zählt nicht.
    if (!inHud) {
        const int2 lastFull = int2(int(fullWidth) - 1, int(fullHeight) - 1);
        float2 best = k;
        float3 bestC = c;
        uint strong = 0u;
        for (int fy = 0; fy < 4; ++fy) {
            for (int fx = 0; fx < 4; ++fx) {
                const float3 cf = max(fullImage[min(p * 4 + int2(fx, fy), lastFull)].rgb * workingToScene, 0.0);
                const float2 kf = keys(cf);
                if (max(kf.x, kf.y) > 0.5) ++strong;
                if (max(kf.x, kf.y) > max(best.x, best.y)) { best = kf; bestC = cf; }
            }
        }
        if (strong >= 2u) { k = best; c = bestC; }
    }
    const float key = max(k.x, k.y);

    // Nachbarschaft: letzte Karten 3x3 (wachsen), Licht des letzten Bildes und jetzt je 5x5,
    // dazu die mittlere Helligkeit der Umgebung (9x9, jeder zweite Punkt) für "ist eine Lampe".
    float4 prevMax = 0.0;
    float prevKey5 = 0.0, curKey5 = 0.0, around = 0.0;
    for (int y = -2; y <= 2; ++y) {
        for (int x = -2; x <= 2; ++x) {
            const int2 q = clamp(p + int2(x, y), int2(0, 0), hi);
            if (reset < 0.5) {
                const float4 h = history[q];
                if (abs(x) <= 1 && abs(y) <= 1) prevMax = max(prevMax, h);
                prevKey5 = max(prevKey5, h.w);
            }
            const float3 cq = quarter[q].rgb;
            const float2 uq = (float2(q) + 0.5) / float2(qWidth, qHeight);
            if (!hud(uq)) { const float2 kk = keys(cq); curKey5 = max(curKey5, max(kk.x, kk.y)); }
            around += lum(quarter[clamp(p + int2(x, y) * 2, int2(0, 0), hi)].rgb);
        }
    }
    around /= 25.0;
    const float L = lum(c);
    // Lampe: mindestens doppelt so hell wie der Durchschnitt drumherum.
    const float lamp = saturate((L - 2.0 * around) / max(L, 1e-3) * 2.0);

    const float fade = exp(-dt / 0.7);
    // "Zuletzt gesehen" breitet sich nur ein kleines Stück aus (Nachbarn mit 0,85 gewichtet): Rot und Blau müssen
    // wirklich nah beieinander aufleuchten (ein Lichtbalken), nicht irgendwo in der Nähe vieler Streifenwagen.
    const float4 prevSelf = reset < 0.5 ? history[p] : float4(0.0, 0.0, 0.0, 0.0);
    const float redSeen = max(k.x, fade * max(prevSelf.x, 0.85 * prevMax.x));
    const float blueSeen = max(k.y, fade * max(prevSelf.y, 0.85 * prevMax.y));
    // Blinken: Licht geht an, wo eben keins war, oder aus, wo eben eins war (5x5 Spiel für Bewegung).
    const float on = saturate((key - prevKey5) * 3.0);
    const float off = reset < 0.5 ? saturate((history[p].w - curKey5) * 3.0) : 0.0;
    const float blink = max(max(on, off), exp(-dt / 0.5) * prevMax.z);
    historyOut[p] = float4(redSeen, blueSeen, blink, key);

    // Bei Tag (helle Umgebung) zählt ein Licht kaum: Himmel zwischen Blättern, sonnige Blüten und Reflexe
    // blinken sonst beim Bewegen wie Blaulichter. In Dämmerung und Nacht voll.
    const float dayDamp = lerp(1.0, 0.12, smoothstep(0.06, 0.2, around));
    const float police = saturate(min(redSeen, blueSeen) * 3.0) * saturate(blink * 2.0) * lamp * dayDamp;
    const float bright = clamp(max(c.r, c.b), 0.5, 3.0);
    const float3 policeLight = (k.x * float3(1.0, 0.05, 0.035) + k.y * float3(0.06, 0.28, 1.0)) * police * bright;

    // Ampel & farbiges Licht: gesättigt, hell genug, Lampe, ruhig an derselben Stelle.
    const float mx = max(c.r, max(c.g, c.b)), mn = min(c.r, min(c.g, c.b));
    const float sat = mx > 1e-3 ? (mx - mn) / mx : 0.0;
    // Lampe in dunkler Umgebung: mindestens dreimal so hell wie drumherum, und drumherum ist es dunkel.
    const float darkAround = 1.0 - smoothstep(0.03, 0.08, around);
    const float lampStrict = saturate((L - 3.0 * around) / max(L, 1e-3) * 2.0);
    const float ka = inHud ? 0.0 : saturate((sat - 0.6) * 4.0) * saturate((mx - threshold * 0.5) / (threshold * 0.5)) * lampStrict * darkAround;
    const float before = reset < 0.5 ? history2[p].r : 0.0;
    const float steady = ka > 0.2 ? min(before + dt / 0.6, 1.0) : max(before - dt / 0.3, 0.0);
    history2Out[p] = float4(steady, 0.0, 0.0, 0.0);
    const float ampel = ka * steady * (1.0 - saturate(police * 2.0));
    const float3 ampelLight = min(c, 3.0) * ampel * 0.5;

    // Nur bei Fahndung: Blaulicht nur, solange die Fahndung hält (Ampel-Licht immer).
    const float gate = wantedOnly > 0.5 ? (wanted.Load(int3(1, 0, 0)).w > 0.0 ? 1.0 : 0.0) : 1.0;
    float3 testLight = 0.0;
    const float4 testState = wanted.Load(int3(15, 0, 0));   // Test-Uhr, Test-Schalter (Bits)
    if ((uint(testState.y + 0.5) & 64u) != 0u) {
        // Gedachter Lichtbalken: links rot, rechts blau, je drei kurze Blitze im Wechsel (wie das Blaulicht am Rand).
        const float ph = frac(testState.x * 1.4);
        const float h = frac(ph * 2.0);
        const float flashOn = (frac(h * 3.0) < 0.55 && h < 0.85) ? 1.0 : 0.0;
        const float r = 2.5 * float(qHeight) / 540.0;
        const float2 lampR = float2(0.47 * float(qWidth), 0.6 * float(qHeight)), lampB = float2(0.53 * float(qWidth), 0.6 * float(qHeight));
        const float dR = length(float2(p) - lampR) / r, dB = length(float2(p) - lampB) / r;
        testLight = flashOn * (ph < 0.5 ? exp(-dR * dR) * float3(1.0, 0.05, 0.035) : exp(-dB * dB) * float3(0.06, 0.28, 1.0)) * 2.5;
    }
    glow[p] = float4((policeLight * gate + testLight) * wPolice + ampelLight * wAmpel, 1.0);
}
