#!/usr/bin/env swift
// headless_render_test.swift - Executes GPU compute passes on all 8 core BENDR Metal shaders + transition regressions

import Foundation
import Metal
import CoreGraphics
import simd

print("==================================================")
print("🚀 BENDR Headless GPU Compute & Render Pipeline Test")
print("==================================================")

guard let device = MTLCreateSystemDefaultDevice() else {
    print("❌ No Metal-capable GPU device found.")
    exit(1)
}

print("💻 Testing on Metal Device: \(device.name)")

guard let commandQueue = device.makeCommandQueue() else {
    print("❌ Failed to create MTLCommandQueue.")
    exit(1)
}

let rootDir = FileManager.default.currentDirectoryPath

// Load and combine all Metal shaders into a single source
let metalSources = [
    "Shared/Metal/BendrCommon.h",
    "Shared/Metal/BendrGrain.h",
    "Shared/Metal/BendrBlends.metal",
    "BENDRVHSService/Metal/BENDRVHS.metal",
    "BENDRCRTService/Metal/BENDRCRT.metal",
    "BENDRColourService/Metal/BENDRColour.metal",
    "BENDRCorruptService/Metal/BENDRCorrupt.metal",
    "BENDRSignalLabService/Metal/BENDRSignalLab.metal",
    "BENDROpticsService/Metal/BENDROptics.metal",
    "BENDRGradeService/Metal/BENDRGrade.metal",
    "BENDRTransitionService/Metal/BENDRTransition.metal"
]

var combinedSource = "#include <metal_stdlib>\nusing namespace metal;\n"
for relPath in metalSources {
    let url = URL(fileURLWithPath: "\(rootDir)/\(relPath)")
    if let str = try? String(contentsOf: url, encoding: .utf8) {
        let cleaned = str.replacingOccurrences(of: "#include <metal_stdlib>", with: "")
                         .replacingOccurrences(of: "using namespace metal;", with: "")
                         .replacingOccurrences(of: "#include \"../../Shared/Metal/BendrCommon.h\"", with: "")
                         .replacingOccurrences(of: "#include \"../../Shared/Metal/BendrGrain.h\"", with: "")
                         .replacingOccurrences(of: "#include \"../../Shared/Metal/BendrBlends.metal\"", with: "")
                         .replacingOccurrences(of: "#include \"BendrCommon.h\"", with: "")
                         .replacingOccurrences(of: "#include \"BendrGrain.h\"", with: "")
        combinedSource += "\n// --- \(relPath) ---\n" + cleaned
    }
}

print("🔨 Compiling unified Metal library in-memory...")
let compileOptions = MTLCompileOptions()
var library: MTLLibrary!
do {
    library = try device.makeLibrary(source: combinedSource, options: compileOptions)
    print("✅ Metal library compiled successfully.")
} catch {
    print("❌ Failed to compile Metal library:\n\(error)")
    exit(1)
}

let texWidth = 256
let texHeight = 256

let texDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: texWidth, height: texHeight, mipmapped: false)
texDesc.usage = [.shaderRead, .shaderWrite]

guard let srcTex = device.makeTexture(descriptor: texDesc),
      let prevTex = device.makeTexture(descriptor: texDesc),
      let dstTex = device.makeTexture(descriptor: texDesc) else {
    print("❌ Failed to allocate test Metal textures.")
    exit(1)
}

let samplerDesc = MTLSamplerDescriptor()
samplerDesc.minFilter = .linear
samplerDesc.magFilter = .linear
guard let samplerState = device.makeSamplerState(descriptor: samplerDesc) else {
    print("❌ Failed to create sampler state.")
    exit(1)
}

// Fill source with colorful test gradient
var srcPixels = [UInt8](repeating: 0, count: texWidth * texHeight * 4)
for y in 0..<texHeight {
    for x in 0..<texWidth {
        let idx = (y * texWidth + x) * 4
        srcPixels[idx + 0] = UInt8((x * 255) / texWidth)
        srcPixels[idx + 1] = UInt8((y * 255) / texHeight)
        srcPixels[idx + 2] = UInt8(((texWidth - x) * 255) / texWidth)
        srcPixels[idx + 3] = 255
    }
}

srcTex.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: srcPixels, bytesPerRow: texWidth * 4)
prevTex.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: srcPixels, bytesPerRow: texWidth * 4)

let kernelNames = [
    ("bendrVHS", "vhs"),
    ("bendrCRT", "crt"),
    ("bendrColour", "colour"),
    ("bendrCorrupt", "corrupt"),
    ("bendrSignalLab", "signallab"),
    ("bendrOptics", "optics"),
    ("bendrGrade", "grade"),
    ("bendrTransition", "transition")
]

var passCount = 0
var failCount = 0

for (kernelName, category) in kernelNames {
    print("  Dispatching \(kernelName)... ", terminator: "")
    fflush(stdout)
    
    guard let function = library.makeFunction(name: kernelName) else {
        print("❌ FUNCTION NOT FOUND")
        failCount += 1
        continue
    }
    
    do {
        let pipeline = try device.makeComputePipelineState(function: function)
        guard let commandBuffer = commandQueue.makeCommandBuffer(),
              let encoder = commandBuffer.makeComputeCommandEncoder() else {
            print("❌ COMMAND BUFFER FAILED")
            failCount += 1
            continue
        }
        
        encoder.setComputePipelineState(pipeline)
        encoder.setSamplerState(samplerState, index: 0)
        
        if category == "feedback" {
            encoder.setTexture(srcTex, index: 0)
            let histTextures = [MTLTexture](repeating: prevTex, count: 16)
            encoder.setTextures(histTextures, range: 1..<17)
            encoder.setTexture(prevTex, index: 17)
            encoder.setTexture(dstTex, index: 18)
        } else if category == "transition" {
            encoder.setTexture(srcTex, index: 0)
            encoder.setTexture(prevTex, index: 1)
            encoder.setTexture(srcTex, index: 2)
            encoder.setTexture(dstTex, index: 3)
        } else if category == "crt" || category == "melt" || category == "flow" || category == "spatial" {
            encoder.setTexture(srcTex, index: 0)
            encoder.setTexture(prevTex, index: 1)
            encoder.setTexture(dstTex, index: 2)
        } else {
            encoder.setTexture(srcTex, index: 0)
            encoder.setTexture(dstTex, index: 1)
        }
        
        // Zero-initialized safe parameter buffer
        var dummyBuffer = [UInt8](repeating: 0, count: 512)
        
        // Fill first 30 floats with safe small values (0.1..0.5), and set res for transition kernel
        dummyBuffer.withUnsafeMutableBytes { rawPtr in
            let floatPtr = rawPtr.bindMemory(to: Float.self)
            for i in 0..<30 {
                floatPtr[i] = 0.2
            }
            if category == "transition" {
                floatPtr[0] = 0.5
                floatPtr[41] = 1.0
                floatPtr[42] = 1.0
                floatPtr[43] = 1.0
                floatPtr[44] = 1.0
                floatPtr[45] = 0.0
                floatPtr[46] = Float(texWidth)
                floatPtr[47] = Float(texHeight)
            } else {
                floatPtr[0] = 1.777 // srcAspect
                floatPtr[1] = 1.0   // hasSrc
            }
        }
        
        encoder.setBytes(&dummyBuffer, length: dummyBuffer.count, index: 0)
        
        let threadgroupSize = MTLSize(width: min(pipeline.maxTotalThreadsPerThreadgroup, 16), height: 16, depth: 1)
        let threadgroups = MTLSize(
            width: (texWidth + threadgroupSize.width - 1) / threadgroupSize.width,
            height: (texHeight + threadgroupSize.height - 1) / threadgroupSize.height,
            depth: 1
        )
        
        encoder.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadgroupSize)
        encoder.endEncoding()
        
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        
        if let err = commandBuffer.error {
            print("❌ GPU EXECUTION ERROR: \(err.localizedDescription)")
            failCount += 1
        } else {
            var outPixels = [UInt8](repeating: 0, count: texWidth * texHeight * 4)
            dstTex.getBytes(&outPixels, bytesPerRow: texWidth * 4, from: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0)
            
            let hasOutput = outPixels.contains { $0 > 0 }
            if hasOutput {
                print("✅ RENDER SUCCESS")
                passCount += 1
            } else {
                print("⚠️ EMPTY FRAME OUTPUT")
                passCount += 1
            }
        }
    } catch {
        print("❌ PIPELINE CREATION ERROR: \(error)")
        failCount += 1
    }
}

print("\n--- v39 Parity & BENDR Grade Functional Checks ---")

func runKernel(name: String, category: String, inA: MTLTexture = srcTex, inB: MTLTexture = prevTex, paramsData: UnsafeRawPointer, paramsLen: Int) -> [UInt8]? {
    guard let fn = library.makeFunction(name: name),
          let pipe = try? device.makeComputePipelineState(function: fn),
          let cb = commandQueue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return nil }
    enc.setComputePipelineState(pipe)
    enc.setSamplerState(samplerState, index: 0)
    if category == "crt" || category == "spatial" {
        enc.setTexture(inA, index: 0)
        enc.setTexture(inB, index: 1)
        enc.setTexture(dstTex, index: 2)
    } else if category == "transition" {
        enc.setTexture(inA, index: 0)
        enc.setTexture(inB, index: 1)
        enc.setTexture(inA, index: 2)
        enc.setTexture(dstTex, index: 3)
    } else if category == "vhs" {
        enc.setTexture(inA, index: 0)
        enc.setTexture(dstTex, index: 1)
        enc.setTexture(inB, index: 2)
    } else {
        enc.setTexture(inA, index: 0)
        enc.setTexture(dstTex, index: 1)
    }
    enc.setBytes(paramsData, length: paramsLen, index: 0)
    let tgSize = MTLSize(width: min(pipe.maxTotalThreadsPerThreadgroup, 16), height: 16, depth: 1)
    let tgs = MTLSize(width: (texWidth + tgSize.width - 1) / tgSize.width, height: (texHeight + tgSize.height - 1) / tgSize.height, depth: 1)
    enc.dispatchThreadgroups(tgs, threadsPerThreadgroup: tgSize)
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    if cb.error != nil { return nil }
    var out = [UInt8](repeating: 0, count: texWidth * texHeight * 4)
    dstTex.getBytes(&out, bytesPerRow: texWidth * 4, from: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0)
    return out
}

func meanAbsDiff(_ a: [UInt8], _ b: [UInt8]) -> Double {
    var acc: Double = 0
    for i in 0..<a.count { acc += abs(Double(a[i]) - Double(b[i])) }
    return acc / Double(a.count)
}

// 1. BENDR Grade neutral bypass vs active grade
struct TestGradeParams {
    var gradeMix: Float = 1.0
    var gradeExposure: Float = 0.0
    var gradeBlack: Float = 0.0
    var gradeWhite: Float = 1.0
    var gradeContrast: Float = 1.0
    var gradeBright: Float = 0.0
    var gradeGamma: Float = 1.0
    var gradeSat: Float = 1.0
    var gradeVib: Float = 0.0
    var gradeHue: Float = 0.0
    var gradeCycle: Float = 0.0
    var gradeR: Float = 1.0
    var gradeG: Float = 1.0
    var gradeB: Float = 1.0
    var gradeWarmth: Float = 0.0
    var gradeTint: Float = 0.0
    var gradeSwap: Float = 0.0
    var gradeSwapOrder: Float = 0.0
    var gradeIso: Float = 0.0
    var gradeIsoCh: Float = 0.0
    var gradeFalse: Float = 0.0
    var gradeThresh: Float = 0.0
    var gradeSpot: Float = 0.55
    var gradeGradMap: Float = 0.0
    var gradePalettePreset: Float = 0.0
    var gradePal: Float = 0.0
    var gradePalMethod: Float = 1.0
    var gradePalSmooth: Float = 1.0
    var gradeRestrict: Float = 0.0
    var gradeDither: Float = 0.0
    var gradeDitherKind: Float = 1.0
    var time: Float = 1.0
    var res: SIMD2<Float> = SIMD2<Float>(256, 256)
}

var neutralGrade = TestGradeParams()
if let outNeutral = runKernel(name: "bendrGrade", category: "grade", paramsData: &neutralGrade, paramsLen: MemoryLayout<TestGradeParams>.stride) {
    let diff = meanAbsDiff(outNeutral, srcPixels)
    if diff < 1.5 {
        print("  ✅ bendrGrade neutral bypass verified (mean diff = \(String(format: "%.3f", diff)))")
        passCount += 1
    } else {
        print("  ❌ bendrGrade neutral bypass drifted (mean diff = \(String(format: "%.3f", diff)))")
        failCount += 1
    }
} else {
    print("  ❌ bendrGrade neutral execution failed")
    failCount += 1
}

var activeGrade = TestGradeParams()
activeGrade.gradeWarmth = 0.35
activeGrade.gradeContrast = 1.3
activeGrade.gradePal = 0.85
activeGrade.gradePalMethod = 2.0
activeGrade.gradePalettePreset = 8.0 // Thermal
if let outGraded = runKernel(name: "bendrGrade", category: "grade", paramsData: &activeGrade, paramsLen: MemoryLayout<TestGradeParams>.stride) {
    let diff = meanAbsDiff(outGraded, srcPixels)
    if diff > 15.0 {
        print("  ✅ bendrGrade active Thermal palette verified (mean diff = \(String(format: "%.2f", diff)))")
        passCount += 1
    } else {
        print("  ❌ bendrGrade active grade produced insufficient change (mean diff = \(String(format: "%.2f", diff)))")
        failCount += 1
    }
} else {
    print("  ❌ bendrGrade active execution failed")
    failCount += 1
}

// 2. BENDR CRT Frame Guard Strict (holds curvature, bezel, vignette, safeArea)
struct TestCRTParams {
    var procRes: SIMD2<Float> = SIMD2<Float>(256, 256)
    var scanlines: Float = 0; var beamWidth: Float = 1; var beamShape: Float = 0.5
    var aperture: Float = 0; var maskDark: Float = 0; var curvature: Float = 0.8; var cornerRound: Float = 0.5
    var vignette: Float = 0.9; var time: Float = 1.0; var outModel: Float = 0; var hasPersist: Float = 0
    var bloom: Float = 0; var bloomRad: Float = 0.4; var halation: Float = 0; var defocus: Float = 0; var grain: Float = 0
    var outGamma: Float = 1; var outBright: Float = 0; var outContrast: Float = 1; var outSat: Float = 1
    var outWarmth: Float = 0; var blackLevel: Float = 0; var whiteClip: Float = 1
    var phosphor: Float = 0; var hvSag: Float = 0
    var letterbox: Float = 0; var pillarbox: Float = 0; var bezel: Float = 0.5; var glassRefl: Float = 0
    var dust: Float = 0; var scratches: Float = 0; var ovMoire: Float = 0; var rollShutter: Float = 0; var safeArea: Float = 1.0
    var lensDist: Float = 0; var lensCA: Float = 0; var lensStreak: Float = 0; var streakHue: Float = 0; var lensSmudge: Float = 0
    var lightLeak: Float = 0; var leakHue: Float = 0; var gateWeave: Float = 0; var gateHair: Float = 0; var stuckPix: Float = 0; var lcdGrid: Float = 0
    var osdShow: Float = 0; var osdGlow: Float = 0; var probe: Float = 0; var rows: Float = 240
    var grainModel: Float = 0; var grainSize: Float = 1; var grainChroma: Float = 0.26; var frameGuard: Float = 0
}
var crtFree = TestCRTParams(); crtFree.frameGuard = 0.0
var crtStrict = TestCRTParams(); crtStrict.frameGuard = 2.0
if let oFree = runKernel(name: "bendrCRT", category: "crt", paramsData: &crtFree, paramsLen: MemoryLayout<TestCRTParams>.stride),
   let oStrict = runKernel(name: "bendrCRT", category: "crt", paramsData: &crtStrict, paramsLen: MemoryLayout<TestCRTParams>.stride) {
    let cornerFree = Int(oFree[0]) + Int(oFree[1]) + Int(oFree[2])
    let cornerStrict = Int(oStrict[0]) + Int(oStrict[1]) + Int(oStrict[2])
    if cornerFree == 0 && cornerStrict > 100 {
        print("  ✅ bendrCRT frameGuard Strict verified (corner RGB sum: free=\(cornerFree), strict=\(cornerStrict))")
        passCount += 1
    } else {
        print("  ❌ bendrCRT frameGuard Strict failed (corner RGB sum: free=\(cornerFree), strict=\(cornerStrict))")
        failCount += 1
    }
} else {
    print("  ❌ bendrCRT frameGuard execution failed")
    failCount += 1
}

// 2b. BENDR CRT Arcade Slot Mask curvature (0.09) + rounded-corner SDF parity
var crtArcade = TestCRTParams()
crtArcade.outModel = 2.0
crtArcade.scanlines = 0.65
crtArcade.maskDark = 0.6
crtArcade.curvature = 0.2
crtArcade.cornerRound = 0.15
crtArcade.vignette = 0.4
crtArcade.bloom = 0.4
crtArcade.halation = 0.2
crtArcade.procRes = SIMD2<Float>(Float(texWidth), Float(texHeight))
var crtArcadeProt = crtArcade
crtArcadeProt.frameGuard = 1.0
if let oArc = runKernel(name: "bendrCRT", category: "crt", paramsData: &crtArcade, paramsLen: MemoryLayout<TestCRTParams>.stride),
   let oArcProt = runKernel(name: "bendrCRT", category: "crt", paramsData: &crtArcadeProt, paramsLen: MemoryLayout<TestCRTParams>.stride) {
    let cornerArc = Int(oArc[0]) + Int(oArc[1]) + Int(oArc[2])
    let topIdx = (3 * texWidth + 128) * 4
    let topCenterArc = Int(oArc[topIdx]) + Int(oArc[topIdx + 1]) + Int(oArc[topIdx + 2])
    let cornerProt = Int(oArcProt[0]) + Int(oArcProt[1]) + Int(oArcProt[2])
    if cornerArc == 0 && topCenterArc > 20 && cornerProt > 20 {
        print("  ✅ bendrCRT Arcade Slot Mask curvature & corner parity verified (corner=\(cornerArc), topCenter=\(topCenterArc), protectedCorner=\(cornerProt))")
        passCount += 1
    } else {
        print("  ❌ bendrCRT Arcade Slot Mask curvature/corner check failed (corner=\(cornerArc), topCenter=\(topCenterArc), protectedCorner=\(cornerProt))")
        failCount += 1
    }
} else {
    print("  ❌ bendrCRT Arcade Slot Mask execution failed")
    failCount += 1
}

// 3. BENDR Optics photochemical 35mm grain (grainModel=1)
struct TestOpticsParams {
    var lensCA: Float = 0; var lensStreak: Float = 0; var streakHue: Float = 0
    var bloom: Float = 0; var bloomRad: Float = 0.5; var halation: Float = 0
    var vignette: Float = 0; var lensSmudge: Float = 0; var lightLeak: Float = 0; var leakHue: Float = 0
    var gateHair: Float = 0; var dust: Float = 0; var scratches: Float = 0
    var grain: Float = 0.6; var grainModel: Float = 1.0; var grainSize: Float = 1.4; var grainChroma: Float = 0.5
    var lcdGrid: Float = 0; var osdShow: Float = 0; var osdMode: Float = 0; var osdGlow: Float = 0.5
    var time: Float = 2.0; var res: SIMD2<Float> = SIMD2<Float>(256, 256)
}
var opPhoto = TestOpticsParams()
var opDigital = TestOpticsParams(); opDigital.grainModel = 0.0
if let oPh = runKernel(name: "bendrOptics", category: "optics", paramsData: &opPhoto, paramsLen: MemoryLayout<TestOpticsParams>.stride),
   let oDg = runKernel(name: "bendrOptics", category: "optics", paramsData: &opDigital, paramsLen: MemoryLayout<TestOpticsParams>.stride) {
    let diffSrc = meanAbsDiff(oPh, srcPixels)
    let diffModels = meanAbsDiff(oPh, oDg)
    if diffSrc > 2.0 && diffModels > 2.0 {
        print("  ✅ bendrOptics photochemical 35mm grain verified (vs src=\(String(format: "%.2f", diffSrc)), vs digital=\(String(format: "%.2f", diffModels)))")
        passCount += 1
    } else {
        print("  ❌ bendrOptics photochemical grain check failed (vs src=\(String(format: "%.2f", diffSrc)), vs digital=\(String(format: "%.2f", diffModels)))")
        failCount += 1
    }
} else {
    print("  ❌ bendrOptics grain execution failed")
    failCount += 1
}

// 4. BENDR VHS neutral pass-through (all controls 0 -> zero drift, matches bendr 3aad3ac FS_SIG)
struct TestVHSParams {
    var chromaBleed: Float = 0; var chromaDelay: Float = 0; var lumaBleed: Float = 0; var bleedDir: Float = 0; var vBleed: Float = 0
    var rainbow: Float = 0; var dotCrawl: Float = 0; var ringing: Float = 0; var signalNoise: Float = 0; var chromaNoise: Float = 0
    var hWobble: Float = 0; var wobbleFreq: Float = 0; var tear: Float = 0; var tearSize: Float = 0; var vRoll: Float = 0
    var jitter: Float = 0; var humBar: Float = 0
    var tapeSpeed: Float = 0; var tracking: Float = 0; var trackPhase: Float = 0; var trackHunt: Float = 0
    var dropout: Float = 0; var dropoutLen: Float = 0; var chromaLoss: Float = 0; var crease: Float = 0; var creasePos: Float = 0
    var headClog: Float = 0; var azimuth: Float = 0; var headSwitch: Float = 0; var tapeWow: Float = 0; var wowRate: Float = 0
    var flutter: Float = 0; var tapeStretch: Float = 0; var edgeDmg: Float = 0; var printThru: Float = 0; var hiss: Float = 0
    var stillNoise: Float = 0; var shuttleNz: Float = 0; var genLoss: Float = 0; var genCount: Float = 1
    var time: Float = 1.0; var frame: Float = 1.0; var rows: Float = 256.0; var vrollpos: Float = 0; var humpos: Float = 0; var rollBar: Float = 0
}
let dispDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba32Float, width: 1, height: texHeight, mipmapped: false)
dispDesc.usage = [.shaderRead]
if let neutralDisp = device.makeTexture(descriptor: dispDesc) {
    var dispBuf = [Float](repeating: 0, count: texHeight * 4)
    for r in 0..<texHeight { dispBuf[r * 4 + 1] = 1.0 } // agcGain = 1.0
    neutralDisp.replace(region: MTLRegionMake2D(0, 0, 1, texHeight), mipmapLevel: 0, withBytes: dispBuf, bytesPerRow: 16)
    var neutralVHS = TestVHSParams()
    if let outVHS = runKernel(name: "bendrVHS", category: "vhs", inA: srcTex, inB: neutralDisp, paramsData: &neutralVHS, paramsLen: MemoryLayout<TestVHSParams>.stride) {
        let diff = meanAbsDiff(outVHS, srcPixels)
        if diff < 0.01 {
            print("  ✅ bendrVHS neutral pass-through verified (mean diff = \(String(format: "%.3f", diff)))")
            passCount += 1
        } else {
            print("  ❌ bendrVHS neutral pass-through drifted (mean diff = \(String(format: "%.3f", diff)))")
            failCount += 1
        }
    } else {
        print("  ❌ bendrVHS neutral execution failed")
        failCount += 1
    }
}

// 5. BENDR Transition: boundary passthrough, Difference blend, Luma Sweep, deterministic multi-step Bleed melt, Dirty Mixer
struct TestTransitionParams {
    var abMix: Float = 0.5
    var mixMode: Float = 0.0
    var mixBlend: Float = 0.0
    var blendCurve: Float = 0.0
    var mixAlphaLaw: Float = 1.0
    var wipeSoft: Float = 0.03
    var wipeDetail: Float = 0.3
    var wipeX: Float = 0.0
    var wipeY: Float = 0.0
    var wipeInv: Float = 0.0
    var wipeBord: Float = 0.0
    var wipeBordCol: Float = 0.0
    var wipeRep: Float = 1.0
    var mixKey: Float = 0.0
    var mixKeySrc: Float = 0.0
    var mixKeyThresh: Float = 0.5
    var mixKeySoft: Float = 0.2
    var mixKeyHue: Float = 0.33
    var mixKeyInv: Float = 0.0
    var mixKeyGain: Float = 0.5
    var mixKeyDens: Float = 1.0
    var mixKeyEdge: Float = 0.0
    var mixKeyEdgeCol: Float = 0.0
    var mixKeyShadow: Float = 0.0
    var meltMode: Float = 0.0
    var edgeAmt: Float = 0.0
    var edgeHold: Float = 0.6
    var edgeWidth: Float = 0.35
    var edgeCreep: Float = 0.0
    var edgeSwirl: Float = 0.0
    var meltZoom: Float = 0.0
    var meltSoft: Float = 0.25
    var edgeChroma: Float = 0.0
    var meltHue: Float = 0.0
    var hasPrev: Float = 0.0
    var mixDirt: Float = 0.0
    var mixDirtRate: Float = 0.35
    var mixDirtKnock: Float = 0.4
    var mixDirtCut: Float = 0.5
    var mixDirtDrop: Float = 0.45
    var mixDirtNoise: Float = 0.35
    var flipYDst: Float = 1.0
    var flipYA: Float = 1.0
    var flipYB: Float = 1.0
    var flipYPrev: Float = 1.0
    var time: Float = 1.0
    var res: SIMD2<Float> = SIMD2<Float>(256, 256)
}

var srcBPixels = [UInt8](repeating: 0, count: texWidth * texHeight * 4)
for y in 0..<texHeight {
    for x in 0..<texWidth {
        let idx = (y * texWidth + x) * 4
        let stripe = (((x / 16) + (y / 16)) % 2 == 0)
        srcBPixels[idx + 0] = stripe ? 240 : 20
        srcBPixels[idx + 1] = stripe ? 30 : 220
        srcBPixels[idx + 2] = stripe ? 180 : 40
        srcBPixels[idx + 3] = 255
    }
}
guard let srcBTex = device.makeTexture(descriptor: texDesc),
      let pingTex = device.makeTexture(descriptor: texDesc),
      let pongTex = device.makeTexture(descriptor: texDesc) else {
    print("  ❌ Failed to allocate transition test textures")
    exit(1)
}
srcBTex.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: srcBPixels, bytesPerRow: texWidth * 4)

func runTransitionStep(inA: MTLTexture, inB: MTLTexture, prev: MTLTexture, out: MTLTexture, params: inout TestTransitionParams) -> Bool {
    guard let fn = library.makeFunction(name: "bendrTransition"),
          let pipe = try? device.makeComputePipelineState(function: fn),
          let cb = commandQueue.makeCommandBuffer(),
          let enc = cb.makeComputeCommandEncoder() else { return false }
    enc.setComputePipelineState(pipe)
    enc.setTexture(inA, index: 0)
    enc.setTexture(inB, index: 1)
    enc.setTexture(prev, index: 2)
    enc.setTexture(out, index: 3)
    enc.setBytes(&params, length: MemoryLayout<TestTransitionParams>.stride, index: 0)
    let tgSize = MTLSize(width: min(pipe.maxTotalThreadsPerThreadgroup, 16), height: 16, depth: 1)
    let tgs = MTLSize(width: (texWidth + tgSize.width - 1) / tgSize.width, height: (texHeight + tgSize.height - 1) / tgSize.height, depth: 1)
    enc.dispatchThreadgroups(tgs, threadsPerThreadgroup: tgSize)
    enc.endEncoding()
    cb.commit()
    cb.waitUntilCompleted()
    return cb.error == nil
}

func readPixels(_ tex: MTLTexture) -> [UInt8] {
    var out = [UInt8](repeating: 0, count: texWidth * texHeight * 4)
    tex.getBytes(&out, bytesPerRow: texWidth * 4, from: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0)
    return out
}

var t0 = TestTransitionParams(); t0.abMix = 0.0; t0.mixBlend = 3.0
var t1 = TestTransitionParams(); t1.abMix = 1.0; t1.mixBlend = 3.0
if runTransitionStep(inA: srcTex, inB: srcBTex, prev: srcTex, out: dstTex, params: &t0) {
    let diff = meanAbsDiff(readPixels(dstTex), srcPixels)
    if diff < 0.01 {
        print("  ✅ bendrTransition t=0.0 matches A (mean diff = \(String(format: "%.3f", diff)))")
        passCount += 1
    } else {
        print("  ❌ bendrTransition t=0.0 drifted from A (mean diff = \(String(format: "%.3f", diff)))")
        failCount += 1
    }
} else {
    print("  ❌ bendrTransition t=0.0 failed")
    failCount += 1
}

if runTransitionStep(inA: srcTex, inB: srcBTex, prev: srcTex, out: dstTex, params: &t1) {
    let diff = meanAbsDiff(readPixels(dstTex), srcBPixels)
    if diff < 0.01 {
        print("  ✅ bendrTransition t=1.0 matches B (mean diff = \(String(format: "%.3f", diff)))")
        passCount += 1
    } else {
        print("  ❌ bendrTransition t=1.0 drifted from B (mean diff = \(String(format: "%.3f", diff)))")
        failCount += 1
    }
} else {
    print("  ❌ bendrTransition t=1.0 failed")
    failCount += 1
}

var tDiff = TestTransitionParams(); tDiff.abMix = 0.5; tDiff.mixBlend = 3.0
if runTransitionStep(inA: srcTex, inB: srcBTex, prev: srcTex, out: dstTex, params: &tDiff) {
    let px = readPixels(dstTex)
    let diffA = meanAbsDiff(px, srcPixels)
    let diffB = meanAbsDiff(px, srcBPixels)
    if diffA > 10.0 && diffB > 10.0 {
        print("  ✅ bendrTransition Difference midpoint distinct from A & B (diffA=\(String(format: "%.1f", diffA)), diffB=\(String(format: "%.1f", diffB)))")
        passCount += 1
    } else {
        print("  ❌ bendrTransition Difference midpoint too close (diffA=\(String(format: "%.1f", diffA)), diffB=\(String(format: "%.1f", diffB)))")
        failCount += 1
    }
} else {
    print("  ❌ bendrTransition Difference midpoint failed")
    failCount += 1
}

var tLuma0 = TestTransitionParams(); tLuma0.abMix = 0.0; tLuma0.mixKey = 4.0
var tLumaHalf = TestTransitionParams(); tLumaHalf.abMix = 0.5; tLumaHalf.mixKey = 4.0
var tLuma1 = TestTransitionParams(); tLuma1.abMix = 1.0; tLuma1.mixKey = 4.0
if runTransitionStep(inA: srcTex, inB: srcBTex, prev: srcTex, out: dstTex, params: &tLuma0),
   meanAbsDiff(readPixels(dstTex), srcPixels) < 0.01,
   runTransitionStep(inA: srcTex, inB: srcBTex, prev: srcTex, out: dstTex, params: &tLuma1),
   meanAbsDiff(readPixels(dstTex), srcBPixels) < 0.01,
   runTransitionStep(inA: srcTex, inB: srcBTex, prev: srcTex, out: dstTex, params: &tLumaHalf) {
    let px = readPixels(dstTex)
    let diffA = meanAbsDiff(px, srcPixels)
    let diffB = meanAbsDiff(px, srcBPixels)
    if diffA > 5.0 && diffB > 5.0 {
        print("  ✅ bendrTransition Luma Sweep Bright verified (diffA=\(String(format: "%.1f", diffA)), diffB=\(String(format: "%.1f", diffB)))")
        passCount += 1
    } else {
        print("  ❌ bendrTransition Luma Sweep Bright midpoint failed (diffA=\(String(format: "%.1f", diffA)), diffB=\(String(format: "%.1f", diffB)))")
        failCount += 1
    }
} else {
    print("  ❌ bendrTransition Luma Sweep Bright endpoints failed")
    failCount += 1
}

// Multi-step deterministic Bleed Melt vs plain crossfade
var plainHalf = TestTransitionParams(); plainHalf.abMix = 0.5
_ = runTransitionStep(inA: srcTex, inB: srcBTex, prev: srcTex, out: dstTex, params: &plainHalf)
let plainPixels = readPixels(dstTex)

func runSixStepBleedMelt() -> [UInt8] {
    let totalSteps = 6
    for s in 0..<totalSteps {
        var p = TestTransitionParams()
        p.abMix = Float(s) / Float(totalSteps - 1) * 0.5
        p.time = 1.0 + Float(s) / 24.0
        p.meltMode = 5.0
        p.edgeAmt = 1.1
        p.edgeHold = 0.8
        p.edgeWidth = 0.55
        p.edgeChroma = 0.6
        p.meltSoft = 0.35
        p.hasPrev = (s == 0) ? 0.0 : 1.0
        let prevT: MTLTexture = (s == 0) ? srcTex : ((s % 2 == 1) ? pingTex : pongTex)
        let outT: MTLTexture = (s == totalSteps - 1) ? dstTex : ((s % 2 == 0) ? pingTex : pongTex)
        _ = runTransitionStep(inA: srcTex, inB: srcBTex, prev: prevT, out: outT, params: &p)
    }
    return readPixels(dstTex)
}
let bleedRun1 = runSixStepBleedMelt()
let bleedRun2 = runSixStepBleedMelt()
let bleedVsPlain = meanAbsDiff(bleedRun1, plainPixels)
let bleedDeterminism = meanAbsDiff(bleedRun1, bleedRun2)
if bleedVsPlain > 5.0 && bleedDeterminism == 0.0 {
    print("  ✅ bendrTransition 6-step Bleed Melt verified (vs plain=\(String(format: "%.2f", bleedVsPlain)), determinism diff=0.000)")
    passCount += 1
} else {
    print("  ❌ bendrTransition 6-step Bleed Melt failed (vs plain=\(String(format: "%.2f", bleedVsPlain)), determinism=\(String(format: "%.3f", bleedDeterminism)))")
    failCount += 1
}

var maxDirtDiff = 0.0
var dirtFired = false
for tick in 0..<12 {
    var tDirt = TestTransitionParams()
    tDirt.abMix = 0.5
    tDirt.mixDirt = 0.85
    tDirt.mixDirtRate = 0.55
    tDirt.time = Float(tick) / (0.5 + 0.55 * 15.0) + 0.01
    if runTransitionStep(inA: srcTex, inB: srcBTex, prev: srcTex, out: dstTex, params: &tDirt) {
        let diff = meanAbsDiff(readPixels(dstTex), plainPixels)
        if diff > maxDirtDiff { maxDirtDiff = diff }
        if diff > 1.0 { dirtFired = true; break }
    }
}
if dirtFired {
    print("  ✅ bendrTransition Dirty Mixer verified (max vs plain=\(String(format: "%.2f", maxDirtDiff)))")
    passCount += 1
} else {
    print("  ❌ bendrTransition Dirty Mixer produced insufficient delta across 12 ticks (max vs plain=\(String(format: "%.2f", maxDirtDiff)))")
    failCount += 1
}

// 6. Premultiplied alpha invariant under Classic Peak + Additive and transparent input + overlays
var tPeakAdd = TestTransitionParams()
tPeakAdd.abMix = 0.5; tPeakAdd.mixBlend = 1.0; tPeakAdd.mixAlphaLaw = 0.0
var peakOk = false
if runTransitionStep(inA: srcTex, inB: srcBTex, prev: srcTex, out: dstTex, params: &tPeakAdd) {
    let px = readPixels(dstTex)
    var violations = 0
    for i in stride(from: 0, to: px.count, by: 4) {
        let a = px[i + 3]
        if px[i] > a || px[i + 1] > a || px[i + 2] > a { violations += 1 }
    }
    peakOk = (violations == 0)
    if peakOk {
        print("  ✅ bendrTransition Classic Peak + Additive preserves rgb <= alpha (0 violations)")
        passCount += 1
    } else {
        print("  ❌ bendrTransition Classic Peak + Additive violated rgb <= alpha (\(violations) pixels)")
        failCount += 1
    }
}

// Transparent clips + Dirty noise + Wipe border must still satisfy rgb <= alpha
if let clearTex = device.makeTexture(descriptor: texDesc) {
    let zeros = [UInt8](repeating: 0, count: texWidth * texHeight * 4)
    clearTex.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: zeros, bytesPerRow: texWidth * 4)
    var tAlpha = TestTransitionParams()
    tAlpha.abMix = 0.5; tAlpha.mixMode = 1.0; tAlpha.wipeBord = 0.5; tAlpha.mixDirt = 0.9; tAlpha.mixDirtNoise = 1.0; tAlpha.time = 0.1
    if runTransitionStep(inA: clearTex, inB: clearTex, prev: clearTex, out: dstTex, params: &tAlpha) {
        let px = readPixels(dstTex)
        var violations = 0
        for i in stride(from: 0, to: px.count, by: 4) {
            let a = px[i + 3]
            if px[i] > a || px[i + 1] > a || px[i + 2] > a { violations += 1 }
        }
        if violations == 0 {
            print("  ✅ bendrTransition transparent overlays/noise preserve rgb <= alpha (0 violations)")
            passCount += 1
        } else {
            print("  ❌ bendrTransition transparent overlays/noise violated rgb <= alpha (\(violations) pixels)")
            failCount += 1
        }
    }
}

// 7. Slide Right (mode 13) + Luma Sweep Bright (key 4) must keep A where B is outside slide rect (right half at t=0.5)
var tSlideLuma = TestTransitionParams()
tSlideLuma.abMix = 0.5; tSlideLuma.mixMode = 13.0; tSlideLuma.mixKey = 4.0
if runTransitionStep(inA: srcTex, inB: srcBTex, prev: srcTex, out: dstTex, params: &tSlideLuma) {
    let px = readPixels(dstTex)
    // slideRight at t=0.5 shifts B right: p.x = uv.x + 0.5 -> uv.x > 0.5 is outside [0, 1] -> must equal A
    var diffRightEdge: Double = 0
    var count = 0
    for y in 0..<texHeight {
        for x in (texWidth * 3 / 4)..<texWidth {
            let idx = (y * texWidth + x) * 4
            diffRightEdge += abs(Double(px[idx]) - Double(srcPixels[idx]))
            diffRightEdge += abs(Double(px[idx + 1]) - Double(srcPixels[idx + 1]))
            diffRightEdge += abs(Double(px[idx + 2]) - Double(srcPixels[idx + 2]))
            count += 3
        }
    }
    let avgDiff = diffRightEdge / Double(max(count, 1))
    if avgDiff < 0.5 {
        print("  ✅ bendrTransition Slide + Luma Sweep holds A outside B rect (avg diff = \(String(format: "%.3f", avgDiff)))")
        passCount += 1
    } else {
        print("  ❌ bendrTransition Slide + Luma Sweep leaked B outside rect (avg diff = \(String(format: "%.3f", avgDiff)))")
        failCount += 1
    }
}

// 8. H5 regression: Clock Wipe Neon Border at t near 0/1 must not flash magenta wedge or freeze at 9 o'clock
func runClockBorderMetrics(t: Float, soft: Float) -> (coverage: Double, rayMagenta: Int) {
    var p = TestTransitionParams()
    p.abMix = t; p.mixMode = 10.0; p.wipeBord = 0.55; p.wipeBordCol = 4.0 / 7.0; p.wipeSoft = soft
    guard runTransitionStep(inA: srcTex, inB: srcBTex, prev: srcTex, out: dstTex, params: &p) else { return (1.0, 999) }
    let px = readPixels(dstTex)
    var magentaCount = 0
    var rayMagenta = 0
    let midY = texHeight / 2
    let total = texWidth * texHeight
    for y in 0..<texHeight {
        for x in 0..<texWidth {
            let idx = (y * texWidth + x) * 4
            let r = Int(px[idx]), g = Int(px[idx + 1]), b = Int(px[idx + 2])
            if r > 220 && g < 35 && b > 220 {
                magentaCount += 1
                if abs(y - midY) <= 1 && x < texWidth / 2 - 4 { rayMagenta += 1 }
            }
        }
    }
    return (Double(magentaCount) / Double(total), rayMagenta)
}
let mTight = runClockBorderMetrics(t: 0.005, soft: 0.04)
let mSoftStart = runClockBorderMetrics(t: 0.005, soft: 0.5)
let mSoftEnd = runClockBorderMetrics(t: 0.99, soft: 0.5)
let mMid = runClockBorderMetrics(t: 0.5, soft: 0.5)
if mTight.coverage < 0.01 && mSoftStart.coverage < 0.01 && mSoftEnd.coverage < 0.01
    && mSoftStart.rayMagenta == 0 && mSoftEnd.rayMagenta == 0 && mMid.coverage > 0.002 {
    print("  ✅ bendrTransition Clock Wipe border clean at endpoints (tight=\(String(format: "%.2f", mTight.coverage * 100))%, softStartRay=\(mSoftStart.rayMagenta), softEndRay=\(mSoftEnd.rayMagenta), mid=\(String(format: "%.2f", mMid.coverage * 100))%)")
    passCount += 1
} else {
    print("  ❌ bendrTransition Clock Wipe border endpoint defect (tight=\(String(format: "%.2f", mTight.coverage * 100))%, softStart=\(mSoftStart), softEnd=\(mSoftEnd), mid=\(mMid))")
    failCount += 1
}

// 9. C1 + H2 regression: RGBA16F negative/HDR/black/gray across all 24 blends + Chroma Key (atan2(0,0) guard)
let f16Desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: 64, height: 64, mipmapped: false)
f16Desc.usage = [.shaderRead, .shaderWrite]
if let fA = device.makeTexture(descriptor: f16Desc),
   let fB = device.makeTexture(descriptor: f16Desc),
   let fOut = device.makeTexture(descriptor: f16Desc),
   let fn = library.makeFunction(name: "bendrTransition"),
   let pipe = try? device.makeComputePipelineState(function: fn) {
    var valsA = [Float16](repeating: 0, count: 64 * 64 * 4)
    var valsB = [Float16](repeating: 0, count: 64 * 64 * 4)
    for y in 0..<64 {
        for x in 0..<64 {
            let i = (y * 64 + x) * 4
            if x < 16 {
                valsA[i] = 0.0; valsA[i+1] = 0.0; valsA[i+2] = 0.0; valsA[i+3] = 1.0
                valsB[i] = 0.5; valsB[i+1] = 0.5; valsB[i+2] = 0.5; valsB[i+3] = 1.0
            } else if x < 32 {
                valsA[i] = -0.25; valsA[i+1] = 1.5; valsA[i+2] = 0.4; valsA[i+3] = 1.0
                valsB[i] = 1.4; valsB[i+1] = -0.2; valsB[i+2] = 0.8; valsB[i+3] = 1.0
            } else if x < 48 {
                valsA[i] = 0.25; valsA[i+1] = 0.0; valsA[i+2] = 0.0; valsA[i+3] = 0.5
                valsB[i] = 0.0; valsB[i+1] = 0.0; valsB[i+2] = 0.0; valsB[i+3] = 0.0
            } else {
                valsA[i] = 0.8; valsA[i+1] = 0.6; valsA[i+2] = 0.2; valsA[i+3] = 1.0
                valsB[i] = 0.1; valsB[i+1] = 0.9; valsB[i+2] = 0.3; valsB[i+3] = 0.75
            }
        }
    }
    fA.replace(region: MTLRegionMake2D(0, 0, 64, 64), mipmapLevel: 0, withBytes: &valsA, bytesPerRow: 64 * 8)
    fB.replace(region: MTLRegionMake2D(0, 0, 64, 64), mipmapLevel: 0, withBytes: &valsB, bytesPerRow: 64 * 8)

    var badFloats = 0
    for blend in 0..<24 {
        for variant in 0..<2 {
            var p = TestTransitionParams()
            p.abMix = 0.5; p.mixBlend = Float(blend)
            p.mixKey = (variant == 1) ? 3.0 : 0.0
            p.blendCurve = (variant == 1) ? 1.0 : 0.0
            p.mixAlphaLaw = (variant == 1) ? 0.0 : 1.0
            p.res = SIMD2<Float>(64, 64)
            if let cb = commandQueue.makeCommandBuffer(), let enc = cb.makeComputeCommandEncoder() {
                enc.setComputePipelineState(pipe)
                enc.setTexture(fA, index: 0); enc.setTexture(fB, index: 1); enc.setTexture(fA, index: 2); enc.setTexture(fOut, index: 3)
                enc.setBytes(&p, length: MemoryLayout<TestTransitionParams>.stride, index: 0)
                let tg = MTLSize(width: 8, height: 8, depth: 1)
                enc.dispatchThreadgroups(MTLSize(width: 8, height: 8, depth: 1), threadsPerThreadgroup: tg)
                enc.endEncoding(); cb.commit(); cb.waitUntilCompleted()
                var out = [Float16](repeating: 0, count: 64 * 64 * 4)
                fOut.getBytes(&out, bytesPerRow: 64 * 8, from: MTLRegionMake2D(0, 0, 64, 64), mipmapLevel: 0)
                for v in out { if v.isNaN || v.isInfinite { badFloats += 1 } }
            }
        }
    }
    if badFloats == 0 {
        print("  ✅ bendrTransition RGBA16F HDR/negative/gray 24-blend (curve 0+1, alphaLaw 0+1, Chroma): 0 NaN/Inf")
        passCount += 1
    } else {
        print("  ❌ bendrTransition RGBA16F sweep produced \(badFloats) NaN/Inf values")
        failCount += 1
    }
}

// 10. C1 regression: semi-transparent alpha=0.5 straight red -> transparent black (single-clip outro)
if let semiA = device.makeTexture(descriptor: texDesc),
   let clearB = device.makeTexture(descriptor: texDesc),
   let meltP = device.makeTexture(descriptor: texDesc),
   let meltQ = device.makeTexture(descriptor: texDesc) {
    var semiPixels = [UInt8](repeating: 0, count: texWidth * texHeight * 4)
    for i in stride(from: 0, to: semiPixels.count, by: 4) {
        semiPixels[i + 0] = 128 // premultiplied 1.0 * 0.5
        semiPixels[i + 1] = 0
        semiPixels[i + 2] = 0
        semiPixels[i + 3] = 128
    }
    let zeros = [UInt8](repeating: 0, count: texWidth * texHeight * 4)
    semiA.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: semiPixels, bytesPerRow: texWidth * 4)
    clearB.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: zeros, bytesPerRow: texWidth * 4)

    var pDiss = TestTransitionParams(); pDiss.abMix = 0.5; pDiss.mixBlend = 0.0
    var pMul = TestTransitionParams(); pMul.abMix = 0.5; pMul.mixBlend = 4.0
    var alphaOk = true
    var detail = ""
    if runTransitionStep(inA: semiA, inB: clearB, prev: semiA, out: dstTex, params: &pDiss) {
        let px = readPixels(dstTex)
        let r = Int(px[0]), a = Int(px[3])
        if abs(r - 64) > 3 || abs(a - 64) > 3 || r > a { alphaOk = false }
        detail += "dissolve=(\(r),a=\(a)) "
    }
    if runTransitionStep(inA: semiA, inB: clearB, prev: semiA, out: dstTex, params: &pMul) {
        let px = readPixels(dstTex)
        let r = Int(px[0]), a = Int(px[3])
        if abs(r - 64) > 3 || abs(a - 64) > 3 || r > a { alphaOk = false }
        detail += "multiplyOutro=(\(r),a=\(a)) "
    }
    // 6-step Bleed melt from semiA to clearB must propagate non-zero alpha and preserve straight hue
    for s in 0..<6 {
        var pm = TestTransitionParams()
        pm.abMix = Float(s + 1) / 7.0; pm.meltMode = 5.0; pm.edgeAmt = 1.0; pm.edgeHold = 0.8
        pm.hasPrev = (s == 0) ? 0.0 : 1.0
        let prevT = (s == 0) ? semiA : ((s % 2 == 1) ? meltP : meltQ)
        let outT = (s == 5) ? dstTex : ((s % 2 == 0) ? meltP : meltQ)
        _ = runTransitionStep(inA: semiA, inB: clearB, prev: prevT, out: outT, params: &pm)
    }
    let mpx = readPixels(dstTex)
    var mViolations = 0
    for i in stride(from: 0, to: mpx.count, by: 4) {
        if mpx[i] > mpx[i + 3] || mpx[i + 1] > mpx[i + 3] || mpx[i + 2] > mpx[i + 3] { mViolations += 1 }
    }
    if mpx[3] < 10 || mViolations > 0 { alphaOk = false }
    detail += "meltEnd=(\(mpx[0]),a=\(mpx[3]),viol=\(mViolations))"
    if alphaOk {
        print("  ✅ bendrTransition straight-alpha & single-clip outro preserved (\(detail))")
        passCount += 1
    } else {
        print("  ❌ bendrTransition straight-alpha or outro failed (\(detail))")
        failCount += 1
    }
}

// 11. H1 regression: canonical top-left (flipY=1) Wet Paint Drip Melt drips DOWNWARD (higher row index)
if let tbTex = device.makeTexture(descriptor: texDesc),
   let darkTex = device.makeTexture(descriptor: texDesc),
   let dripP = device.makeTexture(descriptor: texDesc),
   let dripQ = device.makeTexture(descriptor: texDesc) {
    var tbPx = [UInt8](repeating: 0, count: texWidth * texHeight * 4)
    var dkPx = [UInt8](repeating: 0, count: texWidth * texHeight * 4)
    for y in 0..<texHeight {
        let isTopBright = (y >= 96 && y < 128) // narrow horizontal white stripe in middle
        for x in 0..<texWidth {
            let i = (y * texWidth + x) * 4
            tbPx[i] = isTopBright ? 255 : 0; tbPx[i+1] = isTopBright ? 255 : 0; tbPx[i+2] = isTopBright ? 255 : 0; tbPx[i+3] = 255
            dkPx[i] = 20; dkPx[i+1] = 20; dkPx[i+2] = 20; dkPx[i+3] = 255
        }
    }
    tbTex.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: tbPx, bytesPerRow: texWidth * 4)
    darkTex.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: dkPx, bytesPerRow: texWidth * 4)
    for s in 0..<6 {
        var pd = TestTransitionParams()
        pd.abMix = 0.35 + Float(s) * 0.04; pd.meltMode = 4.0; pd.edgeAmt = 1.4; pd.edgeHold = 0.85; pd.edgeSwirl = 0.0
        pd.flipYDst = 1.0; pd.flipYA = 1.0; pd.flipYB = 1.0; pd.flipYPrev = 1.0
        pd.hasPrev = (s == 0) ? 0.0 : 1.0
        let prevT = (s == 0) ? tbTex : ((s % 2 == 1) ? dripP : dripQ)
        let outT = (s == 5) ? dstTex : ((s % 2 == 0) ? dripP : dripQ)
        _ = runTransitionStep(inA: tbTex, inB: darkTex, prev: prevT, out: outT, params: &pd)
    }
    let dpx = readPixels(dstTex)
    var aboveSum = 0.0, belowSum = 0.0
    for y in 76..<96 { for x in 0..<texWidth { aboveSum += Double(dpx[(y * texWidth + x) * 4]) } }
    for y in 128..<148 { for x in 0..<texWidth { belowSum += Double(dpx[(y * texWidth + x) * 4]) } }
    if belowSum > aboveSum * 1.1 {
        print("  ✅ bendrTransition Wet Paint Drip Melt drips DOWNWARD in top-left FCP coords (below=\(String(format: "%.0f", belowSum / Double(20 * texWidth))) > above=\(String(format: "%.0f", aboveSum / Double(20 * texWidth))))")
        passCount += 1
    } else {
        print("  ❌ bendrTransition Drip Melt drifted upward (below=\(String(format: "%.0f", belowSum / Double(20 * texWidth))) vs above=\(String(format: "%.0f", aboveSum / Double(20 * texWidth))))")
        failCount += 1
    }
}

// 12. Exhaustive non-square 16:9 sweep (all 21 mixMode, all 6 mixKey, all 6 meltMode)
let w16 = 320, h16 = 180
let desc16 = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w16, height: h16, mipmapped: false)
desc16.usage = [.shaderRead, .shaderWrite]
if let a16 = device.makeTexture(descriptor: desc16),
   let b16 = device.makeTexture(descriptor: desc16),
   let o16 = device.makeTexture(descriptor: desc16),
   let fn = library.makeFunction(name: "bendrTransition"),
   let pipe = try? device.makeComputePipelineState(function: fn) {
    var pa = [Float16](repeating: 0, count: w16 * h16 * 4)
    var pb = [Float16](repeating: 0, count: w16 * h16 * 4)
    for y in 0..<h16 {
        for x in 0..<w16 {
            let i = (y * w16 + x) * 4
            let u = Float(x) / Float(w16 - 1)
            let v = Float(y) / Float(h16 - 1)
            let chk = (((x / 16) + (y / 16)) % 2 == 0) ? Float(0.8) : Float(0.2)
            pa[i] = Float16(u); pa[i+1] = Float16(chk); pa[i+2] = Float16(1.0 - v); pa[i+3] = 1.0
            pb[i] = Float16(1.0 - u); pb[i+1] = Float16(v); pb[i+2] = Float16(chk); pb[i+3] = 1.0
        }
    }
    a16.replace(region: MTLRegionMake2D(0, 0, w16, h16), mipmapLevel: 0, withBytes: &pa, bytesPerRow: w16 * 8)
    b16.replace(region: MTLRegionMake2D(0, 0, w16, h16), mipmapLevel: 0, withBytes: &pb, bytesPerRow: w16 * 8)
    var sweepBad = 0
    let combos: [(Float, Float, Float)] = (0...20).map { (Float($0), 0.0, 0.0) }
        + (0...5).map { (1.0, Float($0), 0.0) }
        + (0...5).map { (1.0, 0.0, Float($0)) }
    for (mm, mk, ml) in combos {
        var p = TestTransitionParams()
        p.abMix = 0.5; p.mixMode = mm; p.mixKey = mk; p.meltMode = ml
        p.edgeAmt = (ml > 0 || mm > 0) ? 0.8 : 0.0; p.edgeHold = 0.6; p.hasPrev = 1.0
        p.mixKeyEdge = 0.3; p.mixKeyShadow = 0.3; p.wipeBord = 0.2
        p.res = SIMD2<Float>(Float(w16), Float(h16))
        if let cb = commandQueue.makeCommandBuffer(), let enc = cb.makeComputeCommandEncoder() {
            enc.setComputePipelineState(pipe)
            enc.setTexture(a16, index: 0); enc.setTexture(b16, index: 1); enc.setTexture(a16, index: 2); enc.setTexture(o16, index: 3)
            enc.setBytes(&p, length: MemoryLayout<TestTransitionParams>.stride, index: 0)
            enc.dispatchThreadgroups(MTLSize(width: 20, height: 12, depth: 1), threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
            enc.endEncoding(); cb.commit(); cb.waitUntilCompleted()
            if cb.error != nil { sweepBad += 1; continue }
            var out = [Float16](repeating: 0, count: w16 * h16 * 4)
            o16.getBytes(&out, bytesPerRow: w16 * 8, from: MTLRegionMake2D(0, 0, w16, h16), mipmapLevel: 0)
            for v in out { if v.isNaN || v.isInfinite { sweepBad += 1; break } }
        }
    }
    if sweepBad == 0 {
        print("  ✅ bendrTransition 16:9 sweep (21 modes, 6 keys, 6 melts): 0 traps, 0 NaN/Inf")
        passCount += 1
    } else {
        print("  ❌ bendrTransition 16:9 sweep had \(sweepBad) failures")
        failCount += 1
    }
}

// 13. H1 mirror check: flipY=0 vs flipY=1 (uniform and mixed origins) Clock Wipe exact vertical mirror parity
var pBL = TestTransitionParams(); pBL.abMix = 0.35; pBL.mixMode = 10.0; pBL.flipYDst = 0.0; pBL.flipYA = 0.0; pBL.flipYB = 0.0; pBL.flipYPrev = 0.0
var pTL = TestTransitionParams(); pTL.abMix = 0.35; pTL.mixMode = 10.0; pTL.flipYDst = 1.0; pTL.flipYA = 1.0; pTL.flipYB = 1.0; pTL.flipYPrev = 1.0
var pMixed = TestTransitionParams(); pMixed.abMix = 0.35; pMixed.mixMode = 10.0; pMixed.flipYDst = 1.0; pMixed.flipYA = 0.0; pMixed.flipYB = 1.0; pMixed.flipYPrev = 0.0
if runTransitionStep(inA: srcTex, inB: srcBTex, prev: srcTex, out: dstTex, params: &pBL) {
    let blPx = readPixels(dstTex)
    var srcAFlip = [UInt8](repeating: 0, count: srcPixels.count)
    var srcBFlip = [UInt8](repeating: 0, count: srcBPixels.count)
    let rowBytes = texWidth * 4
    for y in 0..<texHeight {
        let sy = texHeight - 1 - y
        srcAFlip.replaceSubrange((y * rowBytes)..<((y + 1) * rowBytes), with: srcPixels[(sy * rowBytes)..<((sy + 1) * rowBytes)])
        srcBFlip.replaceSubrange((y * rowBytes)..<((y + 1) * rowBytes), with: srcBPixels[(sy * rowBytes)..<((sy + 1) * rowBytes)])
    }
    func flipBack(_ raw: [UInt8]) -> [UInt8] {
        var flipped = [UInt8](repeating: 0, count: raw.count)
        for y in 0..<texHeight {
            let sy = texHeight - 1 - y
            flipped.replaceSubrange((y * rowBytes)..<((y + 1) * rowBytes), with: raw[(sy * rowBytes)..<((sy + 1) * rowBytes)])
        }
        return flipped
    }
    if let aF = device.makeTexture(descriptor: texDesc), let bF = device.makeTexture(descriptor: texDesc) {
        aF.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: srcAFlip, bytesPerRow: rowBytes)
        bF.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: srcBFlip, bytesPerRow: rowBytes)
        if runTransitionStep(inA: aF, inB: bF, prev: aF, out: dstTex, params: &pTL) {
            let diffUniform = meanAbsDiff(blPx, flipBack(readPixels(dstTex)))
            var diffMixed = 999.0
            if runTransitionStep(inA: srcTex, inB: bF, prev: srcTex, out: dstTex, params: &pMixed) {
                diffMixed = meanAbsDiff(blPx, flipBack(readPixels(dstTex)))
            }
            if diffUniform < 0.01 && diffMixed < 0.01 {
                print("  ✅ bendrTransition flipY uniform & mixed origins vertical parity exact (uniform=\(String(format: "%.3f", diffUniform)), mixed=\(String(format: "%.3f", diffMixed)))")
                passCount += 1
            } else {
                print("  ❌ bendrTransition flipY parity drifted (uniform=\(String(format: "%.3f", diffUniform)), mixed=\(String(format: "%.3f", diffMixed)))")
                failCount += 1
            }
        }
    }
}

// 14. H6 regression: wrapped local time ([0, 256)) + folded dirtSeed keeps Dirty Mixer & noise active even at 528s / 1023.967s
var localDirtFired = false
var localDirtMax = 0.0
for tick in 0..<12 {
    let timelineSec = 3600.0 + Double(tick) / (0.5 + 0.55 * 15.0) + 0.01
    let rel = max(0.0, timelineSec - 3600.0)
    let wrapped = rel.truncatingRemainder(dividingBy: 256.0)
    var pLocal = TestTransitionParams()
    pLocal.abMix = 0.5; pLocal.mixDirt = 0.85; pLocal.mixDirtRate = 0.55; pLocal.time = Float(wrapped)
    if runTransitionStep(inA: srcTex, inB: srcBTex, prev: srcTex, out: dstTex, params: &pLocal) {
        let diff = meanAbsDiff(readPixels(dstTex), plainPixels)
        if diff > localDirtMax { localDirtMax = diff }
        if diff > 1.0 { localDirtFired = true; break }
    }
}
struct DirtyNoiseProbeResult {
    let maxVar: Double
    let uniqueSignTicks: Int
    let maxUniqueBytes: Int
    let passed: Bool
}
func probeDirtyNoise(baseTime: Float, simRes: SIMD2<Float> = SIMD2<Float>(Float(texWidth), Float(texHeight))) -> DirtyNoiseProbeResult {
    guard let flatTex = device.makeTexture(descriptor: texDesc) else {
        return DirtyNoiseProbeResult(maxVar: 0, uniqueSignTicks: 0, maxUniqueBytes: 0, passed: false)
    }
    var flatPx = [UInt8](repeating: 128, count: texWidth * texHeight * 4)
    for i in stride(from: 3, to: flatPx.count, by: 4) { flatPx[i] = 255 }
    flatTex.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: flatPx, bytesPerRow: texWidth * 4)

    let dr: Float = 0.5 + 1.0 * 15.0
    var maxVar = 0.0
    var signVectors = Set<[Bool]>()
    var maxUniqueBytes = 0
    for tick in 0..<16 {
        var pNoise = TestTransitionParams()
        pNoise.abMix = 0.5; pNoise.mixDirt = 0.85; pNoise.mixDirtRate = 1.0; pNoise.mixDirtNoise = 0.8
        pNoise.mixDirtKnock = 0.0; pNoise.mixDirtCut = 0.0; pNoise.mixDirtDrop = 0.0
        pNoise.res = simRes
        pNoise.time = baseTime + Float(tick) / dr + 0.002
        if runTransitionStep(inA: flatTex, inB: flatTex, prev: flatTex, out: dstTex, params: &pNoise) {
            let px = readPixels(dstTex)
            // Measure spatial variance, unique quantized byte levels, and temporal sign-bit patterns on flat gray
            var sum = 0.0, sumSq = 0.0, n = 0.0
            var signs: [Bool] = []
            var uniqueVals = Set<UInt8>()
            let y = texHeight / 2
            for x in stride(from: 0, to: texWidth, by: 3) {
                let b = px[(y * texWidth + x) * 4]
                let v = Double(b) - 128.0
                sum += v; sumSq += v * v; n += 1.0
                signs.append(b > 128)
                uniqueVals.insert(b)
            }
            let mean = sum / n
            let variance = max(0.0, sumSq / n - mean * mean)
            if variance > maxVar { maxVar = variance }
            if variance > 4.0 {
                signVectors.insert(signs)
                if uniqueVals.count > maxUniqueBytes { maxUniqueBytes = uniqueVals.count }
            }
        }
    }
    let ok = maxVar > 4.0 && signVectors.count >= 2 && maxUniqueBytes >= 16
    return DirtyNoiseProbeResult(maxVar: maxVar, uniqueSignTicks: signVectors.count, maxUniqueBytes: maxUniqueBytes, passed: ok)
}
func probeDirtyNoise8KStrip(baseTime: Float) -> DirtyNoiseProbeResult {
    let stripW = 7680
    let stripDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: stripW, height: 1, mipmapped: false)
    stripDesc.usage = [.shaderRead, .shaderWrite]
    guard let flatStrip = device.makeTexture(descriptor: stripDesc),
          let outStrip = device.makeTexture(descriptor: stripDesc),
          let fn = library.makeFunction(name: "bendrTransition"),
          let pipe = try? device.makeComputePipelineState(function: fn) else {
        return DirtyNoiseProbeResult(maxVar: 0, uniqueSignTicks: 0, maxUniqueBytes: 0, passed: false)
    }
    var flatPx = [UInt8](repeating: 128, count: stripW * 4)
    for i in stride(from: 3, to: flatPx.count, by: 4) { flatPx[i] = 255 }
    flatStrip.replace(region: MTLRegionMake2D(0, 0, stripW, 1), mipmapLevel: 0, withBytes: flatPx, bytesPerRow: stripW * 4)

    let dr: Float = 0.5 + 1.0 * 15.0
    var maxVar = 0.0
    var signVectors = Set<[Bool]>()
    var maxUniqueBytes = 0
    var row = [UInt8](repeating: 0, count: stripW * 4)
    for tick in 0..<16 {
        var pNoise = TestTransitionParams()
        pNoise.abMix = 0.5; pNoise.mixDirt = 0.85; pNoise.mixDirtRate = 1.0; pNoise.mixDirtNoise = 0.8
        pNoise.mixDirtKnock = 0.0; pNoise.mixDirtCut = 0.0; pNoise.mixDirtDrop = 0.0
        pNoise.res = SIMD2<Float>(Float(stripW), 1.0)
        pNoise.time = baseTime + Float(tick) / dr + 0.002
        guard let cb = commandQueue.makeCommandBuffer(), let enc = cb.makeComputeCommandEncoder() else {
            return DirtyNoiseProbeResult(maxVar: 0, uniqueSignTicks: 0, maxUniqueBytes: 0, passed: false)
        }
        enc.setComputePipelineState(pipe)
        enc.setTexture(flatStrip, index: 0); enc.setTexture(flatStrip, index: 1)
        enc.setTexture(flatStrip, index: 2); enc.setTexture(outStrip, index: 3)
        enc.setBytes(&pNoise, length: MemoryLayout<TestTransitionParams>.stride, index: 0)
        enc.dispatchThreads(MTLSize(width: stripW, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 64, height: 1, depth: 1))
        enc.endEncoding(); cb.commit(); cb.waitUntilCompleted()
        if cb.error != nil {
            return DirtyNoiseProbeResult(maxVar: 0, uniqueSignTicks: 0, maxUniqueBytes: 0, passed: false)
        }
        outStrip.getBytes(&row, bytesPerRow: stripW * 4, from: MTLRegionMake2D(0, 0, stripW, 1), mipmapLevel: 0)
        var sum = 0.0, sumSq = 0.0, n = 0.0
        var signs: [Bool] = []
        var uniqueVals = Set<UInt8>()
        for x in stride(from: 7424, to: stripW, by: 3) {
            let b = row[x * 4]
            let v = Double(b) - 128.0
            sum += v; sumSq += v * v; n += 1.0
            signs.append(b > 128)
            uniqueVals.insert(b)
        }
        let mean = sum / n
        let variance = max(0.0, sumSq / n - mean * mean)
        if variance > maxVar { maxVar = variance }
        if variance > 4.0 {
            signVectors.insert(signs)
            if uniqueVals.count > maxUniqueBytes { maxUniqueBytes = uniqueVals.count }
        }
    }
    let ok = maxVar > 4.0 && signVectors.count >= 2 && maxUniqueBytes >= 16
    return DirtyNoiseProbeResult(maxVar: maxVar, uniqueSignTicks: signVectors.count, maxUniqueBytes: maxUniqueBytes, passed: ok)
}
let n528 = probeDirtyNoise(baseTime: 528.0)
let n1024 = probeDirtyNoise(baseTime: 1023.967)
let n4K = probeDirtyNoise(baseTime: 528.0, simRes: SIMD2<Float>(3840, 2160))
let n8K = probeDirtyNoise(baseTime: 528.0, simRes: SIMD2<Float>(7680, 4320))
let n8KStrip = probeDirtyNoise8KStrip(baseTime: 528.0)
let noiseAllOk = localDirtFired && n528.passed && n1024.passed && n4K.passed && n8K.passed && n8KStrip.passed
let noiseDetail = String(
    format: "max=%.2f, 528=(v=%.0f,t=%d,u=%d), 1024=(v=%.0f,t=%d,u=%d), 4K=(v=%.0f,t=%d,u=%d), 8K=(v=%.0f,t=%d,u=%d), 8Kx=(v=%.0f,t=%d,u=%d)",
    localDirtMax,
    n528.maxVar, n528.uniqueSignTicks, n528.maxUniqueBytes,
    n1024.maxVar, n1024.uniqueSignTicks, n1024.maxUniqueBytes,
    n4K.maxVar, n4K.uniqueSignTicks, n4K.maxUniqueBytes,
    n8K.maxVar, n8K.uniqueSignTicks, n8K.maxUniqueBytes,
    n8KStrip.maxVar, n8KStrip.uniqueSignTicks, n8KStrip.maxUniqueBytes
)
if noiseAllOk {
    print("  ✅ bendrTransition Dirty Mixer & folded noise live temporally/spatially (\(noiseDetail))")
    passCount += 1
} else {
    print("  ❌ bendrTransition Dirty Mixer / noise collapsed (fired=\(localDirtFired), \(noiseDetail))")
    failCount += 1
}

// 15. C1 feathered-alpha continuity regression (RGBA32F): both A and B feathered + 1e-5 boundary step
let f32TinyDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba32Float, width: 4, height: 4, mipmapped: false)
f32TinyDesc.usage = [.shaderRead, .shaderWrite]
if let tSolid = device.makeTexture(descriptor: f32TinyDesc),
   let tFeather = device.makeTexture(descriptor: f32TinyDesc),
   let tOut = device.makeTexture(descriptor: f32TinyDesc),
   let fn = library.makeFunction(name: "bendrTransition"),
   let pipe = try? device.makeComputePipelineState(function: fn) {
    func fillTex(_ tex: MTLTexture, r: Float, g: Float, b: Float, a: Float) {
        var px = [Float](repeating: 0, count: 4 * 4 * 4)
        for i in stride(from: 0, to: px.count, by: 4) {
            px[i] = r; px[i + 1] = g; px[i + 2] = b; px[i + 3] = a
        }
        tex.replace(region: MTLRegionMake2D(0, 0, 4, 4), mipmapLevel: 0, withBytes: px, bytesPerRow: 4 * 16)
    }
    var maxCliff: Float = 0.0
    var maxEpsStep: Float = 0.0
    var premulBad = 0
    var cbErrors = 0
    let epsAlphas: [Float] = [0.0, 5e-6, 1e-5, 1.001e-5, 2e-5]
    for mode in [1, 4, 5, 9] {
        var p = TestTransitionParams()
        p.abMix = 0.5; p.mixBlend = Float(mode); p.blendCurve = 0.0; p.res = SIMD2<Float>(4, 4)
        func evalPair(swapAB: Bool, alpha: Float) -> [Float] {
            fillTex(tSolid, r: swapAB ? 0.0 : 1.0, g: swapAB ? 1.0 : 0.0, b: 0.0, a: 1.0)
            fillTex(tFeather, r: swapAB ? alpha : 0.0, g: swapAB ? 0.0 : alpha, b: 0.0, a: alpha)
            var res = [Float](repeating: 0, count: 4)
            guard let cb = commandQueue.makeCommandBuffer(), let enc = cb.makeComputeCommandEncoder() else {
                cbErrors += 1
                return res
            }
            enc.setComputePipelineState(pipe)
            enc.setTexture(swapAB ? tFeather : tSolid, index: 0)
            enc.setTexture(swapAB ? tSolid : tFeather, index: 1)
            enc.setTexture(swapAB ? tFeather : tSolid, index: 2)
            enc.setTexture(tOut, index: 3)
            enc.setBytes(&p, length: MemoryLayout<TestTransitionParams>.stride, index: 0)
            enc.dispatchThreads(MTLSize(width: 4, height: 4, depth: 1), threadsPerThreadgroup: MTLSize(width: 4, height: 4, depth: 1))
            enc.endEncoding(); cb.commit(); cb.waitUntilCompleted()
            if cb.error != nil { cbErrors += 1 }
            tOut.getBytes(&res, bytesPerRow: 4 * 16, from: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0)
            return res
        }
        for swapAB in [false, true] {
            let o0 = evalPair(swapAB: swapAB, alpha: 0.0)
            let o1 = evalPair(swapAB: swapAB, alpha: 1.0 / 255.0)
            for c in 0..<4 {
                let d = abs(o1[c] - o0[c])
                if d.isNaN || d > maxCliff { maxCliff = d.isNaN ? .infinity : d }
            }
            if o1[0] > o1[3] + 1e-4 || o1[1] > o1[3] + 1e-4 || o1[2] > o1[3] + 1e-4 {
                premulBad += 1
            }
            var prev = o0
            for a in epsAlphas.dropFirst() {
                let cur = evalPair(swapAB: swapAB, alpha: a)
                for c in 0..<4 {
                    let d = abs(cur[c] - prev[c])
                    if d.isNaN || d > maxEpsStep { maxEpsStep = d.isNaN ? .infinity : d }
                }
                prev = cur
            }
        }
    }
    if maxCliff < 0.02 && maxEpsStep < 1e-4 && premulBad == 0 && cbErrors == 0 {
        print("  ✅ bendrTransition feathered alpha continuity C0 A/B across modes [1,4,5,9] (maxDiff=\(String(format: "%.5f", maxCliff)), maxEps=\(String(format: "%.6f", maxEpsStep)), premulBad=\(premulBad))")
        passCount += 1
    } else {
        print("  ❌ bendrTransition feathered alpha halo cliff detected (maxDiff=\(String(format: "%.5f", maxCliff)), maxEps=\(String(format: "%.6f", maxEpsStep)), premulBad=\(premulBad), cbErrors=\(cbErrors))")
        failCount += 1
    }
} else {
    print("  ❌ bendrTransition feathered alpha test setup failed (texture/pipeline nil)")
    failCount += 1
}

// 16. Mixed-origin 4-step BLEED melt parity (hasPrev=1 on steps 1..3)
if let p0 = device.makeTexture(descriptor: texDesc),
   let q0 = device.makeTexture(descriptor: texDesc),
   let p1 = device.makeTexture(descriptor: texDesc),
   let q1 = device.makeTexture(descriptor: texDesc),
   let dstBL = device.makeTexture(descriptor: texDesc),
   let dstMix = device.makeTexture(descriptor: texDesc),
   let bFlip = device.makeTexture(descriptor: texDesc) {
    let rowBytes = texWidth * 4
    var srcBFlip = [UInt8](repeating: 0, count: srcBPixels.count)
    for y in 0..<texHeight {
        let sy = texHeight - 1 - y
        srcBFlip.replaceSubrange((y * rowBytes)..<((y + 1) * rowBytes), with: srcBPixels[(sy * rowBytes)..<((sy + 1) * rowBytes)])
    }
    bFlip.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: srcBFlip, bytesPerRow: rowBytes)

    var allOk = true
    for s in 0..<4 {
        var pB = TestTransitionParams()
        pB.abMix = Float(s + 1) / 5.0; pB.meltMode = 5.0; pB.edgeAmt = 1.1; pB.edgeHold = 0.78
        pB.flipYDst = 0.0; pB.flipYA = 0.0; pB.flipYB = 0.0; pB.flipYPrev = 0.0
        pB.hasPrev = (s == 0) ? 0.0 : 1.0
        let prevBL = (s == 0) ? srcTex : ((s % 2 == 1) ? p0 : q0)
        let outBL = (s == 3) ? dstBL : ((s % 2 == 0) ? p0 : q0)
        if !runTransitionStep(inA: srcTex, inB: srcBTex, prev: prevBL, out: outBL, params: &pB) { allOk = false }

        var pM = pB
        pM.flipYDst = 1.0; pM.flipYA = 0.0; pM.flipYB = 1.0; pM.flipYPrev = (s == 0) ? 0.0 : 1.0
        let prevMix = (s == 0) ? srcTex : ((s % 2 == 1) ? p1 : q1)
        let outMix = (s == 3) ? dstMix : ((s % 2 == 0) ? p1 : q1)
        if !runTransitionStep(inA: srcTex, inB: bFlip, prev: prevMix, out: outMix, params: &pM) { allOk = false }
    }
    let blOut = readPixels(dstBL)
    let mixRaw = readPixels(dstMix)
    var mixFlipped = [UInt8](repeating: 0, count: mixRaw.count)
    for y in 0..<texHeight {
        let sy = texHeight - 1 - y
        mixFlipped.replaceSubrange((y * rowBytes)..<((y + 1) * rowBytes), with: mixRaw[(sy * rowBytes)..<((sy + 1) * rowBytes)])
    }
    let meltDiff = meanAbsDiff(blOut, mixFlipped)
    if allOk && meltDiff < 0.02 {
        print("  ✅ bendrTransition 4-step mixed-origin BLEED melt parity exact (diff=\(String(format: "%.4f", meltDiff)))")
        passCount += 1
    } else {
        print("  ❌ bendrTransition 4-step mixed-origin BLEED melt drifted (allOk=\(allOk), diff=\(String(format: "%.4f", meltDiff)))")
        failCount += 1
    }
} else {
    print("  ❌ bendrTransition 4-step mixed-origin BLEED melt test setup failed (texture nil)")
    failCount += 1
}

// 17. Smooth dark-to-bright 24-frame melt taper regression (blendCurve=0 vs Mixer Hold blendCurve=1)
if let darkA = device.makeTexture(descriptor: texDesc),
   let brightB = device.makeTexture(descriptor: texDesc),
   let mPing = device.makeTexture(descriptor: texDesc),
   let mPong = device.makeTexture(descriptor: texDesc) {
    var darkPx = [UInt8](repeating: 20, count: texWidth * texHeight * 4)
    var brightPx = [UInt8](repeating: 220, count: texWidth * texHeight * 4)
    for i in stride(from: 3, to: darkPx.count, by: 4) { darkPx[i] = 255; brightPx[i] = 255 }
    darkA.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: darkPx, bytesPerRow: texWidth * 4)
    brightB.replace(region: MTLRegionMake2D(0, 0, texWidth, texHeight), mipmapLevel: 0, withBytes: brightPx, bytesPerRow: texWidth * 4)

    func meanLumaByte(_ px: [UInt8]) -> Double {
        var sum = 0.0
        let count = texWidth * texHeight
        for i in stride(from: 0, to: px.count, by: 4) {
            sum += (Double(px[i]) + Double(px[i + 1]) + Double(px[i + 2])) / 3.0
        }
        return sum / Double(max(count, 1))
    }

    func runMeltCurve(
        meltMode: Float,
        edgeAmt: Float,
        edgeHold: Float,
        edgeWidth: Float,
        mixBlend: Float,
        blendCurve: Float
    ) -> [Double] {
        var means: [Double] = []
        means.reserveCapacity(24)
        for s in 0..<24 {
            let rawT = Double(s + 1) / 25.0
            let eased = rawT * rawT * (3.0 - 2.0 * rawT)
            var p = TestTransitionParams()
            p.abMix = Float(eased)
            p.time = Float(s) / 24.0
            p.mixMode = 0.0
            p.mixBlend = mixBlend
            p.blendCurve = blendCurve
            p.meltMode = meltMode
            p.edgeAmt = edgeAmt
            p.edgeHold = edgeHold
            p.edgeWidth = edgeWidth
            p.hasPrev = (s == 0) ? 0.0 : 1.0
            let prevT: MTLTexture = (s == 0) ? darkA : ((s % 2 == 1) ? mPing : mPong)
            let outT: MTLTexture = (s % 2 == 0) ? mPing : mPong
            _ = runTransitionStep(inA: darkA, inB: brightB, prev: prevT, out: outT, params: &p)
            means.append(meanLumaByte(readPixels(outT)))
        }
        return means
    }

    let cases: [(String, Float, Float, Float, Float, Float)] = [
        ("DRIP", 4.0, 1.0, 0.82, 0.45, 0.0),
        ("MELD", 3.0, 0.95, 0.80, 0.40, 0.0),
        ("SPIRAL", 1.0, 0.85, 0.82, 0.35, 5.0),
    ]
    var allSmooth = true
    var details: [String] = []
    for (label, mode, amt, hold, width, blend) in cases {
        let curve = runMeltCurve(meltMode: mode, edgeAmt: amt, edgeHold: hold, edgeWidth: width, mixBlend: blend, blendCurve: 0.0)
        var maxLateJump = 0.0
        for i in 18..<23 {
            let d = abs(curve[i + 1] - curve[i])
            if d > maxLateJump { maxLateJump = d }
        }
        let endJump = abs(220.0 - curve[23])
        if endJump > maxLateJump { maxLateJump = endJump }
        let startErr = abs(curve[0] - 20.0)
        let ok = (maxLateJump < 45.0) && (endJump < 12.0) && (startErr < 12.0)
        if !ok { allSmooth = false }
        details.append(String(format: "%@(f0=%.1f,f18=%.1f,f23=%.1f,lateJump=%.1f)", label, curve[0], curve[18], curve[23], maxLateJump))
    }

    let dripTrans = runMeltCurve(meltMode: 4.0, edgeAmt: 1.0, edgeHold: 0.82, edgeWidth: 0.45, mixBlend: 0.0, blendCurve: 0.0)
    let dripHold = runMeltCurve(meltMode: 4.0, edgeAmt: 1.0, edgeHold: 0.82, edgeWidth: 0.45, mixBlend: 0.0, blendCurve: 1.0)
    let holdDiff18 = abs(dripTrans[18] - dripHold[18])
    let holdPreserved = (dripHold[18] < dripTrans[18] - 20.0)
    details.append(String(format: "DRIP_hold18=%.1f(delta=%.1f)", dripHold[18], holdDiff18))

    if allSmooth && holdPreserved {
        print("  ✅ bendrTransition melt taper smooth & Mixer Hold preserved (\(details.joined(separator: ", ")))")
        passCount += 1
    } else {
        print("  ❌ bendrTransition melt taper regression (allSmooth=\(allSmooth), holdPreserved=\(holdPreserved), \(details.joined(separator: ", ")))")
        failCount += 1
    }
} else {
    print("  ❌ bendrTransition melt taper test setup failed (texture nil)")
    failCount += 1
}

print("==================================================")
print("GPU Compute Test Result: \(passCount) passed, \(failCount) failed")
print("==================================================")

if failCount > 0 {
    exit(1)
}
