// BENDRTransitionParams.swift: Parameter declarations, GPU struct, and FxPlug state model for BENDR Transition

import Foundation
import CoreMedia
import FxPlug

struct TransitionParams: Codable {
    // Transition, blend, and alpha law (5 floats)
    var abMix: Float = 0.5          // Transition progress (0..1)
    var mixMode: Float = 0.0        // 0=Cross Dissolve, 1..12=Wipes, 13..16=Slides, 17..20=Stretches
    var mixBlend: Float = 0.0       // 0..23 matching BendrBlends.metal
    var blendCurve: Float = 0.0     // 0=Transition (A->Blend->B), 1=Mixer Hold (A->Blend)
    var mixAlphaLaw: Float = 1.0    // 0=Classic Peak, 1=Linear Alpha

    // Wipe geometry (8 floats)
    var wipeSoft: Float = 0.03      // Edge softness (0..1)
    var wipeDetail: Float = 0.3     // Blinds/checker/noise frequency (0..1)
    var wipeX: Float = 0.0          // Wipe center X (-1..1)
    var wipeY: Float = 0.0          // Wipe center Y (-1..1)
    var wipeInv: Float = 0.0        // Invert wipe field (0/1)
    var wipeBord: Float = 0.0       // Colored border width along wipe seam (0..1)
    var wipeBordCol: Float = 0.0    // Normalized bench-mixer border color (0..1)
    var wipeRep: Float = 1.0        // Multi-tiling repeat count (1..4)

    // Keyer and luma sweep (11 floats)
    var mixKey: Float = 0.0         // 0=Off, 1=Luma Sweep Bright, 2=Luma Sweep Dark, 3=Luma White, 4=Luma Black, 5=Chroma
    var mixKeySrc: Float = 0.0      // 0=Incoming (B), 1=Outgoing (A)
    var mixKeyThresh: Float = 0.5   // Keyer threshold (0..1)
    var mixKeySoft: Float = 0.2     // Keyer / sweep softness (0.01..1)
    var mixKeyHue: Float = 0.33     // Target chroma hue (0..1)
    var mixKeyInv: Float = 0.0      // Invert key matte (0/1)
    var mixKeyGain: Float = 0.5     // Matte contrast gain (0..1)
    var mixKeyDens: Float = 1.0     // Matte density (0..1)
    var mixKeyEdge: Float = 0.0     // Key edge outline width (0..1)
    var mixKeyEdgeCol: Float = 0.0  // Normalized key outline color (0..1)
    var mixKeyShadow: Float = 0.0   // Key drop shadow intensity (0..1)

    // Recursive BENDR melts (11 floats: exact mix.frag.glsl modes 0..5)
    var meltMode: Float = 0.0       // 0=Edge, 1=Frame, 2=Motion, 3=Meld, 4=Drip, 5=Bleed
    var edgeAmt: Float = 0.0        // Melt amount (0..2)
    var edgeHold: Float = 0.0       // Feedback hold (0..1.5)
    var edgeWidth: Float = 0.35     // Band / contour width (0..1)
    var edgeCreep: Float = 0.0      // Creep toward outgoing side (0..1)
    var edgeSwirl: Float = 0.0      // Rotation / drip angle (-1..1)
    var meltZoom: Float = 0.0       // Feedback zoom per frame (-1..1)
    var meltSoft: Float = 0.25      // 5-tap softening per pass (0..1)
    var edgeChroma: Float = 0.0     // YIQ chroma bleed lag (0..1)
    var meltHue: Float = 0.0        // YIQ hue spin per pass (-1..1)
    var hasPrev: Float = 0.0        // 1.0 when prevTex holds previous transition frame

    // Dirty mixer crossbar glitches (6 floats, stateless time-hash driven)
    var mixDirt: Float = 0.0        // Fault event probability & decay (0..1)
    var mixDirtRate: Float = 0.35   // Fault event clock rate (0..1)
    var mixDirtKnock: Float = 0.4   // Timebase knock horizontal shear (0..1)
    var mixDirtCut: Float = 0.5     // Crossbar wrong-input snap cuts (0..1)
    var mixDirtDrop: Float = 0.45   // Dropped scanline bands (0..1)
    var mixDirtNoise: Float = 0.35  // Switching transient RF grain (0..1)

    // Time (1 float -> total 42 floats = 168 bytes) + resolution (offset 168, size 8 -> total 176 bytes)
    var time: Float = 0.0
    var res: SIMD2<Float> = SIMD2<Float>(1920.0, 1080.0)
}

struct TransitionState: BendrParams {
    var gpu: TransitionParams = TransitionParams()
    var hasTiming: Bool = false
    var effectStartVal: Int64 = 0
    var effectStartScale: Int32 = 1
    var effectDurVal: Int64 = 0
    var effectDurScale: Int32 = 1
    var frameDurVal: Int64 = 1
    var frameDurScale: Int32 = 30
    var easeCurve: Int32 = 1
    var manualMode: Bool = false
    var manualAbMix: Float = 0.5
    var lookbackSteps: Int32 = 0

    var effectStartCMTime: CMTime {
        CMTime(value: effectStartVal, timescale: max(effectStartScale, 1))
    }

    var effectDurationCMTime: CMTime {
        CMTime(value: effectDurVal, timescale: max(effectDurScale, 1))
    }

    var frameDurationCMTime: CMTime {
        if frameDurVal > 0 && frameDurScale > 0 {
            return CMTime(value: frameDurVal, timescale: frameDurScale)
        }
        return CMTime(value: 1, timescale: 30)
    }

    static func applyEase(_ rawT: Double, curve: Int32) -> Double {
        let t = min(max(rawT, 0.0), 1.0)
        switch curve {
        case 1: // Ease In / Out
            return t * t * (3.0 - 2.0 * t)
        case 2: // Ease In
            return t * t
        case 3: // Ease Out
            return 1.0 - (1.0 - t) * (1.0 - t)
        case 4: // S-Curve Punch (smootherstep)
            return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
        default: // 0: Linear
            return t
        }
    }

    func resolvedAbMix(atTimeSec nowSec: Double) -> Float {
        if manualMode || !hasTiming {
            return min(max(manualAbMix, 0.0), 1.0)
        }
        let startSec = CMTimeGetSeconds(effectStartCMTime)
        let durSec = CMTimeGetSeconds(effectDurationCMTime)
        if durSec.isFinite && durSec > 1e-6 && startSec.isFinite && nowSec.isFinite {
            let rawT = min(max((nowSec - startSec) / durSec, 0.0), 1.0)
            return Float(Self.applyEase(rawT, curve: easeCurve))
        }
        return min(max(manualAbMix, 0.0), 1.0)
    }
}

enum TransitionParamID: UInt32 {
    // Internal image well wired to Transition B in .motr (not published in Inspector)
    case transitionB    = 9200

    // Group 1: Transition & Blend
    case mixMode        = 9201
    case mixBlend       = 9202
    case blendCurve     = 9203
    case easeCurve      = 9204
    case manualProgress = 9205
    case abMix          = 9206
    case mixAlphaLaw    = 9207

    // Group 2: Wipe Geometry
    case wipeSoft       = 9210
    case wipeDetail     = 9211
    case wipeX          = 9212
    case wipeY          = 9213
    case wipeInv        = 9214
    case wipeBord       = 9215
    case wipeBordCol    = 9216
    case wipeRep        = 9217

    // Group 3: Keyer & Luma Sweep
    case mixKey         = 9220
    case mixKeySrc      = 9221
    case mixKeyThresh   = 9222
    case mixKeySoft     = 9223
    case mixKeyHue      = 9224
    case mixKeyInv      = 9225
    case mixKeyGain     = 9226
    case mixKeyDens     = 9227
    case mixKeyEdge     = 9228
    case mixKeyEdgeCol  = 9229
    case mixKeyShadow   = 9230

    // Group 4: Recursive Melts (bounded lookback unroll)
    case meltMode       = 9231
    case edgeAmt        = 9232
    case edgeHold       = 9233
    case edgeWidth      = 9234
    case edgeCreep      = 9235
    case edgeSwirl      = 9236
    case meltZoom       = 9237
    case meltSoft       = 9238
    case edgeChroma     = 9239
    case meltHue        = 9240

    // Group 5: Dirty Mixer
    case mixDirt        = 9241
    case mixDirtRate    = 9242
    case mixDirtKnock   = 9243
    case mixDirtCut     = 9244
    case mixDirtDrop    = 9245
    case mixDirtNoise   = 9246
}
