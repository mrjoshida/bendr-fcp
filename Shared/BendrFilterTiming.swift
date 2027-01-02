// BendrFilterTiming.swift — FxTimingAPI_v4 bridge for effect-local shader time across all filters.

import Foundation
import CoreMedia
import FxPlug

enum BendrFilterTiming {
    /// Returns the validated effect start time in seconds when FxTimingAPI_v4 reports a numeric finite range.
    static func effectStartSeconds(apiManager: PROAPIAccessing) -> Double? {
        guard let timingApi = apiManager.api(for: FxTimingAPI_v4.self) as? FxTimingAPI_v4 else {
            return nil
        }
        var startT = CMTime.invalid
        var durT = CMTime.invalid
        timingApi.startTime(forEffect: &startT)
        timingApi.durationTime(forEffect: &durT)

        let s = CMTimeGetSeconds(startT)
        let d = CMTimeGetSeconds(durT)
        if startT.isNumeric && durT.isNumeric
            && startT.timescale > 0 && durT.timescale > 0
            && s.isFinite && d.isFinite && d > 1e-6 {
            return s
        }
        return nil
    }

    /// Resolves effect-local elapsed seconds and [0, 256)-wrapped shader time via FxTimingAPI_v4.
    static func resolve(apiManager: PROAPIAccessing, renderTime: CMTime) -> (elapsedSec: Double, shaderTime: Float) {
        let startSec = effectStartSeconds(apiManager: apiManager)
        let elapsed = BendrTiming.effectLocalSeconds(nowSec: CMTimeGetSeconds(renderTime), startSec: startSec)
        let shaderTime = BendrTiming.wrappedShaderTime(seconds: elapsed)
        return (elapsedSec: elapsed, shaderTime: shaderTime)
    }

    static func localShaderTime(apiManager: PROAPIAccessing, renderTime: CMTime) -> Float {
        resolve(apiManager: apiManager, renderTime: renderTime).shaderTime
    }
}
