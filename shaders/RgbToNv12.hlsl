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
    float4 cmpB; // x, y Punkt auf der Linie (0..1 im Bild), z 1 = SDR-Weiß im HDR (203 nits), w Beschriftung:
                 // Bits 0..1 Stil (0 aus), darüber je 10 Bit Hochformat-Streifen links/rechts (0/0 = ganzes Bild)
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
// Veyra City: Hochformat 9:16 (padding.y = 1 + Mitte des Streifens als Anteil der Bildbreite, 0 = aus).
// Liefert linken Rand und Groesse des Bereichs der Quelle, der in der Ausgabe landet (in Quellpixeln) -
// gleiche Rechnung wie verticalCropSpan in CaptureScale.h.
void outputRegion(out float2 origin, out float2 region) {
    const float2 src = float2(sourceWidth ? sourceWidth : width, sourceHeight ? sourceHeight : height);
    origin = 0.0; region = src;
    const float crop = asfloat(padding.y);
    if (crop < 0.5) return;
    const float want = floor(src.y * 9.0 / 16.0 + 0.5);
    const float stripe = want + fmod(want, 2.0);
    if (stripe >= src.x) return;
    const float left = clamp((crop - 1.0) * src.x - stripe * 0.5, 0.0, src.x - stripe);
    origin.x = left - fmod(floor(left), 2.0) - frac(left);
    region.x = stripe;
}
// Ausgabe-Bildpunkt (Mitte) -> Anteil im ganzen Quellbild (dort liegen Trennlinie und Vergleich).
float2 outputToSourceUv(float2 o) {
    float2 origin, region; outputRegion(origin, region);
    const float2 src = float2(sourceWidth ? sourceWidth : width, sourceHeight ? sourceHeight : height);
    return (origin + (o + 0.5) * region / float2(width, height)) / src;
}
// Dünne Trennlinie im Veyra-City-Pink (#E2559C), gleiche Farbe wie im Fenster.
float3 withLine(float3 color, uint2 o) {
    if (cmpA.x < 1.5 || cmpA.w < 0.5) return color;
    const float2 size = float2(width, height);
    const float2 uv = outputToSourceUv(float2(o));
    const float d = (uv.x - cmpB.x) * cmpA.y + (uv.y - cmpB.y) * cmpA.z;
    // Abstand je Ausgabe-Bildpunkt (beim Hochformat ist nur ein Teil der Quelle zu sehen).
    float2 origin, region; outputRegion(origin, region);
    const float2 src = float2(sourceWidth ? sourceWidth : width, sourceHeight ? sourceHeight : height);
    const float2 pxStep = region / src / size;
    const float grad = length(float2(cmpA.y * pxStep.x, cmpA.z * pxStep.y));
    const float dist = abs(d) / max(grad, 1e-6);
    const float halfW = 0.5 * max(1.0, float(height) / 1080.0);
    const float cover = saturate(halfW + 0.5 - dist);
    const float3 pink = reserved.x == 0 ? float3(0.886, 0.333, 0.612) : float3(0.512, 0.387, 0.463);
    return lerp(color, pink, cover);
}
// Veyra City: Beschriftung beider Seiten (Vorher/Nachher ...) - gleiche Schrift und gleiches Layout wie im
// VideoPresenter (cityLabelLayout): schmale, fette Schrift im GTA-VI-Stil (1-Bit-Vorlage, 44 Zeilen
// Versalhoehe), weiss in einer dunklen Box. Hier mit geglaetteten Kanten (4 Abtastungen je Punkt).
// Zeichen: A B C E F G H I L N O R T V Y; je Zeichen kFontRows Zeilen, Bit x = Spalte x.
static const int kFontRows = 48, kFontCap = 44;
static const uint kFont[15 * 48] = {
    0x0u, 0x0u, 0x3F000u, 0x7F800u, 0x7F800u, 0x7F800u, 0x7F800u, 0xFFC00u, 0xFFC00u, 0xFFC00u, 0xFFC00u, 0x1FFE00u,
    0x1FFE00u, 0x1FFE00u, 0x1FFE00u, 0x3FFF00u, 0x3F7F00u, 0x3F3F00u, 0x3F3F00u, 0x7F3F80u, 0x7F3F80u, 0x7E1F80u, 0xFE1F80u, 0xFE1FC0u,
    0xFE1FC0u, 0xFC0FC0u, 0x1FC0FC0u, 0x1FC0FE0u, 0x1FC0FE0u, 0x1FC0FE0u, 0x3FFFFE0u, 0x3FFFFF0u, 0x3FFFFF0u, 0x3FFFFF0u, 0x7FFFFF8u, 0x7FFFFF8u,
    0x7FFFFF8u, 0x7F003F8u, 0xFF003FCu, 0xFF003FCu, 0xFE001FCu, 0xFE001FCu, 0x1FE001FEu, 0x1FE001FEu, 0x1FC000FEu, 0x1FC000FEu, 0x0u, 0x0u,
    0x0u, 0x0u, 0x1FFF8u, 0xFFFF8u, 0x1FFFF8u, 0x3FFFF8u, 0x7FFFF8u, 0xFFFFF8u, 0xFFFFF8u, 0xFFFFF8u, 0x1FE03F8u, 0x1FE03F8u,
    0x1FC03F8u, 0x1FC03F8u, 0x1FC03F8u, 0x1FC03F8u, 0x1FC03F8u, 0x1FC03F8u, 0xFE03F8u, 0xFE03F8u, 0xFF87F8u, 0x7FFFF8u, 0x3FFFF8u, 0x1FFFF8u,
    0x3FFFF8u, 0x7FFFF8u, 0xFFFFF8u, 0xFE03F8u, 0x1FC03F8u, 0x1FC03F8u, 0x1FC03F8u, 0x3FC03F8u, 0x3FC03F8u, 0x3FC03F8u, 0x3FC03F8u, 0x1FC03F8u,
    0x1FC03F8u, 0x1FE03F8u, 0x1FF03F8u, 0x1FFFFF8u, 0xFFFFF8u, 0xFFFFF8u, 0x7FFFF8u, 0x3FFFF8u, 0x1FFFF8u, 0x3FFF8u, 0x0u, 0x0u,
    0x0u, 0x0u, 0xFFC00u, 0x1FFE00u, 0x7FFF80u, 0x7FFFC0u, 0xFFFFC0u, 0x1FFFFE0u, 0x1FFFFF0u, 0x3FE0FF0u, 0x3F807F0u, 0x3F807F8u,
    0x3F803F8u, 0x7F003F8u, 0x7F003F8u, 0x7F003F8u, 0x7F003FCu, 0x1FCu, 0x1FCu, 0x1FCu, 0x1FCu, 0x1FCu, 0x1FCu, 0x1FCu,
    0x1FCu, 0x1FCu, 0x1FCu, 0x1FCu, 0x1FCu, 0x1FCu, 0x1FCu, 0x7F003FCu, 0x7F003FCu, 0x7F003F8u, 0x7F003F8u, 0x3F803F8u,
    0x3F803F8u, 0x3F807F8u, 0x3FC0FF0u, 0x1FFFFF0u, 0x1FFFFE0u, 0xFFFFE0u, 0xFFFFC0u, 0x7FFF80u, 0x3FFF00u, 0xFFC00u, 0xE000u, 0x0u,
    0x0u, 0x0u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x3F8u, 0x3F8u,
    0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x1FFFF8u, 0x1FFFF8u, 0x1FFFF8u, 0x1FFFF8u,
    0x1FFFF8u, 0x1FFFF8u, 0x1FFFF8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u,
    0x3F8u, 0x3F8u, 0x3F8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x0u, 0x0u,
    0x0u, 0x0u, 0x3FFFF8u, 0x3FFFF8u, 0x3FFFF8u, 0x3FFFF8u, 0x3FFFF8u, 0x3FFFF8u, 0x3FFFF8u, 0x3FFFF8u, 0x3F8u, 0x3F8u,
    0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x1FFFF8u, 0x1FFFF8u, 0x1FFFF8u,
    0x1FFFF8u, 0x1FFFF8u, 0x1FFFF8u, 0x1FFFF8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u,
    0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x0u, 0x0u,
    0x0u, 0x0u, 0xFFC00u, 0x3FFE00u, 0x7FFF80u, 0xFFFFC0u, 0x1FFFFC0u, 0x1FFFFE0u, 0x3FFFFF0u, 0x3FC1FF0u, 0x3F80FF0u, 0x7F807F8u,
    0x7F003F8u, 0x7F003F8u, 0x7F003F8u, 0x7F003F8u, 0x3FCu, 0x3FCu, 0x3FCu, 0x3FCu, 0x3FCu, 0x3FCu, 0x3FCu, 0x7FF83FCu,
    0x7FF83FCu, 0x7FF83FCu, 0x7FF83FCu, 0x7FF83FCu, 0x7FF83FCu, 0x7FF83FCu, 0x7F003FCu, 0x7F003FCu, 0x7F003F8u, 0x7F003F8u, 0x7F003F8u, 0x7F007F8u,
    0x7F007F8u, 0x7F00FF0u, 0x7F81FF0u, 0x7FFFFF0u, 0x7FFFFE0u, 0x7FFFFC0u, 0x3FFFFC0u, 0x1FFFF80u, 0xFFFF00u, 0x1FFC00u, 0x3C000u, 0x0u,
    0x0u, 0x0u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u,
    0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFFFFFF8u, 0xFFFFFF8u, 0xFFFFFF8u, 0xFFFFFF8u,
    0xFFFFFF8u, 0xFFFFFF8u, 0xFFFFFF8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u,
    0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0xFE003F8u, 0x0u, 0x0u,
    0x0u, 0x0u, 0x3F0u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u,
    0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u,
    0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u,
    0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x7F8u, 0x0u, 0x0u,
    0x0u, 0x0u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u,
    0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u,
    0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u, 0x3F8u,
    0x3F8u, 0x3F8u, 0x3F8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x7FFFF8u, 0x0u, 0x0u,
    0x0u, 0x0u, 0xFE003F8u, 0xFE003F8u, 0xFE007F8u, 0xFE007F8u, 0xFE00FF8u, 0xFE00FF8u, 0xFE00FF8u, 0xFE01FF8u, 0xFE01FF8u, 0xFE03FF8u,
    0xFE03FF8u, 0xFE03FF8u, 0xFE07FF8u, 0xFE07FF8u, 0xFE0FFF8u, 0xFE0FFF8u, 0xFE0FFF8u, 0xFE1FFF8u, 0xFE1FFF8u, 0xFE3FBF8u, 0xFE3FBF8u, 0xFE7F3F8u,
    0xFE7F3F8u, 0xFE7E3F8u, 0xFEFE3F8u, 0xFEFE3F8u, 0xFFFC3F8u, 0xFFFC3F8u, 0xFFF83F8u, 0xFFF83F8u, 0xFFF83F8u, 0xFFF03F8u, 0xFFF03F8u, 0xFFE03F8u,
    0xFFE03F8u, 0xFFE03F8u, 0xFFC03F8u, 0xFFC03F8u, 0xFF803F8u, 0xFF803F8u, 0xFF003F8u, 0xFF003F8u, 0xFF003F8u, 0xFE003F8u, 0x0u, 0x0u,
    0x0u, 0x0u, 0xFF800u, 0x3FFE00u, 0x7FFF00u, 0xFFFF80u, 0x1FFFFC0u, 0x1FFFFE0u, 0x3FFFFE0u, 0x3FE1FF0u, 0x7F80FF0u, 0x7F807F8u,
    0x7F007F8u, 0xFF003F8u, 0xFF003F8u, 0xFE003F8u, 0xFE003FCu, 0xFE003FCu, 0xFE003FCu, 0xFE001FCu, 0xFE001FCu, 0xFE001FCu, 0xFE001FCu, 0xFE001FCu,
    0xFE001FCu, 0xFE001FCu, 0xFE001FCu, 0xFE001FCu, 0xFE001FCu, 0xFE001FCu, 0xFE003FCu, 0xFE003FCu, 0xFE003FCu, 0xFE003F8u, 0xFF003F8u, 0x7F003F8u,
    0x7F007F8u, 0x7F80FF0u, 0x7FC1FF0u, 0x3FFFFE0u, 0x3FFFFE0u, 0x1FFFFC0u, 0xFFFFC0u, 0x7FFF80u, 0x3FFF00u, 0xFFC00u, 0x1C000u, 0x0u,
    0x0u, 0x0u, 0x1FFF8u, 0xFFFF8u, 0x1FFFF8u, 0x3FFFF8u, 0x7FFFF8u, 0xFFFFF8u, 0xFFFFF8u, 0x1FFFFF8u, 0x1FE03F8u, 0x1FE03F8u,
    0x1FC03F8u, 0x1FC03F8u, 0x1FC03F8u, 0x1FC03F8u, 0x1FC03F8u, 0x1FC03F8u, 0x1FC03F8u, 0x1FC03F8u, 0x1FC03F8u, 0x1FE03F8u, 0xFF83F8u, 0xFFFFF8u,
    0x7FFFF8u, 0x7FFFF8u, 0x3FFFF8u, 0x1FFFF8u, 0x1FFFF8u, 0x1FFFF8u, 0x1FC3F8u, 0x3FC3F8u, 0x3FC3F8u, 0x3F83F8u, 0x7F83F8u, 0x7F83F8u,
    0x7F03F8u, 0xFF03F8u, 0xFF03F8u, 0xFE03F8u, 0x1FE03F8u, 0x1FE03F8u, 0x3FC03F8u, 0x3FC03F8u, 0x3FC03F8u, 0x7F803F8u, 0x0u, 0x0u,
    0x0u, 0x0u, 0x3FFFFFEu, 0x3FFFFFEu, 0x3FFFFFEu, 0x3FFFFFEu, 0x3FFFFFEu, 0x3FFFFFEu, 0x3FFFFFEu, 0x3FFFFFCu, 0x1FC00u, 0x1FC00u,
    0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u,
    0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u,
    0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x0u, 0x0u,
    0x0u, 0x0u, 0xFE000FEu, 0xFE000FEu, 0xFF001FEu, 0xFF001FEu, 0x7F001FEu, 0x7F001FCu, 0x7F001FCu, 0x7F803FCu, 0x3F803FCu, 0x3F803F8u,
    0x3F803F8u, 0x3F803F8u, 0x3FC07F8u, 0x1FC07F0u, 0x1FC07F0u, 0x1FC07F0u, 0x1FC07F0u, 0xFE0FF0u, 0xFE0FE0u, 0xFE0FE0u, 0xFE0FE0u, 0x7F0FC0u,
    0x7F1FC0u, 0x7F1FC0u, 0x7F1FC0u, 0x3F1F80u, 0x3F9F80u, 0x3F9F80u, 0x3FBF80u, 0x3FBF80u, 0x1FBF00u, 0x1FFF00u, 0x1FFF00u, 0x1FFF00u,
    0xFFE00u, 0xFFE00u, 0xFFE00u, 0xFFE00u, 0x7FC00u, 0x7FC00u, 0x7FC00u, 0x7FC00u, 0x7FC00u, 0x3F800u, 0x0u, 0x0u,
    0x0u, 0x0u, 0x7F800FEu, 0x7F801FEu, 0x7F801FEu, 0x3FC01FEu, 0x3FC03FCu, 0x1FC03FCu, 0x1FC03F8u, 0x1FE03F8u, 0xFE07F8u, 0xFE07F0u,
    0xFF07F0u, 0x7F07F0u, 0x7F0FE0u, 0x7F0FE0u, 0x3F8FE0u, 0x3F9FC0u, 0x3F9FC0u, 0x1F9FC0u, 0x1FDF80u, 0x1FFF80u, 0xFFF80u, 0xFFF00u,
    0x7FF00u, 0x7FE00u, 0x7FE00u, 0x3FE00u, 0x3FC00u, 0x3FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u,
    0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x1FC00u, 0x0u, 0x0u};
static const float kAdvance[15] = {32.762f, 30.943f, 31.378f, 27.394f, 26.651f, 32.173f, 33.595f, 16.260f, 26.779f, 33.531f, 33.082f, 30.546f, 30.008f, 31.776f, 30.008f};
static const float kTrack = 0.06 * 44.0;   // Laufweite, steckt in kAdvance
static const int kText[48] = {13,10,11,6,3,11,-1,-1, 9,0,2,6,6,3,11,-1, 1,3,4,10,11,3,-1,-1,
                              0,4,12,3,11,-1,-1,-1, 10,11,7,5,7,9,0,8, 13,3,14,11,0,-1,-1,-1};
int textLength(int text) { int n = 0; [unroll] for (int i = 0; i < 8; ++i) if (kText[text * 8 + i] >= 0) n = i + 1; return n; }
float textWidth(int text) {
    float w = 0.0;
    [unroll] for (int i = 0; i < 8; ++i) { const int g = kText[text * 8 + i]; if (g >= 0) w += kAdvance[g]; }
    return w - kTrack;
}
// Ein Punkt der Vorlage (Vorlagen-Einheiten, x ab Textanfang, y ab oberster Zeile): 1 = Schrift.
float fontAt(int text, float2 q) {
    if (q.x < 0.0 || q.y < 0.0 || q.y >= float(kFontRows)) return 0.0;
    const int row = int(q.y), len = textLength(text);
    float pen = 0.0;
    [loop] for (int i = 0; i < 8; ++i) {
        if (i >= len) break;
        const int glyph = kText[text * 8 + i];
        if (q.x < pen + kAdvance[glyph] || i == len - 1) {
            const int col = int(q.x - pen);
            return (col >= 0 && col < 32 && ((kFont[glyph * kFontRows + row] >> uint(col)) & 1u) != 0u) ? 1.0 : 0.0;
        }
        pen += kAdvance[glyph];
    }
    return 0.0;
}
// Anteil der Schrift in einem Bildpunkt (2 x 2 Abtastungen); p in Pixeln ab Textanfang.
float fontCoverage(int text, float2 p, float inv) {
    float n = 0.0;
    [unroll] for (int sy = 0; sy < 2; ++sy)
        [unroll] for (int sx = 0; sx < 2; ++sx)
            n += fontAt(text, (p + float2(0.25 + 0.5 * sx, 0.25 + 0.5 * sy)) * inv);
    return n * 0.25;
}
float3 withLabels(float3 color, uint2 o) {
    const uint labelBits = uint(max(cmpB.w, 0.0) + 0.5);
    if (cmpA.x < 1.5 || (labelBits & 3u) == 0u) return color;
    const int style = int(labelBits & 3u);
    const float imgW = float(width), imgH = float(height);
    // Linie (Punkt cmpB.xy, Richtung cmpA.yz im ganzen Quellbild) in Anteile der Ausgabe umrechnen.
    float2 origin, region; outputRegion(origin, region);
    const float2 src = float2(sourceWidth ? sourceWidth : width, sourceHeight ? sourceHeight : height);
    // Veyra City: Ecken im Hochformat-Streifen ("Nur im Hochformat-Bereich"), in Ausgabe-Pixeln. Ist die
    // Aufnahme selbst hochkant, ist der Streifen die ganze Ausgabe.
    float cornerL = 0.0, cornerR = imgW;
    const uint spanA = (labelBits >> 12u) & 1023u, spanB = (labelBits >> 2u) & 1023u;
    if (spanB > spanA) {
        cornerL = clamp((float(spanA) / 1023.0 * src.x - origin.x) / region.x * imgW, 0.0, imgW);
        cornerR = clamp((float(spanB) / 1023.0 * src.x - origin.x) / region.x * imgW, 0.0, imgW);
        if (cornerR <= cornerL) { cornerL = 0.0; cornerR = imgW; }
        if (float(o.x) < cornerL || float(o.x) >= cornerR) return color;
    }
    const float2 lineP = (cmpB.xy * src - origin) / region;
    float2 lineN = float2(cmpA.y, cmpA.z) * region / src;
    lineN /= max(length(lineN), 1e-6);
    const float cs = lineN.x, sn = lineN.y;
    const float cap = max(10.0, round(imgH * 0.026));
    const float sc = cap / float(kFontCap);
    const float padX = round(cap * 0.4), padY = round(cap * 0.25);
    const float m = round(cap * 0.6), h = ceil(float(kFontRows) * sc) + 2.0 * padY;
    const float w0 = ceil(textWidth((style - 1) * 2) * sc) + 2.0 * padX;
    const float w1 = ceil(textWidth((style - 1) * 2 + 1) * sc) + 2.0 * padX;
    float bl, bt, al, at;
    if (abs(cs) >= abs(sn)) {
        bt = imgH - m - h; at = bt;
        const float v = (bt + h * 0.5) / imgH;
        const float xl = (lineP.x - (v - lineP.y) * sn / cs) * imgW;
        if (cs > 0.0) { bl = min(cornerL + m, xl - m - w0); al = xl + m; } else { bl = max(cornerR - m - w0, xl + m); al = xl - m - w1; }
    } else {
        bl = cornerL + m; al = cornerL + m;
        const float u = (al + w1 * 0.5) / imgW;
        const float yl = (lineP.y - (u - lineP.x) * cs / sn) * imgH;
        if (sn > 0.0) { bt = min(m, yl - m - h); at = yl + m; } else { bt = max(imgH - m - h, yl + m); at = yl - m - h; }
    }
    const float ink = reserved.x == 0 ? 0.95 : 0.58, back = 0.07;
    const float2 p = float2(o);
    [unroll] for (int k = 0; k < 2; ++k) {
        const float left = round(k == 0 ? bl : al), top = round(k == 0 ? bt : at), wk = round(k == 0 ? w0 : w1);
        if (p.x < left || p.y < top || p.x >= left + wk || p.y >= top + round(h)) continue;
        const int text = (style - 1) * 2 + k;
        const float inv = 1.0 / sc;
        const float2 local = p - float2(left + padX, top + padY);
        const float over = fontCoverage(text, local, inv);
        return lerp(float3(back, back, back), float3(ink, ink, ink), over);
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
    // Veyra City: beim Hochformat nur der 9:16-Streifen (outputRegion), sonst das ganze Bild.
    float2 origin, region; outputRegion(origin, region);
    const float2 scale = region / float2(width, height);
    const float2 centre = origin + (float2(o) + 0.5) * scale;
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
