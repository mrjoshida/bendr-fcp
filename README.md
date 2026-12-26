# BENDR Effects for Final Cut Pro

Native FxPlug 4 plugin suite bringing [BENDR](https://github.com/mrjoshida/bendr)'s stateless, single-frame analog and glitch finishing stages directly into Final Cut Pro as one unified **`BENDR.app` + `BENDRService.pluginkit`** bundle with precompiled Metal shaders (`default.metallib`).

## Core 7 Stateless Plugins

These 7 plugins map cleanly to FxPlug 4's stateless single-frame `FxTileableEffect` model with zero cross-frame feedback hacks:

| Plugin | UUID | Description |
|--------|------|-------------|
| **BENDR Grade** | `F9A2B3C4-D5E6-4789-8A1B-2C3D4E5F6A78` | Full v39 color grade: exposure, levels, contrast, gamma, YIQ hue/vibrance/saturation, warmth/tint, channel swap/isolate, false color, Oklab spot threshold, 9 luma-sorted palettes, and Bayer/hash dithering |
| **BENDR Optics** | `F8A2B3C4-D5E6-4789-8A1B-2C3D4E5F6A77` | Lens chromatic aberration, anamorphic streaks, optical bloom, film halation, photochemical 35mm CMY grain, light leaks, dirty glass, and retro camcorder HUD |
| **BENDR CRT** | `B4C2D1E0-4567-4890-ABCD-EF0123456781` | CRT monitor scanlines, aperture grille/slot/triad shadow masks, screen curvature, bezel, 35mm CMY grain, and Frame Guard (Free / Protected / Strict) |
| **BENDR VHS** | `B4C2D1E0-4567-4890-ABCD-EF0123456780` | VHS tape degradation, per-scanline PLL sync tear/jitter, NTSC composite chroma bleed, dot crawl, dropouts, and multi-generation loss |
| **BENDR Colour** | `C1A2B3C4-D5E6-4789-8A1B-2C3D4E5F6A78` | Video-mixer color processing, bent enhancer isolines, differentiators, rainbow colorizer, RGB split, solarize, and posterize |
| **BENDR Corrupt** | `C3A2B3C4-D5E6-4789-8A1B-2C3D4E5F6A7A` | Pixel sorting, macroblock shift, 8x8 DCT quantization crush, halftone dot matrix, and FM warp |
| **BENDR Signal Lab** | `F4A2B3C4-D5E6-4789-8A1B-2C3D4E5F6A73` | NTSC crosstalk, FM carrier modulation, slitscan, PNG filter avalanche, 1-bit Bayer dither, moire, and snow |

Stateful/temporal BENDR stages (Feedback, Flow, Melt, Scan, multi-channel Mixer, Codec Mosh, live modulation routes) stay in headless [bendr](https://github.com/mrjoshida/bendr) (`--float16 --out-prores`, `--fcpxml-cuts`) where true GPU frame memory and multi-channel routing run at 100% fidelity.

## Requirements

- **macOS 13.0+** (Apple Silicon or Intel)
- **Xcode 16+** with Metal Toolchain (`xcodebuild -downloadComponent MetalToolchain`)
- **Final Cut Pro** (provides `FxPlug.framework` and `PluginManager.framework`, embedded into `BENDRService.pluginkit`)
- **XcodeGen** (`brew install xcodegen`)

## Building, Packaging & Registration

Build the unified `BENDR.app` + `BENDRService.pluginkit`, install it to `~/Applications/BENDR/BENDR.app`, register with macOS PlugInKit, and install all Motion Templates in one command:

```bash
cd bendr-fcp
bash Scripts/package.sh
```

Verify PlugInKit registration, ObjC FxPlug 4 protocol ABI, embedded frameworks, and GPU pipeline loading from the shipped `default.metallib`:

```bash
pluginkit -m -v -i com.bendr.fxplug.service
swift Scripts/test_fxplug_host.swift
```

## Automated Testing & Verification

```bash
cd bendr-fcp
bash Scripts/run_suite.sh
# Or stage templates to a temp directory:
bash Scripts/run_suite.sh --out-dir /tmp/bendr-templates
```

The suite validates:
1. Real Apple `xcrun metal` + `metallib` compilation and linking (`Scripts/verify_metal.sh`)
2. Byte-for-byte Swift-to-Metal parameter struct ABI layout across all 7 plugins (`Scripts/test_struct_alignments.swift`)
3. Live GPU compute execution and v39 functional checks (`Scripts/headless_render_test.swift`)
4. 1080p visual snapshot verification (`Scripts/render_snapshots.swift`)
5. Motion Template `.moef` generation (`Scripts/make_templates.py`)

## Architecture

- **Single unified wrapper + XPC:** `BENDR.app` embeds one `BENDRService.pluginkit` bundle (`WRAPPER_EXTENSION = pluginkit`) declaring all 7 plugins in `ProPlugPlugInList`, sharing one cached precompiled `default.metallib` and one `BendrMetalContext` per GPU.
- **Self-contained frameworks:** `FxPlug.framework` and `PluginManager.framework` are embedded inside `BENDRService.pluginkit/Contents/Frameworks/` (`@executable_path/../Frameworks`).
- **Zero-copy IOSurface Metal compute:** All 7 plugins process `FxImageTile` IOSurface textures directly via Metal compute kernels.

## License

Same license as the BENDR source project.
