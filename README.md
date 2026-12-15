# Veyra City

**GTA VI edition of [Veyra](https://github.com/Likely7/Veyra-NRVideo) – for everyone who plays GTA VI on a console and watches, records or streams the picture through a capture card on a PC.**

Veyra City takes your console's picture, reads the GTA HUD (wanted stars, compass, ammo, health bar, hitmarker) and reacts with its own image effects: police lights at the screen edge, real emergency lights shining into the game world, shot punch, hits with blood splatter and much more. On top of that come Vice City looks, cinematic lens effects and a completely new interface in GTA VI style.

> **Unofficial modified version of Veyra by Likely7 and Veyra contributors. Not affiliated with or endorsed by the Veyra project.**

| Wanted look & combat FX | Comparison original / enhanced |
|:---:|:---:|
| ![Wanted look and combat FX](docs/veyra-city/fahndung-kampf.gif) | ![Split view](docs/veyra-city/vergleich.gif) |
| Police lights at the edge, emergency lights and shot punch – all triggered by the real GTA HUD | The divider sweeps across the picture by itself – in recordings too |

---

## Contents

- [What's new compared to Veyra?](#whats-new-compared-to-veyra)
- [The "GTA VI" tab](#the-gta-vi-tab)
  - [Vice City looks](#vice-city-looks)
  - [Effects](#effects)
  - [HUD protection](#hud-protection)
  - [Wanted look](#wanted-look)
  - [Combat FX](#combat-fx)
  - [Test display](#test-display)
- [Comparison original / enhanced](#comparison-original--enhanced)
- [Recording, instant replay, GIF and screenshots](#recording-instant-replay-gif-and-screenshots)
- [Interface](#interface)
- [Installation](#installation)
- [Building it yourself](#building-it-yourself)
- [Good to know](#good-to-know)
- [License and notices](#license-and-notices)

---

## What's new compared to Veyra?

| Area | Veyra | Veyra City |
|---|---|---|
| Interface | Standard design | GTA VI design: own background, colours, transparency, top bar, own icon |
| Pro mode | Image quality, audio, display | additional **GTA VI** tab with a sidebar |
| Looks | – | one-click Vice City looks, save your own looks (including LUT) |
| Lens effects | – | bloom, light rays, anamorphic streaks, lens ghosts, halo, light stars, halation, aberration, vignette, film grain, auto exposure, FOV |
| HUD detection | – | detects stars, compass, ammo, health bar and hitmarker right in the picture |
| Wanted look | – | police lights at the edge, search-area look, emergency lights (ELS) in the game world |
| Combat FX | – | combat look, shot punch, hit effect with blood splatter, hitmarker and kill effect |
| Comparison | Split / original only | rotatable divider, automatic movement or 360° rotation, Before/After labels, portrait area, seamless GIF loop – **also in recordings** |
| Recording | Original size | resolution 480p to 4K, frame rate 15/30/45/60 fps and portrait 9:16 right in the top bar |
| GIF | – | GIF from the instant replay, landscape or portrait |
| Screenshots | Original size | resolution 480p to 4K, landscape or portrait |
| Quick guide | Capture setup | additional guided tour through every Veyra City feature |
| Languages | – | all new texts in 11 languages |

The full list of changes is in [`VEYRA-CITY-CHANGELOG.md`](VEYRA-CITY-CHANGELOG.md).

---

## The "GTA VI" tab

Everything Veyra City adds lives in Pro mode in its own **GTA VI** tab. The sidebar on the left jumps to each section and unfolds it. Every section can be folded, every effect switched on and off on its own, and every slider has a default-value tick and a reset button. The **?** icon opens a guided tour that explains every feature.

### Vice City looks

<img src="docs/veyra-city/gta-vi-looks.png" width="360" align="right" alt="Vice City looks">

- **One-click styles:** Vice City Sunset, Neon Night, Cinematic, GTA Artwork (comic style), Realistic, Fake NR looks
- **Custom looks:** save the current settings under your own name – everything is saved: colour, effects, curves, LUT, sharpening, lens & lights
- **Strength:** one slider that makes colour and all effects stronger or weaker together
- **Look control:** one switch turns looks, colour and effects off completely – then they cost no performance
- **Hold V** to briefly show the original (key can be changed)

<br clear="right">

### Effects

<img src="docs/veyra-city/gta-vi-effekte.png" width="300" align="right" alt="Effects">

- **Details & depth:** texture, clarity, dehaze
- **Sharpening & camera:** sharpening with noise protection, FOV (narrower field of view), chromatic aberration, vignette, film grain
- **Lens & lights:** auto exposure, bloom with threshold, anamorphic streaks, light rays from the sun and bright sky
- **Experimental:** lens ghosts, halo flare, light stars around street lights and headlights, halation
- **LUT:** import your own `.cube` files (Cineon, sRGB or PQ), adjustable strength – "Natural HDR 1–3" are included

All distances are matched to the picture height – the effects look the same at 1080p, 1440p and 4K.

<br clear="right">

### HUD protection

<img src="docs/veyra-city/gta-vi-experimentell-lut-hud.png" width="300" align="right" alt="Experimental, LUT and HUD protection">

Keeps the minimap, HUD and subtitles sharp:

- **Frame gen only:** the HUD gets no interpolation smearing, the effects still apply
- **All effects:** the HUD stays completely unchanged
- Burned-in subtitles without smearing
- Add your own regions and move them in the picture with the mouse

<br clear="right">

### Wanted look

<img src="docs/veyra-city/fahndungs-look.png" width="300" align="right" alt="Wanted look">

Detects the wanted stars (white, grey, flashing, red) and the compass – even against a bright sky:

- **Police lights at the edge:** flash red/blue while the police are after you. White stars = full, grey = quieter, flashing = even quieter, red = off. Position (left/right, top/bottom, corners, random), evenness, speed and reach can be adjusted – the default matches real patrol cars.
- **Search area:** with red stars the picture gets cooler and less saturated, a dark edge breathes, a helicopter searchlight slowly roams over the picture.
- **Emergency lights (ELS):** only real flashing police lights (red and blue alternating) get a glow around the lamp and throw light onto the ground, walls and cars in time with the flashing – dimmed by day, full at night. Adjustable reach, optionally only while wanted.

<br clear="right">

### Combat FX

<img src="docs/veyra-city/kampf-fx.png" width="300" align="right" alt="Combat FX">

Detects your shots (from the ammo display), hits (from the health bar) and hitmarkers (at the crosshair):

- **Combat look:** colder, more contrast, darker edge and more film grain during a shootout
- **Shot punch:** every shot you fire gives a short kick – brightness, contrast, shake, colour fringe and FOV zoom adjustable individually. Reloading and the money display trigger nothing.
- **Hit effect:** when you get hit, the edge pulses red and the picture briefly loses colour and sharpness – with **blood splatter** at the edge that gets stronger the less health you have
- **Hitmarker effect:** you hit → short kick in the centre (a yellow cross makes the edge glow yellow); a kill → kill moment, briefly almost black and white with a red edge

Every effect has a **test button** that triggers it once right away – so everything can be tuned without a shootout.

<br clear="right">

### Test display

![Test display](docs/veyra-city/testanzeige.png)

A display in the style of the GTA HUD shows live what Veyra City currently detects: health, hits, combat, compass, state, police lights, search area, stars, ammo, shots and hitmarker – with magnifiers on the crosshair and ammo. The measuring points can also be shown in the picture.

### Coming soon

<img src="docs/veyra-city/kommt-bald.png" width="300" alt="Driving look and cinema mode">

- **Driving look:** detects driving from the minimap and adapts the picture
- **Cinema mode:** letterbox bars, film grain, screenshots with a Veyra City signature

---

## Comparison original / enhanced

- **Split:** drag the divider in the picture with the mouse (original on the left, enhanced on the right)
- **Rotate line:** 0–180° with snap points – vertical, horizontal or exactly from corner to corner
- **Move automatically:** the line sweeps back and forth by itself, with an adjustable pause at the end
- **Rotate in a circle:** the line turns 360° around the centre
- **Labels in the picture:** "Before / After" (translated in every language) – they move with the line
- **Only in the portrait area:** line and labels stay inside the 9:16 crop
- **Seamless loop:** speed and pause match the GIF length – a perfect before/after GIF loop
- **In recordings and instant replays too:** comparison, divider and labels end up in the video
- **Hold V** to briefly show the original

---

## Recording, instant replay, GIF and screenshots

| Screenshots | Recording |
|:---:|:---:|
| ![Screenshot resolution](docs/veyra-city/screenshot-aufloesung.png) | ![Recording resolution and frame rate](docs/veyra-city/aufnahme-aufloesung-bildrate.png) |

- Resolution for screenshots and recordings right in the top bar: original, 480p, 720p, 900p, 1080p, 1440p, 4K
- Landscape 16:9 or portrait 9:16 (Shorts, TikTok, Reels) per target, with a frame in the picture that can be moved
- Frame rate for recordings and instant replay: original, 15, 30, 45, 60 fps
- Instant replay length right in the top bar
- GIF from the last seconds of the instant replay: length, size, frame rate and format in the GIF menu
- The buttons show the selected setting (e.g. "Original · 30 fps")
- Folder buttons open the screenshot or recording folder directly

---

## Interface

| Appearance | Home |
|:---:|:---:|
| ![Appearance](docs/veyra-city/darstellung.png) | ![Home](docs/veyra-city/start.png) |

- GTA VI background behind the whole interface, can be dimmed
- Adjustable transparency and colour of the large areas, text boxes and borders
- New top bar (adjustable size and position), header with screenshot, recording, instant replay, GIF and virtual camera
- Image quality reorganised, sections fold and unfold the same way everywhere
- Esc switches between Pro mode and settings
- Hotkeys in the tooltips
- "Performance diagnostics" button next to frame rate and timing
- Own Veyra City icon, only one taskbar icon

![Top bar](docs/veyra-city/leiste.png)

<details>
<summary>Image quality tab (expand)</summary>

![Image quality](docs/veyra-city/bildqualitaet.png)

</details>

---

## Installation

1. Download the latest `Veyra City … - Windows.zip` from **[Releases](../../releases)**.
2. Unpack it, e.g. to `C:\Veyra City` (not to `C:\Program Files`).
3. Start **`Veyra City.exe`**.
4. Choose your capture card as the source and open the **GTA VI** tab in Pro mode – the quick guide explains everything on the first start.

**Requirements**

- Windows 10 or 11 (64-bit)
- Graphics card with DirectX 12
- Capture card connected to the console

Tested with an AMD Radeon RX 7600 XT, Elgato 4K S and Xbox Series X. Veyra City has not been tested with NVIDIA or Intel graphics cards – feedback is welcome.

---

## Building it yourself

Veyra City builds like Veyra with CMake and Visual Studio (see the original instructions in `README_EN.md` / `README_CN.md`).

- The vendor SDKs (NVIDIA DLSS, Intel XeSS, AMD FidelityFX/AMF etc.) are **not** included – they have their own licenses. `scripts/ci/fetch-sdks.ps1` downloads them directly from the vendors on GitHub.
- The new shaders are in `shaders/City*.hlsl`, the effect control in `src/pipeline/CityLensPass.cpp`.

---

## Good to know

- HUD detection is tuned for the normal GTA VI HUD at default size and 16:9. The **test display** shows right away whether everything is detected.
- All effects only work on the picture coming from the capture card – nothing in the game or on the console is changed.
- Recordings and the instant replay include the effects. For clean clips at 1440p a higher bitrate is worth it (Settings → Recording, e.g. 40–50 Mbit/s).
- Depending on the effect, Veyra City costs a few milliseconds of GPU time per frame. The look control turns everything off at once.

---

## License and notices

- Based on Veyra by Likely7 ([github.com/Likely7/Veyra-NRVideo](https://github.com/Likely7/Veyra-NRVideo)), Copyright (c) 2026 Likely7 and Veyra contributors
- License: GNU GPL-3.0-only like Veyra (see `LICENSE`, `NOTICE.md`, `THIRD_PARTY_NOTICES.md`)
- All Veyra City changes: [`VEYRA-CITY-CHANGELOG.md`](VEYRA-CITY-CHANGELOG.md)
- The vendor SDKs (NVIDIA DLSS, Intel XeSS, AMD FidelityFX/AMF etc.) are not included – they have their own licenses. For building, `scripts/ci/fetch-sdks.ps1` downloads them directly from the vendors on GitHub.
- GTA VI is a trademark of Rockstar Games. Veyra City is a fan project not affiliated with Rockstar Games.
