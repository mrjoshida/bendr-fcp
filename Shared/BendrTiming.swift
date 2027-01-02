// BendrTiming.swift — Pure Swift/CoreMedia effect-local shader time helpers (no FxPlug import).

import Foundation
import CoreMedia

enum BendrTiming {
    /// Wrap period in seconds keeping float32 shader hash functions well below 2^24 precision limits.
    static let wrapPeriodSeconds: Double = 256.0

    /// Returns elapsed seconds relative to effect start when finite, otherwise raw timeline seconds.
    static func effectLocalSeconds(nowSec: Double, startSec: Double?) -> Double {
        guard nowSec.isFinite else { return 0.0 }
        if let start = startSec, start.isFinite {
            return max(0.0, nowSec - start)
        }
        return nowSec
    }

    /// Wraps seconds strictly into [0, period) in Double before converting to Float.
    static func wrappedShaderTime(seconds: Double, period: Double = wrapPeriodSeconds) -> Float {
        guard seconds.isFinite, period.isFinite, period > 0.0 else { return 0.0 }
        let wrapped = seconds.truncatingRemainder(dividingBy: period)
        let pos = wrapped >= 0.0 ? wrapped : (wrapped + period)
        let f = Float(pos)
        return (f >= Float(period) || !f.isFinite) ? 0.0 : f
    }

    /// Computes effect-local time wrapped strictly into [0, period).
    static func localShaderTime(nowSec: Double, startSec: Double?, period: Double = wrapPeriodSeconds) -> Float {
        wrappedShaderTime(seconds: effectLocalSeconds(nowSec: nowSec, startSec: startSec), period: period)
    }
}

/// Wraps a single-clip filter's parameter snapshot with its effect start time so
/// renderDestinationImage can compute fresh per-frame time even when FCP caches pluginState.
struct BendrTimedState<P: Codable>: BendrParams {
    var params: P
    var effectStartSec: Double?

    func resolvedTiming(at renderTime: CMTime) -> (elapsedSec: Double, shaderTime: Float) {
        let elapsed = BendrTiming.effectLocalSeconds(
            nowSec: CMTimeGetSeconds(renderTime),
            startSec: effectStartSec
        )
        let shaderTime = BendrTiming.wrappedShaderTime(seconds: elapsed)
        return (elapsedSec: elapsed, shaderTime: shaderTime)
    }
}
