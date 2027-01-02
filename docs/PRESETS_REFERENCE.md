# BENDR Suite for Final Cut Pro — Presets Reference Guide

This document provides a comprehensive catalog of the **60 curated presets** included with the BENDR suite for Final Cut Pro across the 8 core plugins.

Every preset is available as a drag-and-drop Motion Template in Final Cut Pro under the corresponding **BENDR** category in the Effects and Transitions browsers.

---

## 1. BENDR VHS (`BENDR - VHS`)

| Preset Name | Description | Key Dialed Parameters |
|---|---|---|
| **Broadcast Decay** | Subtle broadcast transmission decay with RF dot crawl, ringing, and line wobble. | `chromaBleed: 0.35`, `dotCrawl: 0.3`, `ringing: 0.35`, `jitter: 0.2`, `genLoss: 0.15` |
| **Chewed Tape** | Physical magnetic tape crease damage, dropout bursts, tracking hunt, and color loss. | `tracking: 0.55`, `trackHunt: 0.6`, `crease: 0.6`, `dropout: 0.5`, `chromaLoss: 0.4` |
| **Dead Deck** | Heavily worn helical transport with head switching noise, dropouts, and dubbing loss. | `chromaBleed: 0.6`, `jitter: 0.5`, `tracking: 0.55`, `headSwitch: 0.8`, `tapeWow: 0.5` |
| **Sync Death** | Horizontal sync hook skew tearing, vertical rolling drift, and line jitter. | `tear: 0.55`, `tearSize: 0.5`, `hWobble: 0.45`, `vRoll: 0.12`, `jitter: 0.6` |
| **Sixth Generation Dub** | Compounded multi-generation tape dubbing loss with heavy tape hiss and ringing. | `tapeSpeed: 0.85`, `genLoss: 0.55`, `genCount: 9.0`, `chromaLoss: 0.5`, `hiss: 0.35` |
| **Head Clog** | Severe tape head clogging, azimuth misalignment, and luma/chroma loss. | `headClog: 0.75`, `azimuth: 0.5`, `tracking: 0.3`, `chromaLoss: 0.6`, `dropout: 0.35` |
| **Dying Spool** | Extreme wow & flutter, stretched tape stock, edge damage, and print-through. | `tapeStretch: 0.7`, `flutter: 0.7`, `wowRate: 0.6`, `edgeDmg: 0.6`, `printThru: 0.5` |
| **Pause Still Frame** | VCR pause mode with helical head still-frame noise and flutter. | `stillNoise: 0.8`, `headSwitch: 0.6`, `tapeStretch: 0.3`, `flutter: 0.4`, `hiss: 0.25` |

---

## 2. BENDR CRT (`BENDR - CRT`)

| Preset Name | Description | Key Dialed Parameters |
|---|---|---|
| **Studio Trinitron** | Precision broadcast production monitor with fine aperture grille. | `outModel: Aperture Grille`, `scanlines: 0.5`, `maskDark: 0.45`, `bloom: 0.25` |
| **CRT Rephoto** | Camera rephotographing curved CRT glass with bloom flare, halation, and defocus. | `bloom: 0.5`, `halation: 0.5`, `defocus: 0.3`, `grain: 0.45`, `curvature: 0.4` |
| **Arcade Slot Mask** | High-contrast arcade coin-op monitor with slot mask phosphor triad. | `outModel: Slot Mask`, `scanlines: 0.65`, `maskDark: 0.6`, `curvature: 0.2`, `bloom: 0.4` |
| **Dot Triad Shadow Mask** | Classic consumer color television delta dot triad screen texture. | `outModel: Dot Triad`, `scanlines: 0.6`, `maskDark: 0.55`, `curvature: 0.25`, `glassRefl: 0.2` |
| **BW Security Monitor** | Monochrome surveillance monitor with persistent phosphor and heavy scanlines. | `outModel: B&W`, `scanlines: 0.75`, `maskDark: 0.4`, `phosphor: 0.3`, `outContrast: 1.3` |
| **Worn Tube Overdrive** | Aged CRT display with intense electron beam scatter and warm halation. | `outModel: Aperture Grille`, `scanlines: 0.4`, `bloom: 0.7`, `halation: 0.6`, `outWarmth: 0.2` |

---

## 3. BENDR Colour (`BENDR - Colour`)

| Preset Name | Description | Key Dialed Parameters |
|---|---|---|
| **Rainbow Rite** | Sweeping isoline color bands, high saturation, and enhancer glow. | `colorize: 0.85`, `colorBands: 1.8`, `colorSweep: 0.25`, `saturation: 1.3`, `glow: 0.45` |
| **Psych Wash** | Luma-to-chroma cross-synthesis, RGB channel split, and posterization. | `lumaHue: 0.65`, `rgbSep: 0.35`, `invFlick: 0.28`, `saturation: 2.1`, `posterize: 0.3` |
| **Enhancer Burn** | Peaking differentiator overshoot, solarization, and edge ringing. | `rgbSep: 0.22`, `contrast: 1.55`, `saturation: 1.6`, `glow: 0.7`, `solarize: 0.2` |
| **Neon Haze** | Luma-keyed neon glow, chromatic separation, and warm color wash. | `lumaHue: 0.3`, `rgbSep: 0.15`, `colorize: 0.3`, `saturation: 2.0`, `glow: 0.65` |
| **Vol I — Enhancer Lines** | Fine contour isolines, luma quantizer steps, and crisp edge relief. | `contour: 0.95`, `contourBands: 9.0`, `contourWidth: 1.3`, `lumaSteps: 0.55` |
| **Vol II — Colouriser** | Bold psychedelic color banded contours and harmonic wash. | `contour: 0.45`, `contourBands: 9.0`, `colorize: 0.6`, `colorBands: 1.6`, `saturation: 1.7` |
| **Vol III — Full Bend** | High-density contour isolines, 1-bit dither, and heavy RGB split. | `contour: 0.6`, `contourBands: 12.0`, `dither: 0.4`, `colorize: 0.5`, `rgbSep: 0.2` |
| **Lines — Engraving** | Serpentine analog line-delay feedback buffer simulation. | `mline: 1.0`, `mlineGain: 1.2`, `mlineFb: 0.95`, `mlineWin: 40.0`, `contrast: 1.25` |

---

## 4. BENDR Corrupt (`BENDR - Corrupt`)

| Preset Name | Description | Key Dialed Parameters |
|---|---|---|
| **Datamosh Macroblocks** | Macroblock displacement and drift warping simulating dropped P-frames. | `blockShift: 0.75`, `blockSize: 0.45`, `fmWarp: 0.45`, `driftWarp: 0.35` |
| **Pixel Sort Cascade** | Directional luminance threshold scanline pixel sorting cascade. | `pixelSort: 0.9`, `sortThresh: 0.42`, `driftWarp: 0.12` |
| **Halftone Dot Matrix** | High-contrast screen-printing halftone dot matrix rasterization. | `dotify: 0.92`, `dotSize: 0.45` |
| **DCT Quantization Crush** | 8x8 Discrete Cosine Transform high-frequency block quantizer crushing. | `dctAmt: 0.85`, `dctQ: 0.7`, `dctTilt: 0.4`, `dctChroma: 0.8`, `dctBlock: 0.5` |
| **JPEGs Compression Decay** | Aggressive JPEG recompression decay with macroblock shifting. | `blockShift: 0.55`, `blockSize: 0.4`, `dctAmt: 0.9`, `dctQ: 0.85`, `pixelSort: 0.25` |
| **FM Warp Drift** | High-frequency FM coordinate modulation and horizontal shearing. | `fmWarp: 0.7`, `driftWarp: 0.5`, `blockShift: 0.3`, `blockSize: 0.25` |

---

## 5. BENDR Signal Lab (`BENDR - Signal Lab`)

| Preset Name | Description | Key Dialed Parameters |
|---|---|---|
| **1-Bit Bayer Dither Crush** | Vintage 4x4 Bayer matrix ordered dither with monochrome crushing. | `bitCrush: 0.9`, `bitScale: 0.4` |
| **FM Carrier Modulation** | RF carrier frequency modulation synthesis on video scanlines. | `fmAmt: 0.85`, `fmCarrier: 0.4` |
| **Slitscan Time Warp** | Continuous time-domain raster slit scanning displacement. | `slitscan: 0.8`, `slitDir: Horizontal` |
| **PNG Avalanche Glitch** | Lossless PNG predictive filter reconstruction error avalanche. | `pngAmt: 0.85`, `pngRun: 0.6` |
| **NTSC Crosstalk Fringing** | 3.58 MHz color subcarrier crosstalk and high-frequency fringing. | `ntscArt: 0.9`, `ntscFringe: 0.7`, `snow: 0.3`, `snowAniso: 0.5` |
| **Radial Field Warp** | Polar coordinate field synthesis with color phase modulation. | `fieldMod: 0.8`, `fieldSrc: Radial`, `fieldWarp: 0.6`, `fieldHue: 0.4` |

---

## 6. BENDR Optics (`BENDR - Optics`)

| Preset Name | Description | Key Dialed Parameters |
|---|---|---|
| **Retro Camcorder HUD** | Authentic VHS camcorder OSD (REC dot + battery + timecode) and lens flare. | `osdShow: 1.0`, `osdGlow: 0.7`, `lensCA: 0.4`, `vignette: 0.4`, `grain: 0.2` |
| **Anamorphic Blue Streak and Bloom** | Horizontal anamorphic flare streak on highlights with optical bloom. | `lensStreak: 0.85`, `streakHue: 0.6`, `bloom: 0.65`, `halation: 0.5`, `vignette: 0.4` |
| **Vintage Film Halation and Grain** | Warm red film halation, heavy stock grain, scratches, and light leaks. | `halation: 0.85`, `bloom: 0.4`, `grain: 0.4`, `lightLeak: 0.4`, `scratches: 0.35` |
| **Dirty Glass and Flare** | Smudged front lens element, warm edge light leak, and vignette. | `lensSmudge: 0.7`, `lightLeak: 0.6`, `bloom: 0.5`, `vignette: 0.45` |
| **Heavy Chromatic Aberration** | Extreme radial red-cyan optical dispersion and edge fringing. | `lensCA: 0.9`, `lensStreak: 0.3`, `vignette: 0.5`, `grain: 0.15` |
| **Vision3 500T Photochemical Grain** | Organic 35mm CMY photochemical film grain with warm red halation and subtle bloom. | `grain: 0.45`, `grainModel: 1`, `grainSize: 1.25`, `grainChroma: 0.42`, `halation: 0.55`, `bloom: 0.28`, `bloomRad: 0.35`, `vignette: 0.32` |

---

## 7. BENDR Grade (`BENDR - Grade`)

| Preset Name | Description | Key Dialed Parameters |
|---|---|---|
| **Sodium Night Print** | Warm tungsten streetlamp contrast with subtle Sodium Night palette chromatic grade. | `gradeMix: 1.0`, `gradeExposure: 0.1`, `gradeBlack: 0.03`, `gradeWhite: 0.96`, `gradeContrast: 1.24`, `gradeGamma: 0.94`, `gradeSat: 1.15`, `gradeVib: 0.28`, `gradeWarmth: 0.25`, `gradeTint: -0.06`, `gradePalettePreset: 6`, `gradePal: 0.45`, `gradePalMethod: 0`, `gradePalSmooth: 1.0` |
| **Riso Pink Blue Zine** | Risograph two-ink pink and cobalt gradient map with ordered Bayer 4x4 dithering. | `gradeMix: 1.0`, `gradeContrast: 1.22`, `gradePalettePreset: 7`, `gradeGradMap: 0.85`, `gradeDither: 0.35`, `gradeDitherKind: 1` |
| **Sepia Bleach Bypass** | High-contrast desaturated silver print with warm sepia palette wash. | `gradeMix: 1.0`, `gradeBlack: 0.05`, `gradeContrast: 1.38`, `gradeGamma: 0.9`, `gradeSat: 0.45`, `gradeWarmth: 0.18`, `gradePalettePreset: 5`, `gradePal: 0.55`, `gradePalMethod: 4` |
| **Thermal Infrared Palette** | False-color thermal camera gradient palette map with subtle Bayer dithering. | `gradeMix: 1.0`, `gradePalettePreset: 8`, `gradePal: 0.92`, `gradePalMethod: 1`, `gradePalSmooth: 1.0`, `gradeDither: 0.25`, `gradeDitherKind: 1` |
| **4-Tone Green LCD Dither** | Handheld 4-tone olive LCD palette restriction with Bayer 4x4 ordered dithering. | `gradeMix: 1.0`, `gradeContrast: 1.15`, `gradePalettePreset: 2`, `gradeRestrict: 1.0`, `gradeDither: 0.65`, `gradeDitherKind: 1` |

---

## 8. BENDR Transition (`BENDR - Transitions`)

| Preset Name | Description | Key Dialed Parameters |
|---|---|---|
| **Additive Flash Dissolve** | High-energy additive bloom crossfade with S-curve punch easing. | `mixMode: 0`, `mixBlend: 1`, `blendCurve: 0`, `easeCurve: 4` |
| **Difference Phase Clash** | Midpoint difference blend inversion across outgoing and incoming clips. | `mixMode: 0`, `mixBlend: 3`, `blendCurve: 0`, `easeCurve: 1` |
| **Screen Bloom Dissolve** | Screen blend transition with gentle bleed melt and analog chroma lag. | `mixMode: 0`, `mixBlend: 5`, `meltMode: 5`, `edgeAmt: 0.45`, `edgeHold: 0.45`, `edgeChroma: 0.4`, `easeCurve: 1` |
| **Exclusion Analog Wash** | Smooth exclusion blend transition with classic analog midpoint wash. | `mixMode: 0`, `mixBlend: 7`, `blendCurve: 0`, `easeCurve: 1` |
| **XOR Logic Glitch** | Bitwise 8-bit XOR blend transition accented by dirty crossbar line dropouts. | `mixMode: 0`, `mixBlend: 18`, `mixDirt: 0.35`, `mixDirtDrop: 0.4`, `easeCurve: 0` |
| **Wrap Add Overdrive** | Modular wrap-add color rollover with bleed contour melt and chroma lag. | `mixMode: 0`, `mixBlend: 17`, `meltMode: 5`, `edgeAmt: 0.55`, `edgeHold: 0.55`, `edgeChroma: 0.6`, `easeCurve: 4` |
| **Luma Burn (Bright First)** | Highlights bleed through first via high-gain luma sweep and screen blend. | `mixMode: 0`, `mixKey: 4`, `mixKeySoft: 0.22`, `mixKeyGain: 0.65`, `mixBlend: 5`, `easeCurve: 1` |
| **Luma Shadow Pull (Dark First)** | Dark regions reveal the incoming shot first with a magenta key edge. | `mixMode: 0`, `mixKey: 5`, `mixKeySoft: 0.22`, `mixKeyEdge: 0.25`, `mixKeyEdgeCol: 4`, `easeCurve: 1` |
| **Liquid Seam Bleed** | Deterministic recursive 9-tap Sobel bleed melt with overlay blend and chroma lag. | `mixMode: 0`, `meltMode: 5`, `edgeAmt: 1.1`, `edgeHold: 0.78`, `edgeWidth: 0.55`, `edgeChroma: 0.65`, `meltSoft: 0.35`, `mixBlend: 9`, `easeCurve: 1` |
| **Wet Paint Drip Melt** | Directional recursive drip contour melt pulling bright history downward. | `mixMode: 0`, `meltMode: 4`, `edgeAmt: 1.0`, `edgeHold: 0.82`, `edgeWidth: 0.45`, `edgeSwirl: 0.0`, `meltSoft: 0.3`, `edgeChroma: 0.45`, `easeCurve: 1` |
| **Organic Island Meld** | Previous-frame luminance opens drifting islands with subtle zoom and hue spin. | `mixMode: 0`, `meltMode: 3`, `edgeAmt: 0.95`, `edgeHold: 0.8`, `edgeWidth: 0.4`, `meltZoom: 0.2`, `meltHue: 0.15`, `meltSoft: 0.3`, `easeCurve: 1` |
| **Feedback Spiral Dissolve** | Full-frame recursive swirl feedback trail with hue cycling and screen blend. | `mixMode: 0`, `meltMode: 1`, `edgeAmt: 0.85`, `edgeHold: 0.82`, `edgeSwirl: 0.35`, `meltZoom: 0.25`, `meltHue: 0.25`, `meltSoft: 0.35`, `mixBlend: 5`, `easeCurve: 1` |
| **Edge Smear Wipe** | Horizontal wipe whose moving seam smears and creeps via recursive feedback. | `mixMode: 1`, `wipeSoft: 0.08`, `meltMode: 0`, `edgeAmt: 0.9`, `edgeHold: 0.85`, `edgeWidth: 0.5`, `edgeCreep: 0.6`, `edgeChroma: 0.5`, `easeCurve: 1` |
| **Dirty Crossbar Cut** | Failing bench switcher with timebase knock, wrong-input snaps, and line dropouts. | `mixMode: 0`, `mixDirt: 0.85`, `mixDirtRate: 0.55`, `mixDirtKnock: 0.6`, `mixDirtCut: 0.75`, `mixDirtDrop: 0.7`, `mixDirtNoise: 0.45`, `easeCurve: 0` |
| **Clock Wipe Neon Border** | Radial clock wipe with magenta bench-mixer edge border rule. | `mixMode: 10`, `wipeBord: 0.55`, `wipeBordCol: 4`, `wipeSoft: 0.04`, `easeCurve: 1` |
