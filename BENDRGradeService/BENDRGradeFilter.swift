// BENDRGradeFilter.swift — FxTileableEffect implementation for BENDR Grade

import Foundation
import FxPlug
import CoreMedia

@objc(BENDRGradeFilter)
public class BENDRGradeFilter: NSObject, FxTileableEffect {

    private let apiManager: PROAPIAccessing

    @objc(initWithAPIManager:)
    public required init(apiManager: PROAPIAccessing) {
        self.apiManager = apiManager
        super.init()
    }

    public func properties(_ properties: AutoreleasingUnsafeMutablePointer<NSDictionary?>) throws {
        properties.pointee = [
            kFxPropertyKey_MayRemapTime: false,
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

        // Group 1: Tone & Colour Correction
        parmsApi.addFloatSlider(withName: "Amount", parameterID: GradeParamID.gradeMix.rawValue, defaultValue: 1.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Exposure", parameterID: GradeParamID.gradeExposure.rawValue, defaultValue: 0.0, parameterMin: -4.0, parameterMax: 4.0, sliderMin: -4.0, sliderMax: 4.0, delta: 0.05, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Black Level", parameterID: GradeParamID.gradeBlack.rawValue, defaultValue: 0.0, parameterMin: -0.5, parameterMax: 0.5, sliderMin: -0.5, sliderMax: 0.5, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "White Level", parameterID: GradeParamID.gradeWhite.rawValue, defaultValue: 1.0, parameterMin: 0.25, parameterMax: 2.0, sliderMin: 0.25, sliderMax: 2.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Contrast", parameterID: GradeParamID.gradeContrast.rawValue, defaultValue: 1.0, parameterMin: 0.0, parameterMax: 3.0, sliderMin: 0.0, sliderMax: 3.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Brightness", parameterID: GradeParamID.gradeBright.rawValue, defaultValue: 0.0, parameterMin: -1.0, parameterMax: 1.0, sliderMin: -1.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Gamma", parameterID: GradeParamID.gradeGamma.rawValue, defaultValue: 1.0, parameterMin: 0.2, parameterMax: 4.0, sliderMin: 0.2, sliderMax: 4.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Saturation", parameterID: GradeParamID.gradeSat.rawValue, defaultValue: 1.0, parameterMin: 0.0, parameterMax: 2.5, sliderMin: 0.0, sliderMax: 2.5, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Vibrance", parameterID: GradeParamID.gradeVib.rawValue, defaultValue: 0.0, parameterMin: -1.0, parameterMax: 2.0, sliderMin: -1.0, sliderMax: 2.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Hue Rotate", parameterID: GradeParamID.gradeHue.rawValue, defaultValue: 0.0, parameterMin: -0.5, parameterMax: 0.5, sliderMin: -0.5, sliderMax: 0.5, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Hue Cycle", parameterID: GradeParamID.gradeCycle.rawValue, defaultValue: 0.0, parameterMin: -2.0, parameterMax: 2.0, sliderMin: -2.0, sliderMax: 2.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Red Gain", parameterID: GradeParamID.gradeR.rawValue, defaultValue: 1.0, parameterMin: 0.0, parameterMax: 3.0, sliderMin: 0.0, sliderMax: 3.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Green Gain", parameterID: GradeParamID.gradeG.rawValue, defaultValue: 1.0, parameterMin: 0.0, parameterMax: 3.0, sliderMin: 0.0, sliderMax: 3.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Blue Gain", parameterID: GradeParamID.gradeB.rawValue, defaultValue: 1.0, parameterMin: 0.0, parameterMax: 3.0, sliderMin: 0.0, sliderMax: 3.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Warmth", parameterID: GradeParamID.gradeWarmth.rawValue, defaultValue: 0.0, parameterMin: -1.0, parameterMax: 1.0, sliderMin: -1.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Tint", parameterID: GradeParamID.gradeTint.rawValue, defaultValue: 0.0, parameterMin: -1.0, parameterMax: 1.0, sliderMin: -1.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)

        // Group 2: Colour Damage & Stylization
        parmsApi.addFloatSlider(withName: "Channel Swap", parameterID: GradeParamID.gradeSwap.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addPopupMenu(withName: "Swap Order", parameterID: GradeParamID.gradeSwapOrder.rawValue, defaultValue: 1, menuEntries: [
            "RGB", "RBG", "GRB", "GBR", "BRG", "BGR"
        ], parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Channel Isolate", parameterID: GradeParamID.gradeIso.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addPopupMenu(withName: "Isolate Channel", parameterID: GradeParamID.gradeIsoCh.rawValue, defaultValue: 0, menuEntries: [
            "Red", "Green", "Blue"
        ], parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "False Colour", parameterID: GradeParamID.gradeFalse.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Threshold", parameterID: GradeParamID.gradeThresh.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Spot Hue", parameterID: GradeParamID.gradeSpot.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Gradient Map", parameterID: GradeParamID.gradeGradMap.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)

        // Group 3: Palette, Restrict & Dither
        parmsApi.addPopupMenu(withName: "Palette Preset", parameterID: GradeParamID.gradePalettePreset.rawValue, defaultValue: 0, menuEntries: [
            "Default 8-Colour",
            "8-Colour Home Micro",
            "4-Tone Green LCD",
            "Cyan Magenta Duo",
            "Amber Terminal",
            "Sepia Print",
            "Sodium Night",
            "Riso Pink Blue",
            "Thermal"
        ], parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Palette", parameterID: GradeParamID.gradePal.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addPopupMenu(withName: "Palette Method", parameterID: GradeParamID.gradePalMethod.rawValue, defaultValue: 0, menuEntries: [
            "Guide", "Map", "Restrict", "Dither", "Tint"
        ], parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Map Smooth", parameterID: GradeParamID.gradePalSmooth.rawValue, defaultValue: 1.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Restrict", parameterID: GradeParamID.gradeRestrict.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Dither", parameterID: GradeParamID.gradeDither.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addPopupMenu(withName: "Dither Pattern", parameterID: GradeParamID.gradeDitherKind.rawValue, defaultValue: 1, menuEntries: [
            "Bayer 2x2", "Bayer 4x4", "Bayer 8x8", "Noise"
        ], parameterFlags: 0)
    }

    public func pluginState(_ pluginState: AutoreleasingUnsafeMutablePointer<NSData?>, at renderTime: CMTime, quality qualityLevel: UInt) throws {
        guard let parmsApi = apiManager.api(for: FxParameterRetrievalAPI_v6.self) as? FxParameterRetrievalAPI_v6 else {
            return
        }

        var p = GradeParams()
        var fVal: Double = 0.0
        var iVal: Int32 = 0

        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeMix.rawValue, at: renderTime) { p.gradeMix = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeExposure.rawValue, at: renderTime) { p.gradeExposure = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeBlack.rawValue, at: renderTime) { p.gradeBlack = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeWhite.rawValue, at: renderTime) { p.gradeWhite = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeContrast.rawValue, at: renderTime) { p.gradeContrast = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeBright.rawValue, at: renderTime) { p.gradeBright = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeGamma.rawValue, at: renderTime) { p.gradeGamma = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeSat.rawValue, at: renderTime) { p.gradeSat = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeVib.rawValue, at: renderTime) { p.gradeVib = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeHue.rawValue, at: renderTime) { p.gradeHue = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeCycle.rawValue, at: renderTime) { p.gradeCycle = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeR.rawValue, at: renderTime) { p.gradeR = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeG.rawValue, at: renderTime) { p.gradeG = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeB.rawValue, at: renderTime) { p.gradeB = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeWarmth.rawValue, at: renderTime) { p.gradeWarmth = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeTint.rawValue, at: renderTime) { p.gradeTint = Float(fVal) }

        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeSwap.rawValue, at: renderTime) { p.gradeSwap = Float(fVal) }
        if parmsApi.getIntValue(&iVal, fromParameter: GradeParamID.gradeSwapOrder.rawValue, at: renderTime) { p.gradeSwapOrder = Float(iVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeIso.rawValue, at: renderTime) { p.gradeIso = Float(fVal) }
        if parmsApi.getIntValue(&iVal, fromParameter: GradeParamID.gradeIsoCh.rawValue, at: renderTime) { p.gradeIsoCh = Float(iVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeFalse.rawValue, at: renderTime) { p.gradeFalse = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeThresh.rawValue, at: renderTime) { p.gradeThresh = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeSpot.rawValue, at: renderTime) { p.gradeSpot = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeGradMap.rawValue, at: renderTime) { p.gradeGradMap = Float(fVal) }

        if parmsApi.getIntValue(&iVal, fromParameter: GradeParamID.gradePalettePreset.rawValue, at: renderTime) { p.gradePalettePreset = Float(iVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradePal.rawValue, at: renderTime) { p.gradePal = Float(fVal) }
        if parmsApi.getIntValue(&iVal, fromParameter: GradeParamID.gradePalMethod.rawValue, at: renderTime) { p.gradePalMethod = Float(iVal + 1) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradePalSmooth.rawValue, at: renderTime) { p.gradePalSmooth = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeRestrict.rawValue, at: renderTime) { p.gradeRestrict = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: GradeParamID.gradeDither.rawValue, at: renderTime) { p.gradeDither = Float(fVal) }
        if parmsApi.getIntValue(&iVal, fromParameter: GradeParamID.gradeDitherKind.rawValue, at: renderTime) { p.gradeDitherKind = Float(iVal) }

        let startSec = BendrFilterTiming.effectStartSeconds(apiManager: apiManager)
        p.time = BendrTimedState(params: p, effectStartSec: startSec).resolvedTiming(at: renderTime).shaderTime
        pluginState.pointee = try BendrTimedState(params: p, effectStartSec: startSec).encode() as NSData
    }

    public func destinationImageRect(_ destinationImageRect: UnsafeMutablePointer<FxRect>, sourceImages: [FxImageTile], destinationImage: FxImageTile, pluginState: Data?, at renderTime: CMTime) throws {
        destinationImageRect.pointee = sourceImages.first?.imagePixelBounds ?? destinationImage.imagePixelBounds
    }

    public func sourceTileRect(_ sourceTileRect: UnsafeMutablePointer<FxRect>, sourceImageIndex: UInt, sourceImages: [FxImageTile], destinationTileRect: FxRect, destinationImage: FxImageTile, pluginState: Data?, at renderTime: CMTime) throws {
        sourceTileRect.pointee = destinationTileRect
    }

    public func renderDestinationImage(_ destinationImage: FxImageTile, sourceImages: [FxImageTile], pluginState: Data?, at renderTime: CMTime) throws {
        guard let pluginState = pluginState,
              let state = try? BendrTimedState<GradeParams>.decode(from: pluginState),
              let srcTile = sourceImages.first else {
            return
        }

        var params = state.params
        params.time = state.resolvedTiming(at: renderTime).shaderTime
        try BENDRGradeRenderer.render(destination: destinationImage, source: srcTile, params: params)
    }
}
