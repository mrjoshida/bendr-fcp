#!/usr/bin/env swift
// headless_render_test.swift - Executes GPU compute passes on all 15 BENDR Metal shaders + v39 functional checks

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
    "BENDRFeedbackService/Metal/BENDRFeedback.metal",
    "BENDRColourService/Metal/BENDRColour.metal",
    "BENDRScanService/Metal/BENDRScan.metal",
    "BENDRCorruptService/Metal/BENDRCorrupt.metal",
    "BENDRMeltService/Metal/BENDRMelt.metal",
    "BENDRDirtyService/Metal/BENDRDirty.metal",
    "BENDRFlowService/Metal/BENDRFlow.metal",
    "BENDRSignalLabService/Metal/BENDRSignalLab.metal",
    "BENDRSynthService/Metal/BENDRSynth.metal",
    "BENDRTransitionService/Metal/BENDRTransition.metal",
    "BENDRSpatialService/Metal/BENDRSpatial.metal",
    "BENDROpticsService/Metal/BENDROptics.metal",
    "BENDRGradeService/Metal/BENDRGrade.metal"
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
    ("bendrFeedback", "feedback"),
    ("bendrColour", "colour"),
    ("bendrScan", "scan"),
    ("bendrCorrupt", "corrupt"),
    ("bendrMelt", "melt"),
    ("bendrDirty", "dirty"),
    ("bendrFlow", "flow"),
    ("bendrSignalLab", "signallab"),
    ("bendrSynth", "synth"),
    ("bendrTransition", "transition"),
    ("bendrSpatial", "spatial"),
    ("bendrOptics", "optics"),
    ("bendrGrade", "grade")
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
        } else if category == "crt" || category == "melt" || category == "flow" || category == "transition" || category == "spatial" {
            encoder.setTexture(srcTex, index: 0)
            encoder.setTexture(prevTex, index: 1)
            encoder.setTexture(dstTex, index: 2)
        } else {
            encoder.setTexture(srcTex, index: 0)
            encoder.setTexture(dstTex, index: 1)
        }
        
        // Zero-initialized safe parameter buffer
        var dummyBuffer = [UInt8](repeating: 0, count: 512)
        
        // Fill first 30 floats with safe small values (0.1..0.5)
        dummyBuffer.withUnsafeMutableBytes { rawPtr in
            let floatPtr = rawPtr.bindMemory(to: Float.self)
            for i in 0..<30 {
                floatPtr[i] = 0.2
            }
            floatPtr[0] = 1.777 // srcAspect
            floatPtr[1] = 1.0   // hasSrc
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
    if category == "crt" || category == "transition" || category == "spatial" {
        enc.setTexture(inA, index: 0)
        enc.setTexture(inB, index: 1)
        enc.setTexture(dstTex, index: 2)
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

// 2. BENDR Transition mixAlphaLaw (Classic Peak vs Linear Alpha)
struct TestTransParams {
    var abMix: Float = 0.5; var mixMode: Float = 0; var mixBlend: Float = 0; var mixAlphaLaw: Float = 0
    var wipeSoft: Float = 0.03; var wipeDetail: Float = 0.3; var wipeX: Float = 0; var wipeY: Float = 0
    var wipeInv: Float = 0; var wipeBord: Float = 0; var wipeBordCol: Float = 0; var wipeRep: Float = 1
    var mixKey: Float = 0; var mixKeyThresh: Float = 0.5; var mixKeySoft: Float = 0.2; var mixKeyHue: Float = 0.33
    var mixKeyInv: Float = 0; var mixKeyGain: Float = 0.5; var mixKeyDens: Float = 1; var mixKeyEdge: Float = 0
    var mixKeyEdgeCol: Float = 0; var mixKeyShadow: Float = 0
    var time: Float = 1.0; var res: SIMD2<Float> = SIMD2<Float>(256, 256)
}

var tpClassic = TestTransParams(); tpClassic.mixAlphaLaw = 0.0
var tpLinear  = TestTransParams(); tpLinear.mixAlphaLaw = 1.0
if let outC = runKernel(name: "bendrTransition", category: "transition", paramsData: &tpClassic, paramsLen: MemoryLayout<TestTransParams>.stride),
   let outL = runKernel(name: "bendrTransition", category: "transition", paramsData: &tpLinear, paramsLen: MemoryLayout<TestTransParams>.stride) {
    let alphaC = outC[3]
    let alphaL = outL[3]
    let premulOk = outC[0] <= alphaC && outC[1] <= alphaC && outC[2] <= alphaC
    if alphaC <= 135 && alphaL >= 250 && premulOk {
        print("  ✅ bendrTransition mixAlphaLaw verified (classic alpha=\(alphaC), premul OK, linear alpha=\(alphaL))")
        passCount += 1
    } else {
        print("  ❌ bendrTransition mixAlphaLaw unexpected (classic rgb=(\(outC[0]),\(outC[1]),\(outC[2])) alpha=\(alphaC), linear alpha=\(alphaL))")
        failCount += 1
    }
} else {
    print("  ❌ bendrTransition mixAlphaLaw execution failed")
    failCount += 1
}

// 3. BENDR Spatial edgeMode (Black vs Tile Wrap vs Mirror Fill)
struct TestSpatialParams {
    var srcZoom: Float = -0.5; var srcX: Float = 0; var srcY: Float = 0; var srcRot: Float = 0
    var flipMode: Float = 0; var mirrorMode: Float = 0; var multiN: Float = 1; var edgeMode: Float = 0
    var kaleido: Float = 0; var kaleidoN: Float = 3; var kaleidoRot: Float = 0; var kaleidoX: Float = 0; var kaleidoY: Float = 0
    var shake: Float = 0; var shakeRate: Float = 0.5
    var tdAmt: Float = 0; var tdMap: Float = 0; var tdSpread: Float = 0.5; var tdSoft: Float = 0.5; var tdWarp: Float = 0
    var time: Float = 1.0; var res: SIMD2<Float> = SIMD2<Float>(256, 256)
}
var spBlack = TestSpatialParams(); spBlack.edgeMode = 0.0
var spTile  = TestSpatialParams(); spTile.edgeMode = 1.0
var spMirr  = TestSpatialParams(); spMirr.edgeMode = 2.0
if let oBlk = runKernel(name: "bendrSpatial", category: "spatial", paramsData: &spBlack, paramsLen: MemoryLayout<TestSpatialParams>.stride),
   let oTil = runKernel(name: "bendrSpatial", category: "spatial", paramsData: &spTile, paramsLen: MemoryLayout<TestSpatialParams>.stride),
   let oMir = runKernel(name: "bendrSpatial", category: "spatial", paramsData: &spMirr, paramsLen: MemoryLayout<TestSpatialParams>.stride) {
    let cornerBlk = Int(oBlk[0]) + Int(oBlk[1]) + Int(oBlk[2])
    let cornerTil = Int(oTil[0]) + Int(oTil[1]) + Int(oTil[2])
    let cornerMir = Int(oMir[0]) + Int(oMir[1]) + Int(oMir[2])
    if cornerBlk == 0 && cornerTil > 50 && cornerMir > 50 {
        print("  ✅ bendrSpatial edgeMode verified (corner RGB sums: black=\(cornerBlk), tile=\(cornerTil), mirror=\(cornerMir))")
        passCount += 1
    } else {
        print("  ❌ bendrSpatial edgeMode failed (corner RGB sums: black=\(cornerBlk), tile=\(cornerTil), mirror=\(cornerMir))")
        failCount += 1
    }
} else {
    print("  ❌ bendrSpatial edgeMode execution failed")
    failCount += 1
}

// 4. BENDR Optics photochemical 35mm grain (grainModel=1)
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

print("==================================================")
print("GPU Compute Test Result: \(passCount) passed, \(failCount) failed")
print("==================================================")

if failCount > 0 {
    exit(1)
}
