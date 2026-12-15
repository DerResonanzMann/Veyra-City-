// Only the frame-stat panel's scissor is shaded. Each packed glyph uses 16 bits:
// 15 for the cells of its 3x5 bitmap, bit 15 marks a label (drawn dimmer, in the
// accent colour). 0xFFFF is a separator: a thin line between the groups.
// Veyra City [154]: one row "SUB 93.0 | OUT 90.0 | 1% LOW 85.2" on a rounded dark
// panel with a thin accent border, instead of three white lines on black.
cbuffer FrameStats : register(b0) {
    uint2 origin;
    uint packedScale;   // bits 0-7: cell size in pixels, bit 8: linear (scRGB) output, bits 16-31: panel width
    float ink;
    uint4 glyphs[5];
};

// Veyra City [155]: the packed words are picked with fixed indices. Dynamically indexing the root
// constants (glyphs[i][j]) read wrong values for the first glyph of every uint4 on some drivers
// ("90.05", "L4W" on screen).
uint glyphWord(uint i) {
    const uint4 v = i < 4 ? glyphs[0] : (i < 8 ? glyphs[1] : (i < 12 ? glyphs[2] : (i < 16 ? glyphs[3] : glyphs[4])));
    const uint k = i & 3u;
    return k == 0 ? v.x : (k == 1 ? v.y : (k == 2 ? v.z : v.w));
}

float4 vsMain(uint vertex : SV_VertexID) : SV_Position {
    const float2 corners[3] = {float2(-1, -1), float2(-1, 3), float2(3, -1)};
    return float4(corners[vertex], 0, 1);
}

float4 psMain(float4 position : SV_Position) : SV_Target {
    const uint scale = max(packedScale & 0xFFu, 1u);
    const bool linearOut = ((packedScale >> 8) & 1u) != 0;
    const float2 size = float2(float(packedScale >> 16), 11.0 * scale);
    const float2 p = position.xy - float2(origin);
    // Rounded panel: outside the corners the picture stays untouched.
    const float r = 3.0 * scale;
    const float2 q = abs(p - size * 0.5) - (size * 0.5 - r);
    const float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    if (d > 0.0) discard;

    const float3 panel = float3(0.035, 0.045, 0.06);
    const float3 border = float3(0.22, 0.62, 0.66);
    const float3 label = float3(0.40, 0.80, 0.82);
    const float3 value = float3(0.97, 0.97, 0.97);
    const float3 separator = float3(0.28, 0.34, 0.40);
    float3 colour = d > -1.25 ? border : panel;

    const uint2 cell = uint2(p) / scale;
    if (d <= -1.25 && cell.x >= 3) {
        const uint textX = cell.x - 3;
        const uint index = textX / 4;
        const uint column = textX % 4;
        if (index < 40) {
            const uint word = glyphWord(index / 2);
            const uint g = (word >> ((index % 2) * 16)) & 0xFFFFu;
            if (g == 0xFFFFu) {
                // Separator: a line through the middle of its slot, taller than the text.
                const float mid = (3.0 + index * 4.0 + 1.5) * scale;
                if (abs(p.x - mid) <= max(0.5, 0.35 * scale) && cell.y >= 2 && cell.y < 9) colour = separator;
            } else if (cell.y >= 3 && cell.y < 8 && column < 3) {
                const uint row = cell.y - 3;
                if (((g >> (row * 3 + 2 - column)) & 1u) != 0) colour = (g & 0x8000u) != 0 ? label : value;
            }
        }
    }
    // The ink level already encodes white for this output (sRGB, PQ or scRGB); scRGB is linear.
    const float3 encoded = linearOut ? pow(colour, 2.2) : colour;
    return float4(encoded * ink, 1);
}
