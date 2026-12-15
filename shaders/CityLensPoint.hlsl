// Veyra City - Linse & Lichter, Schritt 2: Punktlichter für Lichtsterne und anamorphe Streifen.
// Ein Punkt muss heller als die Schwelle sein und sich deutlich von seiner Umgebung abheben -
// Straßenlaternen und Scheinwerfer ja, ein heller Himmel nein.
cbuffer Params : register(b0) {
    uint qWidth; uint qHeight; float threshold; float ringScale;   // ringScale: Viertel-Höhe / 540 (4K = 1)
    float strict; float pad2; float pad3; float pad4;   // strict: 0 Streifen, 1 Reflexe/Halo (begrenzt hell), 2 Lichtsterne (nur kleine Lampen)
};
Texture2D<float4> quarter : register(t0);
RWTexture2D<float4> points : register(u0);

float luma(float3 c) { return dot(max(c, 0.0), float3(0.2126, 0.7152, 0.0722)); }

[numthreads(8,8,1)]
void main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= qWidth || id.y >= qHeight) return;
    const int2 p = int2(id.xy);
    const int2 hi = int2(qWidth - 1, qHeight - 1);
    const float3 c = quarter[p].rgb;
    const float l = luma(c);
    // Umgebung auf zwei Ringen (6 und 14 Pixel): der hellere zählt. Eine Lampe oder die Sonne hebt sich
    // von beiden ab, ein heller Himmel, Wolken oder weiße Kleidung nicht.
    // Veyra City [133]: auf dem inneren Ring zählt der zweithellste Punkt statt des Mittels. Eine Lampe ist
    // nach (fast) allen Seiten heller; eine helle Kante (Rand der schwarzen Balken, Hemd, Himmel) hat immer
    // mehrere gleich helle Nachbarn und bekommt so keine Sterne und Streifen mehr.
    float top1 = 0.0, top2 = 0.0, around2 = 0.0;
    const float rs = ringScale > 0.0 ? ringScale : 1.0;
    [unroll] for (int k = 0; k < 8; ++k) {
        const float a = 0.785398 * k + 0.39;
        const float2 d = float2(cos(a), sin(a));
        const float r1 = luma(quarter[clamp(p + int2(round(d * 6.0 * rs)), int2(0, 0), hi)].rgb);
        top2 = max(top2, min(top1, r1));
        top1 = max(top1, r1);
        around2 += luma(quarter[clamp(p + int2(round(d * 14.0 * rs)), int2(0, 0), hi)].rgb);
    }
    const float around = max(top2, around2 / 8.0);
    // Schwelle 0..1 -> 0,5..1,0 des SDR-Weiß: bei 0,7-0,8 zählen nur fast weiße Lichter. Veyra City: die
    // Streifen-Schwelle reicht bis 2 (1,5 x Weiß) - dann zählen nur noch HDR-Spitzen; der Teiler wächst
    // oben mit, damit diese nicht übermäßig hell werden.
    // Veyra City [136]: für die Lichtsterne beginnt die Schwelle höher (0..1 -> 0,75..1,0 des Weiß) - auch
    // auf 0 funkeln dann keine halbhellen Flächen.
    const float t = strict > 1.5 ? 0.75 + 0.25 * saturate(threshold) : 0.5 + 0.5 * threshold;
    float excess = max(l - t, 0.0) / max(1.0 - t, 0.07 * t);
    // Veyra City [134]: mindestens 55 % heller als die Umgebung (vorher 40 %) - helle Sand- und Stoffstellen
    // zwischen dunklen Flächen zählen so nicht mehr als Lampe.
    const float standOut = saturate(((l - around) / max(l, 1e-3) - 0.55) * 4.0);
    float compact = 1.0;
    // Veyra City [137]: auch für Linsenreflexe und Halo-Flare begrenzt hell - die Sonne und Glanzlichter auf dem
    // Wasser machten sonst einen großen farbigen Schleier über dunkle Bereiche.
    if (strict > 0.5 && strict < 1.5) excess = 2.0 * excess / (1.0 + excess);
    if (strict > 1.5) {
        // Veyra City [136]: Lichtsterne nur an kleinen Lampen. Schon 3 Pixel neben der Mitte muss es nach fast
        // allen Seiten deutlich dunkler sein (zweithellster Punkt höchstens gut halb so hell) - große helle
        // Stellen (Sand, Stoff, Autolack, Fenster) bekommen keinen Stern.
        float n1 = 0.0, n2 = 0.0;
        [unroll] for (int k = 0; k < 8; ++k) {
            const float a = 0.785398 * k;
            const float r = luma(quarter[clamp(p + int2(round(float2(cos(a), sin(a)) * max(3.0 * rs, 2.0))), int2(0, 0), hi)].rgb);
            n2 = max(n2, min(n1, r));
            n1 = max(n1, r);
        }
        compact = saturate((0.7 - n2 / max(l, 1e-3)) * 5.0);
        // Helligkeit begrenzen (0..2): HDR-Spitzen machten die Sterne sonst schon bei 0,05 grell.
        excess = 2.0 * excess / (1.0 + excess);
    }
    const float m = max(c.r, max(c.g, c.b));
    points[p] = float4(c / max(m, 1e-4) * excess * standOut * compact, 1.0);
}
