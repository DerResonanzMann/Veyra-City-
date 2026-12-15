.pragma library
// Veyra City: die Vice-City-Looks - fertige Werte für Veyras Farb-Engine. Wird vom GTA-VI-Tab
// (Looks-Karte) und von den Farb-Presets der Farbe-Karte gemeinsam benutzt.
// sharpen / bloom: 0 = aus, 1 = Standard; bloomThreshold 0..1 (niedriger = mehr leuchtet).
// Veyra City [145]: alle Looks haben dieselben Details und dieselbe Schärfe wie "Fake-NR-Look Stark"
// (Textur 65, Klarheit 45, Dunst 25, Schärfe 1,35) - ein Look ändert nur Farbe, Licht und Effekte.

var looks = [
    { id: "sunset", name: "Vice City Sunset", note: "Warm, pink-orange Lichter, weiche Kurve",
      from: "#F7B79B", to: "#E2559C",
      values: { highlights: -15, shadows: 12, contrast: 8, temperature: 18, tint: 6, vibrance: 22, saturation: 4,
                paramLights: 8, paramDarks: -6,
                texture: 65, clarity: 45, dehaze: 25, lutStrength: 35,
                sharpen: 1.35, bloom: 1.2, bloomThreshold: 0.55, sharpenNoise: 25,
                // Linse & Lichter: warmer Schimmer und Lichtstrahlen der tiefen Sonne. Veyra City [133]: ohne
                // Lichtsterne (funkelten auf jeder hellen Fläche), weniger Korn und Halation.
                lensGhosts: 0.15, flareHalo: 0, starburst: 0, anamorphic: 0, halation: 0.3,
                chromaShift: 0, vignette: 0.4, grain: 0.06, godRays: 0.4, godRaysThreshold: 0.8, autoExposure: 0,
                grading: [[320, 18, 0], [30, 10, 0], [35, 25, 0], [0, 0, 0]] } },
    { id: "neon", name: "Neon Night", note: "Kräftige Neonfarben, tiefe Schatten",
      from: "#A47FD8", to: "#4FB3C8",
      values: { contrast: 18, blacks: -15, highlights: -8, temperature: -10, tint: 10, vibrance: 35, saturation: 8,
                texture: 65, clarity: 45, dehaze: 25, lutStrength: 40,
                sharpen: 1.35, bloom: 1.8, bloomThreshold: 0.45, sharpenNoise: 25,
                // Linse & Lichter: blaue Kino-Streifen und feine Sterne nur an echten Neonlichtern, leichter Farbsaum.
                // Veyra City [133]: viel zurückhaltender - hohe Schwellen, weniger Streifen, Korn und Farbsaum.
                // [134]: Bloom wieder wie vorher, Halo-Flare aus.
                // [151]: Lichtsterne wirken unter 1 quadratisch - 0,45 sieht aus wie vorher 0,2.
                lensGhosts: 0, flareHalo: 0, starburst: 0.45, starThreshold: 0.85, anamorphic: 0.4, anamorphicThreshold: 1,
                halation: 0.2, chromaShift: 0.2, vignette: 0.5, grain: 0.06, godRays: 0, autoExposure: 0,
                "mixerSaturation.4": 25, "mixerSaturation.6": 15, "mixerSaturation.7": 25,
                grading: [[255, 28, 0], [280, 8, 0], [320, 22, 0], [0, 0, 0]] } },
    { id: "cinematic", name: "Cinematic", note: "Teal & Orange, leicht entsättigt",
      from: "#4FB3C8", to: "#F39A52",
      values: { contrast: 10, whites: -10, blacks: 6, saturation: -12, vibrance: 6, paramShadows: 10, paramHighlights: -8,
                texture: 65, clarity: 45, dehaze: 25, lutStrength: 50,
                sharpen: 1.35, bloom: 0.8, bloomThreshold: 0.65,
                // Linse & Lichter: Filmkamera - Streifen, Halo, Korn und dunkle Ränder.
                lensGhosts: 0.4, flareHalo: 0.4, starburst: 0, anamorphic: 0.6, halation: 0.3,
                chromaShift: 0.3, vignette: 0.8, grain: 0.4, godRays: 0.3, autoExposure: 0,
                grading: [[190, 25, 0], [0, 0, 0], [35, 22, 0], [0, 0, 0]] } },
    // Veyra City [143]: wie die offiziellen GTA-VI-Artworks - Pastellfarben, lila-rosa Schatten, pfirsich-warme
    // Lichter, türkiser Himmel, angehobene Tiefen (kein echtes Schwarz), glatte "gemalte" Flächen (Textur
    // runter) bei klaren Konturen (Klarheit und Schärfe), weicher Schimmer. Ohne LUT, Korn und Linseneffekte.
    // [145]: Details und Schärfe wie bei allen Looks (Textur 65, Klarheit 45, Dunst 25, Schärfe 1,35).
    { id: "artwork", name: "GTA Artwork", note: "Comic-Stil der GTA-VI-Bilder: Pastell und lila Schatten",
      from: "#9F7BFF", to: "#FFB38A",
      values: { contrast: -8, highlights: -25, shadows: 40, whites: 10, blacks: 25, saturation: 10, vibrance: 35,
                temperature: 4, tint: 8, texture: 65, clarity: 45, dehaze: 25, lut: "", lutStrength: 0,
                sharpen: 1.35, bloom: 1.2, bloomThreshold: 0.6, sharpenNoise: 40,
                lensGhosts: 0, flareHalo: 0, starburst: 0, anamorphic: 0, halation: 0.15,
                chromaShift: 0, vignette: 0, grain: 0, godRays: 0, autoExposure: 0,
                "mixerHue.3": 15, "mixerSaturation.3": -25, "mixerSaturation.4": 20, "mixerSaturation.5": 15,
                "mixerSaturation.6": 25, "mixerSaturation.7": 20,
                grading: [[275, 35, 5], [320, 12, 0], [30, 25, 0], [0, 0, 0]] } },
    // Veyra City [147]: wie GTA Artwork, dazu die Comic-Effekte - gezeichnete Konturen (dunkel getönt statt
    // schwarz), gemalte Flächen und weiche Farbstufen. Bloom etwas schwächer, damit die Flächen klar bleiben.
    // Veyra City [147/149]: wie GTA Artwork, dazu die Comic-Effekte - gezeichnete Konturen (dunkel getönt statt
    // schwarz), gemalte Flächen und weiche Farbstufen. [149]: heller und bunter wie die GTA-VI-Artworks (offene
    // Schatten, Pastell, Türkis/Pink statt dunklem Lila), sauberere Linien und Flächen.
    { id: "artworkComic", name: "GTA Artwork Comic", note: "Wie GTA Artwork, dazu Konturen, gemalte Flächen und Farbstufen",
      from: "#7B5CFF", to: "#FF9F7A",
      values: { exposure: 0.15, contrast: -10, highlights: -20, shadows: 55, whites: 5, blacks: 35, saturation: 15, vibrance: 45,
                temperature: 2, tint: 6, texture: 65, clarity: 45, dehaze: 25, lut: "", lutStrength: 0,
                sharpen: 1.35, bloom: 0.8, bloomThreshold: 0.65, sharpenNoise: 40,
                lensGhosts: 0, flareHalo: 0, starburst: 0, anamorphic: 0, halation: 0.1,
                chromaShift: 0, vignette: 0, grain: 0, godRays: 0, autoExposure: 0,
                ink: 1, inkWidth: 1.2, inkEdge: 0.03, inkTint: 0.35, paint: 1, paintSize: 1.5,
                poster: 0.4, posterLevels: 6, posterSoft: 0.8, comicOn: 1, inkOn: 1, paintOn: 1, posterOn: 1,
                "mixerHue.3": 15, "mixerSaturation.3": -15, "mixerSaturation.4": 25, "mixerSaturation.5": 25,
                "mixerSaturation.6": 25, "mixerSaturation.7": 25,
                grading: [[270, 25, 8], [320, 8, 0], [30, 20, 0], [0, 0, 0]] } },
    { id: "real", name: "Realistisch", note: "Fast neutral, mehr Details",
      from: "#9FB3A8", to: "#D9D2C5",
      values: { highlights: -10, shadows: 6, vibrance: 8, texture: 65, clarity: 45, dehaze: 25, lutStrength: 25,
                sharpen: 1.35, bloom: 0.3, bloomThreshold: 0.75,
                // Linse & Lichter: wie ein echtes Auge/Objektiv - Belichtung passt sich an, kaum sichtbare Effekte.
                lensGhosts: 0.15, flareHalo: 0, starburst: 0, anamorphic: 0, halation: 0,
                chromaShift: 0.15, vignette: 0.3, grain: 0.1, godRays: 0, autoExposure: 0.5 } },
    { id: "nr", name: "Fake-NR-Look", pinned: true, note: "Wie AMD NR: viel Struktur, etwas kühler",
      from: "#8FA3A8", to: "#C9CDC8",
      values: { contrast: 6, highlights: -12, shadows: 8, blacks: -4, saturation: 0, vibrance: 0, temperature: -4,
                texture: 65, clarity: 45, dehaze: 25, lutStrength: 60,
                sharpen: 1.35, bloom: 0, bloomThreshold: 0.6,
                lensGhosts: 0, flareHalo: 0, starburst: 0, anamorphic: 0.01, halation: 0,
                chromaShift: 0, vignette: 0, grain: 0, godRays: 0.45, godRaysSmoothing: 0.33, autoExposure: 0.1 } },
    // Werte des eigenen Looks "Fake NR Look Strong Custom" (Veyra City [140], Schärfe 1,35 seit [145]), mit der
    // mitgelieferten LUT "Natural HDR 2" (Eingang sRGB). Halo-Flare aus, aber mit seinen Einstellungen.
    { id: "nrStrong", name: "Fake-NR-Look Stark", pinned: true, note: "Wie AMD NR, kräftiger: knackige Details",
      from: "#6E8287", to: "#B9BDB6",
      values: { contrast: 0, highlights: -12, shadows: 15, blacks: 5, saturation: 0, vibrance: -5, temperature: 0,
                texture: 65, clarity: 45, dehaze: 25, lut: "Natural HDR 2.cube", lutInputSpace: 1, lutStrength: 35,
                sharpen: 1.35, bloom: 1.25, bloomThreshold: 0.8, sharpenNoise: 25,
                lensGhosts: 0, flareHalo: 0, flareThreshold: 0.25, flareDispersal: 0.27, flareSize: 0.65,
                starburst: 0.01, starLength: 0.2, anamorphic: 0.2, anamorphicThreshold: 0.08, halation: 0,
                chromaShift: 0, vignette: 0, grain: 0, godRays: 0.15, godRaysSmoothing: 0.33, autoExposure: 0.05 } }
];

// Wachsen nur bis Stärke 1 mit: Details, LUT-Stärke, Licht & Schärfe und Linse & Lichter.
var fixedKeys = ["texture", "clarity", "dehaze", "sharpen", "bloom", "bloomThreshold",
                 // Veyra City: Linse & Lichter bleiben bei jeder Look-Stärke gleich.
                 "lensGhosts", "flareHalo", "starburst", "anamorphic", "halation",
                 "chromaShift", "vignette", "grain", "godRays", "autoExposure",
                 "ink", "paint", "poster"];   // Veyra City [147]: Comic

// Effekt -> Bit im Farb-Bypass (Haken). Steht ein Effekt im Look auf 0, wird sein Haken beim Anwenden entfernt.
var fxBits = { texture: 8, clarity: 9, dehaze: 10, sharpen: 11, bloom: 12, lensGhosts: 16, flareHalo: 17, starburst: 18,
               anamorphic: 20, halation: 21, chromaShift: 22, vignette: 23, grain: 24, godRays: 25, autoExposure: 27 };

// Beim Ausschalten eines Looks gehen auch seine Linsen-Effekte aus.
var lensOff = { effectScale: 1, lensGhosts: 0, flareHalo: 0, starburst: 0, anamorphic: 0, halation: 0,
                chromaShift: 0, vignette: 0, grain: 0, godRays: 0, autoExposure: 0, ink: 0, paint: 0, poster: 0 };

// Veyra City [147]: Looks ohne Comic-Werte schalten die Comic-Effekte aus (sonst blieben sie vom vorigen Look stehen).
// [149]: ebenso die Belichtung (nur GTA Artwork Comic hebt sie an).
var comicOff = { ink: 0, paint: 0, poster: 0, exposure: 0 };

function find(id) {
    for (var i = 0; i < looks.length; ++i) if (looks[i].id === id) return looks[i];
    return null;
}

// Werte mit der Stärke k skalieren (1 = Standard, bis 10). Der Farbton der Räder bleibt,
// nur Sättigung und Helligkeit der Räder werden skaliert. Die Engine hält alles im gültigen Bereich.
// Standard-Looks oben, angeheftete (Fake-NR-Look, Fake-NR-Look Stark) stehen fest oben in "Eigene Looks".
var standard = looks.filter(function (l) { return !l.pinned; });
var pinned = looks.filter(function (l) { return !!l.pinned; });

// Regler-Positionen, keine Stärken - werden nie skaliert.
var unscaled = ["bloomThreshold", "godRaysSmoothing", "godRaysThreshold", "godRaysLength",
                "anamorphicThreshold", "sharpenNoise", "starThreshold",
                "lut", "lutInputSpace",
                "inkWidth", "inkEdge", "inkTint", "paintSize", "posterLevels", "posterSoft",   // [147] Comic
                "comicOn", "inkOn", "paintOn", "posterOn"];   // Veyra City [133]: Schwellen, Rauschschutz und die LUT des Looks   // Veyra City: Schwelle der Streifen, Rauschschutz

function scaled(values, k) {
    var out = {};
    // Farbstimmung wird mit k skaliert. Details, Schärfe, Bloom und Linse & Lichter bleiben die Grundwerte
    // und werden in der Engine mit effectScale = k multipliziert (2 x Schärfe 0,80 = 1,60 im Bild).
    for (var key in values) {
        // Effekte bleiben Grundwerte (die Regler zeigen sie so); die Stärke wirkt über effectScale.
        if (unscaled.indexOf(key) >= 0 || fixedKeys.indexOf(key) >= 0) out[key] = values[key];
        else if (key === "grading") out.grading = values.grading.map(function (w) { return [w[0], w[1] * k, w[2] * k]; });
        else out[key] = Math.round(values[key] * k * 100) / 100;
    }
    out.effectScale = Math.max(0, k);
    return out;
}

// Vorschau-Verlauf für einen gespeicherten (eigenen) Look aus seinen echten Werten:
// links die Schatten, rechts die Lichter (Farbräder), dazu Temperatur, Tönung und Sättigung.
// Hat der Look die Werte eines Standard-Looks, bekommt er genau dessen Verlauf.
function previewColors(v) {
    var wheels = v.grading || [];
    var near = function (a, b) { return Math.abs((a || 0) - (b || 0)) < 0.6; };
    for (var i = 0; i < looks.length; ++i) {
        var lv = looks[i].values, g = lv.grading || [[0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0]], same = true;
        if (!near(v.temperature, lv.temperature) || !near(v.tint, lv.tint) || !near(v.vibrance, lv.vibrance) || !near(v.saturation, lv.saturation)) same = false;
        for (var z = 0; same && z < 4; ++z) {
            var w = wheels[z] || [0, 0, 0];
            if (!near(w[1], g[z][1]) || (g[z][1] > 0 && !near(w[0], g[z][0]))) same = false;
        }
        if (same) return [looks[i].from, looks[i].to];
    }
    var hue = function (h) {           // Farbton (Grad) als kräftige Farbe
        var k = function (n) { var t = (n + h / 30) % 12; return 0.6 - 0.45 * Math.max(-1, Math.min(t - 3, 9 - t, 1)); };
        return [k(0), k(8), k(4)];
    };
    var mix = function (a, b, t) { t = Math.max(0, Math.min(1, t)); return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]; };
    var shade = function (base, wheel) {
        var c = base;
        if (wheel && wheel[1] > 0) c = mix(c, hue(wheel[0]), wheel[1] / 100 * 1.6);
        var glob = wheels[3];
        if (glob && glob[1] > 0) c = mix(c, hue(glob[0]), glob[1] / 100 * 1.2);
        var t = v.temperature || 0, n = v.tint || 0;
        if (t !== 0) c = mix(c, t > 0 ? [0.95, 0.6, 0.32] : [0.31, 0.7, 0.78], Math.abs(t) / 100 * 1.2);
        if (n !== 0) c = mix(c, n > 0 ? [0.89, 0.33, 0.61] : [0.44, 0.81, 0.48], Math.abs(n) / 100 * 1.2);
        var boost = ((v.vibrance || 0) + (v.saturation || 0)) / 200;
        var grey = (c[0] + c[1] + c[2]) / 3;
        c = [grey + (c[0] - grey) * (1 + boost), grey + (c[1] - grey) * (1 + boost), grey + (c[2] - grey) * (1 + boost)];
        var hex = function (x) { var s = Math.round(Math.max(0, Math.min(1, x)) * 255).toString(16); return s.length < 2 ? "0" + s : s; };
        return "#" + hex(c[0]) + hex(c[1]) + hex(c[2]);
    };
    return [shade([0.62, 0.70, 0.66], wheels[0]), shade([0.85, 0.82, 0.77], wheels[2])];
}
