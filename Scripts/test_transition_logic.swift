// test_transition_logic.swift — Santa-safe pure-Swift unit tests for real production
// TransitionStepAlignment, TransitionState, and BendrTexturePool (pipes sources to `swift -`).

import Foundation

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0])
let rootURL = scriptURL.deletingLastPathComponent().deletingLastPathComponent()

let productionFiles = [
    "Shared/BendrPluginState.swift",
    "Shared/BendrTiming.swift",
    "Shared/BendrTexturePool.swift",
    "BENDRTransitionService/BENDRTransitionParams.swift",
    "BENDRTransitionService/BENDRTransitionAlignment.swift",
]

var combined = "import Foundation\nimport CoreMedia\nimport Metal\n\n"
for rel in productionFiles {
    let url = rootURL.appendingPathComponent(rel)
    guard let text = try? String(contentsOf: url, encoding: .utf8) else {
        print("❌ Failed to read \(rel)")
        exit(1)
    }
    // Strip top-level duplicate imports so concatenated source compiles as one unit
    let stripped = text
        .split(separator: "\n", omittingEmptySubsequences: false)
        .filter { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            return t != "import Foundation" && t != "import CoreMedia" && t != "import Metal"
        }
        .joined(separator: "\n")
    combined += "// --- \(rel) ---\n" + stripped + "\n\n"
}

let testHarness = #"""
// --- Unit Test Harness ---
var passCount = 0
var failCount = 0

func expect(_ condition: Bool, _ label: String, _ detail: String = "") {
    if condition {
        print("  ✅ \(label)" + (detail.isEmpty ? "" : " (\(detail))"))
        passCount += 1
    } else {
        print("  ❌ \(label)" + (detail.isEmpty ? "" : " (\(detail))"))
        failCount += 1
    }
}

func makeTime(_ sec: Double, scale: Int32 = 2400) -> CMTime {
    CMTime(value: Int64((sec * Double(scale)).rounded()), timescale: scale)
}

func makeFrame(_ frame: Int, fps: Int32 = 24) -> CMTime {
    CMTime(value: Int64(frame), timescale: fps)
}

print("==================================================")
print("🧪 BENDR Transition Logic & Texture Pool Unit Tests")
print("==================================================")

let stepTimes = (10...14).map { makeFrame($0) }
let tol = 0.55 / 24.0

// 1. Exact count normal
let normalRaw = (10...14).map { TransitionTileCandidate(item: $0, mediaTime: makeFrame($0), hasError: false) }
let normalOut = TransitionStepAlignment.alignChannelSteps(rawTiles: normalRaw, stepTimes: stepTimes, toleranceSec: tol)
expect(normalOut == [10, 11, 12, 13, 14], "alignChannelSteps: normal exact count", "\(normalOut)")

// 2. Slipped/trimmed clip (mt = 12..16 while stepTimes = 10..14)
let slippedRaw = (12...16).map { TransitionTileCandidate(item: $0, mediaTime: makeFrame($0), hasError: false) }
let slippedOut = TransitionStepAlignment.alignChannelSteps(rawTiles: slippedRaw, stepTimes: stepTimes, toleranceSec: tol)
expect(slippedOut == [12, 13, 14, 15, 16], "alignChannelSteps: slipped clip stays monotonic 1:1", "\(slippedOut)")

// 3a. Still image (mt = 0) with 1 errored historical tile (5 slots preserved)
let stillErrSlots = [
    TransitionTileCandidate(item: "b0", mediaTime: makeFrame(0), hasError: true),
    TransitionTileCandidate(item: "b1", mediaTime: makeFrame(0), hasError: false),
    TransitionTileCandidate(item: "b2", mediaTime: makeFrame(0), hasError: false),
    TransitionTileCandidate(item: "b3", mediaTime: makeFrame(0), hasError: false),
    TransitionTileCandidate(item: "b4", mediaTime: makeFrame(0), hasError: false),
]
let stillErrOut = TransitionStepAlignment.alignChannelSteps(rawTiles: stillErrSlots, stepTimes: stepTimes, toleranceSec: tol)
expect(stillErrOut == [nil, "b1", "b2", "b3", "b4"], "alignChannelSteps: still image with errored slot keeps current frame", "\(stillErrOut)")

// 3b. Still image (mt = 0) with 1 omitted tile (4 valid slots)
let stillOmitted = (1...4).map { TransitionTileCandidate(item: "b\($0)", mediaTime: makeFrame(0), hasError: false) }
let stillOmittedOut = TransitionStepAlignment.alignChannelSteps(rawTiles: stillOmitted, stepTimes: stepTimes, toleranceSec: tol)
expect(stillOmittedOut == ["b4", "b4", "b4", "b4", "b4"], "alignChannelSteps: still image constant mediaTime collapse", "\(stillOmittedOut)")

// 3c. Still image with omitted slot AND errored final slot must NOT resurrect stale media
let stillErrTail = [
    TransitionTileCandidate(item: "b1", mediaTime: makeFrame(0), hasError: false),
    TransitionTileCandidate(item: "b2", mediaTime: makeFrame(0), hasError: false),
    TransitionTileCandidate(item: "b3", mediaTime: makeFrame(0), hasError: false),
    TransitionTileCandidate(item: "b4", mediaTime: makeFrame(0), hasError: true),
]
let stillErrTailOut = TransitionStepAlignment.alignChannelSteps(rawTiles: stillErrTail, stepTimes: stepTimes, toleranceSec: tol)
expect(stillErrTailOut[4] == nil, "alignChannelSteps: still image omitted slot + errored tail stays nil", "\(stillErrTailOut)")

// 4a. Offset clip (+10s) with current frame errored (5 slots preserved) -> last MUST be nil
let offsetErrSlots = [
    TransitionTileCandidate(item: 100, mediaTime: makeTime(10.0), hasError: false),
    TransitionTileCandidate(item: 101, mediaTime: makeTime(10.0 + 1.0/24.0), hasError: false),
    TransitionTileCandidate(item: 102, mediaTime: makeTime(10.0 + 2.0/24.0), hasError: false),
    TransitionTileCandidate(item: 103, mediaTime: makeTime(10.0 + 3.0/24.0), hasError: false),
    TransitionTileCandidate(item: 104, mediaTime: makeTime(10.0 + 4.0/24.0), hasError: true),
]
let offsetErrOut = TransitionStepAlignment.alignChannelSteps(rawTiles: offsetErrSlots, stepTimes: stepTimes, toleranceSec: tol)
expect(offsetErrOut[4] == nil && offsetErrOut[3] == 103, "alignChannelSteps: offset clip errored current frame stays nil", "\(offsetErrOut)")

// 4b. Offset clip (+10s) with current frame omitted (4 valid slots, mt does not match stepTimes) -> last MUST be nil
let offsetOmitted = (0..<4).map { TransitionTileCandidate(item: 100 + $0, mediaTime: makeTime(10.0 + Double($0)/24.0), hasError: false) }
let offsetOmittedOut = TransitionStepAlignment.alignChannelSteps(rawTiles: offsetOmitted, stepTimes: stepTimes, toleranceSec: tol)
expect(offsetOmittedOut[4] == nil, "alignChannelSteps: offset clip omitted frame never pulls stale t-1", "\(offsetOmittedOut)")

// 5. Partial timeline-matching clip (1-to-1 monotonic, no tile reuse)
let partialRaw = [
    TransitionTileCandidate(item: 10, mediaTime: makeFrame(10), hasError: false),
    TransitionTileCandidate(item: 12, mediaTime: makeFrame(12), hasError: false),
    TransitionTileCandidate(item: 14, mediaTime: makeFrame(14), hasError: false),
]
let partialOut = TransitionStepAlignment.alignChannelSteps(rawTiles: partialRaw, stepTimes: stepTimes, toleranceSec: tol)
expect(partialOut == [10, nil, 12, nil, 14], "alignChannelSteps: partial monotonic 1:1 without reuse", "\(partialOut)")

// 5b. Omitted AND reordered partial slots (Rule 3 stably sorts by mediaTime)
let reorderedRaw = [
    TransitionTileCandidate(item: 14, mediaTime: makeFrame(14), hasError: false),
    TransitionTileCandidate(item: 12, mediaTime: makeFrame(12), hasError: false),
    TransitionTileCandidate(item: 10, mediaTime: makeFrame(10), hasError: false),
    TransitionTileCandidate(item: 13, mediaTime: makeFrame(13), hasError: false),
]
let reorderedOut = TransitionStepAlignment.alignChannelSteps(rawTiles: reorderedRaw, stepTimes: stepTimes, toleranceSec: tol)
expect(reorderedOut == [10, nil, 12, 13, 14], "alignChannelSteps: omitted + reordered slots still match", "\(reorderedOut)")

// 6. Single collapsed valid tile fallback (e.g. host returns 1 frame with no error)
let singleTile = [TransitionTileCandidate(item: 99, mediaTime: makeTime(10.0), hasError: false)]
let singleOut = TransitionStepAlignment.alignChannelSteps(rawTiles: singleTile, stepTimes: stepTimes, toleranceSec: tol)
expect(singleOut == [nil, nil, nil, nil, 99], "alignChannelSteps: single valid collapsed tile lands on final step", "\(singleOut)")

// 7. resolveFallback behavior
let missingCurrent: [Int?] = [1, 2, 3, nil]
let missingCurrentResolved = (0..<4).map { TransitionStepAlignment.resolveFallback(in: missingCurrent, at: $0, missingFallback: -1) }
expect(missingCurrentResolved == [-1, -1, -1, -1], "resolveFallback: missing current frame never pulls stale media", "\(missingCurrentResolved)")

let missingHistory: [Int?] = [1, nil, 3, nil, 5]
expect(TransitionStepAlignment.resolveFallback(in: missingHistory, at: 1, missingFallback: -1) == 3, "resolveFallback: prefers nearest later valid frame")
expect(TransitionStepAlignment.resolveFallback(in: missingHistory, at: 3, missingFallback: -1) == 5, "resolveFallback: picks final valid frame when step before end missing")

// 8. TransitionState timing, easing, lookback, and time wrapping
var st = TransitionState()
st.hasTiming = true
st.effectStartVal = 0; st.effectStartScale = 24
st.effectDurVal = 10; st.effectDurScale = 24
st.frameDurVal = 1; st.frameDurScale = 24
st.easeCurve = 0 // Linear
let midAb = st.resolvedAbMix(atTimeSec: 4.0 / 24.0)
expect(abs(midAb - (5.0 / 11.0)) < 1e-4, "TransitionState.resolvedAbMix symmetric (i+1)/(N+1)", String(format: "%.4f", midAb))
expect(st.resolvedAbMix(atTimeSec: -1.0 / 24.0) == 0.0, "TransitionState.resolvedAbMix clamps <= start to 0")
expect(st.resolvedAbMix(atTimeSec: 10.0 / 24.0) == 1.0, "TransitionState.resolvedAbMix clamps >= end to 1")
var curvesOk = true
for c in Int32(0)...Int32(4) {
    var prev = TransitionState.applyEase(0.0, curve: c)
    if abs(prev) > 1e-6 { curvesOk = false }
    for step in 1...20 {
        let cur = TransitionState.applyEase(Double(step) / 20.0, curve: c)
        if cur < prev - 1e-9 || cur < -1e-6 || cur > 1.0 + 1e-6 { curvesOk = false }
        prev = cur
    }
    if abs(prev - 1.0) > 1e-6 { curvesOk = false }
}
expect(curvesOk, "TransitionState.applyEase endpoints & 21-point monotonicity for curves 0..4")

st.manualMode = true; st.manualAbMix = 0.73
expect(abs(st.resolvedAbMix(atTimeSec: 0.0) - 0.73) < 1e-5, "TransitionState.resolvedAbMix honors manualMode")

st.manualMode = false
st.effectStartVal = 3600; st.effectStartScale = 1
let tLocalTimed = st.localShaderTime(atTimeSec: 3600.0 + 300.5)
expect(tLocalTimed >= 0.0 && tLocalTimed < 256.0 && abs(tLocalTimed - 44.5) < 1e-4, "TransitionState.localShaderTime wraps timed 3600s+ in [0,256)", "\(tLocalTimed)")
st.hasTiming = false
let tLocalUntimed = st.localShaderTime(atTimeSec: 3600.0)
let tLocalNeg = st.localShaderTime(atTimeSec: -1.0 / 30.0)
let tLocalTinyNeg = st.localShaderTime(atTimeSec: -1e-8)
let tLocalNaN = st.localShaderTime(atTimeSec: .nan)
expect(tLocalUntimed >= 0.0 && tLocalUntimed < 256.0 && abs(tLocalUntimed - 16.0) < 1e-4, "TransitionState.localShaderTime wraps untimed 3600s in [0,256)", "\(tLocalUntimed)")
expect(tLocalNeg >= 0.0 && tLocalNeg < 256.0, "TransitionState.localShaderTime wraps negative lookback in [0,256)", "\(tLocalNeg)")
expect(tLocalTinyNeg >= 0.0 && tLocalTinyNeg < 256.0, "TransitionState.localShaderTime wraps tiny negative strictly inside [0,256)", "\(tLocalTinyNeg)")
expect(tLocalNaN == 0.0, "TransitionState.localShaderTime guards NaN")

// 8b. Shared BendrTiming helpers (used by all 7 single-clip filters and BENDR Transition)
expect(abs(BendrTiming.effectLocalSeconds(nowSec: 3669.5, startSec: 3669.0) - 0.5) < 1e-9, "BendrTiming.effectLocalSeconds computes offset relative to effect start")
expect(BendrTiming.effectLocalSeconds(nowSec: 3668.0, startSec: 3669.0) == 0.0, "BendrTiming.effectLocalSeconds clamps pre-start to 0")
expect(abs(BendrTiming.effectLocalSeconds(nowSec: 3669.5, startSec: nil) - 3669.5) < 1e-9, "BendrTiming.effectLocalSeconds falls back to raw time when untimed")
expect(BendrTiming.effectLocalSeconds(nowSec: .nan, startSec: 1.0) == 0.0, "BendrTiming.effectLocalSeconds guards NaN nowSec")
expect(abs(BendrTiming.localShaderTime(nowSec: 3669.5, startSec: 3669.0) - 0.5) < 1e-5, "BendrTiming.localShaderTime matches 0.5s at 01:01:09.5 with start=3669s")
expect(abs(BendrTiming.localShaderTime(nowSec: 3669.5, startSec: nil) - 85.5) < 1e-4, "BendrTiming.localShaderTime wraps untimed 3669.5s to 85.5s")
expect(BendrTiming.wrappedShaderTime(seconds: 256.0) == 0.0, "BendrTiming.wrappedShaderTime wraps exact 256.0 to 0.0")
let wrappedTinyNeg = BendrTiming.wrappedShaderTime(seconds: -1e-8)
expect(wrappedTinyNeg >= 0.0 && wrappedTinyNeg < 256.0, "BendrTiming.wrappedShaderTime wraps tiny negative strictly into [0,256)")
expect(BendrTiming.wrappedShaderTime(seconds: .infinity) == 0.0 && BendrTiming.wrappedShaderTime(seconds: 10.0, period: 0.0) == 0.0, "BendrTiming.wrappedShaderTime guards non-finite and zero period")

struct MockFilterParams: Codable { var time: Float = 0.0; var gain: Float = 1.5 }
let encodedTimed = try? BendrTimedState(params: MockFilterParams(time: 0.0, gain: 2.25), effectStartSec: 1.0).encode()
if let data = encodedTimed, let decoded = try? BendrTimedState<MockFilterParams>.decode(from: data) {
    let t0 = decoded.resolvedTiming(at: CMTime(value: 24, timescale: 24)).shaderTime
    let t8 = decoded.resolvedTiming(at: CMTime(value: 32, timescale: 24)).shaderTime
    let t33 = decoded.resolvedTiming(at: CMTime(value: 57, timescale: 24)).shaderTime
    expect(
        decoded.params.gain == 2.25 && abs(t0 - 0.0) < 1e-5 && abs(t8 - (8.0 / 24.0)) < 1e-4 && abs(t33 - (33.0 / 24.0)) < 1e-4,
        "BendrTimedState animates per-frame time from cached pluginState",
        String(format: "t0=%.3f t8=%.3f t33=%.3f", t0, t8, t33)
    )
} else {
    expect(false, "BendrTimedState encode/decode round-trip")
}

expect(TransitionState.effectiveMaxLookback(frameDurationSec: 1.0/24.0) == 12, "effectiveMaxLookback 24fps == 12")
expect(TransitionState.effectiveMaxLookback(frameDurationSec: 1.0/30.0) == 15, "effectiveMaxLookback 30fps == 15")
expect(TransitionState.effectiveMaxLookback(frameDurationSec: 1.0/60.0) == 18, "effectiveMaxLookback 60fps == 18")

st.hasTiming = true; st.effectStartVal = 10; st.effectStartScale = 24; st.lookbackSteps = 5
let clampedTimes = st.chronologicalStepTimes(endingAt: makeFrame(12))
expect(clampedTimes.count == 6 && CMTimeCompare(clampedTimes[0], makeFrame(10)) == 0 && CMTimeCompare(clampedTimes[5], makeFrame(12)) == 0, "chronologicalStepTimes clamps oldest to startT")

// 9. BendrTexturePool: 4K DCI pooling, 8K rejection, usage matching, count/byte eviction, drain
if let device = MTLCreateSystemDefaultDevice() {
    let pool = BendrTexturePool()
    if let dci1 = pool.acquireFloat16(device: device, width: 4096, height: 2160),
       let dci2 = pool.acquireFloat16(device: device, width: 4096, height: 2160),
       let dci3 = pool.acquireFloat16(device: device, width: 4096, height: 2160) {
        pool.release(dci1)
        pool.release(dci2)
        expect(pool.count == 2, "BendrTexturePool pools 2x 4K DCI RGBA16F (135 MiB <= 144 MiB)", "count=\(pool.count)")
        pool.release(dci3)
        expect(pool.count == 2, "BendrTexturePool FIFO byte-budget evicts oldest 4K DCI (202.5 > 144 MiB)", "count=\(pool.count)")
    } else {
        expect(false, "BendrTexturePool allocated 4K DCI textures")
    }
    pool.drain()
    expect(pool.count == 0, "BendrTexturePool drain clears count to 0")

    if let uhd8k = pool.acquireFloat16(device: device, width: 7680, height: 4320) {
        pool.release(uhd8k)
        expect(pool.count == 0, "BendrTexturePool rejects single texture > 72 MiB (8K)", "count=\(pool.count)")
    } else {
        print("  ℹ️ Skipping 8K pool rejection check (device returned nil)")
    }

    if let ro = pool.acquire(device: device, width: 64, height: 64, format: .rgba16Float, usage: [.shaderRead]) {
        pool.release(ro)
        let rw = pool.acquire(device: device, width: 64, height: 64, format: .rgba16Float, usage: [.shaderRead, .shaderWrite])
        expect(rw != nil && rw !== ro && pool.count == 1, "BendrTexturePool enforces usage.isSuperset")
    }
    pool.drain()

    var smalls: [MTLTexture] = []
    for _ in 0..<5 {
        if let t = pool.acquire(device: device, width: 64, height: 64, format: .bgra8Unorm, usage: [.shaderRead, .shaderWrite]) {
            smalls.append(t)
        }
    }
    for t in smalls { pool.release(t) }
    expect(pool.count == 4, "BendrTexturePool caps count at 4 textures", "count=\(pool.count)")
    pool.drain()
} else {
    print("  ⚠️ Skipping BendrTexturePool Metal checks (no Metal device)")
}

print("==================================================")
print("Transition Logic Test Result: \(passCount) passed, \(failCount) failed")
print("==================================================")
if failCount > 0 { exit(1) }
"""#

combined += testHarness

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/swift")
proc.arguments = ["-"]
let stdinPipe = Pipe()
proc.standardInput = stdinPipe
do {
    try proc.run()
    let data = combined.data(using: .utf8) ?? Data()
    DispatchQueue.global().async {
        stdinPipe.fileHandleForWriting.write(data)
        stdinPipe.fileHandleForWriting.closeFile()
    }
    proc.waitUntilExit()
    exit(proc.terminationStatus)
} catch {
    print("❌ Failed to launch swift -: \(error.localizedDescription)")
    exit(1)
}
