// BENDRTransitionAlignment.swift — Pure-Swift channel tile alignment and fallback helpers

import Foundation
import CoreMedia

struct TransitionTileCandidate<T> {
    let item: T
    let mediaTime: CMTime
    let hasError: Bool
}

enum TransitionStepAlignment {
    /// Aligns raw tiles for a single source channel (A or B) against requested stepTimes.
    /// Expects `rawTiles` to preserve errored slots (`hasError == true`) rather than pre-filtering them.
    static func alignChannelSteps<T>(
        rawTiles: [TransitionTileCandidate<T>],
        stepTimes: [CMTime],
        toleranceSec: Double
    ) -> [T?] {
        let totalSteps = stepTimes.count
        guard totalSteps > 0 else { return [] }
        guard !rawTiles.isEmpty else { return Array(repeating: nil, count: totalSteps) }

        // Rule 1: Positional 1:1 mapping when host returned one slot per requested step
        // (assumes the host preserves per-channel request order so slipped clips stay aligned 1:1).
        // Handles slipped/trimmed clips, still images with errored history, and offset clips
        // whose current frame errored without pulling stale media.
        if rawTiles.count == totalSteps {
            return rawTiles.map { $0.hasError ? nil : $0.item }
        }

        let validTiles = rawTiles.filter { !$0.hasError }
        guard !validTiles.isEmpty else {
            return Array(repeating: nil, count: totalSteps)
        }

        // Rule 2: Still-image constant-mediaTime collapse when multiple valid tiles share the same timestamp
        // and the final raw slot did not fail (never resurrect stale media over an errored current frame).
        if validTiles.count >= 2 && rawTiles[rawTiles.count - 1].hasError == false {
            var minSec = Double.greatestFiniteMagnitude
            var maxSec = -Double.greatestFiniteMagnitude
            var allFinite = true
            for tile in validTiles {
                let mt = tile.mediaTime
                guard mt.isValid && !mt.isIndefinite else {
                    allFinite = false
                    break
                }
                let sec = CMTimeGetSeconds(mt)
                guard sec.isFinite else {
                    allFinite = false
                    break
                }
                if sec < minSec { minSec = sec }
                if sec > maxSec { maxSec = sec }
            }
            if allFinite && (maxSec - minSec) <= 1e-6 {
                return Array(repeating: validTiles[validTiles.count - 1].item, count: totalSteps)
            }
        }

        // Rule 3: Strict 1-to-1 monotonic timestamp matching (no tile reuse across steps).
        // Sort validTiles stably by finite mediaTime so omitted-and-reordered host responses stay matched.
        let sortedValid = validTiles.enumerated().sorted { lhs, rhs in
            let lmt = lhs.element.mediaTime
            let rmt = rhs.element.mediaTime
            let lOk = lmt.isValid && !lmt.isIndefinite && CMTimeGetSeconds(lmt).isFinite
            let rOk = rmt.isValid && !rmt.isIndefinite && CMTimeGetSeconds(rmt).isFinite
            if lOk && rOk {
                let ls = CMTimeGetSeconds(lmt)
                let rs = CMTimeGetSeconds(rmt)
                if ls != rs { return ls < rs }
                return lhs.offset < rhs.offset
            }
            if lOk != rOk { return lOk }
            return lhs.offset < rhs.offset
        }.map(\.element)

        var matched = Array<T?>(repeating: nil, count: totalSteps)
        var anyTimestampMatch = false
        var nextMinIdx = 0

        for (stepIndex, targetTime) in stepTimes.enumerated() {
            guard targetTime.isValid && !targetTime.isIndefinite else { continue }
            let targetSec = CMTimeGetSeconds(targetTime)
            guard targetSec.isFinite else { continue }
            guard nextMinIdx < sortedValid.count else { break }

            var bestIdx: Int?
            var bestDelta = Double.greatestFiniteMagnitude
            for j in nextMinIdx..<sortedValid.count {
                let mt = sortedValid[j].mediaTime
                guard mt.isValid && !mt.isIndefinite else { continue }
                let sec = CMTimeGetSeconds(mt)
                guard sec.isFinite else { continue }
                let delta = abs(sec - targetSec)
                if delta <= toleranceSec && delta < bestDelta {
                    bestDelta = delta
                    bestIdx = j
                }
            }
            if let chosen = bestIdx {
                matched[stepIndex] = sortedValid[chosen].item
                nextMinIdx = chosen + 1
                anyTimestampMatch = true
            }
        }

        // Rule 4: Single collapsed valid tile fallback when host collapsed the request
        // and the final raw slot did not fail.
        if !anyTimestampMatch && validTiles.count == 1 && rawTiles[rawTiles.count - 1].hasError == false {
            matched[totalSteps - 1] = validTiles[0].item
        }

        return matched
    }

    /// Resolves a missing step entry for a single channel without pulling stale media when the
    /// current (final) frame is absent (single-clip intro/outro or errored current frame).
    static func resolveFallback<T>(in raw: [T?], at index: Int, missingFallback: T) -> T {
        guard !raw.isEmpty && index >= 0 && index < raw.count else {
            return missingFallback
        }
        let lastIdx = raw.count - 1
        if raw[lastIdx] == nil {
            return missingFallback
        }
        if let direct = raw[index] {
            return direct
        }
        if index < lastIdx {
            for j in (index + 1)...lastIdx {
                if let candidate = raw[j] { return candidate }
            }
        }
        return missingFallback
    }
}
