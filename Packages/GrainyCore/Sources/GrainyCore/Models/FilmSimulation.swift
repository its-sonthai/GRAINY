import Foundation

/// Eleven Fujifilm-inspired software film simulations.
/// These are inspired software simulations — not official Fujifilm hardware profiles.
public enum FilmSimulationType: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case proviaStandard
    case velviaVivid
    case astiaSoft
    case classicChrome
    case classicNegative
    case nostalgicNegative
    case eternaCinema
    case eternaBleachBypass
    case acros
    case blackAndWhite
    case sepia

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .proviaStandard: "PROVIA / Standard"
        case .velviaVivid: "Velvia / Vivid"
        case .astiaSoft: "ASTIA / Soft"
        case .classicChrome: "Classic Chrome"
        case .classicNegative: "Classic Negative"
        case .nostalgicNegative: "Nostalgic Negative"
        case .eternaCinema: "ETERNA / Cinema"
        case .eternaBleachBypass: "ETERNA Bleach Bypass"
        case .acros: "ACROS"
        case .blackAndWhite: "Black & White"
        case .sepia: "Sepia"
        }
    }

    public var shortCode: String {
        switch self {
        case .proviaStandard: "STD"
        case .velviaVivid: "V"
        case .astiaSoft: "S"
        case .classicChrome: "CC"
        case .classicNegative: "NC"
        case .nostalgicNegative: "NN"
        case .eternaCinema: "E"
        case .eternaBleachBypass: "EB"
        case .acros: "ACROS"
        case .blackAndWhite: "B&W"
        case .sepia: "SEPIA"
        }
    }

    public var subtitle: String {
        switch self {
        case .proviaStandard: "Balanced everyday color fidelity & natural tone"
        case .velviaVivid: "High-chroma landscape & vibrant sky intensity"
        case .astiaSoft: "Gentle portrait contrast & luminous skin tones"
        case .classicChrome: "Documentary muted blues, soft reds & rich shadows"
        case .classicNegative: "Hard-edged street negative with green-shifted shadows"
        case .nostalgicNegative: "Warm amber highlights & deep 1970s print warmth"
        case .eternaCinema: "Low-saturation motion-picture flat latitude"
        case .eternaBleachBypass: "High-contrast silver-retained desaturated grit"
        case .acros: "Rich micro-contrast monochrome with sculpted shadows"
        case .blackAndWhite: "Clean neutral monochrome silver print"
        case .sepia: "Warm archival darkroom sepia toning"
        }
    }

    public var accessTier: AccessTier {
        switch self {
        case .proviaStandard, .velviaVivid, .astiaSoft, .classicChrome, .blackAndWhite, .sepia:
            .free
        case .classicNegative, .nostalgicNegative, .eternaCinema, .eternaBleachBypass, .acros:
            .subscriptionOnly
        }
    }

    public var accentHex: String {
        switch self {
        case .proviaStandard: "#7E94A8"
        case .velviaVivid: "#4E8F5B"
        case .astiaSoft: "#C89D8A"
        case .classicChrome: "#6E7F7D"
        case .classicNegative: "#A85642"
        case .nostalgicNegative: "#C88B44"
        case .eternaCinema: "#556E78"
        case .eternaBleachBypass: "#837F78"
        case .acros: "#B8B4AC"
        case .blackAndWhite: "#96928B"
        case .sepia: "#9E7752"
        }
    }

    public var isMonochrome: Bool {
        switch self {
        case .acros, .blackAndWhite, .sepia: true
        default: false
        }
    }

    /// Calibrated sensitometric baseline for each Fujifilm-inspired simulation.
    public var baselineProfile: FilmSimulationBaseline {
        switch self {
        case .proviaStandard:
            FilmSimulationBaseline(
                colorMatrix: ColorMatrix3x3(values: [
                    1.01, -0.01, 0.00,
                    0.00,  1.01, -0.01,
                    0.00,  0.01,  0.99
                ]),
                saturation: 1.02,
                vibrance: 0.05,
                contrast: 1.02,
                highlightRolloff: 0.62,
                shadowLift: 0.0,
                fadeBlackPoint: 0.006,
                toneCurvePoints: [0.00, 0.24, 0.50, 0.76, 0.99],
                shadowTint: RGBVector(r: 0.0, g: 0.002, b: 0.004),
                highlightTint: RGBVector(r: 0.004, g: 0.003, b: 0.0),
                warmthDeltaK: 40,
                tintDelta: 0,
                monochromeWeight: 0.0,
                sepiaAmount: 0.0
            )

        case .velviaVivid:
            FilmSimulationBaseline(
                colorMatrix: ColorMatrix3x3(values: [
                    1.12, -0.08, -0.04,
                   -0.05,  1.10, -0.05,
                    0.02, -0.06,  1.04
                ]),
                saturation: 1.32,
                vibrance: 0.24,
                contrast: 1.18,
                highlightRolloff: 0.48,
                shadowLift: -0.07,
                fadeBlackPoint: 0.0,
                toneCurvePoints: [0.00, 0.20, 0.50, 0.80, 1.00],
                shadowTint: RGBVector(r: 0.004, g: -0.004, b: 0.014),
                highlightTint: RGBVector(r: 0.012, g: 0.004, b: 0.006),
                warmthDeltaK: 100,
                tintDelta: 6,
                monochromeWeight: 0.0,
                sepiaAmount: 0.0
            )

        case .astiaSoft:
            FilmSimulationBaseline(
                colorMatrix: ColorMatrix3x3(values: [
                    0.99,  0.02, -0.01,
                    0.01,  1.00, -0.01,
                    0.00,  0.02,  0.98
                ]),
                saturation: 1.04,
                vibrance: 0.10,
                contrast: 0.92,
                highlightRolloff: 0.84,
                shadowLift: 0.06,
                fadeBlackPoint: 0.016,
                toneCurvePoints: [0.02, 0.27, 0.52, 0.76, 0.96],
                shadowTint: RGBVector(r: 0.006, g: 0.004, b: 0.008),
                highlightTint: RGBVector(r: 0.014, g: 0.010, b: 0.006),
                warmthDeltaK: 140,
                tintDelta: 3,
                monochromeWeight: 0.0,
                sepiaAmount: 0.0
            )

        case .classicChrome:
            FilmSimulationBaseline(
                colorMatrix: ColorMatrix3x3(values: [
                    0.94,  0.08, -0.02,
                    0.02,  0.96,  0.02,
                   -0.02,  0.09,  0.93
                ]),
                saturation: 0.78,
                vibrance: -0.06,
                contrast: 1.14,
                highlightRolloff: 0.76,
                shadowLift: -0.06,
                fadeBlackPoint: 0.018,
                toneCurvePoints: [0.02, 0.21, 0.49, 0.77, 0.96],
                shadowTint: RGBVector(r: -0.008, g: 0.006, b: 0.014),
                highlightTint: RGBVector(r: 0.016, g: 0.012, b: -0.004),
                warmthDeltaK: 80,
                tintDelta: -3,
                monochromeWeight: 0.0,
                sepiaAmount: 0.0
            )

        case .classicNegative:
            FilmSimulationBaseline(
                colorMatrix: ColorMatrix3x3(values: [
                    1.06,  0.00, -0.06,
                   -0.03,  1.05, -0.02,
                   -0.04,  0.08,  0.96
                ]),
                saturation: 0.92,
                vibrance: 0.04,
                contrast: 1.22,
                highlightRolloff: 0.72,
                shadowLift: -0.08,
                fadeBlackPoint: 0.020,
                toneCurvePoints: [0.02, 0.19, 0.48, 0.79, 0.97],
                shadowTint: RGBVector(r: -0.014, g: 0.014, b: 0.006),
                highlightTint: RGBVector(r: 0.026, g: 0.010, b: -0.012),
                warmthDeltaK: 160,
                tintDelta: -6,
                monochromeWeight: 0.0,
                sepiaAmount: 0.0
            )

        case .nostalgicNegative:
            FilmSimulationBaseline(
                colorMatrix: ColorMatrix3x3(values: [
                    1.07,  0.03, -0.10,
                    0.02,  1.01, -0.03,
                   -0.02,  0.05,  0.97
                ]),
                saturation: 1.04,
                vibrance: 0.08,
                contrast: 1.06,
                highlightRolloff: 0.80,
                shadowLift: 0.03,
                fadeBlackPoint: 0.024,
                toneCurvePoints: [0.02, 0.24, 0.50, 0.77, 0.95],
                shadowTint: RGBVector(r: 0.014, g: 0.006, b: -0.008),
                highlightTint: RGBVector(r: 0.036, g: 0.022, b: -0.014),
                warmthDeltaK: 420,
                tintDelta: 4,
                monochromeWeight: 0.0,
                sepiaAmount: 0.0
            )

        case .eternaCinema:
            FilmSimulationBaseline(
                colorMatrix: ColorMatrix3x3(values: [
                    0.93,  0.06,  0.01,
                    0.02,  0.95,  0.03,
                    0.01,  0.07,  0.92
                ]),
                saturation: 0.72,
                vibrance: -0.08,
                contrast: 0.84,
                highlightRolloff: 0.92,
                shadowLift: 0.10,
                fadeBlackPoint: 0.042,
                toneCurvePoints: [0.04, 0.28, 0.51, 0.73, 0.93],
                shadowTint: RGBVector(r: -0.008, g: 0.008, b: 0.014),
                highlightTint: RGBVector(r: 0.012, g: 0.010, b: 0.002),
                warmthDeltaK: -60,
                tintDelta: -4,
                monochromeWeight: 0.0,
                sepiaAmount: 0.0
            )

        case .eternaBleachBypass:
            FilmSimulationBaseline(
                colorMatrix: ColorMatrix3x3(values: [
                    0.86,  0.10,  0.04,
                    0.06,  0.88,  0.06,
                    0.04,  0.10,  0.86
                ]),
                saturation: 0.44,
                vibrance: -0.14,
                contrast: 1.36,
                highlightRolloff: 0.56,
                shadowLift: -0.14,
                fadeBlackPoint: 0.012,
                toneCurvePoints: [0.01, 0.16, 0.48, 0.83, 0.99],
                shadowTint: RGBVector(r: -0.008, g: 0.002, b: 0.010),
                highlightTint: RGBVector(r: 0.018, g: 0.014, b: 0.004),
                warmthDeltaK: -120,
                tintDelta: -2,
                monochromeWeight: 0.0,
                sepiaAmount: 0.0
            )

        case .acros:
            FilmSimulationBaseline(
                colorMatrix: ColorMatrix3x3.identity,
                saturation: 0.0,
                vibrance: 0.0,
                contrast: 1.24,
                highlightRolloff: 0.78,
                shadowLift: -0.08,
                fadeBlackPoint: 0.014,
                toneCurvePoints: [0.01, 0.19, 0.50, 0.80, 0.97],
                shadowTint: RGBVector(r: 0.0, g: 0.0, b: 0.006),
                highlightTint: RGBVector(r: 0.006, g: 0.006, b: 0.004),
                warmthDeltaK: 0,
                tintDelta: 0,
                monochromeWeight: 1.0,
                sepiaAmount: 0.0
            )

        case .blackAndWhite:
            FilmSimulationBaseline(
                colorMatrix: ColorMatrix3x3.identity,
                saturation: 0.0,
                vibrance: 0.0,
                contrast: 1.08,
                highlightRolloff: 0.68,
                shadowLift: 0.0,
                fadeBlackPoint: 0.012,
                toneCurvePoints: [0.01, 0.23, 0.50, 0.77, 0.98],
                shadowTint: .zero,
                highlightTint: .zero,
                warmthDeltaK: 0,
                tintDelta: 0,
                monochromeWeight: 1.0,
                sepiaAmount: 0.0
            )

        case .sepia:
            FilmSimulationBaseline(
                colorMatrix: ColorMatrix3x3.identity,
                saturation: 0.0,
                vibrance: 0.0,
                contrast: 1.02,
                highlightRolloff: 0.80,
                shadowLift: 0.03,
                fadeBlackPoint: 0.030,
                toneCurvePoints: [0.03, 0.25, 0.51, 0.76, 0.95],
                shadowTint: RGBVector(r: 0.014, g: 0.008, b: -0.006),
                highlightTint: RGBVector(r: 0.022, g: 0.014, b: -0.006),
                warmthDeltaK: 0,
                tintDelta: 0,
                monochromeWeight: 1.0,
                sepiaAmount: 0.85
            )
        }
    }
}

public struct FilmSimulationBaseline: Sendable, Equatable {
    public let colorMatrix: ColorMatrix3x3
    public let saturation: Float
    public let vibrance: Float
    public let contrast: Float
    public let highlightRolloff: Float
    public let shadowLift: Float
    public let fadeBlackPoint: Float
    public let toneCurvePoints: [Float]
    public let shadowTint: RGBVector
    public let highlightTint: RGBVector
    public let warmthDeltaK: Float
    public let tintDelta: Float
    public let monochromeWeight: Float
    public let sepiaAmount: Float
}

public enum DynamicRangeMode: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case dr100 = "DR100"
    case dr200 = "DR200"
    case dr400 = "DR400"

    public var id: String { rawValue }
    public var displayLabel: String { rawValue }

    /// Extra highlight compression strength applied in linear light to protect bright highlights.
    public var highlightRolloffBoost: Float {
        switch self {
        case .dr100: 0.0
        case .dr200: 0.16
        case .dr400: 0.32
        }
    }

    public var kneeDrop: Float {
        switch self {
        case .dr100: 0.0
        case .dr200: 0.10
        case .dr400: 0.20
        }
    }
}

public enum GrainEffectStrength: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case off = "OFF"
    case weak = "WEAK"
    case strong = "STRONG"

    public var id: String { rawValue }
    public var displayLabel: String { rawValue }

    public var intensityValue: Float {
        switch self {
        case .off: 0.0
        case .weak: 0.28
        case .strong: 0.62
        }
    }
}

public enum GrainEffectSize: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case small = "SMALL"
    case large = "LARGE"

    public var id: String { rawValue }
    public var displayLabel: String { rawValue }

    public var normalizedParticleSize: Float {
        switch self {
        case .small: 0.0010
        case .large: 0.0021
        }
    }

    public var roughness: Float {
        switch self {
        case .small: 0.26
        case .large: 0.72
        }
    }
}

public enum ColorChromeStrength: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case off = "OFF"
    case weak = "WEAK"
    case strong = "STRONG"

    public var id: String { rawValue }
    public var displayLabel: String { rawValue }

    public var shaderWeight: Float {
        switch self {
        case .off: 0.0
        case .weak: 0.5
        case .strong: 1.0
        }
    }
}

public enum WhiteBalancePreset: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case auto
    case daylight
    case shade
    case fluorescent
    case incandescent
    case underwater
    case customKelvin

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: "Auto"
        case .daylight: "Daylight"
        case .shade: "Shade"
        case .fluorescent: "Fluorescent"
        case .incandescent: "Incandescent"
        case .underwater: "Underwater"
        case .customKelvin: "Kelvin"
        }
    }

    public var shortCode: String {
        switch self {
        case .auto: "AWB"
        case .daylight: "DAY"
        case .shade: "SHADE"
        case .fluorescent: "FLUO"
        case .incandescent: "TUNG"
        case .underwater: "UW"
        case .customKelvin: "K"
        }
    }

    public func resolvedKelvin(customKelvin: Float) -> Float {
        switch self {
        case .auto: 5500
        case .daylight: 5600
        case .shade: 6800
        case .fluorescent: 4400
        case .incandescent: 3400
        case .underwater: 7200
        case .customKelvin: customKelvin
        }
    }

    public var tintOffset: Float {
        switch self {
        case .auto: 0
        case .daylight: 1
        case .shade: 4
        case .fluorescent: 14
        case .incandescent: -4
        case .underwater: -10
        case .customKelvin: 0
        }
    }
}

/// Complete Fujifilm-inspired custom recipe configuration.
/// Every parameter directly drives the GPU rendering pipeline in GrainyImaging.
public struct FujifilmRecipeSettings: Codable, Hashable, Sendable {
    public var filmSimulation: FilmSimulationType
    public var dynamicRange: DynamicRangeMode
    public var highlightTone: Float        // -2.0 ... +4.0
    public var shadowTone: Float           // -2.0 ... +4.0
    public var color: Float                // -4.0 ... +4.0
    public var sharpnessStep: Float        // -4.0 ... +4.0
    public var highISONoiseReduction: Float // -4.0 ... +4.0
    public var clarity: Float              // -5.0 ... +5.0
    public var grainStrength: GrainEffectStrength
    public var grainSize: GrainEffectSize
    public var colorChromeEffect: ColorChromeStrength
    public var colorChromeFXBlue: ColorChromeStrength

    // White Balance & Shift
    public var whiteBalancePreset: WhiteBalancePreset
    public var customKelvin: Float         // 2500K ... 10000K
    public var wbShiftRed: Int             // -9 (Cyan) ... +9 (Red)
    public var wbShiftBlue: Int            // -9 (Yellow) ... +9 (Blue)

    // Shooting cues & optical extras (simulated where hardware aperture is fixed)
    public var lightLeakIntensity: Float   // 0.0 ... 1.0
    public var simulatedApertureF: Double? // e.g., 1.4, 2.0, 2.8, 4.0, 5.6, 8.0, 11.0
    public var targetISO: Int?
    public var shutterSpeedHint: String?
    public var focusMode: FocusControlMode

    public init(
        filmSimulation: FilmSimulationType = .proviaStandard,
        dynamicRange: DynamicRangeMode = .dr200,
        highlightTone: Float = 0.0,
        shadowTone: Float = 0.0,
        color: Float = 0.0,
        sharpnessStep: Float = 0.0,
        highISONoiseReduction: Float = 0.0,
        clarity: Float = 0.0,
        grainStrength: GrainEffectStrength = .weak,
        grainSize: GrainEffectSize = .small,
        colorChromeEffect: ColorChromeStrength = .off,
        colorChromeFXBlue: ColorChromeStrength = .off,
        whiteBalancePreset: WhiteBalancePreset = .auto,
        customKelvin: Float = 5500,
        wbShiftRed: Int = 0,
        wbShiftBlue: Int = 0,
        lightLeakIntensity: Float = 0.0,
        simulatedApertureF: Double? = nil,
        targetISO: Int? = nil,
        shutterSpeedHint: String? = nil,
        focusMode: FocusControlMode = .autoContinuous
    ) {
        self.filmSimulation = filmSimulation
        self.dynamicRange = dynamicRange
        self.highlightTone = highlightTone
        self.shadowTone = shadowTone
        self.color = color
        self.sharpnessStep = sharpnessStep
        self.highISONoiseReduction = highISONoiseReduction
        self.clarity = clarity
        self.grainStrength = grainStrength
        self.grainSize = grainSize
        self.colorChromeEffect = colorChromeEffect
        self.colorChromeFXBlue = colorChromeFXBlue
        self.whiteBalancePreset = whiteBalancePreset
        self.customKelvin = customKelvin
        self.wbShiftRed = wbShiftRed
        self.wbShiftBlue = wbShiftBlue
        self.lightLeakIntensity = lightLeakIntensity
        self.simulatedApertureF = simulatedApertureF
        self.targetISO = targetISO
        self.shutterSpeedHint = shutterSpeedHint
        self.focusMode = focusMode
    }

    public var formattedWBShift: String {
        let rStr = wbShiftRed >= 0 ? "R+\(wbShiftRed)" : "R\(wbShiftRed)"
        let bStr = wbShiftBlue >= 0 ? "B+\(wbShiftBlue)" : "B\(wbShiftBlue)"
        return "\(rStr) \(bStr)"
    }
}

/// Curated built-in recipe featured in the Film & Recipe Gallery.
public struct BuiltInRecipePreset: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let authorLabel: String
    public let tag: String
    public let accessTier: AccessTier
    public let accentHex: String
    public let recipe: CameraRecipe

    public init(
        id: String,
        title: String,
        subtitle: String,
        authorLabel: String,
        tag: String,
        accessTier: AccessTier,
        accentHex: String,
        recipe: CameraRecipe
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.authorLabel = authorLabel
        self.tag = tag
        self.accessTier = accessTier
        self.accentHex = accentHex
        self.recipe = recipe
    }
}
