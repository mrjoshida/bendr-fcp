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
let (_, stringsOut) = runCapture("/usr/bin/strings", [binaryPath])
check("Binary uses real Apple NeedsFullBuffer property key", stringsOut.contains("NeedsFullBuffer") && !stringsOut.contains("kFxPropertyKey_NeedsFullBuffer"))
check("Binary uses real Apple PixelTransformSupport property key", stringsOut.contains("PixelTransformSupport") && !stringsOut.contains("kFxPropertyKey_PixelTransformSupport"))
check("Binary uses real Apple VariesWhenParamsAreStatic property key", stringsOut.contains("VariesWhenParamsAreStatic") && !stringsOut.contains("kFxPropertyKey_VariesWhenParamsAreStatic"))
check("Binary uses real Apple DesiredProcessingColorInfo property key", stringsOut.contains("DesiredProcessingColorInfo") && !stringsOut.contains("kFxPropertyKey_DesiredProcessingColorInfo"))

func archesForBinary(_ path: String) -> [String] {
    let (status, out) = runCapture("/usr/bin/lipo", ["-archs", path])
    guard status == 0 else { return [] }
    return out.split(whereSeparator: { $0.isWhitespace }).map(String.init)
}

func resolveArm64Selrefs(_ path: String, arch: String) -> [UInt64: String] {
    let (_, methOut) = runCapture("/usr/bin/otool", ["-arch", arch, "-s", "__TEXT", "__objc_methname", path])
    var baseAddr: UInt64 = 0
    var bytes: [UInt8] = []
    for line in methOut.components(separatedBy: "\n") {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let parts = trimmed.split(whereSeparator: { $0.isWhitespace })
        guard parts.count >= 2, let addr = UInt64(parts[0], radix: 16) else { continue }
        if baseAddr == 0 { baseAddr = addr }
        for word in parts.dropFirst() {
            let clean = String(word)
            guard clean.count == 8, let val = UInt32(clean, radix: 16) else {
                // Handle trailing shorter word at end of section in byte order (little-endian)
                var idx = clean.startIndex
                while idx < clean.endIndex {
                    let next = clean.index(idx, offsetBy: 2, limitedBy: clean.endIndex) ?? clean.endIndex
                    if let b = UInt8(clean[idx..<next], radix: 16) { bytes.append(b) }
                    idx = next
                }
                continue
            }
            bytes.append(UInt8(val & 0xFF))
            bytes.append(UInt8((val >> 8) & 0xFF))
            bytes.append(UInt8((val >> 16) & 0xFF))
            bytes.append(UInt8((val >> 24) & 0xFF))
        }
    }
    func readCString(at target: UInt64) -> String? {
        guard baseAddr > 0, target >= baseAddr else { return nil }
        let off = Int(target - baseAddr)
        guard off >= 0 && off < bytes.count else { return nil }
        var end = off
        while end < bytes.count && bytes[end] != 0 { end += 1 }
        return String(bytes: bytes[off..<end], encoding: .utf8)
    }

    var map: [UInt64: String] = [:]
    for seg in ["__DATA", "__DATA_CONST"] {
        let (_, selOut) = runCapture("/usr/bin/otool", ["-arch", arch, "-v", "-s", seg, "__objc_selrefs", path])
        for line in selOut.components(separatedBy: "\n") {
            let parts = line.trimmingCharacters(in: .whitespaces).split(whereSeparator: { $0.isWhitespace })
            guard parts.count >= 2,
                  let refAddr = UInt64(parts[0], radix: 16),
                  parts[1].hasPrefix("0x"),
                  let rawPtr = UInt64(parts[1].dropFirst(2), radix: 16) else { continue }
            // Strip arm64 chained-fixup metadata bits to obtain vmaddr offset within __TEXT
            let segBase = baseAddr & ~0xFFFFFFFF
            let target = segBase | (rawPtr & 0xFFFFFFFF)
            if let name = readCString(at: target) {
                map[refAddr] = name
            }
        }
    }
    return map
}

// Helper: parse `otool -arch <arch> -ov` class baseMethods (before baseProtocols)
func parseObjCMethods(otoolOutput: String, targetClass: String, selrefs: [UInt64: String] = [:]) -> [(selector: String, types: String, imp: String)] {
    let lines = otoolOutput.components(separatedBy: "\n")
    var results: [(selector: String, types: String, imp: String)] = []
    var inTargetClass = false
    var inBaseMethods = false
    var pendingName = ""
    var pendingTypes = ""
    for line in lines {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("name ") {
            let parts = trimmed.split(separator: " ", omittingEmptySubsequences: true)
            if let last = parts.last, !inBaseMethods {
                inTargetClass = (String(last) == targetClass)
            } else if inBaseMethods {
                var sel = parts.last.map(String.init) ?? ""
                if sel.hasPrefix("(0x") && sel.hasSuffix(")"),
                   let addr = UInt64(sel.dropFirst(3).dropLast(), radix: 16),
                   let resolved = selrefs[addr] {
                    sel = resolved
                }
                pendingName = sel
            }
        } else if inTargetClass && trimmed.hasPrefix("baseMethods ") {
            if trimmed.contains(" 0x0") || trimmed.contains("__mh_execute_header") {
                inBaseMethods = false
            } else {
                inBaseMethods = true
            }
            pendingName = ""
            pendingTypes = ""
        } else if inBaseMethods && (trimmed.hasPrefix("baseProtocols ") || trimmed.hasPrefix("ivars ") || trimmed.hasPrefix("baseProperties ") || trimmed.hasPrefix("classMethods ")) {
            inBaseMethods = false
            inTargetClass = false
        } else if inBaseMethods && trimmed.hasPrefix("types ") {
            pendingTypes = trimmed.split(separator: " ", omittingEmptySubsequences: true).last.map(String.init) ?? ""
        } else if inBaseMethods && trimmed.hasPrefix("imp ") {
            results.append((selector: pendingName, types: pendingTypes, imp: trimmed))
            pendingName = ""
            pendingTypes = ""
        }
    }
    return results
}

func checkFxPlugBinary(_ path: String, label: String) {
    let arches = archesForBinary(path)
    guard !arches.isEmpty else {
        check("\(label) reports architectures via lipo", false, path)
        return
    }
    for arch in arches {
        let isArm64 = arch.hasPrefix("arm64")
        let boolCode = isArm64 ? "B" : "c"
        let (_, otoolOut) = runCapture("/usr/bin/otool", ["-arch", arch, "-ov", path])
        let selrefs = isArm64 ? resolveArm64Selrefs(path, arch: arch) : [:]
        let tileMethods = parseObjCMethods(otoolOutput: otoolOut, targetClass: "FxImageTile", selrefs: selrefs)
        let reqMethods = parseObjCMethods(otoolOutput: otoolOut, targetClass: "FxImageTileRequest", selrefs: selrefs)
        let timingMethods = parseObjCMethods(otoolOutput: otoolOut, targetClass: "FxRemoteTimingHandler", selrefs: selrefs)
        let paramMethods = parseObjCMethods(otoolOutput: otoolOut, targetClass: "FxRemoteParameterHandler", selrefs: selrefs)
        let checks: [(cls: String, methods: [(selector: String, types: String, imp: String)], expected: [(String, String)])] = [
            ("FxImageTile", tileMethods, [
                ("imageOrigin", "Q16@0:8"),
                ("imageSource", "Q16@0:8"),
                ("parameterID", "I16@0:8"),
                ("mediaTime", "{?=qiIq}16@0:8"),
                ("requestError", "@16@0:8"),
                ("scaleX", "d16@0:8"),
                ("scaleY", "d16@0:8"),
                ("colorSpace", "^{CGColorSpace=}16@0:8"),
                ("colorSpaceType", "Q16@0:8"),
                ("metalTextureForDevice:", "@24@0:8@16"),
            ]),
            ("FxImageTileRequest", reqMethods, [
                ("initWithSource:time:includeFilters:parameterID:", "@56@0:8Q16{?=qiIq}24\(boolCode)48I52"),
            ]),
            ("FxRemoteTimingHandler", timingMethods, [
                ("startTimeForEffect:", "v24@0:8^{?=qiIq}16"),
                ("durationTimeForEffect:", "v24@0:8^{?=qiIq}16"),
                ("frameDuration:", "v24@0:8^{?=qiIq}16"),
            ]),
            ("FxRemoteParameterHandler", paramMethods, [
                ("addImageReferenceWithName:parameterID:parameterFlags:", "\(boolCode)32@0:8@16I24I28"),
            ]),
        ]
        var missing: [String] = []
        var totalExpected = 0
        for group in checks {
            for (sel, enc) in group.expected {
                totalExpected += 1
                let hit = group.methods.contains { ($0.selector == sel || $0.imp.contains("-[\(group.cls) \(sel)]")) && $0.types == enc }
                if !hit { missing.append("\(group.cls).\(sel)(\(enc))") }
            }
        }
        check("\(label) [\(arch)] exports exact selector encodings", missing.isEmpty, missing.isEmpty ? "\(totalExpected)/\(totalExpected)" : "missing: \(missing.joined(separator: ", "))")
    }
}

// Verify embedded FxPlug.framework (and FCP's when installed) across ALL slices via lipo + otool -arch <arch> -ov
let embeddedFxPlugBin = "\(pluginkitPath)/Contents/Frameworks/FxPlug.framework/Versions/A/FxPlug"
if fm.fileExists(atPath: embeddedFxPlugBin) {
    checkFxPlugBinary(embeddedFxPlugBin, label: "Embedded FxPlug.framework")
} else {
    check("Embedded FxPlug.framework binary exists", false, embeddedFxPlugBin)
}
let fcpFxPlugBin = "/Applications/Final Cut Pro.app/Contents/Frameworks/FxPlug.framework/Versions/A/FxPlug"
if fm.fileExists(atPath: fcpFxPlugBin) {
    checkFxPlugBinary(fcpFxPlugBin, label: "Final Cut Pro FxPlug.framework")
}

// Verify BENDRTransitionFilter exports scheduleInputs across ALL slices; single-clip filters omit it
let serviceArches = archesForBinary(binaryPath)
let singleClipFilters = [
    "BENDRGradeFilter", "BENDROpticsFilter", "BENDRCRTFilter",
    "BENDRVHSFilter", "BENDRColourFilter", "BENDRCorruptFilter", "BENDRSignalLabFilter"
]
check("BENDRService reports architectures via lipo", !serviceArches.isEmpty, serviceArches.joined(separator: ", "))
for arch in serviceArches {
    let isArm64 = arch.hasPrefix("arm64")
    let boolCode = isArm64 ? "B" : "c"
    let expectedScheduleTypes = "\(boolCode)64@0:8^@16@24{?=qiIq}32^@56"
    let (_, serviceOtool) = runCapture("/usr/bin/otool", ["-arch", arch, "-ov", binaryPath])
    let selrefs = isArm64 ? resolveArm64Selrefs(binaryPath, arch: arch) : [:]
    if isArm64 {
        check("Resolved \(arch) __objc_selrefs for BENDRService", !selrefs.isEmpty, "\(selrefs.count) selrefs")
    }
    var emptySingleClip: [String] = []
    var badSingleClip: [String] = []
    for cls in singleClipFilters {
        let methods = parseObjCMethods(otoolOutput: serviceOtool, targetClass: cls, selrefs: selrefs)
        if methods.isEmpty { emptySingleClip.append(cls) }
        if methods.contains(where: { $0.selector == "scheduleInputs:withPluginState:atTime:error:" }) {
            badSingleClip.append(cls)
        }
    }
    check(
        "Single-clip filter baseMethods [\(arch)] parsed non-empty and omit scheduleInputs",
        emptySingleClip.isEmpty && badSingleClip.isEmpty,
        (emptySingleClip.isEmpty && badSingleClip.isEmpty) ? "7/7" : "empty=\(emptySingleClip) bad=\(badSingleClip)"
    )
    let transMethods = parseObjCMethods(otoolOutput: serviceOtool, targetClass: "BENDRTransitionFilter", selrefs: selrefs)
    let transScheduleOk = transMethods.contains {
        $0.selector == "scheduleInputs:withPluginState:atTime:error:" && $0.types == expectedScheduleTypes
    }
    check("BENDRTransitionFilter baseMethods [\(arch)] exports scheduleInputs (\(expectedScheduleTypes))", transScheduleOk)
}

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

// 3b. Verify base BENDR Transition .motr + all 15 preset .motr files using Foundation XMLDocument (Santa-safe)
let transRoot = "\(NSHomeDirectory())/Movies/Motion Templates.localized/Transitions.localized"
var motrPaths: [String] = ["\(transRoot)/BENDR/BENDR Transition/BENDR Transition.motr"]
let presetsDir = "\(transRoot)/BENDR - Transitions"
if let presetEntries = try? fm.contentsOfDirectory(atPath: presetsDir) {
    for entry in presetEntries.sorted() {
        let p = "\(presetsDir)/\(entry)/\(entry).motr"
        if fm.fileExists(atPath: p) { motrPaths.append(p) }
    }
}
var motrFailures: [String] = []
for path in motrPaths {
    let label = URL(fileURLWithPath: path).lastPathComponent
    guard fm.fileExists(atPath: path) else {
        motrFailures.append("\(label) missing")
        continue
    }
    do {
        let doc = try XMLDocument(contentsOf: URL(fileURLWithPath: path), options: [])
        let motrXml = try String(contentsOfFile: path, encoding: .utf8)
        let targets = (try? doc.nodes(forXPath: "//publishSettings/target")) as? [XMLElement] ?? []
        let channels = targets.compactMap { $0.attribute(forName: "channel")?.stringValue }
        let audioTimings = (try? doc.nodes(forXPath: "//audio[@name='Audio Layer']//timing")) as? [XMLElement] ?? []
        let audioOuts = audioTimings.compactMap { $0.attribute(forName: "out")?.stringValue }
        let audioOk = !audioOuts.isEmpty && audioOuts.allSatisfy { $0 == "7431424 7680000 1 0" }
        let dzANodes = (try? doc.nodes(forXPath: "//scenenode[@name='Transition A']//parameter[@name='Drop Zone Type' and @id='321']")) as? [XMLElement] ?? []
        let dzBNodes = (try? doc.nodes(forXPath: "//scenenode[@name='Transition B']//parameter[@name='Drop Zone Type' and @id='321']")) as? [XMLElement] ?? []
        let dzAOk = dzANodes.count == 1 && dzANodes[0].attribute(forName: "value")?.stringValue == "1"
        let dzBOk = dzBNodes.count == 1 && dzBNodes[0].attribute(forName: "value")?.stringValue == "2"
        let rmZeroOk = motrXml.contains("<renderModel>0</renderModel>") && !motrXml.contains("<renderModel>1</renderModel>")
        let ok = motrXml.contains("name=\"Transition A\"")
            && motrXml.contains("name=\"Transition B\"")
            && motrXml.contains("id=\"9200\"")
            && !channels.contains("./9200")
            && !channels.contains("./10001")
            && channels.first == "./9201"
            && dzAOk
            && dzBOk
            && audioOk
            && rmZeroOk
        if !ok { motrFailures.append("\(label) invalid(first=\(channels.first ?? "nil"),dzA=\(dzAOk),dzB=\(dzBOk),audio=\(audioOuts.joined(separator: ",")),rm0=\(rmZeroOk))") }
    } catch {
        motrFailures.append("\(label) parseError:\(error.localizedDescription)")
    }
}
check("All 16 transition .motr files valid XML with renderModel=0 (base + 15 presets)", motrPaths.count == 16 && motrFailures.isEmpty, motrFailures.isEmpty ? "\(motrPaths.count)/16" : "count=\(motrPaths.count) failures=\(motrFailures.joined(separator: "; "))")

// 3c. Verify all 52 installed effect .moef files parse as valid XML with renderModel=0
let effectsRoot = "\(NSHomeDirectory())/Movies/Motion Templates.localized/Effects.localized"
var moefPaths: [String] = []
if let cats = try? fm.contentsOfDirectory(atPath: effectsRoot) {
    for cat in cats.sorted() where cat == "BENDR" || cat.hasPrefix("BENDR - ") {
        let catDir = "\(effectsRoot)/\(cat)"
        if let entries = try? fm.contentsOfDirectory(atPath: catDir) {
            for entry in entries.sorted() {
                let p = "\(catDir)/\(entry)/\(entry).moef"
                if fm.fileExists(atPath: p) { moefPaths.append(p) }
            }
        }
    }
}
var moefFailures: [String] = []
for path in moefPaths {
    let label = URL(fileURLWithPath: path).lastPathComponent
    do {
        _ = try XMLDocument(contentsOf: URL(fileURLWithPath: path), options: [])
        let xml = try String(contentsOfFile: path, encoding: .utf8)
        let rmZeroOk = xml.contains("<renderModel>0</renderModel>") && !xml.contains("<renderModel>1</renderModel>")
        let loopOk = !xml.contains("<inpoint>4004 120000 1 0</inpoint>")
            && xml.contains("<inpoint>12007996 120000 1 0</inpoint>")
            && xml.contains("<type>7</type>")
        if !rmZeroOk { moefFailures.append("\(label) badRenderModel") }
        if !loopOk { moefFailures.append("\(label) badLoopEndMarker") }
    } catch {
        moefFailures.append("\(label) parseError:\(error.localizedDescription)")
    }
}
check("All 52 effect .moef files valid XML with renderModel=0 (7 core + 45 presets)", moefPaths.count == 52 && moefFailures.isEmpty, moefFailures.isEmpty ? "\(moefPaths.count)/52" : "count=\(moefPaths.count) failures=\(moefFailures.joined(separator: "; "))")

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
