// BENDROpticsFilter.swift — FxTileableEffect implementation for BENDR Optics

import Foundation
import FxPlug
import CoreMedia

@objc(BENDROpticsFilter)
public class BENDROpticsFilter: NSObject, FxTileableEffect {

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

        // Group 1: Lens & Optics
        parmsApi.addFloatSlider(withName: "Chromatic Aberration", parameterID: OpticsParamID.lensCA.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Anamorphic Streak", parameterID: OpticsParamID.lensStreak.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Streak Coating Tint", parameterID: OpticsParamID.streakHue.rawValue, defaultValue: 0.5, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Highlight Bloom", parameterID: OpticsParamID.bloom.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Bloom Radius", parameterID: OpticsParamID.bloomRad.rawValue, defaultValue: 0.3, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Film Halation", parameterID: OpticsParamID.halation.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Lens Vignette", parameterID: OpticsParamID.vignette.rawValue, defaultValue: 0.3, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)

        // Group 2: Film & Glass Texture
        parmsApi.addFloatSlider(withName: "Dirty Glass Smudge", parameterID: OpticsParamID.lensSmudge.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Film Light Leak", parameterID: OpticsParamID.lightLeak.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Leak Color", parameterID: OpticsParamID.leakHue.rawValue, defaultValue: 0.08, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Gate Hair", parameterID: OpticsParamID.gateHair.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Dust & Lint", parameterID: OpticsParamID.dust.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Film Scratches", parameterID: OpticsParamID.scratches.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Film Grain", parameterID: OpticsParamID.grain.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addPopupMenu(withName: "Grain Model", parameterID: OpticsParamID.grainModel.rawValue, defaultValue: 0, menuEntries: [
            "Digital Hash",
            "Photochemical 35mm"
        ], parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Grain Size", parameterID: OpticsParamID.grainSize.rawValue, defaultValue: 1.0, parameterMin: 0.25, parameterMax: 4.0, sliderMin: 0.25, sliderMax: 4.0, delta: 0.05, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Grain Chroma", parameterID: OpticsParamID.grainChroma.rawValue, defaultValue: 0.26, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)

        // Group 3: Display & Retro HUD
        parmsApi.addFloatSlider(withName: "LCD Subpixel Grid", parameterID: OpticsParamID.lcdGrid.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "Camcorder OSD", parameterID: OpticsParamID.osdShow.rawValue, defaultValue: 0.0, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
        parmsApi.addPopupMenu(withName: "OSD Mode", parameterID: OpticsParamID.osdMode.rawValue, defaultValue: 0, menuEntries: [
            "REC + Timecode",
            "Playback HUD",
            "Tape Counter"
        ], parameterFlags: 0)
        parmsApi.addFloatSlider(withName: "OSD Glow", parameterID: OpticsParamID.osdGlow.rawValue, defaultValue: 0.5, parameterMin: 0.0, parameterMax: 1.0, sliderMin: 0.0, sliderMax: 1.0, delta: 0.01, parameterFlags: 0)
    }

    public func pluginState(_ pluginState: AutoreleasingUnsafeMutablePointer<NSData?>, at renderTime: CMTime, quality qualityLevel: UInt) throws {
        guard let parmsApi = apiManager.api(for: FxParameterRetrievalAPI_v6.self) as? FxParameterRetrievalAPI_v6 else {
            return
        }

        var p = OpticsParams()
        var fVal: Double = 0.0
        var iVal: Int32 = 0

        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.lensCA.rawValue, at: renderTime) { p.lensCA = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.lensStreak.rawValue, at: renderTime) { p.lensStreak = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.streakHue.rawValue, at: renderTime) { p.streakHue = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.bloom.rawValue, at: renderTime) { p.bloom = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.bloomRad.rawValue, at: renderTime) { p.bloomRad = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.halation.rawValue, at: renderTime) { p.halation = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.vignette.rawValue, at: renderTime) { p.vignette = Float(fVal) }

        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.lensSmudge.rawValue, at: renderTime) { p.lensSmudge = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.lightLeak.rawValue, at: renderTime) { p.lightLeak = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.leakHue.rawValue, at: renderTime) { p.leakHue = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.gateHair.rawValue, at: renderTime) { p.gateHair = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.dust.rawValue, at: renderTime) { p.dust = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.scratches.rawValue, at: renderTime) { p.scratches = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.grain.rawValue, at: renderTime) { p.grain = Float(fVal) }
        if parmsApi.getIntValue(&iVal, fromParameter: OpticsParamID.grainModel.rawValue, at: renderTime) { p.grainModel = Float(iVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.grainSize.rawValue, at: renderTime) { p.grainSize = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.grainChroma.rawValue, at: renderTime) { p.grainChroma = Float(fVal) }

        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.lcdGrid.rawValue, at: renderTime) { p.lcdGrid = Float(fVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.osdShow.rawValue, at: renderTime) { p.osdShow = Float(fVal) }
        if parmsApi.getIntValue(&iVal, fromParameter: OpticsParamID.osdMode.rawValue, at: renderTime) { p.osdMode = Float(iVal) }
        if parmsApi.getFloatValue(&fVal, fromParameter: OpticsParamID.osdGlow.rawValue, at: renderTime) { p.osdGlow = Float(fVal) }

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
              let state = try? BendrTimedState<OpticsParams>.decode(from: pluginState),
              let srcTile = sourceImages.first else {
            return
        }

        var params = state.params
        params.time = state.resolvedTiming(at: renderTime).shaderTime
        try BENDROpticsRenderer.render(destination: destinationImage, source: srcTile, params: params)
    }
}