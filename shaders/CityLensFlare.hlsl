// Veyra City - Linse & Lichter, Schritt 4: alle Lichteffekte in Viertel-Auflösung, als Licht in
// Szenen-Einheiten, das danach auf das Bild addiert wird.
//   Linsenreflexe   farbige, unterschiedlich große Abbilder heller Lichter auf der Achse durch die Bildmitte
//   Halo-Flare      Reflexe in gleichen Abständen plus Regenbogen-Ring, mit Farbsaum (R/G/B-Versatz)
//   Lichtsterne     Strahlen um Punktlichter (Laternen, Scheinwerfer), zum Ende hin leicht farbig
//   Experimentell   anamorphe Streifen, Halation, Lichtstrahlen
cbuffer Params : register(b0) {
    uint qWidth; uint qHeight; float aspect; float frame;
    float ghostAmount; float ghostThreshold; float haloAmount; float haloThreshold;
    float haloCount; float haloDispersal; float haloSize; float caR;
    float caG; float caB; float starAmount; float starRays;
    float starLength; float starRotation; float starChroma; float streakAmount;
    float halationAmount; float raysAmount; float raysThreshold; float raysLength;   // Lichtstrahlen: Schwelle 0..1, Länge 0,1..1
};
Texture2D<float4> quarter : register(t0);
Texture2D<float4> points : register(t1);
Texture2D<float4> stat : register(t2);
Texture2D<float4> streak : register(t3);   // fertig verwischte anamorphe Streifen (CityLensStreak)
Texture2D<float4> glow : register(t4);     // weich verwischte Punktlichter: Quelle der Linsenreflexe und des Halo-Flares
Texture2D<float4> stars : register(t5);    // alle Strahlen der Lichtsterne, entlang jeder Richtung verwischt
Texture2D<float4> ghostSrc : register(t6); // Lampen nur leicht verwischt: Quelle der Linsenreflexe
RWTexture2D<float4> light : register(u0);
SamplerState pointClamp : register(s0);
SamplerState linearClamp : register(s1);

float luma(float3 c) { return dot(max(c, 0.0), float3(0.2126, 0.7152, 0.0722)); }

// 0 außerhalb des Bilds, weicher Rand nach innen.
float inside(float2 uv) {
    const float2 e = min(uv, 1.0 - uv);
    return saturate(min(e.x, e.y) * 24.0);
}

// Das Licht über der Schwelle, mit seiner Farbe (hellster Kanal = 1) mal dem Überschuss.
float3 bright(float2 uv, float threshold) {
    const float3 c = quarter.SampleLevel(linearClamp, uv, 0).rgb;
    // Veyra City: Strahlen-Schwelle bis 2 (1,8 x Weiß); der Teiler wächst oben mit (sonst zu grell).
    const float t = 0.2 + 0.8 * threshold;
    const float excess = max(luma(c) - t, 0.0) / max(1.0 - t, 0.2 * t);
    const float m = max(c.r, max(c.g, c.b));
    return c / max(m, 1e-4) * excess * inside(uv);
}

// Weiches Licht der hellen Punktlichter (nur echte Lampen, keine hellen Flächen), außerhalb des Bilds 0.
float3 glowAt(float2 uv) {
    return glow.SampleLevel(linearClamp, uv, 0).rgb * inside(uv);
}

// Leicht verwischte Lampen für die Linsenreflexe, außerhalb des Bilds 0.
float3 ghostAt(float2 uv) {
    return ghostSrc.SampleLevel(linearClamp, uv, 0).rgb * inside(uv);
}

// Farbkreis 0..1: rot - gelb - grün - cyan - blau - violett.
float3 hue(float h) {
    h = frac(h);
    return saturate(float3(abs(h * 6.0 - 3.0) - 1.0, 2.0 - abs(h * 6.0 - 2.0), 2.0 - abs(h * 6.0 - 4.0)));
}

float hash(float2 p) {
    p = frac(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return frac(p.x * p.y);
}

[numthreads(8,8,1)]
void main(uint3 id : SV_DispatchThreadID) {
    if (id.x >= qWidth || id.y >= qHeight) return;
    const float2 uv = (float2(id.xy) + 0.5) / float2(qWidth, qHeight);
    const float2 px = 1.0 / float2(qWidth, qHeight);
    const float2 squash = float2(aspect, 1.0);   // runde Formen trotz Breitbild
    float3 result = 0.0;
    float3 lensLight = 0.0;

    // --- Linsenreflexe (Stil Fx1, wie ReShade) -----------------------------------------
    if (ghostAmount > 0.0) {
        // Wie bei einer echten Linse (und in ReShade) liegen die Reflexe einer Lampe auf der Linie von der
        // Lampe durch die Bildmitte. Reflex k einer Lampe bei L liegt bei 0.5 + (L - 0.5) / s:
        //   s > 1   zwischen Lampe und Mitte (die Kette beginnt an der Lampe und läuft zur Mitte)
        //   s < 0   gegenüber, hinter der Mitte - kleiner und schwächer
        // Alle Reflexe sind kleiner als die Lampe (|s| > 1). Quelle sind nur leicht verwischte Lampen
        // (ghostSrc), daher kleine, klare Flecken statt großer verwaschener Flächen.
        // Sechs Reflexe, wenige und dezent wie in ReShade: drei zwischen Lampe und Mitte, drei gegenüber.
        static const float s[6] = {1.45, 2.1, 3.3, -1.6, -2.5, -4.2};
        static const float3 tint[6] = {float3(1.0, 0.5, 0.25), float3(0.4, 1.0, 0.5), float3(0.35, 0.55, 1.0),
            float3(0.85, 0.4, 1.0), float3(1.0, 0.85, 0.35), float3(0.3, 0.9, 1.0)};
        float3 g = 0.0;
        [unroll] for (int k = 0; k < 6; ++k) {
            const float2 d = (uv - 0.5) * s[k];
            const float2 src = 0.5 + d;
            // Farbsaum: Rot und Blau nur ein wenig versetzt - ein feiner Regenbogenrand, kein Dreifachbild.
            const float ca = 0.008 + 0.004 * float(k);
            const float3 c = float3(ghostAt(0.5 + d * (1.0 + ca)).r, ghostAt(src).g, ghostAt(0.5 + d * (1.0 - ca)).b);
            // Lichter nahe der Bildmitte spiegeln am stärksten, zum Rand hin schwächer.
            const float window = pow(saturate(1.0 - length((src - 0.5) * squash) / (0.5 * length(squash))), 1.5);
            const float side = s[k] > 0.0 ? 1.0 : 0.6;   // gegenüber etwas schwächer
            g += c * lerp(tint[k], 1.0, 0.3) * window * side * (0.9 / abs(s[k]));
        }
        const float fade = 1.0 - smoothstep(0.45, 0.95, length((uv - 0.5) * squash) / (0.5 * aspect));
        // Weich begrenzt: hohe Werte machen die Reflexe kräftiger, aber nie zu einer Fläche über dem Bild.
        const float3 gl = g * ghostAmount * 0.8 * fade;
        lensLight += gl / (1.0 + 0.6 * max(gl.r, max(gl.g, gl.b)));
    }

    // --- Halo-Flare (Stil Fx2) ---------------------------------------------------------
    if (haloAmount > 0.0) {
        const float2 flipped = 1.0 - uv;
        const float2 toCentre = 0.5 - flipped;
        const float2 ghostVec = toCentre * haloDispersal;
        float2 dir = toCentre * squash;
        dir = length(dir) > 1e-5 ? normalize(dir) : float2(1.0, 0.0);
        dir.x /= aspect;
        float3 acc = 0.0;
        const int count = int(haloCount);
        [loop] for (int i = 0; i < count; ++i) {
            const float2 off = flipped + ghostVec * float(i);
            const float w = pow(saturate(1.0 - length((0.5 - off) * squash) / (0.5 * length(squash))), 8.0);
            acc += float3(glowAt(off + dir * caR).r, glowAt(off + dir * caG).g, glowAt(off + dir * caB).b) * w;
        }
        // Veyra City [136]: der Ring sitzt nicht mehr fest um die Bildmitte, sondern um jede helle Lampe (wie in
        // ReShade): hier wird das Licht aller Lampen im Abstand R gesammelt - jede Lampe bekommt so ihren eigenen
        // Regenbogen-Ring, der mit ihr wandert. Rot, Grün und Blau mit leicht verschiedenem Radius (Farbsaum),
        // dazu ein weicher Regenbogen-Verlauf entlang des Rings. Je Bildpunkt eine eigene Drehung (kein Muster).
        const float R = 0.04 + 0.22 * haloSize;   // Bildhöhen (Ring-Größe 0,33 -> gut 11 %)
        const float jitter = hash(float2(id.xy)) * 6.2831853 / 40.0;
        // [137]: je Farbe zählt der hellste Treffer auf dem Ring statt der Summe - viele kleine Glanzlichter
        // (Wasser, Blätter) addieren sich so nicht mehr zu einem großen Schleier; eine Lampe bleibt gleich hell.
        float3 ring = 0.0;
        [loop] for (int k = 0; k < 40; ++k) {
            const float a = jitter + 6.2831853 * float(k) / 40.0;
            const float2 o = float2(cos(a) / aspect, sin(a)) * R;
            const float3 band = lerp(1.0, hue(float(k) / 40.0 + 0.05) * 1.3, 0.35);
            ring = max(ring, float3(glowAt(uv + o * (1.0 + 5.0 * caR)).r, glowAt(uv + o * (1.0 + 5.0 * caG)).g,
                                    glowAt(uv + o * (1.0 + 5.0 * caB)).b) * band);
        }
        lensLight += (acc * 0.6 + ring * 1.0) * haloAmount * 1.2;
    }

    // --- Lichtsterne -------------------------------------------------------------------
    float3 starLight = 0.0;
    if (starAmount > 0.0) {
        // Die Strahlen sind schon fertig (CityLensStreak entlang jeder Richtung), dazu ein heller Kern.
        // Veyra City [136]: halb so stark wie vorher (die Punktlichter sind jetzt begrenzt hell); 1 = Standard.
        starLight = (stars.SampleLevel(linearClamp, uv, 0).rgb * 8.0 + points.SampleLevel(linearClamp, uv, 0).rgb * 0.25) * starAmount;
    }
    result += lensLight + starLight;

    // --- Experimentell -----------------------------------------------------------------
    if (streakAmount > 0.0) {
        // Anamorphe Streifen: in CityLensStreak waagerecht verwischt, hier nur leicht blau eingefärbt.
        result += streak.SampleLevel(linearClamp, uv, 0).rgb * float3(0.45, 0.65, 1.0) * streakAmount * 0.08;   // 1 = früherer Wert 0,01
    }
    if (halationAmount > 0.0) {
        // Halation: rötlicher Schimmer um helle Kanten wie bei Film.
        float3 h = 0.0;
        [unroll] for (int k = 0; k < 8; ++k) {
            const float a = 0.785398 * k + 0.39;
            h += bright(uv + float2(cos(a), sin(a)) * px * 3.0, 0.45);
        }
        result += h / 8.0 * float3(1.0, 0.32, 0.12) * halationAmount * 0.35;
    }
    if (raysAmount > 0.0) {
        // Lichtstrahlen: Licht entlang des Wegs zum hellsten Bereich (Sonne, helle Lampen). Viele kleine
        // Schritte mit einer festen Zufallsverschiebung pro Pixel - so entstehen keine Stufen und Kopien.
        // Die Strahlen reichen etwas mehr als die halbe Strecke zum Licht, nicht über das ganze Bild.
        const float4 st = stat.Load(int3(0, 0, 0));
        const float2 source = clamp(st.yz, 0.0, 1.0);
        const float jitter = frac(52.9829189 * frac(dot(float2(id.xy), float2(0.06711056, 0.00583715))));
        const float2 delta = (source - uv) * clamp(raysLength, 0.1, 1.0) / 40.0;
        float3 g = 0.0;
        float decay = 1.0;
        [loop] for (int j = 0; j < 40; ++j) {
            g += bright(uv + delta * (float(j) + jitter), raysThreshold) * decay;
            decay *= 0.95;
        }
        result += g * raysAmount * 0.00625 * saturate(st.w * 25.0);   // 1 = früherer Wert 0,25
    }
    light[id.xy] = float4(clamp(result, 0.0, 64.0), 1.0);
}
