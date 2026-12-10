// Veyra City - Linse & Lichter, Schritt 1: das Bild in Viertel-Auflösung (Mittel über 4x4 Pixel),
// in Szenen-Einheiten (1.0 = SDR-Weiß). Bereiche aus dem HUD-Schutz werden mit weichem Rand
// geleert, damit Minimap, Kompass und Anzeigen keine Reflexe und Strahlen werfen.
cbuffer Params : register(b0) {
    uint srcWidth; uint srcHeight; uint qWidth; uint qHeight;
    float workingToScene; float hudFeather; float pad0; float pad1;
    float4 hud[5];   // left, top, right, bottom (0..1); leer = 0
};
Texture2D<float4> source : register(t0);
RWTexture2D<float4> quarter : register(u0);
SamplerState pointClamp : register(s0);
SamplerState linearClamp : register(s1);

float hudKeep(float2 uv) {
    float keep = 1.0;
    [unroll] for (int i = 0; i < 5; ++i) {
        const float4 r = hud[i];
        const float l = min(r.x, r.z), rr = max(r.x, r.z);
        if (rr - l <= 0.0 || r.w - r.y <= 0.0) continue;
        const float2 d = max(float2(l, r.y) - uv, uv - float2(rr, r.w));   // > 0 außerhalb
        keep = min(keep, saturate(max(d.x, d.y) / hudFeather));
    }
    return keep;
}

[numthreads(8,8,1)]
void main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= qWidth || id.y >= qHeight) return;
    const float2 texel = 1.0 / float2(srcWidth, srcHeight);
    const float2 uv = (float2(id.xy) + 0.5) / float2(qWidth, qHeight);
    // Vier bilineare Abtastungen decken den 4x4-Block ab.
    float3 c = source.SampleLevel(linearClamp, uv + texel * float2(-1.0, -1.0), 0).rgb;
    c += source.SampleLevel(linearClamp, uv + texel * float2(1.0, -1.0), 0).rgb;
    c += source.SampleLevel(linearClamp, uv + texel * float2(-1.0, 1.0), 0).rgb;
    c += source.SampleLevel(linearClamp, uv + texel * float2(1.0, 1.0), 0).rgb;
    c = max(c * 0.25 * workingToScene, 0.0);
    quarter[id.xy] = float4(min(c, 64.0) * hudKeep(uv), 1.0);
}
