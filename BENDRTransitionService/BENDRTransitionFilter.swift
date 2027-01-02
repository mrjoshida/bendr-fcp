// BENDRTransitionFilter.swift: FxTileableEffect implementation for BENDR Transition
// Supports stateless A/B blends, wipes, keyers, dirty mixer, and deterministic bounded-lookback melts.

import Foundation
import FxPlug
import CoreMedia

@objc(BENDRTransitionFilter)
public class BENDRTransitionFilter: NSObject, FxTileableEffect {

    private let apiManager: PROAPIAccessing

    @objc(initWithAPIManager:)
    public required init(apiManager: PROAPIAccessing) {
        self.apiManager = apiManager
        super.init()
    }

    public func properties(_ properties: AutoreleasingUnsafeMutablePointer<NSDictionary?>) throws {
        properties.pointee = [
            kFxPropertyKey_MayRemapTime: true,
            kFxPropertyKey_VariesWhenParamsAreStatic: true,
            kFxPropertyKey_PixelTransformSupport: NSNumber(value: FxPixelTransformSupport.scale.rawValue),
            kFxPropertyKey_DesiredProcessingColorInfo: NSNumber(value: FxImageColorInfo.RGB_GAMMA_VIDEO.rawValue),
            kFxPropertyKey_NeedsFullBuffer: true
        ] as NSDictionary
    }

    public func addParameters() throws {
        guard let parmsApi = apiManager.api(for: FxParameterCreationAPI_v5.self) as? FxParameterCreationAPI_v5 else {
            return
        }

        // Image well wired by .motr to Transition B (unpublished in FCP Inspector)
        _ = parmsApi.addImageReference(
            withName: "Transition B",
            parameterID: TransitionParamID.transitionB.rawValue,
            parameterFlags: FxParameterFlags.NOT_ANIMATABLE.rawValue
        )

        // Group 1: Transition & Blend (labels aligned with bendr mix_strip.js & canonical bottom-left math)
        parmsApi.addPopupMenu(withName: "Transition Type", parameterID: TransitionParamID.mixMode.rawValue, defaultValue: 0, menuEntries: [
            "Cross Dissolve",
            "Horizontal Wipe",
            "Vertical Wipe",
            "Diagonal Wipe",
            "Box / Rectangle Wipe",
            "Circle Wipe",
            "Horizontal Split",
            "Vertical Split",
            "Venetian Blinds V",
            "Venetian Blinds H",
            "Clock Wipe",
            "Diagonal Bars",
            "Blocks / Noise Wipe",
            "Slide Right",
            "Slide Left",
            "Slide Up",
            "Slide Down",
            "Stretch Right",
            "Stretch Left",
            "Stretch Up",
            "Stretch Down"
        ], parameterFlags: 0)
        parmsApi.addPopupMenu(withName: "Blend Mode", parameterID: TransitionParamID.mixBlend.rawValue, defaultValue: 0, menuEntries: [
            "Normal / Mix", "Additive", "Non-Additive", "Difference", "Multiply", "Screen",
            "Darken", "Exclusion", "Subtract", "Overlay", "Hard Light", "Soft Light",
            "Vivid Light", "Pin Light", "Color Dodge", "Color Burn", "Divide", "Wrap Add",
            "XOR Logic", "AND Logic", "Hue", "Saturation", "Color", "Luminosity"
        ], parameterFlags: 0)
        parmsApi.addPopupMenu(withName: "Blend Curve", parameterID: TransitionParamID.blendCurve.rawValue, defaultValue: 0, menuEntries: [
            "Transition (A -> Blend -> B)", "Mixer Hold (A -> Blend)"
        ], parameterFlags: 0)
        parmsApi.addPopupMenu(withName: "Easing Curve", parameterID: TransitionParamID.easeCurve.rawValue, defaultValue: 1, menuEntries: [
            "Linear", "Ease In / Out", "Ease In", "Ease Out", "S-Curve Punch"
        ], parameterFlags: 0)
        parmsApi.addToggleButton(withName: "Manual Progress", parameterID: TransitionParamID.manualProgress.rawValue, defaultValue: false, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Transition Progress", parameterID: TransitionParamID.abMix.rawValue, defaultValue: 0.5, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addPopupMenu(withName: "Alpha Law", parameterID: TransitionParamID.mixAlphaLaw.rawValue, defaultValue: 1, menuEntries: [
            "Classic Peak", "Linear Alpha"
        ], parameterFlags: 0)

        // Group 2: Wipe Geometry
        parmsApi.addFloatSlider(withName: "Wipe Softness", parameterID: TransitionParamID.wipeSoft.rawValue, defaultValue: 0.03, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Wipe Frequency", parameterID: TransitionParamID.wipeDetail.rawValue, defaultValue: 0.3, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Center X", parameterID: TransitionParamID.wipeX.rawValue, defaultValue: 0.0, parameterMin: -1.0, parameterMax: 1.0, sliderMin: -1.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Center Y", parameterID: TransitionParamID.wipeY.rawValue, defaultValue: 0.0, parameterMin: -1.0, parameterMax: 1.0, sliderMin: -1.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addToggleButton(withName: "Invert Wipe", parameterID: TransitionParamID.wipeInv.rawValue, defaultValue: false, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Border Wipe", parameterID: TransitionParamID.wipeBord.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addPopupMenu(withName: "Border Color", parameterID: TransitionParamID.wipeBordCol.rawValue, defaultValue: 0, menuEntries: [
            "White", "Yellow", "Cyan", "Green", "Magenta", "Red", "Blue", "Black"
        ], parameterFlags: 0)
        parmsApi.addIntSlider(withName: "Multi-Tiling", parameterID: TransitionParamID.wipeRep.rawValue, defaultValue: 1, parameterMin: 1, parameterMax: 4, sliderMin: 1, sliderMax: 4, delta: 1, parameterFlags: 0)

        // Group 3: Keyer & Luma Sweep (0..3 match BENDR v40 mixKey indices)
        parmsApi.addPopupMenu(withName: "Key Mode", parameterID: TransitionParamID.mixKey.rawValue, defaultValue: 0, menuEntries: [
            "Off",
            "Luma Key (White / Fixed)",
            "Luma Key (Black / Fixed)",
            "Chroma Key",
            "Luma Sweep (Bright First)",
            "Luma Sweep (Dark First)"
        ], parameterFlags: 0)
        parmsApi.addPopupMenu(withName: "Key Source", parameterID: TransitionParamID.mixKeySrc.rawValue, defaultValue: 0, menuEntries: [
            "Incoming (B)", "Outgoing (A)"
        ], parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Threshold", parameterID: TransitionParamID.mixKeyThresh.rawValue, defaultValue: 0.5, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Softness", parameterID: TransitionParamID.mixKeySoft.rawValue, defaultValue: 0.2, parameterMin: 0.01, parameterMax: 1.0, sliderMin: 0.01, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Chroma Hue", parameterID: TransitionParamID.mixKeyHue.rawValue, defaultValue: 0.33, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addToggleButton(withName: "Invert Key", parameterID: TransitionParamID.mixKeyInv.rawValue, defaultValue: false, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Key Gain", parameterID: TransitionParamID.mixKeyGain.rawValue, defaultValue: 0.5, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Key Density", parameterID: TransitionParamID.mixKeyDens.rawValue, defaultValue: 1.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Edge Width", parameterID: TransitionParamID.mixKeyEdge.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addPopupMenu(withName: "Edge Color", parameterID: TransitionParamID.mixKeyEdgeCol.rawValue, defaultValue: 0, menuEntries: [
            "White", "Yellow", "Cyan", "Green", "Magenta", "Red", "Blue", "Black"
        ], parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Drop Shadow", parameterID: TransitionParamID.mixKeyShadow.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)

        // Group 4: Recursive Melts (bounded lookback unroll)
        parmsApi.addPopupMenu(withName: "Melt Mode", parameterID: TransitionParamID.meltMode.rawValue, defaultValue: 0, menuEntries: [
            "Edge", "Frame", "Motion", "Meld", "Drip", "Bleed"
        ], parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Melt Amount", parameterID: TransitionParamID.edgeAmt.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 2.0, sliderMin: 0.0, sliderMax: 2.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Melt Hold", parameterID: TransitionParamID.edgeHold.rawValue, defaultValue: 0.6, parameterMin: 0.0, parameterMax: 1.5, sliderMin: 0.0, sliderMax: 1.5, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Melt Width", parameterID: TransitionParamID.edgeWidth.rawValue, defaultValue: 0.35, parameterMin: 0.0, parameterMax: 2.0, sliderMin: 0.0, sliderMax: 2.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Edge Creep", parameterID: TransitionParamID.edgeCreep.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Melt Swirl / Angle", parameterID: TransitionParamID.edgeSwirl.rawValue, defaultValue: 0.0, parameterMin: -1.0, parameterMax: 1.0, sliderMin: -1.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Melt Zoom", parameterID: TransitionParamID.meltZoom.rawValue, defaultValue: 0.0, parameterMin: -1.0, parameterMax: 1.0, sliderMin: -1.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Melt Softness", parameterID: TransitionParamID.meltSoft.rawValue, defaultValue: 0.25, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Melt Chroma Bleed", parameterID: TransitionParamID.edgeChroma.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Melt Hue Spin", parameterID: TransitionParamID.meltHue.rawValue, defaultValue: 0.0, parameterMin: -1.0, parameterMax: 1.0, sliderMin: -1.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)

        // Group 5: Dirty Mixer
        parmsApi.addFloatSlider(withName: "Dirty Mixer", parameterID: TransitionParamID.mixDirt.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Dirty Clock Rate", parameterID: TransitionParamID.mixDirtRate.rawValue, defaultValue: 0.35, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Timebase Knock", parameterID: TransitionParamID.mixDirtKnock.rawValue, defaultValue: 0.4, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Crossbar Cuts", parameterID: TransitionParamID.mixDirtCut.rawValue, defaultValue: 0.5, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Line Dropouts", parameterID: TransitionParamID.mixDirtDrop.rawValue, defaultValue: 0.45, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Switching Noise", parameterID: TransitionParamID.mixDirtNoise.rawValue, defaultValue: 0.35, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
    }

    public func pluginState(_ pluginState: AutoreleasingUnsafeMutablePointer<NSData?>, at renderTime: CMTime, quality qualityLevel: UInt) throws {
        guard let parmsApi = apiManager.api(for: FxParameterRetrievalAPI_v6.self) as? FxParameterRetrievalAPI_v6 else {
            return
        }

        var state = TransitionState()
        var fVal: Double = 0.0
        var iVal: Int32 = 0
        var bVal = ObjCBool(false)

        if parmsApi.getIntValue(&iVal, fromParameter: TransitionParamID.mixMode.rawValue, at: renderTime) { state.gpu.mixMode = Float(iVal) }
        if parmsApi.getIntValue(&iVal, fromParameter: TransitionParamID.mixBlend.rawValue, at: renderTime) { state.gpu.mixBlend = Float(iVal) }
        if parmsApi.getIntValue(&iVal, fromParameter: TransitionParamID.blendCurve.rawValue, at: renderTime) { state.gpu.blendCurve = Float(iVal) }
        if parmsApi.getIntValue(&iVal, fromParameter: TransitionParamID.easeCurve.rawValue, at: renderTime) { state.easeCurve = iVal }
        if parmsApi.getBoolValue(&bVal, fromParameter: TransitionParamID.manualProgress.rawValue, at: renderTime) { state.manualMode = bVal.boolValue }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.abMix.rawValue, at: renderTime) { state.manualAbMix = Float(fVal) }
        if parmsApi.getIntValue(&iVal, fromParameter: TransitionParamID.mixAlphaLaw.rawValue, at: renderTime) { state.gpu.mixAlphaLaw = Float(iVal) }

        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.wipeSoft.rawValue, at: renderTime) { state.gpu.wipeSoft = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.wipeDetail.rawValue, at: renderTime) { state.gpu.wipeDetail = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.wipeX.rawValue, at: renderTime) { state.gpu.wipeX = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.wipeY.rawValue, at: renderTime) { state.gpu.wipeY = Float(fVal) }
        if parmsApi.getBoolValue(&bVal, fromParameter: TransitionParamID.wipeInv.rawValue, at: renderTime) { state.gpu.wipeInv = bVal.boolValue ? 1.0 : 0.0 }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.wipeBord.rawValue, at: renderTime) { state.gpu.wipeBord = Float(fVal) }
        if parmsApi.getIntValue(&iVal, fromParameter: TransitionParamID.wipeBordCol.rawValue, at: renderTime) { state.gpu.wipeBordCol = Float(min(max(iVal, 0), 7)) / 7.0 }
        if parmsApi.getIntValue(&iVal, fromParameter: TransitionParamID.wipeRep.rawValue, at: renderTime) { state.gpu.wipeRep = Float(iVal) }

        if parmsApi.getIntValue(&iVal, fromParameter: TransitionParamID.mixKey.rawValue, at: renderTime) { state.gpu.mixKey = Float(iVal) }
        if parmsApi.getIntValue(&iVal, fromParameter: TransitionParamID.mixKeySrc.rawValue, at: renderTime) { state.gpu.mixKeySrc = Float(iVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.mixKeyThresh.rawValue, at: renderTime) { state.gpu.mixKeyThresh = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.mixKeySoft.rawValue, at: renderTime) { state.gpu.mixKeySoft = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.mixKeyHue.rawValue, at: renderTime) { state.gpu.mixKeyHue = Float(fVal) }
        if parmsApi.getBoolValue(&bVal, fromParameter: TransitionParamID.mixKeyInv.rawValue, at: renderTime) { state.gpu.mixKeyInv = bVal.boolValue ? 1.0 : 0.0 }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.mixKeyGain.rawValue, at: renderTime) { state.gpu.mixKeyGain = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.mixKeyDens.rawValue, at: renderTime) { state.gpu.mixKeyDens = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.mixKeyEdge.rawValue, at: renderTime) { state.gpu.mixKeyEdge = Float(fVal) }
        if parmsApi.getIntValue(&iVal, fromParameter: TransitionParamID.mixKeyEdgeCol.rawValue, at: renderTime) { state.gpu.mixKeyEdgeCol = Float(min(max(iVal, 0), 7)) / 7.0 }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.mixKeyShadow.rawValue, at: renderTime) { state.gpu.mixKeyShadow = Float(fVal) }

        if parmsApi.getIntValue(&iVal, fromParameter: TransitionParamID.meltMode.rawValue, at: renderTime) { state.gpu.meltMode = Float(iVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.edgeAmt.rawValue, at: renderTime) { state.gpu.edgeAmt = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.edgeHold.rawValue, at: renderTime) { state.gpu.edgeHold = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.edgeWidth.rawValue, at: renderTime) { state.gpu.edgeWidth = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.edgeCreep.rawValue, at: renderTime) { state.gpu.edgeCreep = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.edgeSwirl.rawValue, at: renderTime) { state.gpu.edgeSwirl = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.meltZoom.rawValue, at: renderTime) { state.gpu.meltZoom = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.meltSoft.rawValue, at: renderTime) { state.gpu.meltSoft = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.edgeChroma.rawValue, at: renderTime) { state.gpu.edgeChroma = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.meltHue.rawValue, at: renderTime) { state.gpu.meltHue = Float(fVal) }

        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.mixDirt.rawValue, at: renderTime) { state.gpu.mixDirt = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.mixDirtRate.rawValue, at: renderTime) { state.gpu.mixDirtRate = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.mixDirtKnock.rawValue, at: renderTime) { state.gpu.mixDirtKnock = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.mixDirtCut.rawValue, at: renderTime) { state.gpu.mixDirtCut = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.mixDirtDrop.rawValue, at: renderTime) { state.gpu.mixDirtDrop = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: TransitionParamID.mixDirtNoise.rawValue, at: renderTime) { state.gpu.mixDirtNoise = Float(fVal) }

        if let timingApi = apiManager.api(for: FxTimingAPI_v4.self) as? FxTimingAPI_v4 {
            var startT = CMTime.zero
            var durT = CMTime.zero
            var frameT = CMTime.zero
            timingApi.startTime(forEffect: &startT)
            timingApi.durationTime(forEffect: &durT)
            timingApi.frameDuration(&frameT)

            let durSec = CMTimeGetSeconds(durT)
            let startSec = CMTimeGetSeconds(startT)
            if durSec.isFinite && durSec > 1e-6 && startSec.isFinite && startT.timescale > 0 && durT.timescale > 0 {
                state.hasTiming = true
                state.effectStartVal = startT.value
                state.effectStartScale = startT.timescale
                state.effectDurVal = durT.value
                state.effectDurScale = durT.timescale
            }
            let frameSec = CMTimeGetSeconds(frameT)
            if frameSec.isFinite && frameSec > 1e-5 && frameT.timescale > 0 && frameT.value > 0 {
                state.frameDurVal = frameT.value
                state.frameDurScale = frameT.timescale
            }
        }

        let nowSec = CMTimeGetSeconds(renderTime)
        state.gpu.abMix = state.resolvedAbMix(atTimeSec: nowSec)
        state.gpu.time = state.localShaderTime(atTimeSec: nowSec)

        let p = state.gpu
        let isFixedKey = p.mixKey > 0.5 && p.mixKey < 3.5
        let isLumaSweep = p.mixKey > 3.5
        let isBoundaryPassthrough = state.gpu.abMix <= 0.0005
            || (state.gpu.abMix >= 0.9995 && p.blendCurve < 0.5 && !isFixedKey && (!isLumaSweep || p.mixKeyDens >= 0.999))
        let edgeHasSeam = (p.meltMode > 0.5) || (p.mixMode > 0.5) || (p.mixKey > 0.5)
        let needsHistory = !isBoundaryPassthrough && edgeHasSeam && p.edgeAmt > 0.002 && p.edgeHold > 0.002

        if needsHistory && nowSec.isFinite {
            let frameDurSec = CMTimeGetSeconds(state.frameDurationCMTime)
            let maxSteps = TransitionState.effectiveMaxLookback(frameDurationSec: frameDurSec)
            if state.hasTiming && frameDurSec.isFinite && frameDurSec > 1e-5 {
                let startSec = CMTimeGetSeconds(state.effectStartCMTime)
                let frameIdx = max(0, Int(floor((nowSec - startSec) / frameDurSec + 0.001)))
                state.lookbackSteps = Int32(min(frameIdx, maxSteps))
            } else if state.manualMode {
                state.lookbackSteps = Int32(maxSteps)
            }
        }

        // Sample keyframed manual progress across lookback steps so manual melts evolve cleanly
        if state.manualMode && state.lookbackSteps > 0 {
            let stepTimes = state.chronologicalStepTimes(endingAt: renderTime)
            state.stepAbMix = stepTimes.map { sampleTime in
                var val: Double = Double(state.manualAbMix)
                if parmsApi.getFloatValue(&val, fromParameter: TransitionParamID.abMix.rawValue, at: sampleTime) {
                    return Float(min(max(val, 0.0), 1.0))
                }
                return min(max(state.manualAbMix, 0.0), 1.0)
            }
        }

        pluginState.pointee = try state.encode() as NSData
    }

    public func scheduleInputs(_ outputImageTileRequests: AutoreleasingUnsafeMutablePointer<NSArray?>, withPluginState pluginState: Data?, at requestTime: CMTime) throws {
        let state = pluginState.flatMap { try? TransitionState.decode(from: $0) } ?? TransitionState()
        let stepTimes = state.chronologicalStepTimes(endingAt: requestTime)

        var requests: [FxImageTileRequest] = []
        requests.reserveCapacity(stepTimes.count * 2)

        for sampleTime in stepTimes {
            if let reqA = FxImageTileRequest(source: .effectClip, time: sampleTime, includeFilters: true, parameterID: 0),
               let reqB = FxImageTileRequest(source: .parameter, time: sampleTime, includeFilters: true, parameterID: TransitionParamID.transitionB.rawValue) {
                requests.append(reqA)
                requests.append(reqB)
            }
        }
        outputImageTileRequests.pointee = requests as NSArray
    }

    private static func hasNonEmptyBounds(_ tile: FxImageTile) -> Bool {
        let b = tile.imagePixelBounds
        return b.right > b.left && b.top > b.bottom
    }

    public func destinationImageRect(_ destinationImageRect: UnsafeMutablePointer<FxRect>, sourceImages: [FxImageTile], destinationImage: FxImageTile, pluginState: Data?, at renderTime: CMTime) throws {
        let validA = sourceImages.last(where: {
            $0.imageSource == .effectClip && $0.requestError == nil && Self.hasNonEmptyBounds($0)
        })
        let validB = sourceImages.last(where: {
            $0.imageSource == .parameter
                && $0.parameterID == TransitionParamID.transitionB.rawValue
                && $0.requestError == nil
                && Self.hasNonEmptyBounds($0)
        })
        destinationImageRect.pointee = validA?.imagePixelBounds ?? validB?.imagePixelBounds ?? destinationImage.imagePixelBounds
    }

    public func sourceTileRect(_ sourceTileRect: UnsafeMutablePointer<FxRect>, sourceImageIndex: UInt, sourceImages: [FxImageTile], destinationTileRect: FxRect, destinationImage: FxImageTile, pluginState: Data?, at renderTime: CMTime) throws {
        let idx = Int(sourceImageIndex)
        if idx >= 0 && idx < sourceImages.count {
            sourceTileRect.pointee = sourceImages[idx].imagePixelBounds
        } else {
            sourceTileRect.pointee = destinationTileRect
        }
    }

    private static func matchTiles(
        in tiles: [FxImageTile],
        stepTimes: [CMTime],
        toleranceSec: Double
    ) -> [FxImageTile?] {
        let totalSteps = stepTimes.count
        guard totalSteps > 0 else { return [] }
        guard !tiles.isEmpty else { return Array(repeating: nil, count: totalSteps) }

        var matched = Array<FxImageTile?>(repeating: nil, count: totalSteps)
        var anyTimestampMatch = false

        for (stepIndex, targetTime) in stepTimes.enumerated() {
            if targetTime.isValid && !targetTime.isIndefinite {
                let targetSec = CMTimeGetSeconds(targetTime)
                var bestTile: FxImageTile?
                var bestDelta = Double.greatestFiniteMagnitude
                for tile in tiles {
                    let mt = tile.mediaTime
                    guard mt.isValid && !mt.isIndefinite else { continue }
                    let delta = abs(CMTimeGetSeconds(mt) - targetSec)
                    if delta <= toleranceSec && delta < bestDelta {
                        bestDelta = delta
                        bestTile = tile
                    }
                }
                if let bestTile = bestTile {
                    matched[stepIndex] = bestTile
                    anyTimestampMatch = true
                    continue
                }
            }

            if tiles.count == totalSteps {
                matched[stepIndex] = tiles[stepIndex]
            }
        }

        // If mediaTime is offset/scaled relative to timeline requestTime and a historical
        // tile errored out (1 < tiles.count < totalSteps), keep the latest valid tile for the current frame.
        let lastIdx = totalSteps - 1
        if matched[lastIdx] == nil && !anyTimestampMatch {
            matched[lastIdx] = tiles.last
        }
        return matched
    }

    public func renderDestinationImage(_ destinationImage: FxImageTile, sourceImages: [FxImageTile], pluginState: Data?, at renderTime: CMTime) throws {
        guard let pluginState = pluginState,
              let state = try? TransitionState.decode(from: pluginState) else {
            return
        }

        let stepTimes = state.chronologicalStepTimes(endingAt: renderTime)
        let frameDurSec = CMTimeGetSeconds(state.frameDurationCMTime)
        let toleranceSec = max((frameDurSec.isFinite && frameDurSec > 0.0) ? (0.55 * frameDurSec) : 0.02, 1e-3)

        let aTiles = sourceImages.filter { $0.imageSource == .effectClip && $0.requestError == nil }
        let bTiles = sourceImages.filter {
            $0.imageSource == .parameter
                && $0.parameterID == TransitionParamID.transitionB.rawValue
                && $0.requestError == nil
        }

        let matchedA = Self.matchTiles(in: aTiles, stepTimes: stepTimes, toleranceSec: toleranceSec)
        let matchedB = Self.matchTiles(in: bTiles, stepTimes: stepTimes, toleranceSec: toleranceSec)

        var steps: [(tileA: FxImageTile?, tileB: FxImageTile?, time: CMTime)] = []
        steps.reserveCapacity(stepTimes.count)
        for (idx, t) in stepTimes.enumerated() {
            steps.append((tileA: matchedA[idx], tileB: matchedB[idx], time: t))
        }

        try BENDRTransitionRenderer.renderSequence(
            destination: destinationImage,
            steps: steps,
            state: state,
            renderTime: renderTime
        )
    }
}
