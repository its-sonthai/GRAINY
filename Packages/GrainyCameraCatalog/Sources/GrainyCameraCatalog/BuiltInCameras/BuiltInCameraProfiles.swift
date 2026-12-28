import Foundation
import GrainyCore

/// Canonical IDs for the five launch camera profiles defined in the initial collection.
public enum LaunchCameraID {
    public static let milkAndCream = "grainy.film.milk_and_cream"
    public static let goldenSummer = "grainy.film.golden_summer"
    public static let ccdFlash = "grainy.ccd.ccd_flash"
    public static let softPortrait = "grainy.film.soft_portrait"
    public static let nightSnapshot = "grainy.disposable.night_snapshot"
}

/// Calibrated multi-stage optical and sensitometric blueprints for the five launch cameras.
/// No camera relies on a generic LUT swap; each specifies distinct color matrix crosstalk,
/// characteristic tone curve, highlight shoulder roll-off, grain/noise physics, optics, and flash behavior.
public enum BuiltInCameraProfiles {

    /// 1. MILK & CREAM — Soft, creamy highlights, natural skin tones, muted saturation, subtle grain.
    public static let milkAndCream = CameraProfile(
        id: LaunchCameraID.milkAndCream,
        schemaVersion: 1,
        displayName: "MILK & CREAM",
        subtitle: "35mm Pastel Daylight Stock",
        storyBlurb: "Rolled-off alabaster highlights and calm, muted color balance modeled after overexposed medium-speed color negative film.",
        category: .film,
        accessTier: .free,
        sortOrder: 1,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5780,
            tint: 3,
            saturation: 0.88,
            vibrance: 0.08,
            colorMatrix: ColorMatrix3x3(values: [
                0.98, 0.04, -0.02,
                0.02, 0.99, -0.01,
                0.01, 0.04,  0.95
            ]),
            shadowTint: RGBVector(r: 0.008, g: 0.006, b: 0.002),
            highlightTint: RGBVector(r: 0.012, g: 0.009, b: 0.002),
            skinToneProtection: 0.90
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 0.94,
            highlightRolloff: 0.88,
            highlightCompressionKnee: 0.65,
            shadowLift: 0.04,
            fadeBlackPoint: 0.028,
            toneCurvePoints: [0.03, 0.25, 0.51, 0.75, 0.94]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.22,
            filmGrainSizeNormalized: 0.0010,
            filmGrainRoughness: 0.28,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: -0.06
        ),
        optics: OpticalProfile(
            halationIntensity: 0.06,
            halationThreshold: 0.92,
            halationRadiusRatio: 0.014,
            bloomIntensity: 0.14,
            bloomThreshold: 0.82,
            bloomRadiusRatio: 0.020,
            vignetteIntensity: 0.14,
            vignetteFalloff: 0.82,
            chromaticAberrationRatio: 0.0003,
            edgeSoftness: 0.08
        ),
        flash: FlashProfile(
            defaultMode: .auto,
            flashColorShiftKelvin: -120,
            flashFalloffStrength: 0.22,
            flashSpecularBoost: 0.10
        ),
        framing: FramingProfile(
            defaultAspectRatio: .threeByTwo,
            allowedAspectRatios: [.threeByTwo, .fourByThree, .fourByFive, .oneByOne],
            defaultDateStamp: .none,
            viewfinderOverlay: .rangefinderFramelines
        ),
        experience: ExperienceProfile(
            shutterStyle: .slrMechanical,
            accentHex: "#D8CFC0",
            focalLengthHintMM: 35,
            isoLabel: "ISO 200",
            filmStockCode: "MC-200",
            bodyStyle: .pointAndShoot35,
            shootingMode: .analogFilm,
            collectionGroup: .analog,
            supportsFilmRollSelection: true,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/2.8",
            defaultShutterLabel: "1/250"
        )
    )

    /// 2. GOLDEN SUMMER — Warm sunlight, nostalgic colors, gentle contrast, organic grain.
    public static let goldenSummer = CameraProfile(
        id: LaunchCameraID.goldenSummer,
        schemaVersion: 1,
        displayName: "GOLDEN SUMMER",
        subtitle: "Warm Sunlit 400 Negative",
        storyBlurb: "Amber late-afternoon warmth, subtle cyan-olive shadow depth, red-orange highlight halation, and lively ISO 400 grain.",
        category: .film,
        accessTier: .free,
        sortOrder: 2,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 6220,
            tint: 5,
            saturation: 1.07,
            vibrance: 0.14,
            colorMatrix: ColorMatrix3x3(values: [
                1.05, 0.02, -0.07,
                0.01, 1.01, -0.02,
               -0.02, 0.05,  0.97
            ]),
            shadowTint: RGBVector(r: -0.006, g: 0.008, b: 0.006),
            highlightTint: RGBVector(r: 0.036, g: 0.020, b: -0.012),
            skinToneProtection: 0.72
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.08,
            highlightRolloff: 0.74,
            highlightCompressionKnee: 0.72,
            shadowLift: 0.02,
            fadeBlackPoint: 0.024,
            toneCurvePoints: [0.02, 0.24, 0.50, 0.77, 0.96]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.38,
            filmGrainSizeNormalized: 0.0014,
            filmGrainRoughness: 0.50,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.04
        ),
        optics: OpticalProfile(
            halationIntensity: 0.32,
            halationThreshold: 0.82,
            halationRadiusRatio: 0.020,
            bloomIntensity: 0.18,
            bloomThreshold: 0.78,
            bloomRadiusRatio: 0.018,
            vignetteIntensity: 0.26,
            vignetteFalloff: 0.70,
            chromaticAberrationRatio: 0.0006,
            edgeSoftness: 0.12
        ),
        flash: FlashProfile(
            defaultMode: .off,
            flashColorShiftKelvin: -180,
            flashFalloffStrength: 0.30,
            flashSpecularBoost: 0.16
        ),
        framing: FramingProfile(
            defaultAspectRatio: .threeByTwo,
            allowedAspectRatios: [.threeByTwo, .fourByThree, .oneByOne, .sixteenByNine],
            defaultDateStamp: .none,
            viewfinderOverlay: .rangefinderFramelines
        ),
        experience: ExperienceProfile(
            shutterStyle: .slrMechanical,
            accentHex: "#C27A33",
            focalLengthHintMM: 35,
            isoLabel: "ISO 400",
            filmStockCode: "GS-400",
            bodyStyle: .classicSLR,
            shootingMode: .analogFilm,
            collectionGroup: .analog,
            supportsFilmRollSelection: true,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/2.0",
            defaultShutterLabel: "1/500"
        )
    )

    /// 3. CCD FLASH — Strong direct flash, crisp digital details, distinctive CCD-inspired colors.
    public static let ccdFlash = CameraProfile(
        id: LaunchCameraID.ccdFlash,
        schemaVersion: 1,
        displayName: "CCD FLASH",
        subtitle: "2004 Compact Digital Sensor",
        storyBlurb: "Crisp 5-megapixel CCD acuity, punchy cyan-magenta dye filter color, steep small-sensor highlight roll-off, and direct xenon flash pop.",
        category: .ccdDigital,
        accessTier: .free,
        sortOrder: 3,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5220,
            tint: 8,
            saturation: 1.13,
            vibrance: 0.10,
            colorMatrix: ColorMatrix3x3(values: [
                1.04, -0.04,  0.00,
               -0.02,  1.04, -0.02,
                0.04, -0.03,  0.99
            ]),
            shadowTint: RGBVector(r: -0.008, g: 0.004, b: 0.016),
            highlightTint: RGBVector(r: 0.008, g: 0.008, b: 0.014),
            skinToneProtection: 0.45
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.14,
            highlightRolloff: 0.18,
            highlightCompressionKnee: 0.88,
            shadowLift: -0.04,
            fadeBlackPoint: 0.0,
            toneCurvePoints: [0.00, 0.22, 0.50, 0.80, 1.00]
        ),
        texture: TextureProfile(
            grainModel: .ccdDigitalNoise,
            filmGrainIntensity: 0.0,
            filmGrainSizeNormalized: 0.0008,
            filmGrainRoughness: 0.20,
            digitalNoiseIntensity: 0.28,
            digitalChromaNoiseRatio: 0.36,
            sharpness: 0.58
        ),
        optics: OpticalProfile(
            halationIntensity: 0.0,
            halationThreshold: 0.95,
            halationRadiusRatio: 0.0,
            bloomIntensity: 0.20,
            bloomThreshold: 0.84,
            bloomRadiusRatio: 0.014,
            vignetteIntensity: 0.12,
            vignetteFalloff: 0.85,
            chromaticAberrationRatio: 0.0010,
            edgeSoftness: 0.04
        ),
        flash: FlashProfile(
            defaultMode: .on,
            flashColorShiftKelvin: 320,
            flashFalloffStrength: 0.64,
            flashSpecularBoost: 0.52
        ),
        framing: FramingProfile(
            defaultAspectRatio: .fourByThree,
            allowedAspectRatios: [.fourByThree, .threeByTwo, .oneByOne, .sixteenByNine],
            defaultDateStamp: .quartzAmber,
            viewfinderOverlay: .ccdLCD
        ),
        experience: ExperienceProfile(
            shutterStyle: .compactElectronic,
            accentHex: "#5B654E",
            focalLengthHintMM: 38,
            isoLabel: "CCD 100",
            filmStockCode: "DIGI-04",
            bodyStyle: .ccdCompact,
            shootingMode: .special,
            collectionGroup: .special,
            supportsFilmRollSelection: false,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/2.8",
            defaultShutterLabel: "1/60"
        )
    )

    /// 4. SOFT PORTRAIT — Gentle skin tones, soft highlights, low contrast, subtle film texture.
    public static let softPortrait = CameraProfile(
        id: LaunchCameraID.softPortrait,
        schemaVersion: 1,
        displayName: "SOFT PORTRAIT",
        subtitle: "Medium-Format Studio Emulsion",
        storyBlurb: "Delicate skin-tone linearity, low-contrast velvety shadow transition, and subtle optical diffusion for luminous natural portraits.",
        category: .film,
        accessTier: .free,
        sortOrder: 4,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5640,
            tint: 2,
            saturation: 0.92,
            vibrance: 0.06,
            colorMatrix: ColorMatrix3x3(values: [
                0.96, 0.05, -0.01,
                0.01, 0.98,  0.01,
                0.00, 0.03,  0.97
            ]),
            shadowTint: RGBVector(r: 0.010, g: 0.006, b: 0.008),
            highlightTint: RGBVector(r: 0.016, g: 0.012, b: 0.008),
            skinToneProtection: 0.95
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 0.88,
            highlightRolloff: 0.92,
            highlightCompressionKnee: 0.62,
            shadowLift: 0.09,
            fadeBlackPoint: 0.036,
            toneCurvePoints: [0.04, 0.28, 0.52, 0.75, 0.94]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.16,
            filmGrainSizeNormalized: 0.0009,
            filmGrainRoughness: 0.22,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: -0.14
        ),
        optics: OpticalProfile(
            halationIntensity: 0.06,
            halationThreshold: 0.90,
            halationRadiusRatio: 0.016,
            bloomIntensity: 0.22,
            bloomThreshold: 0.78,
            bloomRadiusRatio: 0.026,
            vignetteIntensity: 0.16,
            vignetteFalloff: 0.88,
            chromaticAberrationRatio: 0.0002,
            edgeSoftness: 0.14
        ),
        flash: FlashProfile(
            defaultMode: .off,
            flashColorShiftKelvin: -80,
            flashFalloffStrength: 0.18,
            flashSpecularBoost: 0.08
        ),
        framing: FramingProfile(
            defaultAspectRatio: .fourByFive,
            allowedAspectRatios: [.fourByFive, .threeByTwo, .fourByThree, .oneByOne],
            defaultDateStamp: .none,
            viewfinderOverlay: .portraitGrid
        ),
        experience: ExperienceProfile(
            shutterStyle: .leafShutter,
            accentHex: "#9B7B62",
            focalLengthHintMM: 50,
            isoLabel: "ISO 160",
            filmStockCode: "SP-160",
            bodyStyle: .mediumFormat,
            shootingMode: .analogFilm,
            collectionGroup: .analog,
            supportsFilmRollSelection: true,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/2.0",
            defaultShutterLabel: "1/160"
        )
    )

    /// 5. NIGHT SNAPSHOT — Direct flash, deep shadows, strong contrast, vintage snapshot aesthetics.
    public static let nightSnapshot = CameraProfile(
        id: LaunchCameraID.nightSnapshot,
        schemaVersion: 1,
        displayName: "NIGHT SNAPSHOT",
        subtitle: "800 ISO Direct-Flash Disposable",
        storyBlurb: "Punchy after-hours point-and-shoot energy: hard flash foreground, deep green-tinged shadows, coarse high-ISO grain, and streetlamp halation.",
        category: .disposable,
        accessTier: .free,
        sortOrder: 5,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5400,
            tint: -6,
            saturation: 1.04,
            vibrance: 0.04,
            colorMatrix: ColorMatrix3x3(values: [
                1.02, -0.02,  0.00,
               -0.01,  1.05, -0.04,
               -0.02,  0.04,  0.98
            ]),
            shadowTint: RGBVector(r: -0.010, g: 0.014, b: 0.002),
            highlightTint: RGBVector(r: 0.022, g: 0.010, b: -0.008),
            skinToneProtection: 0.50
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: -0.05,
            contrast: 1.24,
            highlightRolloff: 0.45,
            highlightCompressionKnee: 0.80,
            shadowLift: -0.14,
            fadeBlackPoint: 0.020,
            toneCurvePoints: [0.02, 0.18, 0.49, 0.81, 0.99]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.58,
            filmGrainSizeNormalized: 0.0020,
            filmGrainRoughness: 0.78,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.14
        ),
        optics: OpticalProfile(
            halationIntensity: 0.48,
            halationThreshold: 0.76,
            halationRadiusRatio: 0.026,
            bloomIntensity: 0.22,
            bloomThreshold: 0.78,
            bloomRadiusRatio: 0.020,
            vignetteIntensity: 0.48,
            vignetteFalloff: 0.52,
            chromaticAberrationRatio: 0.0018,
            edgeSoftness: 0.32
        ),
        flash: FlashProfile(
            defaultMode: .on,
            flashColorShiftKelvin: 180,
            flashFalloffStrength: 0.74,
            flashSpecularBoost: 0.48
        ),
        framing: FramingProfile(
            defaultAspectRatio: .threeByTwo,
            allowedAspectRatios: [.threeByTwo, .fourByThree, .oneByOne],
            defaultDateStamp: .ccdRed,
            viewfinderOverlay: .disposableMark
        ),
        experience: ExperienceProfile(
            shutterStyle: .disposableSnap,
            accentHex: "#A63A2E",
            focalLengthHintMM: 28,
            isoLabel: "ISO 800",
            filmStockCode: "NS-800",
            bodyStyle: .disposablePlastic,
            shootingMode: .special,
            collectionGroup: .special,
            supportsFilmRollSelection: false,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/9.5",
            defaultShutterLabel: "1/100"
        )
    )

    public static let initialCollection: [CameraProfile] = [
        milkAndCream,
        goldenSummer,
        ccdFlash,
        softPortrait,
        nightSnapshot
    ]
}
