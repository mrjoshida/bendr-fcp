#!/usr/bin/env swift
// test_fxplug_host.swift - Verifies the installed BENDRService.pluginkit bundle,
// PlugInKit registration, embedded frameworks, live Apple FxPlug ABI selectors,
// exported ObjC filter classes, .motr XML integrity, and GPU pipeline reflection
// directly from the shipped precompiled default.metallib.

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
check("Binary uses real Apple VariesWhenParamsAreStatic property key", stringsOut.contains("VariesWhenParamsAreStatic") && !stringsOut.contains("kFxPropertyKey_VariesWhenParamsAreStatic"))
check("Binary uses real Apple DesiredProcessingColorInfo property key", stringsOut.contains("DesiredProcessingColorInfo") && !stringsOut.contains("kFxPropertyKey_DesiredProcessingColorInfo"))

// Live Apple FxPlug.framework binary selector checks (when Final Cut Pro is installed)
let fcpFxPlugBin = "/Applications/Final Cut Pro.app/Contents/Frameworks/FxPlug.framework/Versions/A/FxPlug"
if fm.fileExists(atPath: fcpFxPlugBin) {
    let (_, fxStrings) = runCapture("/usr/bin/strings", [fcpFxPlugBin])
    let requiredSelectors = [
        "imageOrigin",
        "imageSource",
        "parameterID",
        "mediaTime",
        "requestError",
        "initWithSource:time:includeFilters:parameterID:",
        "startTimeForEffect:",
        "durationTimeForEffect:",
        "frameDuration:",
        "addImageReferenceWithName:parameterID:parameterFlags:",
    ]
    let missing = requiredSelectors.filter { !fxStrings.contains($0) }
    check("Real Apple FxPlug.framework exports required selectors", missing.isEmpty, missing.isEmpty ? "\(requiredSelectors.count)/\(requiredSelectors.count)" : "missing: \(missing.joined(separator: ", "))")
}

// Verify only BENDRTransitionFilter implements scheduleInputs; the 7 single-clip filters must omit it
let (_, nmSyms) = runCapture("/usr/bin/nm", ["-U", binaryPath])
let singleClipFilters = [
    "BENDRGradeFilter", "BENDROpticsFilter", "BENDRCRTFilter",
    "BENDRVHSFilter", "BENDRColourFilter", "BENDRCorruptFilter", "BENDRSignalLabFilter"
]
let badSingleClipSchedule = singleClipFilters.contains { cls in
    nmSyms.contains("\(cls)") && nmAll.split(separator: "\n").contains { line in
        line.contains(cls) && line.contains("scheduleInputs")
    }
}
check("Single-clip filter classes omit scheduleInputs", !badSingleClipSchedule)
let transitionHasSchedule = nmAll.split(separator: "\n").contains { line in
    line.contains("BENDRTransitionFilter") && line.contains("scheduleInputs")
}
check("BENDRTransitionFilter exports scheduleInputs", transitionHasSchedule)

if let data = try? Data(contentsOf: plistURL),
   let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
   let plugins = plist["ProPlugPlugInList"] as? [[String: Any]] {
    check("ProPlugPlugInList declares 8 core plugins", plugins.count == 8, "\(plugins.count) declared")
    for entry in plugins {
        let cls = entry["className"] as? String ?? ""
        let name = entry["displayName"] as? String ?? cls
        check("Exported ObjC class \(cls)", nmOut.contains("_OBJC_CLASS_$_" + cls), name)
    }
} else {
    check("Read BENDRService.pluginkit Info.plist", false)
}

// 3b. Verify installed BENDR Transition .motr using Foundation XMLDocument (Santa-safe)
let motrPath = "\(NSHomeDirectory())/Movies/Motion Templates.localized/Transitions.localized/BENDR/BENDR Transition/BENDR Transition.motr"
if fm.fileExists(atPath: motrPath) {
    do {
        let doc = try XMLDocument(contentsOf: URL(fileURLWithPath: motrPath), options: [])
        let motrXml = try String(contentsOfFile: motrPath, encoding: .utf8)
        let targets = (try? doc.nodes(forXPath: "//publishSettings/target")) as? [XMLElement] ?? []
        let channels = targets.compactMap { $0.attribute(forName: "channel")?.stringValue }
        let audioTimings = (try? doc.nodes(forXPath: "//audio[@name='Audio Layer']//timing")) as? [XMLElement] ?? []
        let audioOuts = audioTimings.compactMap { $0.attribute(forName: "out")?.stringValue }
        let audioOk = !audioOuts.isEmpty && audioOuts.allSatisfy { $0 == "7431424 7680000 1 0" }
        let okMotr = motrXml.contains("name=\"Transition A\"")
            && motrXml.contains("name=\"Transition B\"")
            && motrXml.contains("id=\"9200\"")
            && !channels.contains("./9200")
            && !channels.contains("./10001")
            && channels.first == "./9201"
            && motrXml.contains("name=\"Drop Zone Type\" id=\"321\"")
            && motrXml.contains("value=\"2\"")
            && audioOk
        check("Installed BENDR Transition .motr valid XML (unpublished 9200/10001, 9201 first, 30f audio)", okMotr, "first=\(channels.first ?? "nil"), audio=\(audioOuts.joined(separator: ","))")
    } catch {
        check("Parse installed BENDR Transition .motr with XMLDocument", false, error.localizedDescription)
    }
} else {
    check("Installed BENDR Transition .motr exists", false, motrPath)
}

// 4. Load shipped precompiled default.metallib directly on GPU and verify all 8 kernels via reflection
guard let device = MTLCreateSystemDefaultDevice() else {
    check("Metal GPU device available", false)
    exit(1)
}
let expectedKernels: [(name: String, expectedBuf0Size: Int?)] = [
    ("bendrGrade", 136),
    ("bendrOptics", 96),
    ("bendrCRT", 224),
    ("bendrVHS", 184),
    ("bendrColour", 248),
    ("bendrCorrupt", 64),
    ("bendrSignalLab", 112),
    ("bendrTransition", 192),
]
do {
    let lib = try device.makeLibrary(URL: URL(fileURLWithPath: metallibPath))
    check("Shipped default.metallib loaded on \(device.name)", true)
    for spec in expectedKernels {
        if let fn = lib.makeFunction(name: spec.name) {
            var reflection: MTLAutoreleasedComputePipelineReflection?
            _ = try device.makeComputePipelineState(function: fn, options: .bindingInfo, reflection: &reflection)
            let buf0 = reflection?.bindings.compactMap { $0 as? MTLBufferBinding }.first(where: { $0.index == 0 })
            let size = buf0?.bufferDataSize ?? -1
            let sizeOk = (size > 0 && size % 4 == 0) && (spec.expectedBuf0Size == nil || size == spec.expectedBuf0Size!)
            check("Precompiled GPU pipeline '\(spec.name)'", sizeOk, "buf0=\(size)B")
        } else {
            check("Precompiled GPU pipeline '\(spec.name)'", false, "function missing")
        }
    }
} catch {
    check("Load shipped default.metallib", false, error.localizedDescription)
}

print("==================================================")
print("PlugInKit Verification Result: \(passCount) passed, \(failCount) failed")
print("==================================================")
if failCount > 0 { exit(1) }
