#!/usr/bin/env swift
// test_struct_alignments.swift - Validates real Swift *Params.swift structs 1:1 against Metal shader structs

import Foundation

print("==================================================")
print("📏 BENDR Swift <-> Metal Struct ABI & Alignment Test")
print("==================================================")

struct PluginSpec {
    let name: String
    let swiftPath: String
    let swiftStruct: String
    let metalPath: String
    let metalStruct: String
}

let specs: [PluginSpec] = [
    PluginSpec(name: "BENDR VHS",        swiftPath: "BENDRVHSService/BENDRVHSParams.swift",             swiftStruct: "VHSParams",        metalPath: "BENDRVHSService/Metal/BENDRVHS.metal",             metalStruct: "VHSParams"),
    PluginSpec(name: "BENDR CRT",        swiftPath: "BENDRCRTService/BENDRCRTParams.swift",             swiftStruct: "CRTParams",        metalPath: "BENDRCRTService/Metal/BENDRCRT.metal",             metalStruct: "Constants"),
    PluginSpec(name: "BENDR Feedback",   swiftPath: "BENDRFeedbackService/BENDRFeedbackParams.swift",   swiftStruct: "FeedbackParams",   metalPath: "BENDRFeedbackService/Metal/BENDRFeedback.metal",   metalStruct: "FeedbackParams"),
    PluginSpec(name: "BENDR Colour",     swiftPath: "BENDRColourService/BENDRColourParams.swift",       swiftStruct: "ColourParams",     metalPath: "BENDRColourService/Metal/BENDRColour.metal",       metalStruct: "ColourParams"),
    PluginSpec(name: "BENDR Scan",       swiftPath: "BENDRScanService/BENDRScanParams.swift",           swiftStruct: "ScanParams",       metalPath: "BENDRScanService/Metal/BENDRScan.metal",           metalStruct: "ScanParams"),
    PluginSpec(name: "BENDR Corrupt",    swiftPath: "BENDRCorruptService/BENDRCorruptParams.swift",     swiftStruct: "CorruptParams",    metalPath: "BENDRCorruptService/Metal/BENDRCorrupt.metal",     metalStruct: "CorruptParams"),
    PluginSpec(name: "BENDR Melt",       swiftPath: "BENDRMeltService/BENDRMeltParams.swift",           swiftStruct: "MeltParams",       metalPath: "BENDRMeltService/Metal/BENDRMelt.metal",           metalStruct: "MeltParams"),
    PluginSpec(name: "BENDR Dirty",      swiftPath: "BENDRDirtyService/BENDRDirtyParams.swift",         swiftStruct: "DirtyParams",      metalPath: "BENDRDirtyService/Metal/BENDRDirty.metal",         metalStruct: "DirtyParams"),
    PluginSpec(name: "BENDR Flow",       swiftPath: "BENDRFlowService/BENDRFlowParams.swift",           swiftStruct: "FlowParams",       metalPath: "BENDRFlowService/Metal/BENDRFlow.metal",           metalStruct: "FlowParams"),
    PluginSpec(name: "BENDR Signal Lab", swiftPath: "BENDRSignalLabService/BENDRSignalLabParams.swift", swiftStruct: "SignalLabParams",  metalPath: "BENDRSignalLabService/Metal/BENDRSignalLab.metal", metalStruct: "SignalLabParams"),
    PluginSpec(name: "BENDR Synth",      swiftPath: "BENDRSynthService/BENDRSynthParams.swift",         swiftStruct: "SynthParams",      metalPath: "BENDRSynthService/Metal/BENDRSynth.metal",         metalStruct: "SynthParams"),
    PluginSpec(name: "BENDR Transition", swiftPath: "BENDRTransitionService/BENDRTransitionParams.swift", swiftStruct: "TransitionParams", metalPath: "BENDRTransitionService/Metal/BENDRTransition.metal", metalStruct: "TransitionParams"),
    PluginSpec(name: "BENDR Spatial",    swiftPath: "BENDRSpatialService/BENDRSpatialParams.swift",     swiftStruct: "SpatialParams",    metalPath: "BENDRSpatialService/Metal/BENDRSpatial.metal",     metalStruct: "SpatialParams"),
    PluginSpec(name: "BENDR Optics",     swiftPath: "BENDROpticsService/BENDROpticsParams.swift",       swiftStruct: "OpticsParams",     metalPath: "BENDROpticsService/Metal/BENDROptics.metal",       metalStruct: "OpticsParams"),
    PluginSpec(name: "BENDR Grade",      swiftPath: "BENDRGradeService/BENDRGradeParams.swift",         swiftStruct: "GradeParams",      metalPath: "BENDRGradeService/Metal/BENDRGrade.metal",         metalStruct: "GradeParams"),
]

enum ScalarKind: String, Equatable {
    case f32
    case u32
    case i32
    case f32x2
    case f32x3
    case f32x4

    var size: Int {
        switch self {
        case .f32, .u32, .i32: return 4
        case .f32x2: return 8
        case .f32x3: return 16
        case .f32x4: return 16
        }
    }

    var alignment: Int {
        switch self {
        case .f32, .u32, .i32: return 4
        case .f32x2: return 8
        case .f32x3: return 16
        case .f32x4: return 16
        }
    }
}

struct FieldDecl {
    let name: String
    let kind: ScalarKind
}

func extractStructBody(source: String, structName: String) -> String? {
    let cleaned = stripComments(source)
    let pattern = "struct\\s+\(NSRegularExpression.escapedPattern(for: structName))\\b[^{]*\\{"
    guard let regex = try? NSRegularExpression(pattern: pattern),
          let match = regex.firstMatch(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned)),
          let openRange = Range(match.range, in: cleaned) else {
        return nil
    }
    var depth = 1
    var idx = openRange.upperBound
    let start = idx
    while idx < cleaned.endIndex && depth > 0 {
        let ch = cleaned[idx]
        if ch == "{" { depth += 1 }
        else if ch == "}" { depth -= 1 }
        if depth == 0 {
            return String(cleaned[start..<idx])
        }
        idx = cleaned.index(after: idx)
    }
    return nil
}

func stripComments(_ body: String) -> String {
    var out = body
    if let blockRegex = try? NSRegularExpression(pattern: "/\\*[\\s\\S]*?\\*/") {
        out = blockRegex.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out), withTemplate: "")
    }
    if let lineRegex = try? NSRegularExpression(pattern: "//[^\\n]*") {
        out = lineRegex.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out), withTemplate: "")
    }
    return out
}

func mapSwiftType(_ raw: String) -> ScalarKind? {
    switch raw.trimmingCharacters(in: .whitespacesAndNewlines) {
    case "Float": return .f32
    case "UInt32": return .u32
    case "Int32": return .i32
    case "SIMD2<Float>", "simd_float2": return .f32x2
    case "SIMD3<Float>", "simd_float3": return .f32x3
    case "SIMD4<Float>", "simd_float4": return .f32x4
    default: return nil
    }
}

func mapMetalType(_ raw: String) -> ScalarKind? {
    switch raw.trimmingCharacters(in: .whitespacesAndNewlines) {
    case "float": return .f32
    case "uint", "uint32_t": return .u32
    case "int", "int32_t": return .i32
    case "float2": return .f32x2
    case "float3": return .f32x3
    case "float4": return .f32x4
    default: return nil
    }
}

func parseSwiftFields(body: String) -> ([FieldDecl], [String]) {
    let cleaned = stripComments(body)
    let pattern = "\\bvar\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*:\\s*([A-Za-z0-9_<>]+)"
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return ([], ["regex error"]) }
    var fields: [FieldDecl] = []
    var errors: [String] = []
    for line in cleaned.components(separatedBy: .newlines) {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty || trimmed.hasPrefix("func ") || trimmed.hasPrefix("static ") || trimmed.hasPrefix("init") || trimmed.contains("{") {
            continue
        }
        let ns = trimmed as NSString
        if let m = regex.firstMatch(in: trimmed, range: NSRange(location: 0, length: ns.length)) {
            let name = ns.substring(with: m.range(at: 1))
            let typeStr = ns.substring(with: m.range(at: 2))
            if let kind = mapSwiftType(typeStr) {
                fields.append(FieldDecl(name: name, kind: kind))
            } else {
                errors.append("Unsupported Swift field type '\(typeStr)' on '\(name)'")
            }
        }
    }
    return (fields, errors)
}

func parseMetalFields(body: String) -> ([FieldDecl], [String]) {
    let cleaned = stripComments(body)
    let typeRegex = try? NSRegularExpression(pattern: "^\\s*([A-Za-z_][A-Za-z0-9_]*)\\s+(.+)$")
    var fields: [FieldDecl] = []
    var errors: [String] = []
    for stmt in cleaned.components(separatedBy: ";") {
        let trimmed = stmt.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { continue }
        let ns = trimmed as NSString
        guard let regex = typeRegex,
              let m = regex.firstMatch(in: trimmed, range: NSRange(location: 0, length: ns.length)) else {
            continue
        }
        let typeStr = ns.substring(with: m.range(at: 1))
        let rest = ns.substring(with: m.range(at: 2))
        guard let kind = mapMetalType(typeStr) else {
            errors.append("Unsupported Metal field type '\(typeStr)' in '\(trimmed)'")
            continue
        }
        for rawName in rest.components(separatedBy: ",") {
            let namePart = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            if namePart.isEmpty { continue }
            if namePart.contains("[") {
                errors.append("Unsupported fixed-size Metal array field '\(namePart)' in struct")
                continue
            }
            fields.append(FieldDecl(name: namePart, kind: kind))
        }
    }
    return (fields, errors)
}

func computeLayout(_ fields: [FieldDecl]) -> (offsets: [Int], size: Int, align: Int, stride: Int) {
    var offset = 0
    var maxAlign = 1
    var offsets: [Int] = []
    for f in fields {
        let a = f.kind.alignment
        if a > maxAlign { maxAlign = a }
        let rem = offset % a
        if rem != 0 { offset += (a - rem) }
        offsets.append(offset)
        offset += f.kind.size
    }
    let size = offset
    let rem = size % maxAlign
    let stride = rem == 0 ? size : size + (maxAlign - rem)
    return (offsets, size, maxAlign, stride)
}

let rootDir = FileManager.default.currentDirectoryPath
var passCount = 0
var failCount = 0

for spec in specs {
    let swiftURL = URL(fileURLWithPath: "\(rootDir)/\(spec.swiftPath)")
    let metalURL = URL(fileURLWithPath: "\(rootDir)/\(spec.metalPath)")

    guard let swiftSrc = try? String(contentsOf: swiftURL, encoding: .utf8),
          let metalSrc = try? String(contentsOf: metalURL, encoding: .utf8) else {
        print("  ❌ \(spec.name): failed to read Swift or Metal source")
        failCount += 1
        continue
    }

    guard let swiftBody = extractStructBody(source: swiftSrc, structName: spec.swiftStruct),
          let metalBody = extractStructBody(source: metalSrc, structName: spec.metalStruct) else {
        print("  ❌ \(spec.name): could not locate struct \(spec.swiftStruct) / \(spec.metalStruct)")
        failCount += 1
        continue
    }

    let (sFields, sErrs) = parseSwiftFields(body: swiftBody)
    let (mFields, mErrs) = parseMetalFields(body: metalBody)

    var issues: [String] = sErrs + mErrs
    if sFields.isEmpty || mFields.isEmpty {
        issues.append("parsed 0 fields (swift=\(sFields.count), metal=\(mFields.count))")
    }
    if sFields.count != mFields.count {
        issues.append("field count mismatch: swift=\(sFields.count) vs metal=\(mFields.count)")
    }

    let sLayout = computeLayout(sFields)
    let mLayout = computeLayout(mFields)

    let pairCount = min(sFields.count, mFields.count)
    for i in 0..<pairCount {
        let sf = sFields[i]
        let mf = mFields[i]
        if sf.kind != mf.kind {
            issues.append("field #\(i) type mismatch: swift \(sf.name):\(sf.kind.rawValue) vs metal \(mf.name):\(mf.kind.rawValue)")
        }
        if sLayout.offsets[i] != mLayout.offsets[i] {
            issues.append("field #\(i) offset mismatch: swift @\(sLayout.offsets[i])B vs metal @\(mLayout.offsets[i])B")
        }
        if sf.name != mf.name {
            // Note minor naming differences only as an error if types differ; check exact names except known legacy aliases
            let allowedAliases: Set<String> = [
                "rGain:rG", "gGain:gG", "bGain:bG",
                "lines:scanLines", "samples:scanSamples"
            ]
            if !allowedAliases.contains("\(sf.name):\(mf.name)") && !allowedAliases.contains("\(mf.name):\(sf.name)") {
                issues.append("field #\(i) name drift: swift '\(sf.name)' vs metal '\(mf.name)'")
            }
        }
    }

    if sLayout.size != mLayout.size || sLayout.stride != mLayout.stride || sLayout.align != mLayout.align {
        issues.append("layout mismatch: swift(\(sLayout.size)B/\(sLayout.stride)B/a\(sLayout.align)) vs metal(\(mLayout.size)B/\(mLayout.stride)B/a\(mLayout.align))")
    }
    if sLayout.align < 4 || sLayout.stride % 4 != 0 {
        issues.append("Metal buffer alignment violation: stride=\(sLayout.stride), align=\(sLayout.align)")
    }

    if issues.isEmpty {
        print("  ✅ \(spec.name) (\(spec.swiftStruct) <-> \(spec.metalStruct)): \(sFields.count) fields, size=\(sLayout.size)B, stride=\(sLayout.stride)B, align=\(sLayout.align)B")
        passCount += 1
    } else {
        print("  ❌ \(spec.name) (\(spec.swiftStruct) <-> \(spec.metalStruct)):")
        for err in issues {
            print("     - \(err)")
        }
        failCount += 1
    }
}

print("==================================================")
if failCount == 0 {
    print("🎉 All \(passCount)/\(specs.count) Real Swift <-> Metal Parameter Structs Match Byte-for-Byte!")
} else {
    print("❌ \(failCount) struct ABI mismatch(es) found (\(passCount)/\(specs.count) passed).")
    exit(1)
}
