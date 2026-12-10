// Veyra City - Linse & Lichter, Schritt 2: Punktlichter für Lichtsterne und anamorphe Streifen.
// Ein Punkt muss heller als die Schwelle sein und sich deutlich von seiner Umgebung abheben -
// Straßenlaternen und Scheinwerfer ja, ein heller Himmel nein.
cbuffer Params : register(b0) {
    uint qWidth; uint qHeight; float threshold; float ringScale;   // ringScale: Viertel-Höhe / 540 (4K = 1)
    float pad1; float pad2; float pad3; float pad4;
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
    float around1 = 0.0, around2 = 0.0;
    const float rs = ringScale > 0.0 ? ringScale : 1.0;
    [unroll] for (int k = 0; k < 8; ++k) {
        const float a = 0.785398 * k + 0.39;
        const float2 d = float2(cos(a), sin(a));
        around1 += luma(quarter[clamp(p + int2(round(d * 6.0 * rs)), int2(0, 0), hi)].rgb);
        around2 += luma(quarter[clamp(p + int2(round(d * 14.0 * rs)), int2(0, 0), hi)].rgb);
    }
    const float around = max(around1, around2) / 8.0;
    // Schwelle 0..1 -> 0,5..1,0 des SDR-Weiß: bei 0,7-0,8 zählen nur fast weiße Lichter.
    const float t = 0.5 + 0.5 * threshold;
    const float excess = max(l - t, 0.0) / max(1.0 - t, 0.05);
    // Mindestens 40 % heller als die Umgebung.
    const float standOut = saturate(((l - around) / max(l, 1e-3) - 0.4) * 3.0);
    const float m = max(c.r, max(c.g, c.b));
    points[p] = float4(c / max(m, 1e-4) * excess * standOut, 1.0);
}
