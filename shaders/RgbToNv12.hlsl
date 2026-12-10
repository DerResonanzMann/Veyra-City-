#include "HdrColor.hlsli"
Texture2D<float4> rgb : register(t0);
#ifdef VEYRA_RECORD_HUD
Texture2D<float4> subOverlay : register(t1);
Texture2D<float4> hudOverlay : register(t2);
#endif
SamplerState linearClamp : register(s1);
// Veyra City: Vergleichsbild (Original, linear FP16) für die geteilte Ansicht in der Aufnahme.
Texture2D<float4> compareRef : register(t8);
RWTexture2D<float> yPlane : register(u0);
RWTexture2D<float2> uvPlane : register(u1);
cbuffer Constants : register(b0) {
    uint width; uint height; uint2 reserved;
    uint sourceWidth; uint sourceHeight; uint2 padding;
#ifdef VEYRA_RECORD_HUD
    float4 subRect; // normLeft, normTop, normWidth, normHeight; z <= 0 disables
    float4 hudRect; // normLeft, normTop, normWidth, normHeight; z <= 0 disables
#endif
    float4 cmpA; // Vergleich: x Art (0 aus, 1 ganz Original, 2 geteilt), y cos, z sin, w 1 = Trennlinie
    float4 cmpB; // x, y Punkt auf der Linie (0..1 im Bild), z 1 = SDR-Weiß im HDR (203 nits), w Beschriftung (0 aus, 1..3 Stil)
};
// reserved.x = HDR/PQ target, reserved.y = output dither step in coded units
// (asfloat), so the colour grade's quantisation error becomes noise instead of
// banding. 0 keeps the exact legacy behaviour for every ungraded path.
float3 convert(float3 c) {
    if(reserved.x){
        float y=dot(c,float3(.2627,.6780,.0593));
        return round(float3(64+876*y,512+896*(c.b-y)/1.8814,512+896*(c.r-y)/1.4746))*64.0/65535.0;
    }
    float y=dot(c,float3(0.2126,0.7152,0.0722));
    return float3((16+219*y)/255.0, (128+224*(c.b-y)/1.8556)/255.0, (128+224*(c.r-y)/1.5748)/255.0);
}
#ifdef VEYRA_RECORD_HUD
// Qt and SubtitleOverlay supply premultiplied sRGB. Match preview blending in SDR;
// in HDR blend in linear scRGB light (1.0 = 80 nits) with overlay white at 203 nits.
float3 blendOverlay(float3 c, Texture2D<float4> tex, float4 rect, float2 uv, uint hdrMode) {
    if (rect.z <= 0.0 || rect.w <= 0.0) return c;
    const float2 localUv = (uv - rect.xy) / rect.zw;
    if (any(localUv < 0.0) || any(localUv > 1.0)) return c;
    const float4 over = tex.SampleLevel(linearClamp, localUv, 0);
    if (over.a <= 1e-5) return c;
    if (hdrMode == 0) return saturate(c * (1.0 - over.a) + over.rgb);
    const float3 srgb = saturate(over.rgb / over.a);
    const float3 overLight = select(srgb <= 0.04045, srgb / 12.92, pow((srgb + 0.055) / 1.055, 2.4));
    return lerp(c, overLight * (203.0 / 80.0), over.a);
}
#endif
// Veyra City: geteilte Ansicht wie im Fenster. Original ist die Seite mit (u-pu)*cos + (v-pv)*sin < 0;
// dort das Vergleichsbild nehmen und so kodieren wie das Bild (SDR: sRGB, scRGB: linear, HDR10: PQ).
float3 compareSwap(float3 c, uint2 p) {
    if (cmpA.x < 0.5) return c;
    const float2 extent = float2(sourceWidth ? sourceWidth : width, sourceHeight ? sourceHeight : height);
    const float2 uv = (float2(p) + 0.5) / extent;
    if (cmpA.x > 1.5 && (uv.x - cmpB.x) * cmpA.y + (uv.y - cmpB.y) * cmpA.z >= 0.0) return c;
    float3 r = max(compareRef.SampleLevel(linearClamp, uv, 0).rgb, 0.0);
    if (cmpB.z > 0.5) r *= 203.0 / 80.0;
    if (reserved.x == 0) return lerp(1.055 * pow(r, 1.0 / 2.4) - 0.055, r * 12.92, step(r, 0.0031308));
    if (reserved.x == 1) return r;
    return HdrEncodePq(r);
}
// Dünne Trennlinie im Veyra-City-Pink (#E2559C), gleiche Farbe wie im Fenster.
float3 withLine(float3 color, uint2 o) {
    if (cmpA.x < 1.5 || cmpA.w < 0.5) return color;
    const float2 size = float2(width, height);
    const float2 uv = (float2(o) + 0.5) / size;
    const float d = (uv.x - cmpB.x) * cmpA.y + (uv.y - cmpB.y) * cmpA.z;
    const float grad = length(float2(cmpA.y / size.x, cmpA.z / size.y));
    const float dist = abs(d) / max(grad, 1e-6);
    const float halfW = 0.5 * max(1.0, float(height) / 1080.0);
    const float cover = saturate(halfW + 0.5 - dist);
    const float3 pink = reserved.x == 0 ? float3(0.886, 0.333, 0.612) : float3(0.512, 0.387, 0.463);
    return lerp(color, pink, cover);
}
// Veyra City: Beschriftung beider Seiten (Vorher/Nachher ...) - gleiche 5x7-Schrift und gleiches Layout wie im
// VideoPresenter (cityLabelLayout). Zeichen: A B C E F G H I L N O R T V Y.
static const uint2 kGlyph[15] = {uint2(0x631FC62Eu,0x4u),uint2(0xE317C62Fu,0x3u),uint2(0xA210862Eu,0x3u),uint2(0xC217843Fu,0x7u),uint2(0x4217843Fu,0x0u),uint2(0xA31E862Eu,0x7u),uint2(0x631FC631u,0x4u),uint2(0x8842108Eu,0x3u),uint2(0xC2108421u,0x7u),uint2(0x631CD671u,0x4u),uint2(0xA318C62Eu,0x3u),uint2(0x5257C62Fu,0x4u),uint2(0x0842109Fu,0x1u),uint2(0x1518C631u,0x1u),uint2(0x08422A31u,0x1u)};
static const int kText[48] = {13,10,11,6,3,11,-1,-1, 9,0,2,6,6,3,11,-1, 1,3,4,10,11,3,-1,-1,
                              0,4,12,3,11,-1,-1,-1, 10,11,7,5,7,9,0,8, 13,3,14,11,0,-1,-1,-1};
int textLength(int text) { int n = 0; [unroll] for (int i = 0; i < 8; ++i) if (kText[text * 8 + i] >= 0) n = i + 1; return n; }
float3 withLabels(float3 color, uint2 o) {
    if (cmpA.x < 1.5 || cmpB.w < 0.5) return color;
    const int style = int(cmpB.w + 0.5);
    const float imgW = float(width), imgH = float(height);
    const float cs = cmpA.y, sn = cmpA.z;
    const float px = max(2.0, round(imgH / 360.0));
    const float m = 4.0 * px, h = 11.0 * px;
    const float w0 = float(textLength((style - 1) * 2)) * 6.0 * px + 5.0 * px;
    const float w1 = float(textLength((style - 1) * 2 + 1)) * 6.0 * px + 5.0 * px;
    float bl, bt, al, at;
    if (abs(cs) >= abs(sn)) {
        bt = imgH - m - h; at = bt;
        const float v = (bt + h * 0.5) / imgH;
        const float xl = (cmpB.x - (v - cmpB.y) * sn / cs) * imgW;
        if (cs > 0.0) { bl = min(m, xl - m - w0); al = xl + m; } else { bl = max(imgW - m - w0, xl + m); al = xl - m - w1; }
    } else {
        bl = m; al = m;
        const float u = (al + w1 * 0.5) / imgW;
        const float yl = (cmpB.y - (u - cmpB.x) * cs / sn) * imgH;
        if (sn > 0.0) { bt = min(m, yl - m - h); at = yl + m; } else { bt = max(imgH - m - h, yl + m); at = yl - m - h; }
    }
    const float ink = reserved.x == 0 ? 0.95 : 0.58, back = 0.07;
    const float2 p = float2(o);
    [unroll] for (int k = 0; k < 2; ++k) {
        const float left = round(k == 0 ? bl : al), top = round(k == 0 ? bt : at), wk = round(k == 0 ? w0 : w1);
        if (p.x < left || p.y < top || p.x >= left + wk || p.y >= top + round(h)) continue;
        float3 outC = float3(back, back, back);
        const int text = (style - 1) * 2 + k;
        const float2 offs = p - float2(left + 3.0 * px, top + 2.0 * px);
        if (offs.x >= 0.0 && offs.y >= 0.0) {
            const int g = int(floor(offs.x / (6.0 * px)));
            const int col = int(floor(offs.x / px)) - g * 6, row = int(floor(offs.y / px));
            if (g < textLength(text) && col < 5 && row < 7) {
                const uint2 bits = kGlyph[kText[text * 8 + g]];
                const int b = row * 5 + col;
                const uint on = b < 32 ? (bits.x >> uint(b)) & 1u : (bits.y >> uint(b - 32)) & 1u;
                if (on != 0u) outC = float3(ink, ink, ink);
            }
        }
        return outC;
    }
    return color;
}
float3 inputColor(uint2 p) {
    float3 c=compareSwap(rgb[p].rgb, p);
#ifdef VEYRA_RECORD_HUD
    if (subRect.z > 0.0 || hudRect.z > 0.0) {
        const float2 extent = float2(sourceWidth ? sourceWidth : width,
                                     sourceHeight ? sourceHeight : height);
        const float2 uv = (float2(p) + 0.5) / extent;
        if (reserved.x == 0) {
            c = saturate(c);
            c = blendOverlay(c, subOverlay, subRect, uv, 0);
            c = blendOverlay(c, hudOverlay, hudRect, uv, 0);
            return c;
        }
        float3 linearBg = reserved.x == 1 ? c : HdrDecodePq(c);
        linearBg = blendOverlay(linearBg, subOverlay, subRect, uv, reserved.x);
        linearBg = blendOverlay(linearBg, hudOverlay, hudRect, uv, reserved.x);
        return HdrEncodePq(linearBg);
    }
#endif
    return reserved.x==1?HdrEncodePq(c):saturate(c);
}
// Veyra City: Aufnahme-Auflösung (padding.x = 1): das Bild wird beim Umwandeln auf width x height
// gebracht. Verkleinern mittelt alle Quellpixel im Bereich (bis 4 x 4 Abtastungen, kein Flimmern),
// Vergrößern ist bilinear. padding.x = 0 (Export, Originalgröße) bleibt wie bisher Pixel für Pixel.
float3 sampleOut(uint2 o) {
    const uint2 last = uint2(sourceWidth ? sourceWidth : width,
                             sourceHeight ? sourceHeight : height) - 1u;
    if (padding.x == 0u || sourceWidth == 0u || sourceHeight == 0u) return inputColor(min(o, last));
    const float2 scale = float2(sourceWidth, sourceHeight) / float2(width, height);
    const float2 centre = (float2(o) + 0.5) * scale;
    if (scale.x <= 1.0 && scale.y <= 1.0) {
        const float2 p = max(centre - 0.5, 0.0);
        const uint2 i = min(uint2(p), last);
        const uint2 j = min(i + 1u, last);
        const float2 f = frac(p);
        const float3 a = lerp(inputColor(i), inputColor(uint2(j.x, i.y)), f.x);
        const float3 b = lerp(inputColor(uint2(i.x, j.y)), inputColor(j), f.x);
        return lerp(a, b, f.y);
    }
    const uint k = uint(clamp(ceil(max(scale.x, scale.y)), 1.0, 4.0));
    float3 sum = 0.0;
    for (uint y = 0; y < k; ++y) {
        for (uint x = 0; x < k; ++x) {
            const float2 q = centre + ((float2(x, y) + 0.5) / float(k) - 0.5) * scale;
            sum += inputColor(min(uint2(max(q, 0.0)), last));
        }
    }
    return sum / float(k * k);
}
[numthreads(16,16,1)]
void main(uint3 id:SV_DispatchThreadID){
    if(id.x>=width||id.y>=height)return;
    // Export leaves the source extent zero and supplies an even-sized texture.
    const uint2 lastOut = uint2(width, height) - 1u;
    const float ditherStep=asfloat(reserved.y);
    const float3 color = withLabels(withLine(sampleOut(id.xy), id.xy), id.xy);
    yPlane[id.xy]=convert(color).x+OutputDither(id.xy,ditherStep);
    if((id.x&1)==0&&(id.y&1)==0){
        const uint2 o1 = min(id.xy + uint2(1,0), lastOut), o2 = min(id.xy + uint2(0,1), lastOut), o3 = min(id.xy + uint2(1,1), lastOut);
        const float3 c = (color + withLabels(withLine(sampleOut(o1), o1), o1) + withLabels(withLine(sampleOut(o2), o2), o2) + withLabels(withLine(sampleOut(o3), o3), o3)) * 0.25;
        uvPlane[id.xy/2]=convert(saturate(c)).yz+OutputDither(id.xy/2,ditherStep);
    }
}
