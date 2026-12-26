#!/usr/bin/env swift
// test_fxplug_host.swift - Verifies the installed BENDRService.pluginkit bundle,
// PlugInKit registration, embedded frameworks, exported ObjC filter classes, and
// GPU pipeline loading directly from the shipped precompiled default.metallib.

import Foundation
import Metal

print("==================================================")
print("🧪 BENDR Unified PlugInKit Bundle & Metallib Verification")
print("==================================================")

let appPath = "\(NSHomeDirectory())/Applications/BENDR/BENDR.app"
let pluginkitPath = "\(appPath)/Contents/PlugIns/BENDRService.pluginkit"
let binaryPath = "\(pluginkitPath)/Contents/MacOS/BENDRService"
let metallibPath = "\(pluginkitPath)/Contents/Resources/default.metallib"

var passCount = 0
var failCount = 0

func check(_ label: String, _ ok: Bool, _ detail: String = "") {
    if ok {
        print("  ✅ \(label)\(detail.isEmpty ? "" : " (\(detail))")")
        passCount += 1
    } else {
        print("  ❌ \(label)\(detail.isEmpty ? "" : " (\(detail))")")
        failCount += 1
    }
}

func runCapture(_ exec: String, _ args: [String]) -> (Int32, String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: exec)
    p.arguments = args
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = pipe
    do {
        try p.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
    } catch {
        return (-1, error.localizedDescription)
    }
}

let fm = FileManager.default
check("BENDRService.pluginkit bundle exists", fm.fileExists(atPath: pluginkitPath))
check("FxPlug.framework embedded", fm.fileExists(atPath: "\(pluginkitPath)/Contents/Frameworks/FxPlug.framework"))
check("PluginManager.framework embedded", fm.fileExists(atPath: "\(pluginkitPath)/Contents/Frameworks/PluginManager.framework"))

// 1. PlugInKit registration check
let (pkStatus, pkOut) = runCapture("/usr/bin/pluginkit", ["-m", "-v", "-i", "com.bendr.fxplug.service"])
check("macOS PlugInKit registration active", pkStatus == 0 && pkOut.contains("BENDRService.pluginkit"), pkOut.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n").first ?? "")

// 2. RPATH check
let (_, rpathOut) = runCapture("/usr/bin/otool", ["-l", binaryPath])
check("LC_RPATH includes @executable_path/../Frameworks", rpathOut.contains("@executable_path/../Frameworks"))

// 3. Info.plist ProPlugPlugInList, exported ObjC classes & FxPlug 4 protocol ABI check
let plistURL = URL(fileURLWithPath: "\(pluginkitPath)/Contents/Info.plist")
let (_, nmOut) = runCapture("/usr/bin/nm", ["-gU", binaryPath])
let (_, nmAll) = runCapture("/usr/bin/nm", [binaryPath])
let (_, stringsOut) = runCapture("/usr/bin/strings", [binaryPath])
check("Binary uses real Apple NeedsFullBuffer property key", stringsOut.contains("NeedsFullBuffer") && !stringsOut.contains("kFxPropertyKey_NeedsFullBuffer"))
check("Binary uses real Apple PixelTransformSupport property key", stringsOut.contains("PixelTransformSupport") && !stringsOut.contains("kFxPropertyKey_PixelTransformSupport"))
check("Filter classes omit broken scheduleInputs implementation", !nmAll.contains("scheduleInputs"))
if let data = try? Data(contentsOf: plistURL),
   let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
   let plugins = plist["ProPlugPlugInList"] as? [[String: Any]] {
    check("ProPlugPlugInList declares 7 core plugins", plugins.count == 7, "\(plugins.count) declared")
    for entry in plugins {
        let cls = entry["className"] as? String ?? ""
        let name = entry["displayName"] as? String ?? cls
        check("Exported ObjC class \(cls)", nmOut.contains("_OBJC_CLASS_$_" + cls), name)
    }
} else {
    check("Read BENDRService.pluginkit Info.plist", false)
}

// 4. Load shipped precompiled default.metallib directly on GPU and verify all 7 kernels
guard let device = MTLCreateSystemDefaultDevice() else {
    check("Metal GPU device available", false)
    exit(1)
}
let expectedKernels = ["bendrGrade", "bendrOptics", "bendrCRT", "bendrVHS", "bendrColour", "bendrCorrupt", "bendrSignalLab"]
do {
    let lib = try device.makeLibrary(URL: URL(fileURLWithPath: metallibPath))
    check("Shipped default.metallib loaded on \(device.name)", true)
    for k in expectedKernels {
        if let fn = lib.makeFunction(name: k) {
            _ = try device.makeComputePipelineState(function: fn)
            check("Precompiled GPU pipeline '\(k)'", true)
        } else {
            check("Precompiled GPU pipeline '\(k)'", false, "function missing")
        }
    }
} catch {
    check("Load shipped default.metallib", false, error.localizedDescription)
}

print("==================================================")
print("PlugInKit Verification Result: \(passCount) passed, \(failCount) failed")
print("==================================================")
if failCount > 0 { exit(1) }
