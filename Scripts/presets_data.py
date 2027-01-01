#!/usr/bin/env python3
"""
presets_data.py - Curated preset library for the 8 core BENDR Final Cut Pro plugins (7 effects + 1 transition).
"""

PRESETS = [
    # =========================================================================
    # 1. BENDR VHS
    # =========================================================================
    {
        "name": 'Broadcast Decay',
        "plugin": 'BENDR VHS',
        "category": 'BENDR - VHS',
        "desc": 'Subtle RF broadcast degradation, dot crawl, ringing, and line wobble',
        "params": {'chromaBleed': 0.35, 'chromaDelay': 0.12, 'rainbow': 0.3, 'dotCrawl': 0.3, 'ringing': 0.35, 'signalNoise': 0.12, 'chromaNoise': 0.1, 'hWobble': 0.1, 'wobbleFreq': 0.15, 'jitter': 0.2, 'humBar': 0.25, 'tapeWow': 0.1, 'headSwitch': 0.2, 'genLoss': 0.15, 'genCount': 2.0},
    },
    {
        "name": 'Chewed Tape',
        "plugin": 'BENDR VHS',
        "category": 'BENDR - VHS',
        "desc": 'Severe tape crease damage, dropout bursts, tracking hunt, and chroma loss',
        "params": {'tracking': 0.55, 'trackHunt': 0.6, 'trackPhase': -0.2, 'crease': 0.6, 'creasePos': 0.44, 'dropout': 0.5, 'dropoutLen': 0.7, 'chromaLoss': 0.4, 'hiss': 0.3, 'genLoss': 0.35, 'genCount': 4.0, 'headSwitch': 0.45, 'tapeWow': 0.35, 'chromaBleed': 0.45, 'signalNoise': 0.12},
    },
    {
        "name": 'Dead Deck',
        "plugin": 'BENDR VHS',
        "category": 'BENDR - VHS',
        "desc": 'Heavily worn deck with head switching noise, dropouts, and generation loss',
        "params": {'chromaBleed': 0.6, 'chromaDelay': 0.25, 'rainbow': 0.15, 'dotCrawl': 0.2, 'signalNoise': 0.3, 'chromaNoise': 0.25, 'hWobble': 0.2, 'jitter': 0.5, 'tracking': 0.55, 'dropout': 0.5, 'headSwitch': 0.8, 'tapeWow': 0.5, 'genLoss': 0.55, 'genCount': 6.0, 'humBar': 0.2},
    },
    {
        "name": 'Sync Death',
        "plugin": 'BENDR VHS',
        "category": 'BENDR - VHS',
        "desc": 'Horizontal sync hook tearing, vertical rolling drift, and line jitter',
        "params": {'tear': 0.55, 'tearSize': 0.5, 'hWobble': 0.45, 'wobbleFreq': 0.4, 'vRoll': 0.12, 'jitter': 0.6, 'humBar': 0.5, 'signalNoise': 0.25, 'chromaBleed': 0.3, 'headSwitch': 0.6},
    },
    {
        "name": 'Sixth Generation Dub',
        "plugin": 'BENDR VHS',
        "category": 'BENDR - VHS',
        "desc": 'Compounded multi-generation dubbing loss with high tape hiss and edge ringing',
        "params": {'tapeSpeed': 0.85, 'genLoss': 0.55, 'genCount': 9.0, 'chromaLoss': 0.5, 'hiss': 0.35, 'headSwitch': 0.5, 'tapeWow': 0.3, 'wowRate': 0.35, 'chromaBleed': 0.6, 'dotCrawl': 0.3, 'ringing': 0.2},
    },
    {
        "name": 'Head Clog',
        "plugin": 'BENDR VHS',
        "category": 'BENDR - VHS',
        "desc": 'Severe tape head clogging, azimuth misalignment, and chroma loss',
        "params": {'headClog': 0.75, 'azimuth': 0.5, 'tracking': 0.3, 'chromaLoss': 0.6, 'hiss': 0.3, 'dropout': 0.35, 'headSwitch': 0.4, 'chromaBleed': 0.4},
    },
    {
        "name": 'Dying Spool',
        "plugin": 'BENDR VHS',
        "category": 'BENDR - VHS',
        "desc": 'Extreme wow and flutter, stretched tape, edge damage, and print-through',
        "params": {'tapeStretch': 0.7, 'flutter': 0.7, 'wowRate': 0.6, 'tapeWow': 0.6, 'edgeDmg': 0.6, 'crease': 0.4, 'creasePos': 0.7, 'printThru': 0.5, 'hiss': 0.45, 'chromaLoss': 0.45, 'genLoss': 0.4, 'genCount': 5.0, 'dropout': 0.45, 'dropoutLen': 0.8, 'chromaBleed': 0.5},
    },
    {
        "name": 'Pause Still Frame',
        "plugin": 'BENDR VHS',
        "category": 'BENDR - VHS',
        "desc": 'VCR pause mode with helical head still-frame noise and flutter',
        "params": {'stillNoise': 0.8, 'headSwitch': 0.6, 'tapeStretch': 0.3, 'flutter': 0.4, 'tracking': 0.25, 'hiss': 0.25, 'chromaBleed': 0.35, 'signalNoise': 0.1},
    },
    # =========================================================================
    # 2. BENDR CRT
    # =========================================================================
    {
        "name": 'CRT Rephoto',
        "plugin": 'BENDR CRT',
        "category": 'BENDR - CRT',
        "desc": 'Camera rephotographing CRT glass with bloom flare, halation, and defocus',
        "params": {'bloom': 0.5, 'bloomRad': 0.35, 'halation': 0.5, 'defocus': 0.3, 'grain': 0.45, 'scanlines': 0.4, 'curvature': 0.4, 'vignette': 0.55, 'outContrast': 1.15, 'outSat': 1.1},
    },
    {
        "name": 'Arcade Slot Mask',
        "plugin": 'BENDR CRT',
        "category": 'BENDR - CRT',
        "desc": 'High-contrast arcade coin-op monitor with slot mask phosphor triad',
        "params": {'outModel': 2.0, 'scanlines': 0.65, 'maskDark': 0.6, 'curvature': 0.2, 'cornerRound': 0.15, 'vignette': 0.4, 'bloom': 0.4, 'halation': 0.2},
    },
    {
        "name": 'Dot Triad Shadow Mask',
        "plugin": 'BENDR CRT',
        "category": 'BENDR - CRT',
        "desc": 'Classic consumer color television delta dot triad screen texture',
        "params": {'outModel': 3.0, 'scanlines': 0.6, 'maskDark': 0.55, 'curvature': 0.25, 'cornerRound': 0.2, 'vignette': 0.45, 'bloom': 0.3, 'glassRefl': 0.2},
    },
    {
        "name": 'BW Security Monitor',
        "plugin": 'BENDR CRT',
        "category": 'BENDR - CRT',
        "desc": 'Monochrome surveillance monitor with persistent phosphor and heavy scanlines',
        "params": {'outModel': 4.0, 'scanlines': 0.75, 'maskDark': 0.4, 'curvature': 0.3, 'cornerRound': 0.25, 'vignette': 0.5, 'outContrast': 1.3, 'outBright': 0.05, 'phosphor': 0.3},
    },
    {
        "name": 'Worn Tube Overdrive',
        "plugin": 'BENDR CRT',
        "category": 'BENDR - CRT',
        "desc": 'Aged CRT display with intense electron beam scatter and warm halation',
        "params": {'outModel': 1.0, 'scanlines': 0.4, 'bloom': 0.7, 'bloomRad': 0.6, 'halation': 0.6, 'vignette': 0.5, 'outWarmth': 0.2},
    },
    {
        "name": 'Studio Trinitron',
        "plugin": 'BENDR CRT',
        "category": 'BENDR - CRT',
        "desc": 'Precision broadcast production monitor with fine aperture grille',
        "params": {'outModel': 1.0, 'scanlines': 0.5, 'maskDark': 0.45, 'curvature': 0.08, 'cornerRound': 0.05, 'vignette': 0.25, 'bloom': 0.25, 'bloomRad': 0.3},
    },
    # =========================================================================
    # 3. BENDR Colour
    # =========================================================================
    {
        "name": 'Rainbow Rite',
        "plugin": 'BENDR Colour',
        "category": 'BENDR - Colour',
        "desc": 'Sweeping isoline color bands, high saturation, and enhancer glow',
        "params": {'colorize': 0.85, 'colorBands': 1.8, 'colorSweep': 0.25, 'saturation': 1.3, 'glow': 0.45, 'contrast': 1.15},
    },
    {
        "name": 'Psych Wash',
        "plugin": 'BENDR Colour',
        "category": 'BENDR - Colour',
        "desc": 'Luma-to-chroma cross-synthesis, RGB channel split, and posterization',
        "params": {'lumaHue': 0.65, 'rgbSep': 0.35, 'invFlick': 0.28, 'saturation': 2.1, 'posterize': 0.3, 'glow': 0.5, 'contrast': 1.3},
    },
    {
        "name": 'Enhancer Burn',
        "plugin": 'BENDR Colour',
        "category": 'BENDR - Colour',
        "desc": 'Peaking differentiator overshoot, solarization, and edge ringing',
        "params": {'rgbSep': 0.22, 'contrast': 1.55, 'saturation': 1.6, 'glow': 0.7, 'solarize': 0.2},
    },
    {
        "name": 'Neon Haze',
        "plugin": 'BENDR Colour',
        "category": 'BENDR - Colour',
        "desc": 'Luma-keyed neon glow, chromatic separation, and warm color wash',
        "params": {'lumaHue': 0.3, 'rgbSep': 0.15, 'colorize': 0.3, 'colorBands': 1.2, 'saturation': 2.0, 'hue': 0.08, 'posterize': 0.35, 'solarize': 0.25, 'glow': 0.65},
    },
    {
        "name": 'Vol I — Enhancer Lines',
        "plugin": 'BENDR Colour',
        "category": 'BENDR - Colour',
        "desc": 'Fine contour isolines, luma quantizer steps, and crisp edge relief',
        "params": {'contour': 0.95, 'contourBands': 9.0, 'contourWidth': 1.3, 'contourHue': 0.04, 'contourFill': 0.18, 'lumaSteps': 0.55, 'stepCount': 5.0, 'contrast': 1.25, 'saturation': 0.55, 'glow': 0.08},
    },
    {
        "name": 'Vol II — Colouriser',
        "plugin": 'BENDR Colour',
        "category": 'BENDR - Colour',
        "desc": 'Bold psychedelic color banded contours and harmonic wash',
        "params": {'contour': 0.45, 'contourBands': 9.0, 'contourWidth': 1.6, 'contourHue': 0.5, 'contourFill': 0.7, 'lumaSteps': 0.75, 'stepCount': 5.0, 'colorize': 0.6, 'colorBands': 1.6, 'colorSweep': 0.18, 'saturation': 1.7, 'lumaHue': 0.25, 'glow': 0.45, 'contrast': 1.25},
    },
    {
        "name": 'Vol III — Full Bend',
        "plugin": 'BENDR Colour',
        "category": 'BENDR - Colour',
        "desc": 'High-density contour isolines, 1-bit dither, and heavy RGB split',
        "params": {'contour': 0.6, 'contourBands': 12.0, 'contourWidth': 1.0, 'contourHue': 0.35, 'contourFill': 0.35, 'lumaSteps': 0.6, 'stepCount': 7.0, 'dither': 0.4, 'colorize': 0.5, 'colorBands': 2.4, 'lumaHue': 0.4, 'rgbSep': 0.2, 'saturation': 1.8, 'contrast': 1.35, 'glow': 0.5},
    },
    {
        "name": 'Lines — Engraving',
        "plugin": 'BENDR Colour',
        "category": 'BENDR - Colour',
        "desc": 'Serpentine analog line-delay feedback buffer simulation',
        "params": {'mline': 1.0, 'mlineGain': 1.2, 'mlineScale': 1.0, 'mlineFb': 0.95, 'mlineWin': 40.0, 'mlineTint': 0.0, 'mlineSerp': 1.0, 'contrast': 1.25, 'saturation': 0.4},
    },
    # =========================================================================
    # 4. BENDR Corrupt
    # =========================================================================
    {
        "name": 'Datamosh Macroblocks',
        "plugin": 'BENDR Corrupt',
        "category": 'BENDR - Corrupt',
        "desc": 'Macroblock displacement and drift warping simulating dropped P-frames',
        "params": {'blockShift': 0.75, 'blockSize': 0.45, 'fmWarp': 0.45, 'driftWarp': 0.35, 'pixelSort': 0.3, 'sortThresh': 0.55},
    },
    {
        "name": 'Pixel Sort Cascade',
        "plugin": 'BENDR Corrupt',
        "category": 'BENDR - Corrupt',
        "desc": 'Directional luminance threshold scanline pixel sorting cascade',
        "params": {'pixelSort': 0.9, 'sortThresh': 0.42, 'driftWarp': 0.12},
    },
    {
        "name": 'Halftone Dot Matrix',
        "plugin": 'BENDR Corrupt',
        "category": 'BENDR - Corrupt',
        "desc": 'High-contrast screen-printing halftone dot matrix rasterization',
        "params": {'dotify': 0.92, 'dotSize': 0.45},
    },
    {
        "name": 'DCT Quantization Crush',
        "plugin": 'BENDR Corrupt',
        "category": 'BENDR - Corrupt',
        "desc": '8x8 Discrete Cosine Transform high-frequency block quantizer crushing',
        "params": {'dctAmt': 0.85, 'dctQ': 0.7, 'dctTilt': 0.4, 'dctChroma': 0.8, 'dctBlock': 0.5},
    },
    {
        "name": 'JPEGs Compression Decay',
        "plugin": 'BENDR Corrupt',
        "category": 'BENDR - Corrupt',
        "desc": 'Aggressive JPEG recompression decay with macroblock shifting',
        "params": {'blockShift': 0.55, 'blockSize': 0.4, 'dctAmt': 0.9, 'dctQ': 0.85, 'pixelSort': 0.25, 'sortThresh': 0.55},
    },
    {
        "name": 'FM Warp Drift',
        "plugin": 'BENDR Corrupt',
        "category": 'BENDR - Corrupt',
        "desc": 'High-frequency FM coordinate modulation and horizontal shearing',
        "params": {'fmWarp': 0.7, 'driftWarp': 0.5, 'blockShift': 0.3, 'blockSize': 0.25},
    },
    # =========================================================================
    # 5. BENDR Signal Lab
    # =========================================================================
    {
        "name": '1-Bit Bayer Dither Crush',
        "plugin": 'BENDR Signal Lab',
        "category": 'BENDR - Signal Lab',
        "desc": 'Vintage 4x4 Bayer matrix ordered dither with monochrome crushing',
        "params": {'bitCrush': 0.9, 'bitScale': 0.4},
    },
    {
        "name": 'FM Carrier Modulation',
        "plugin": 'BENDR Signal Lab',
        "category": 'BENDR - Signal Lab',
        "desc": 'RF carrier frequency modulation synthesis on video scanlines',
        "params": {'fmAmt': 0.85, 'fmCarrier': 0.4},
    },
    {
        "name": 'Slitscan Time Warp',
        "plugin": 'BENDR Signal Lab',
        "category": 'BENDR - Signal Lab',
        "desc": 'Continuous time-domain raster slit scanning displacement',
        "params": {'slitscan': 0.8, 'slitDir': 0.0},
    },
    {
        "name": 'PNG Avalanche Glitch',
        "plugin": 'BENDR Signal Lab',
        "category": 'BENDR - Signal Lab',
        "desc": 'Lossless PNG predictive filter reconstruction error avalanche',
        "params": {'pngAmt': 0.85, 'pngDir': 0.0, 'pngRun': 0.6},
    },
    {
        "name": 'NTSC Crosstalk Fringing',
        "plugin": 'BENDR Signal Lab',
        "category": 'BENDR - Signal Lab',
        "desc": '3.58 MHz color subcarrier crosstalk and high-frequency fringing',
        "params": {'ntscArt': 0.9, 'ntscFringe': 0.7, 'snow': 0.3, 'snowAniso': 0.5},
    },
    {
        "name": 'Radial Field Warp',
        "plugin": 'BENDR Signal Lab',
        "category": 'BENDR - Signal Lab',
        "desc": 'Polar coordinate field synthesis with color phase modulation',
        "params": {'fieldMod': 0.8, 'fieldSrc': 2.0, 'fieldWarp': 0.6, 'fieldHue': 0.4},
    },
    # =========================================================================
    # 6. BENDR Optics
    # =========================================================================
    {
        "name": 'Retro Camcorder HUD',
        "plugin": 'BENDR Optics',
        "category": 'BENDR - Optics',
        "desc": 'Authentic VHS camcorder OSD (REC dot + battery + timecode) and lens flare',
        "params": {'osdShow': 1.0, 'osdGlow': 0.7, 'lensCA': 0.4, 'vignette': 0.4, 'grain': 0.2},
    },
    {
        "name": 'Anamorphic Blue Streak and Bloom',
        "plugin": 'BENDR Optics',
        "category": 'BENDR - Optics',
        "desc": 'Horizontal anamorphic flare streak on highlights with optical bloom',
        "params": {'lensStreak': 0.85, 'streakHue': 0.6, 'bloom': 0.65, 'bloomRad': 0.35, 'halation': 0.5, 'vignette': 0.4},
    },
    {
        "name": 'Vintage Film Halation and Grain',
        "plugin": 'BENDR Optics',
        "category": 'BENDR - Optics',
        "desc": 'Warm red film halation, heavy stock grain, scratches, and light leaks',
        "params": {'halation': 0.85, 'bloom': 0.4, 'grain': 0.4, 'lightLeak': 0.4, 'leakHue': 0.08, 'dust': 0.3, 'scratches': 0.35},
    },
    {
        "name": 'Dirty Glass and Flare',
        "plugin": 'BENDR Optics',
        "category": 'BENDR - Optics',
        "desc": 'Smudged front lens element, warm edge light leak, and vignette',
        "params": {'lensSmudge': 0.7, 'lightLeak': 0.6, 'leakHue': 0.05, 'bloom': 0.5, 'vignette': 0.45},
    },
    {
        "name": 'Heavy Chromatic Aberration',
        "plugin": 'BENDR Optics',
        "category": 'BENDR - Optics',
        "desc": 'Extreme radial red-cyan optical dispersion and edge fringing',
        "params": {'lensCA': 0.9, 'lensStreak': 0.3, 'vignette': 0.5, 'grain': 0.15},
    },
    {
        "name": 'Vision3 500T Photochemical Grain',
        "plugin": 'BENDR Optics',
        "category": 'BENDR - Optics',
        "desc": 'Organic 35mm CMY photochemical film grain with warm red halation and subtle bloom',
        "params": {'grain': 0.45, 'grainModel': 1, 'grainSize': 1.25, 'grainChroma': 0.42, 'halation': 0.55, 'bloom': 0.28, 'bloomRad': 0.35, 'vignette': 0.32},
    },
    # =========================================================================
    # 7. BENDR Grade
    # =========================================================================
    {
        "name": 'Sodium Night Print',
        "plugin": 'BENDR Grade',
        "category": 'BENDR - Grade',
        "desc": 'Warm tungsten streetlamp contrast with subtle Sodium Night palette chromatic grade',
        "params": {'gradeMix': 1.0, 'gradeExposure': 0.1, 'gradeBlack': 0.03, 'gradeWhite': 0.96, 'gradeContrast': 1.24, 'gradeGamma': 0.94, 'gradeSat': 1.15, 'gradeVib': 0.28, 'gradeWarmth': 0.25, 'gradeTint': -0.06, 'gradePalettePreset': 6, 'gradePal': 0.45, 'gradePalMethod': 0, 'gradePalSmooth': 1.0},
    },
    {
        "name": 'Riso Pink Blue Zine',
        "plugin": 'BENDR Grade',
        "category": 'BENDR - Grade',
        "desc": 'Risograph two-ink pink and cobalt gradient map with ordered Bayer 4x4 dithering',
        "params": {'gradeMix': 1.0, 'gradeContrast': 1.22, 'gradePalettePreset': 7, 'gradeGradMap': 0.85, 'gradeDither': 0.35, 'gradeDitherKind': 1},
    },
    {
        "name": 'Sepia Bleach Bypass',
        "plugin": 'BENDR Grade',
        "category": 'BENDR - Grade',
        "desc": 'High-contrast desaturated silver print with warm sepia palette wash',
        "params": {'gradeMix': 1.0, 'gradeBlack': 0.05, 'gradeContrast': 1.38, 'gradeGamma': 0.9, 'gradeSat': 0.45, 'gradeWarmth': 0.18, 'gradePalettePreset': 5, 'gradePal': 0.55, 'gradePalMethod': 4},
    },
    {
        "name": 'Thermal Infrared Palette',
        "plugin": 'BENDR Grade',
        "category": 'BENDR - Grade',
        "desc": 'False-color thermal camera gradient palette map with subtle Bayer dithering',
        "params": {'gradeMix': 1.0, 'gradePalettePreset': 8, 'gradePal': 0.92, 'gradePalMethod': 1, 'gradePalSmooth': 1.0, 'gradeDither': 0.25, 'gradeDitherKind': 1},
    },
    {
        "name": '4-Tone Green LCD Dither',
        "plugin": 'BENDR Grade',
        "category": 'BENDR - Grade',
        "desc": 'Handheld 4-tone olive LCD palette restriction with Bayer 4x4 ordered dithering',
        "params": {'gradeMix': 1.0, 'gradeContrast': 1.15, 'gradePalettePreset': 2, 'gradeRestrict': 1.0, 'gradeDither': 0.65, 'gradeDitherKind': 1},
    },
    # =========================================================================
    # 8. BENDR Transition (A/B Blends, Wipes, Luma Sweep, Melts & Dirty Mixer)
    # =========================================================================
    {
        "name": 'Additive Flash Dissolve',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'High-energy additive bloom crossfade with S-curve punch easing',
        "params": {'mixMode': 0, 'mixBlend': 1, 'blendCurve': 0, 'easeCurve': 4},
    },
    {
        "name": 'Difference Phase Clash',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Midpoint difference blend inversion across outgoing and incoming clips',
        "params": {'mixMode': 0, 'mixBlend': 3, 'blendCurve': 0, 'easeCurve': 1},
    },
    {
        "name": 'Screen Bloom Dissolve',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Screen blend transition with gentle bleed melt and analog chroma lag',
        "params": {'mixMode': 0, 'mixBlend': 5, 'meltMode': 5, 'edgeAmt': 0.45, 'edgeHold': 0.45, 'edgeChroma': 0.4, 'easeCurve': 1},
    },
    {
        "name": 'Exclusion Analog Wash',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Smooth exclusion blend transition with classic analog midpoint wash',
        "params": {'mixMode': 0, 'mixBlend': 7, 'blendCurve': 0, 'easeCurve': 1},
    },
    {
        "name": 'XOR Logic Glitch',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Bitwise 8-bit XOR blend transition accented by dirty crossbar line dropouts',
        "params": {'mixMode': 0, 'mixBlend': 18, 'mixDirt': 0.35, 'mixDirtDrop': 0.4, 'easeCurve': 0},
    },
    {
        "name": 'Wrap Add Overdrive',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Modular wrap-add color rollover with bleed contour melt and chroma lag',
        "params": {'mixMode': 0, 'mixBlend': 17, 'meltMode': 5, 'edgeAmt': 0.55, 'edgeHold': 0.55, 'edgeChroma': 0.6, 'easeCurve': 4},
    },
    {
        "name": 'Luma Burn (Bright First)',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Highlights bleed through first via high-gain luma sweep and screen blend',
        "params": {'mixMode': 0, 'mixKey': 1, 'mixKeySoft': 0.22, 'mixKeyGain': 0.65, 'mixBlend': 5, 'easeCurve': 1},
    },
    {
        "name": 'Luma Shadow Pull (Dark First)',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Dark regions reveal the incoming shot first with a magenta key edge',
        "params": {'mixMode': 0, 'mixKey': 2, 'mixKeySoft': 0.22, 'mixKeyEdge': 0.25, 'mixKeyEdgeCol': 4, 'easeCurve': 1},
    },
    {
        "name": 'Liquid Seam Bleed',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Deterministic recursive 9-tap Sobel bleed melt with overlay blend and chroma lag',
        "params": {'mixMode': 0, 'meltMode': 5, 'edgeAmt': 1.1, 'edgeHold': 0.78, 'edgeWidth': 0.55, 'edgeChroma': 0.65, 'meltSoft': 0.35, 'mixBlend': 9, 'easeCurve': 1},
    },
    {
        "name": 'Wet Paint Drip Melt',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Directional recursive drip contour melt pulling bright history downward',
        "params": {'mixMode': 0, 'meltMode': 4, 'edgeAmt': 1.0, 'edgeHold': 0.82, 'edgeWidth': 0.45, 'edgeSwirl': 0.0, 'meltSoft': 0.3, 'edgeChroma': 0.45, 'easeCurve': 1},
    },
    {
        "name": 'Organic Island Meld',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Previous-frame luminance opens drifting islands with subtle zoom and hue spin',
        "params": {'mixMode': 0, 'meltMode': 3, 'edgeAmt': 0.95, 'edgeHold': 0.8, 'edgeWidth': 0.4, 'meltZoom': 0.2, 'meltHue': 0.15, 'meltSoft': 0.3, 'easeCurve': 1},
    },
    {
        "name": 'Feedback Spiral Dissolve',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Full-frame recursive swirl feedback trail with hue cycling and screen blend',
        "params": {'mixMode': 0, 'meltMode': 1, 'edgeAmt': 0.85, 'edgeHold': 0.82, 'edgeSwirl': 0.35, 'meltZoom': 0.25, 'meltHue': 0.25, 'meltSoft': 0.35, 'mixBlend': 5, 'easeCurve': 1},
    },
    {
        "name": 'Edge Smear Wipe',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Horizontal wipe whose moving seam smears and creeps via recursive feedback',
        "params": {'mixMode': 1, 'wipeSoft': 0.08, 'meltMode': 0, 'edgeAmt': 0.9, 'edgeHold': 0.85, 'edgeWidth': 0.5, 'edgeCreep': 0.6, 'edgeChroma': 0.5, 'easeCurve': 1},
    },
    {
        "name": 'Dirty Crossbar Cut',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Failing bench switcher with timebase knock, wrong-input snaps, and line dropouts',
        "params": {'mixMode': 0, 'mixDirt': 0.85, 'mixDirtRate': 0.55, 'mixDirtKnock': 0.6, 'mixDirtCut': 0.75, 'mixDirtDrop': 0.7, 'mixDirtNoise': 0.45, 'easeCurve': 0},
    },
    {
        "name": 'Clock Wipe Neon Border',
        "plugin": 'BENDR Transition',
        "category": 'BENDR - Transitions',
        "desc": 'Radial clock wipe with magenta bench-mixer edge border rule',
        "params": {'mixMode': 10, 'wipeBord': 0.55, 'wipeBordCol': 4, 'wipeSoft': 0.04, 'easeCurve': 1},
    },
]
