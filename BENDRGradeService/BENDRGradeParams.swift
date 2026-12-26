// BENDRGradeParams.swift — Parameter declarations and state model for BENDR Grade (v39.0 GRADE stage)

import Foundation
import FxPlug

struct GradeParams: BendrParams {
    // Master Amount & Tone Correction
    var gradeMix: Float = 1.0           // Overall grade mix (0..1)
    var gradeExposure: Float = 0.0      // Exposure stops (-4..4)
    var gradeBlack: Float = 0.0         // Black level (-0.5..0.5)
    var gradeWhite: Float = 1.0         // White level (0.25..2.0)
    var gradeContrast: Float = 1.0      // Contrast (0..3.0)
    var gradeBright: Float = 0.0        // Brightness (-1..1)
    var gradeGamma: Float = 1.0         // Gamma (0.2..4.0)
    var gradeSat: Float = 1.0           // Saturation (0..2.5)
    var gradeVib: Float = 0.0           // Vibrance (-1..2.0)
    var gradeHue: Float = 0.0           // Hue rotate turns (-0.5..0.5)
    var gradeCycle: Float = 0.0         // Hue cycle speed turns/sec (-2..2)
    var gradeR: Float = 1.0             // Red gain (0..3.0)
    var gradeG: Float = 1.0             // Green gain (0..3.0)
    var gradeB: Float = 1.0             // Blue gain (0..3.0)
    var gradeWarmth: Float = 0.0        // Warmth (-1..1)
    var gradeTint: Float = 0.0          // Tint (-1..1)

    // Colour Damage & Stylization
    var gradeSwap: Float = 0.0          // Channel swap amount (0..1)
    var gradeSwapOrder: Float = 1.0     // 0=RGB, 1=RBG, 2=GRB, 3=GBR, 4=BRG, 5=BGR
    var gradeIso: Float = 0.0           // Channel isolate amount (0..1)
    var gradeIsoCh: Float = 0.0         // 0=Red, 1=Green, 2=Blue
    var gradeFalse: Float = 0.0         // False colour heat map (0..1)
    var gradeThresh: Float = 0.0        // Threshold matte (0..1)
    var gradeSpot: Float = 0.0          // OKLab spot hue (0..1)
    var gradeGradMap: Float = 0.0       // Gradient map (0..1)

    // Palette, Restrict & Dither
    var gradePalettePreset: Float = 0.0 // 0=Default 8-Color .. 8=Thermal
    var gradePal: Float = 0.0           // Palette amount (0..1)
    var gradePalMethod: Float = 1.0     // 1=Guide, 2=Map, 3=Restrict, 4=Dither, 5=Tint
    var gradePalSmooth: Float = 1.0     // Smooth gradient interpolation (0..1)
    var gradeRestrict: Float = 0.0      // Palette restrict amount (0..1)
    var gradeDither: Float = 0.0        // Dither amount (0..1)
    var gradeDitherKind: Float = 1.0    // 0=Bayer 2, 1=Bayer 4, 2=Bayer 8, 3=Noise

    var time: Float = 0.0
    var res: SIMD2<Float> = SIMD2<Float>(1920.0, 1080.0)
}

enum GradeParamID: UInt32 {
    case groupTone          = 9701
    case gradeMix           = 9702
    case gradeExposure      = 9703
    case gradeBlack         = 9704
    case gradeWhite         = 9705
    case gradeContrast      = 9706
    case gradeBright        = 9707
    case gradeGamma         = 9708
    case gradeSat           = 9709
    case gradeVib           = 9710
    case gradeHue           = 9711
    case gradeCycle         = 9712
    case gradeR             = 9713
    case gradeG             = 9714
    case gradeB             = 9715
    case gradeWarmth        = 9716
    case gradeTint          = 9717

    case groupDamage        = 9720
    case gradeSwap          = 9721
    case gradeSwapOrder     = 9722
    case gradeIso           = 9723
    case gradeIsoCh         = 9724
    case gradeFalse         = 9725
    case gradeThresh        = 9726
    case gradeSpot          = 9727
    case gradeGradMap       = 9728

    case groupPalette       = 9730
    case gradePalettePreset = 9731
    case gradePal           = 9732
    case gradePalMethod     = 9733
    case gradePalSmooth     = 9734
    case gradeRestrict      = 9735
    case gradeDither        = 9736
    case gradeDitherKind    = 9737
}
