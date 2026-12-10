// Veyra City - Linse & Lichter, Schritt 3 (nur für Auto-Belichtung und Lichtstrahlen): mittlere
// Helligkeit (log2) und Schwerpunkt des hellen Lichts, über die Zeit geglättet. Eine Gruppe, die
// Ergebnis-Textur hat ein Pixel: x = log2-Helligkeit, yz = Lichtschwerpunkt (0..1), w = Lichtmenge.
cbuffer Params : register(b0) {
    uint qWidth; uint qHeight; float reset; float rate;
    float centroidRate; float lightThreshold; float pad0; float pad1;
};
Texture2D<float4> quarter : register(t0);
RWTexture2D<float4> stat : register(u0);
SamplerState linearClamp : register(s1);

groupshared float4 shA[256];
groupshared float2 shB[256];

float luma(float3 c) { return dot(max(c, 0.0), float3(0.2126, 0.7152, 0.0722)); }

[numthreads(256,1,1)]
void main(uint3 tid : SV_GroupThreadID) {
    const uint i = tid.x;
    const uint gw = 128, gh = 72;
    const float t = 0.2 + 0.8 * lightThreshold;
    float sumLog = 0.0, count = 0.0, weight = 0.0;
    float2 centre = 0.0;
    for (uint k = i; k < gw * gh; k += 256) {
        const float2 g = (float2(k % gw, k / gw) + 0.5) / float2(gw, gh);
        // Veyra City: die ganze Zelle mitteln (4 gefilterte Abtastungen) statt eines einzelnen Pixels.
        // Sonst springt der Lichtschwerpunkt, sobald eine Lampe bei langsamer Kamerabewegung über die
        // Abtastpunkte wandert - die Lichtstrahlen zitterten dann ohne Glättung hin und her.
        const float2 cell = 0.25 / float2(gw, gh);
        const float3 rgb = 0.25 * (quarter.SampleLevel(linearClamp, g + float2(-cell.x, -cell.y), 0).rgb +
                                   quarter.SampleLevel(linearClamp, g + float2( cell.x, -cell.y), 0).rgb +
                                   quarter.SampleLevel(linearClamp, g + float2(-cell.x,  cell.y), 0).rgb +
                                   quarter.SampleLevel(linearClamp, g + float2( cell.x,  cell.y), 0).rgb);
        const float l = luma(rgb);
        sumLog += log2(max(l, 1e-4));
        count += 1.0;
        const float b = max(l - t, 0.0);
        weight += b;
        centre += b * g;
    }
    shA[i] = float4(sumLog, count, weight, 0.0);
    shB[i] = centre;
    GroupMemoryBarrierWithGroupSync();
    for (uint s = 128; s > 0; s >>= 1) {
        if (i < s) { shA[i] += shA[i + s]; shB[i] += shB[i + s]; }
        GroupMemoryBarrierWithGroupSync();
    }
    if (i == 0) {
        const float4 a = shA[0];
        const float avg = a.x / max(a.y, 1.0);
        const float2 c = a.z > 1e-4 ? shB[0] / a.z : float2(0.5, 0.35);
        float4 next = float4(avg, c, a.z / max(a.y, 1.0));
        const float4 prev = stat[uint2(0, 0)];
        if (reset < 0.5 && all(isfinite(prev))) {
            next.x = lerp(prev.x, next.x, rate);
            next.yz = lerp(prev.yz, next.yz, centroidRate);
            next.w = lerp(prev.w, next.w, centroidRate);
        }
        stat[uint2(0, 0)] = next;
    }
}
