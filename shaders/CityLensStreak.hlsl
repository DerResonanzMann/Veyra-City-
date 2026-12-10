// Veyra City - Linse & Lichter: weiche Unschärfe in eine Richtung (17 Abtastungen). Wird mehrfach
// hintereinander benutzt: waagerecht für die anamorphen Streifen, waagerecht + senkrecht für das
// weiche Licht der Linsenreflexe und des Halo-Flares, und entlang jedes Strahls für die Lichtsterne.
// accumulate = 1 addiert auf das Ziel (alle Strahlen eines Sterns in eine Textur), chroma färbt
// das Licht zum Ende hin (Farbsaum der Sterne).
cbuffer Params : register(b0) {
    uint qWidth; uint qHeight; float dirX; float dirY;   // Abstand zweier Abtastungen in Pixeln
    float falloff; float accumulate; float chroma; float pad0;
};
Texture2D<float4> source : register(t0);
RWTexture2D<float4> target : register(u0);
SamplerState pointClamp : register(s0);
SamplerState linearClamp : register(s1);

float3 hue(float h) {
    h = frac(h);
    return saturate(float3(abs(h * 6.0 - 3.0) - 1.0, 2.0 - abs(h * 6.0 - 2.0), 2.0 - abs(h * 6.0 - 4.0)));
}

[numthreads(8,8,1)]
void main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= qWidth || id.y >= qHeight) return;
    const float2 uv = (float2(id.xy) + 0.5) / float2(qWidth, qHeight);
    const float2 step = float2(dirX, dirY) / float2(qWidth, qHeight);
    float3 sum = 0.0;
    float total = 0.0;
    [unroll] for (int j = -8; j <= 8; ++j) {
        const float w = exp(-abs(float(j)) / falloff);
        float3 s = source.SampleLevel(linearClamp, uv + step * float(j), 0).rgb;
        if (chroma > 0.0) {
            const float t = abs(float(j)) / 8.0;
            s *= lerp(1.0, hue(0.02 + t * 0.55) * 1.6, chroma * t);
        }
        sum += s * w;
        total += w;
    }
    float3 result = sum / total;
    if (accumulate > 0.5) result += target[id.xy].rgb;
    target[id.xy] = float4(result, 1.0);
}
