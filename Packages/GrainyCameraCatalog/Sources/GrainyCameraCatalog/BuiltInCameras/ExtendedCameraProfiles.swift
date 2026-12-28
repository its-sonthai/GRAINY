import Foundation
import GrainyCore

/// Canonical IDs for the expanded Digital Simulation, Analog Film, and Special Camera collections.
public enum ExtendedCameraID {
    // Digital Cameras (Fujifilm-inspired software simulations)
    public static let x100Vintage = "grainy.digital.x100_vintage"
    public static let xProRange = "grainy.digital.xpro_range"
    public static let xTClassic = "grainy.digital.xt_classic"
    public static let gfxMedium = "grainy.digital.gfx_medium"

    // Analog Film Cameras
    public static let compact35 = "grainy.analog.compact_35"
    public static let disposable400 = "grainy.analog.disposable_400"
    public static let vintageCompact = "grainy.analog.vintage_compact"
    public static let classicSLR = "grainy.analog.classic_slr"
    public static let halfFrame72 = "grainy.analog.half_frame_72"
    public static let mediumFormat6x6 = "grainy.analog.medium_6x6"
    public static let instant600 = "grainy.analog.instant_600"

    // Special Cameras
    public static let digicam2003 = "grainy.special.digicam_2003"
    public static let retroFlash = "grainy.special.retro_flash"
    public static let softFocus = "grainy.special.soft_focus"
    public static let nightFilm800T = "grainy.special.night_film_800t"
    public static let cinema16mm = "grainy.special.cinema_16mm"
}

extension BuiltInCameraProfiles {

    // MARK: - A. Digital Cameras (Fujifilm-Inspired)

    /// X100 VINTAGE — Inspired by fixed-23mm hybrid rangefinder compacts with leaf shutter & Classic Chrome soul.
    public static let x100Vintage = CameraProfile(
        id: ExtendedCameraID.x100Vintage,
        schemaVersion: 2,
        displayName: "X100 VINTAGE",
        subtitle: "23mm Hybrid Rangefinder Digital",
        storyBlurb: "Inspired by fixed-lens street rangefinders. Pairs whisper-quiet leaf shutter tactility with customizable film simulations, subtle analog grain, and natural skin preservation.",
        category: .digitalSimulation,
        accessTier: .free,
        sortOrder: 10,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5620,
            tint: 1,
            saturation: 0.94,
            vibrance: 0.06,
            colorMatrix: ColorMatrix3x3(values: [
                0.96, 0.05, -0.01,
                0.01, 0.98,  0.01,
               -0.01, 0.06,  0.95
            ]),
            shadowTint: RGBVector(r: -0.004, g: 0.004, b: 0.010),
            highlightTint: RGBVector(r: 0.012, g: 0.009, b: -0.002),
            skinToneProtection: 0.86
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.06,
            highlightRolloff: 0.78,
            highlightCompressionKnee: 0.68,
            shadowLift: -0.02,
            fadeBlackPoint: 0.012,
            toneCurvePoints: [0.01, 0.23, 0.50, 0.77, 0.97]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.18,
            filmGrainSizeNormalized: 0.0009,
            filmGrainRoughness: 0.24,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.12
        ),
        optics: OpticalProfile(
            halationIntensity: 0.05,
            halationThreshold: 0.90,
            halationRadiusRatio: 0.014,
            bloomIntensity: 0.10,
            bloomThreshold: 0.84,
            bloomRadiusRatio: 0.016,
            vignetteIntensity: 0.14,
            vignetteFalloff: 0.80,
            chromaticAberrationRatio: 0.0002,
            edgeSoftness: 0.04
        ),
        flash: FlashProfile(
            defaultMode: .off,
            flashColorShiftKelvin: -40,
            flashFalloffStrength: 0.28,
            flashSpecularBoost: 0.18
        ),
        framing: FramingProfile(
            defaultAspectRatio: .threeByTwo,
            allowedAspectRatios: [.threeByTwo, .fourByThree, .oneByOne, .fourByFive, .sixteenByNine],
            defaultDateStamp: .none,
            viewfinderOverlay: .digitalEVF
        ),
        experience: ExperienceProfile(
            shutterStyle: .leafShutter,
            accentHex: "#B8A992",
            focalLengthHintMM: 35,
            isoLabel: "ISO 400",
            filmStockCode: "X100-SIM",
            bodyStyle: .digitalX100,
            shootingMode: .digitalSimulation,
            collectionGroup: .digital,
            supportsFilmRollSelection: false,
            supportsFilmSimulations: true,
            defaultSimulation: .classicChrome,
            defaultApertureLabel: "f/2.0",
            defaultShutterLabel: "1/250"
        )
    )

    /// X-PRO RANGE — Inspired by classic optical-viewfinder rangefinder mirrorless bodies for gritty documentary work.
    public static let xProRange = CameraProfile(
        id: ExtendedCameraID.xProRange,
        schemaVersion: 2,
        displayName: "X-PRO RANGE",
        subtitle: "35mm Documentary Rangefinder",
        storyBlurb: "Inspired by brass-plate documentary rangefinders. Crisp micro-contrast, deep negative shadow separation, and full Fujifilm-inspired recipe studio support.",
        category: .digitalSimulation,
        accessTier: .subscriptionOnly,
        sortOrder: 11,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5560,
            tint: -3,
            saturation: 0.96,
            vibrance: 0.05,
            colorMatrix: ColorMatrix3x3(values: [
                1.04, 0.00, -0.04,
               -0.02, 1.03, -0.01,
               -0.03, 0.06,  0.97
            ]),
            shadowTint: RGBVector(r: -0.010, g: 0.010, b: 0.006),
            highlightTint: RGBVector(r: 0.018, g: 0.009, b: -0.006),
            skinToneProtection: 0.78
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.15,
            highlightRolloff: 0.74,
            highlightCompressionKnee: 0.70,
            shadowLift: -0.05,
            fadeBlackPoint: 0.015,
            toneCurvePoints: [0.01, 0.21, 0.49, 0.78, 0.97]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.26,
            filmGrainSizeNormalized: 0.0011,
            filmGrainRoughness: 0.38,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.20
        ),
        optics: OpticalProfile(
            halationIntensity: 0.08,
            halationThreshold: 0.88,
            halationRadiusRatio: 0.016,
            bloomIntensity: 0.08,
            bloomThreshold: 0.86,
            bloomRadiusRatio: 0.014,
            vignetteIntensity: 0.18,
            vignetteFalloff: 0.76,
            chromaticAberrationRatio: 0.0003,
            edgeSoftness: 0.05
        ),
        flash: FlashProfile(
            defaultMode: .off,
            flashColorShiftKelvin: 0,
            flashFalloffStrength: 0.25,
            flashSpecularBoost: 0.15
        ),
        framing: FramingProfile(
            defaultAspectRatio: .threeByTwo,
            allowedAspectRatios: [.threeByTwo, .fourByThree, .oneByOne, .fourByFive, .sixteenByNine, .panoramicXPan],
            defaultDateStamp: .none,
            viewfinderOverlay: .digitalEVF
        ),
        experience: ExperienceProfile(
            shutterStyle: .slrMechanical,
            accentHex: "#A85642",
            focalLengthHintMM: 35,
            isoLabel: "ISO 400",
            filmStockCode: "XPRO-SIM",
            bodyStyle: .digitalXPro,
            shootingMode: .digitalSimulation,
            collectionGroup: .digital,
            supportsFilmRollSelection: false,
            supportsFilmSimulations: true,
            defaultSimulation: .classicNegative,
            defaultApertureLabel: "f/1.4",
            defaultShutterLabel: "1/500"
        )
    )

    /// X-T CLASSIC — Inspired by tactile three-dial SLR-styled mirrorless cameras with versatile PROVIA color.
    public static let xTClassic = CameraProfile(
        id: ExtendedCameraID.xTClassic,
        schemaVersion: 2,
        displayName: "X-T CLASSIC",
        subtitle: "50mm Tactile Dial Digital SLR",
        storyBlurb: "Inspired by mechanical-dial mirrorless flagships. Clean neutral color science built to showcase every film simulation from vivid landscapes to quiet monochrome.",
        category: .digitalSimulation,
        accessTier: .free,
        sortOrder: 12,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5510,
            tint: 1,
            saturation: 1.03,
            vibrance: 0.08,
            colorMatrix: ColorMatrix3x3(values: [
                1.02, -0.01, -0.01,
                0.00,  1.01, -0.01,
                0.00,  0.01,  0.99
            ]),
            shadowTint: RGBVector(r: 0.0, g: 0.002, b: 0.004),
            highlightTint: RGBVector(r: 0.006, g: 0.005, b: 0.0),
            skinToneProtection: 0.84
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.03,
            highlightRolloff: 0.68,
            highlightCompressionKnee: 0.72,
            shadowLift: 0.01,
            fadeBlackPoint: 0.008,
            toneCurvePoints: [0.01, 0.24, 0.50, 0.77, 0.98]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.12,
            filmGrainSizeNormalized: 0.0008,
            filmGrainRoughness: 0.18,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.16
        ),
        optics: OpticalProfile(
            halationIntensity: 0.03,
            halationThreshold: 0.92,
            halationRadiusRatio: 0.012,
            bloomIntensity: 0.06,
            bloomThreshold: 0.86,
            bloomRadiusRatio: 0.012,
            vignetteIntensity: 0.10,
            vignetteFalloff: 0.86,
            chromaticAberrationRatio: 0.0001,
            edgeSoftness: 0.02
        ),
        flash: FlashProfile(
            defaultMode: .off,
            flashColorShiftKelvin: -60,
            flashFalloffStrength: 0.22,
            flashSpecularBoost: 0.12
        ),
        framing: FramingProfile(
            defaultAspectRatio: .threeByTwo,
            allowedAspectRatios: [.threeByTwo, .fourByThree, .oneByOne, .fourByFive, .sixteenByNine],
            defaultDateStamp: .none,
            viewfinderOverlay: .digitalEVF
        ),
        experience: ExperienceProfile(
            shutterStyle: .slrMechanical,
            accentHex: "#7E94A8",
            focalLengthHintMM: 50,
            isoLabel: "ISO 200",
            filmStockCode: "XT-SIM",
            bodyStyle: .digitalXT,
            shootingMode: .digitalSimulation,
            collectionGroup: .digital,
            supportsFilmRollSelection: false,
            supportsFilmSimulations: true,
            defaultSimulation: .proviaStandard,
            defaultApertureLabel: "f/2.0",
            defaultShutterLabel: "1/250"
        )
    )

    /// GFX MEDIUM — Inspired by large-format 4:3 digital medium-format systems with velvety tonal gradation.
    public static let gfxMedium = CameraProfile(
        id: ExtendedCameraID.gfxMedium,
        schemaVersion: 2,
        displayName: "GFX MEDIUM",
        subtitle: "Large-Format 4:3 Digital Sensor",
        storyBlurb: "Inspired by digital medium-format studio cameras. Expansive 4:3 framing, buttery highlight shoulder roll-off, warm amber tonal depth, and whisper-fine grain.",
        category: .digitalSimulation,
        accessTier: .subscriptionOnly,
        sortOrder: 13,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5820,
            tint: 3,
            saturation: 1.02,
            vibrance: 0.10,
            colorMatrix: ColorMatrix3x3(values: [
                1.03, 0.03, -0.06,
                0.01, 1.00, -0.01,
               -0.01, 0.04,  0.97
            ]),
            shadowTint: RGBVector(r: 0.010, g: 0.005, b: -0.002),
            highlightTint: RGBVector(r: 0.024, g: 0.016, b: -0.006),
            skinToneProtection: 0.93
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 0.98,
            highlightRolloff: 0.91,
            highlightCompressionKnee: 0.62,
            shadowLift: 0.05,
            fadeBlackPoint: 0.016,
            toneCurvePoints: [0.02, 0.26, 0.51, 0.76, 0.95]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.09,
            filmGrainSizeNormalized: 0.0007,
            filmGrainRoughness: 0.14,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.18
        ),
        optics: OpticalProfile(
            halationIntensity: 0.06,
            halationThreshold: 0.90,
            halationRadiusRatio: 0.016,
            bloomIntensity: 0.12,
            bloomThreshold: 0.82,
            bloomRadiusRatio: 0.020,
            vignetteIntensity: 0.16,
            vignetteFalloff: 0.88,
            chromaticAberrationRatio: 0.0001,
            edgeSoftness: 0.03
        ),
        flash: FlashProfile(
            defaultMode: .off,
            flashColorShiftKelvin: -80,
            flashFalloffStrength: 0.18,
            flashSpecularBoost: 0.10
        ),
        framing: FramingProfile(
            defaultAspectRatio: .fourByThree,
            allowedAspectRatios: [.fourByThree, .fourByFive, .oneByOne, .threeByTwo, .panoramicXPan],
            defaultDateStamp: .none,
            viewfinderOverlay: .digitalEVF
        ),
        experience: ExperienceProfile(
            shutterStyle: .leafShutter,
            accentHex: "#C88B44",
            focalLengthHintMM: 63,
            isoLabel: "ISO 100",
            filmStockCode: "GFX-MF",
            bodyStyle: .digitalGFX,
            shootingMode: .digitalSimulation,
            collectionGroup: .digital,
            supportsFilmRollSelection: false,
            supportsFilmSimulations: true,
            defaultSimulation: .nostalgicNegative,
            defaultApertureLabel: "f/2.8",
            defaultShutterLabel: "1/125"
        )
    )

    // MARK: - B. Analog Film Cameras

    /// COMPACT 35 — Everyday 1990s 35mm point-and-shoot with 38mm lens, quartz amber date, and film roll loading.
    public static let compact35 = CameraProfile(
        id: ExtendedCameraID.compact35,
        schemaVersion: 2,
        displayName: "COMPACT 35",
        subtitle: "1994 35mm Point & Shoot",
        storyBlurb: "Pocket-sized 38mm autofocus point-and-shoot with crisp direct flash, gentle corner falloff, quartz date imprint, and interchangeable 35mm film rolls.",
        category: .film,
        accessTier: .free,
        sortOrder: 20,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5910,
            tint: 2,
            saturation: 1.06,
            vibrance: 0.10,
            colorMatrix: ColorMatrix3x3(values: [
                1.03, 0.02, -0.05,
                0.00, 1.01, -0.01,
               -0.01, 0.04,  0.97
            ]),
            shadowTint: RGBVector(r: -0.004, g: 0.006, b: 0.008),
            highlightTint: RGBVector(r: 0.020, g: 0.012, b: -0.006),
            skinToneProtection: 0.76
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.07,
            highlightRolloff: 0.72,
            highlightCompressionKnee: 0.74,
            shadowLift: 0.0,
            fadeBlackPoint: 0.018,
            toneCurvePoints: [0.02, 0.23, 0.50, 0.77, 0.97]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.32,
            filmGrainSizeNormalized: 0.0012,
            filmGrainRoughness: 0.42,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.08
        ),
        optics: OpticalProfile(
            halationIntensity: 0.14,
            halationThreshold: 0.85,
            halationRadiusRatio: 0.016,
            bloomIntensity: 0.14,
            bloomThreshold: 0.82,
            bloomRadiusRatio: 0.016,
            vignetteIntensity: 0.28,
            vignetteFalloff: 0.68,
            chromaticAberrationRatio: 0.0008,
            edgeSoftness: 0.14
        ),
        flash: FlashProfile(
            defaultMode: .auto,
            flashColorShiftKelvin: 120,
            flashFalloffStrength: 0.52,
            flashSpecularBoost: 0.34
        ),
        framing: FramingProfile(
            defaultAspectRatio: .threeByTwo,
            allowedAspectRatios: [.threeByTwo, .fourByThree, .oneByOne],
            defaultDateStamp: .quartzAmber,
            viewfinderOverlay: .rangefinderFramelines
        ),
        experience: ExperienceProfile(
            shutterStyle: .compactElectronic,
            accentHex: "#B59C7A",
            focalLengthHintMM: 38,
            isoLabel: "ISO 400",
            filmStockCode: "P&S-35",
            bodyStyle: .pointAndShoot35,
            shootingMode: .analogFilm,
            collectionGroup: .analog,
            supportsFilmRollSelection: true,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/3.5",
            defaultShutterLabel: "1/125"
        )
    )

    /// DISPOSABLE 400 — Single-use plastic lens camera with green-tinted shadow toe, strong vignette & warm light leak.
    public static let disposable400 = CameraProfile(
        id: ExtendedCameraID.disposable400,
        schemaVersion: 2,
        displayName: "DISPOSABLE 400",
        subtitle: "28mm Single-Use Plastic Lens",
        storyBlurb: "Carefree single-use camera loaded with punchy 400 film: fixed plastic optics, pronounced corner vignette, direct flash snap, and occasional warm edge light leaks.",
        category: .disposable,
        accessTier: .free,
        sortOrder: 21,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5470,
            tint: -7,
            saturation: 1.09,
            vibrance: 0.06,
            colorMatrix: ColorMatrix3x3(values: [
                1.01, -0.02,  0.01,
               -0.02,  1.07, -0.05,
               -0.02,  0.05,  0.97
            ]),
            shadowTint: RGBVector(r: -0.010, g: 0.018, b: 0.006),
            highlightTint: RGBVector(r: 0.020, g: 0.012, b: -0.006),
            skinToneProtection: 0.52
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.18,
            highlightRolloff: 0.54,
            highlightCompressionKnee: 0.78,
            shadowLift: -0.06,
            fadeBlackPoint: 0.028,
            toneCurvePoints: [0.03, 0.21, 0.50, 0.80, 0.98]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.50,
            filmGrainSizeNormalized: 0.0018,
            filmGrainRoughness: 0.72,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: -0.04
        ),
        optics: OpticalProfile(
            halationIntensity: 0.24,
            halationThreshold: 0.82,
            halationRadiusRatio: 0.020,
            bloomIntensity: 0.16,
            bloomThreshold: 0.80,
            bloomRadiusRatio: 0.018,
            vignetteIntensity: 0.44,
            vignetteFalloff: 0.54,
            chromaticAberrationRatio: 0.0020,
            edgeSoftness: 0.34,
            lightLeakIntensity: 0.22,
            lightLeakTint: RGBVector(r: 0.98, g: 0.38, b: 0.12)
        ),
        flash: FlashProfile(
            defaultMode: .on,
            flashColorShiftKelvin: 150,
            flashFalloffStrength: 0.68,
            flashSpecularBoost: 0.44
        ),
        framing: FramingProfile(
            defaultAspectRatio: .threeByTwo,
            allowedAspectRatios: [.threeByTwo, .fourByThree],
            defaultDateStamp: .quartzAmber,
            viewfinderOverlay: .disposableMark
        ),
        experience: ExperienceProfile(
            shutterStyle: .disposableSnap,
            accentHex: "#5D8A66",
            focalLengthHintMM: 28,
            isoLabel: "ISO 400",
            filmStockCode: "QS-400",
            bodyStyle: .disposablePlastic,
            shootingMode: .analogFilm,
            collectionGroup: .analog,
            supportsFilmRollSelection: true,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/10",
            defaultShutterLabel: "1/140"
        )
    )

    /// VINTAGE COMPACT — 1980s clamshell 35mm compact with coated amber glass, soft corners & gentle light leaks.
    public static let vintageCompact = CameraProfile(
        id: ExtendedCameraID.vintageCompact,
        schemaVersion: 2,
        displayName: "VINTAGE COMPACT",
        subtitle: "1983 Clamshell 35mm Classic",
        storyBlurb: "Warm single-coated 1980s pocket optics with golden glow, velvety corner softness, and subtle foam-seal amber light leaks.",
        category: .experimental,
        accessTier: .subscriptionOnly,
        sortOrder: 22,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 6150,
            tint: 6,
            saturation: 0.95,
            vibrance: 0.06,
            colorMatrix: ColorMatrix3x3(values: [
                1.05, 0.03, -0.08,
                0.02, 0.99, -0.01,
               -0.01, 0.06,  0.95
            ]),
            shadowTint: RGBVector(r: 0.014, g: 0.008, b: 0.002),
            highlightTint: RGBVector(r: 0.032, g: 0.020, b: -0.010),
            skinToneProtection: 0.78
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.02,
            contrast: 0.97,
            highlightRolloff: 0.84,
            highlightCompressionKnee: 0.66,
            shadowLift: 0.05,
            fadeBlackPoint: 0.038,
            toneCurvePoints: [0.04, 0.26, 0.51, 0.76, 0.94]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.36,
            filmGrainSizeNormalized: 0.0014,
            filmGrainRoughness: 0.48,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: -0.10
        ),
        optics: OpticalProfile(
            halationIntensity: 0.22,
            halationThreshold: 0.82,
            halationRadiusRatio: 0.019,
            bloomIntensity: 0.22,
            bloomThreshold: 0.78,
            bloomRadiusRatio: 0.022,
            vignetteIntensity: 0.36,
            vignetteFalloff: 0.64,
            chromaticAberrationRatio: 0.0012,
            edgeSoftness: 0.26,
            lightLeakIntensity: 0.26,
            lightLeakTint: RGBVector(r: 0.96, g: 0.44, b: 0.14)
        ),
        flash: FlashProfile(
            defaultMode: .auto,
            flashColorShiftKelvin: -80,
            flashFalloffStrength: 0.42,
            flashSpecularBoost: 0.26
        ),
        framing: FramingProfile(
            defaultAspectRatio: .threeByTwo,
            allowedAspectRatios: [.threeByTwo, .fourByThree, .oneByOne],
            defaultDateStamp: .quartzAmber,
            viewfinderOverlay: .rangefinderFramelines
        ),
        experience: ExperienceProfile(
            shutterStyle: .leafShutter,
            accentHex: "#B57B52",
            focalLengthHintMM: 35,
            isoLabel: "ISO 200",
            filmStockCode: "XA-35",
            bodyStyle: .vintageCompact,
            shootingMode: .analogFilm,
            collectionGroup: .analog,
            supportsFilmRollSelection: true,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/2.8",
            defaultShutterLabel: "1/125"
        )
    )

    /// CLASSIC SLR — Full-mechanical 1970s 35mm SLR with 50mm f/1.8 lens & split-prism viewfinder.
    public static let classicSLR = CameraProfile(
        id: ExtendedCameraID.classicSLR,
        schemaVersion: 2,
        displayName: "CLASSIC SLR",
        subtitle: "1976 Mechanical 50mm SLR",
        storyBlurb: "All-metal mechanical 35mm SLR with a clean multi-coated 50mm prime and split-prism finder—the purest optical canvas for loading any color, slide, or B&W film roll.",
        category: .film,
        accessTier: .free,
        sortOrder: 23,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5540,
            tint: 0,
            saturation: 1.00,
            vibrance: 0.06,
            colorMatrix: ColorMatrix3x3(values: [
                1.00, 0.01, -0.01,
                0.00, 1.00,  0.00,
                0.00, 0.02,  0.98
            ]),
            shadowTint: RGBVector(r: 0.0, g: 0.002, b: 0.004),
            highlightTint: RGBVector(r: 0.008, g: 0.006, b: 0.0),
            skinToneProtection: 0.82
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.04,
            highlightRolloff: 0.78,
            highlightCompressionKnee: 0.70,
            shadowLift: 0.01,
            fadeBlackPoint: 0.014,
            toneCurvePoints: [0.01, 0.24, 0.50, 0.76, 0.96]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.24,
            filmGrainSizeNormalized: 0.0011,
            filmGrainRoughness: 0.34,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.14
        ),
        optics: OpticalProfile(
            halationIntensity: 0.10,
            halationThreshold: 0.88,
            halationRadiusRatio: 0.015,
            bloomIntensity: 0.10,
            bloomThreshold: 0.84,
            bloomRadiusRatio: 0.015,
            vignetteIntensity: 0.18,
            vignetteFalloff: 0.78,
            chromaticAberrationRatio: 0.0004,
            edgeSoftness: 0.06
        ),
        flash: FlashProfile(
            defaultMode: .off,
            flashColorShiftKelvin: -40,
            flashFalloffStrength: 0.25,
            flashSpecularBoost: 0.16
        ),
        framing: FramingProfile(
            defaultAspectRatio: .threeByTwo,
            allowedAspectRatios: [.threeByTwo, .fourByThree, .fourByFive, .oneByOne],
            defaultDateStamp: .none,
            viewfinderOverlay: .slrSplitPrism
        ),
        experience: ExperienceProfile(
            shutterStyle: .slrMechanical,
            accentHex: "#C7C2B8",
            focalLengthHintMM: 50,
            isoLabel: "ISO 400",
            filmStockCode: "SLR-50",
            bodyStyle: .classicSLR,
            shootingMode: .analogFilm,
            collectionGroup: .analog,
            supportsFilmRollSelection: true,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/1.8",
            defaultShutterLabel: "1/250"
        )
    )

    /// HALF-FRAME 72 — Vertical 18×24mm half-frame compact with prominent grain & intimate storytelling ratio.
    public static let halfFrame72 = CameraProfile(
        id: ExtendedCameraID.halfFrame72,
        schemaVersion: 2,
        displayName: "HALF-FRAME 72",
        subtitle: "18×24mm Vertical 35mm Body",
        storyBlurb: "Exposes half a standard 35mm frame vertically—doubling your grain character and bringing intimate diary-style 4:5 framing with subtle vintage edge leaks.",
        category: .experimental,
        accessTier: .subscriptionOnly,
        sortOrder: 24,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5740,
            tint: -2,
            saturation: 1.03,
            vibrance: 0.08,
            colorMatrix: ColorMatrix3x3(values: [
                1.02, 0.02, -0.04,
               -0.01, 1.03, -0.02,
               -0.01, 0.05,  0.96
            ]),
            shadowTint: RGBVector(r: -0.004, g: 0.010, b: 0.006),
            highlightTint: RGBVector(r: 0.022, g: 0.014, b: -0.006),
            skinToneProtection: 0.72
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.11,
            highlightRolloff: 0.70,
            highlightCompressionKnee: 0.72,
            shadowLift: 0.0,
            fadeBlackPoint: 0.026,
            toneCurvePoints: [0.03, 0.22, 0.50, 0.78, 0.96]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.52,
            filmGrainSizeNormalized: 0.0019,
            filmGrainRoughness: 0.68,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.02
        ),
        optics: OpticalProfile(
            halationIntensity: 0.20,
            halationThreshold: 0.84,
            halationRadiusRatio: 0.018,
            bloomIntensity: 0.14,
            bloomThreshold: 0.82,
            bloomRadiusRatio: 0.016,
            vignetteIntensity: 0.34,
            vignetteFalloff: 0.62,
            chromaticAberrationRatio: 0.0011,
            edgeSoftness: 0.20,
            lightLeakIntensity: 0.18,
            lightLeakTint: RGBVector(r: 0.95, g: 0.34, b: 0.14)
        ),
        flash: FlashProfile(
            defaultMode: .auto,
            flashColorShiftKelvin: 80,
            flashFalloffStrength: 0.44,
            flashSpecularBoost: 0.28
        ),
        framing: FramingProfile(
            defaultAspectRatio: .fourByFive,
            allowedAspectRatios: [.fourByFive, .fourByThree, .threeByTwo],
            defaultDateStamp: .none,
            viewfinderOverlay: .halfFrameSplit
        ),
        experience: ExperienceProfile(
            shutterStyle: .leafShutter,
            accentHex: "#B56A4E",
            focalLengthHintMM: 28,
            isoLabel: "ISO 400",
            filmStockCode: "HF-72",
            bodyStyle: .halfFrame,
            shootingMode: .analogFilm,
            collectionGroup: .analog,
            supportsFilmRollSelection: true,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/3.5",
            defaultShutterLabel: "1/125"
        )
    )

    /// MEDIUM 6×6 — Twin-lens 120 medium-format camera with 1:1 waist-level finder and ultra-fine grain.
    public static let mediumFormat6x6 = CameraProfile(
        id: ExtendedCameraID.mediumFormat6x6,
        schemaVersion: 2,
        displayName: "MEDIUM 6×6",
        subtitle: "120 Twin-Lens Waist-Level",
        storyBlurb: "Modeled on classic 6×6 twin-lens reflex cameras. Square 1:1 composition, leaf-shutter grace, ultra-fine 120 negative grain, and painterly highlight roll-off.",
        category: .film,
        accessTier: .subscriptionOnly,
        sortOrder: 25,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5690,
            tint: 2,
            saturation: 0.96,
            vibrance: 0.10,
            colorMatrix: ColorMatrix3x3(values: [
                0.98, 0.03, -0.01,
                0.01, 0.99,  0.00,
                0.00, 0.03,  0.97
            ]),
            shadowTint: RGBVector(r: 0.008, g: 0.006, b: 0.008),
            highlightTint: RGBVector(r: 0.016, g: 0.012, b: 0.004),
            skinToneProtection: 0.94
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.02,
            contrast: 0.95,
            highlightRolloff: 0.93,
            highlightCompressionKnee: 0.60,
            shadowLift: 0.06,
            fadeBlackPoint: 0.022,
            toneCurvePoints: [0.02, 0.27, 0.52, 0.76, 0.94]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.12,
            filmGrainSizeNormalized: 0.0007,
            filmGrainRoughness: 0.16,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.10
        ),
        optics: OpticalProfile(
            halationIntensity: 0.08,
            halationThreshold: 0.90,
            halationRadiusRatio: 0.016,
            bloomIntensity: 0.16,
            bloomThreshold: 0.80,
            bloomRadiusRatio: 0.022,
            vignetteIntensity: 0.22,
            vignetteFalloff: 0.84,
            chromaticAberrationRatio: 0.0002,
            edgeSoftness: 0.08
        ),
        flash: FlashProfile(
            defaultMode: .off,
            flashColorShiftKelvin: -60,
            flashFalloffStrength: 0.20,
            flashSpecularBoost: 0.10
        ),
        framing: FramingProfile(
            defaultAspectRatio: .oneByOne,
            allowedAspectRatios: [.oneByOne, .fourByFive, .fourByThree],
            defaultDateStamp: .none,
            viewfinderOverlay: .mediumFormatWaist
        ),
        experience: ExperienceProfile(
            shutterStyle: .leafShutter,
            accentHex: "#8C9A8E",
            focalLengthHintMM: 80,
            isoLabel: "120 · 160",
            filmStockCode: "TLR-66",
            bodyStyle: .mediumFormat,
            shootingMode: .analogFilm,
            collectionGroup: .analog,
            supportsFilmRollSelection: true,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/2.8",
            defaultShutterLabel: "1/125"
        )
    )

    /// INSTANT 600 — Square integral instant film body with milky lifted shadows, teal-warm dye cast, and built-in flash.
    public static let instant600 = CameraProfile(
        id: ExtendedCameraID.instant600,
        schemaVersion: 2,
        displayName: "INSTANT 600",
        subtitle: "Square Integral Instant Pack",
        storyBlurb: "Classic square instant chemistry: creamy lifted matte blacks, soft vintage sharpness, cyan-amber dye warmth, and an eager front flash.",
        category: .experimental,
        accessTier: .subscriptionOnly,
        sortOrder: 26,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 6040,
            tint: -5,
            saturation: 0.89,
            vibrance: 0.06,
            colorMatrix: ColorMatrix3x3(values: [
                0.98, 0.06, -0.04,
               -0.01, 1.02, -0.01,
               -0.02, 0.08,  0.94
            ]),
            shadowTint: RGBVector(r: -0.006, g: 0.018, b: 0.020),
            highlightTint: RGBVector(r: 0.030, g: 0.022, b: -0.006),
            skinToneProtection: 0.68
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.06,
            contrast: 0.90,
            highlightRolloff: 0.86,
            highlightCompressionKnee: 0.64,
            shadowLift: 0.08,
            fadeBlackPoint: 0.062,
            toneCurvePoints: [0.06, 0.28, 0.52, 0.76, 0.93]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.24,
            filmGrainSizeNormalized: 0.0012,
            filmGrainRoughness: 0.34,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: -0.22
        ),
        optics: OpticalProfile(
            halationIntensity: 0.10,
            halationThreshold: 0.86,
            halationRadiusRatio: 0.016,
            bloomIntensity: 0.24,
            bloomThreshold: 0.78,
            bloomRadiusRatio: 0.024,
            vignetteIntensity: 0.32,
            vignetteFalloff: 0.66,
            chromaticAberrationRatio: 0.0014,
            edgeSoftness: 0.24,
            lightLeakIntensity: 0.10
        ),
        flash: FlashProfile(
            defaultMode: .on,
            flashColorShiftKelvin: 100,
            flashFalloffStrength: 0.56,
            flashSpecularBoost: 0.36
        ),
        framing: FramingProfile(
            defaultAspectRatio: .oneByOne,
            allowedAspectRatios: [.oneByOne, .fourByFive],
            defaultDateStamp: .none,
            viewfinderOverlay: .instantFrame
        ),
        experience: ExperienceProfile(
            shutterStyle: .disposableSnap,
            accentHex: "#D45C4A",
            focalLengthHintMM: 42,
            isoLabel: "ASA 640",
            filmStockCode: "INST-600",
            bodyStyle: .instantSquare,
            shootingMode: .instant,
            collectionGroup: .analog,
            supportsFilmRollSelection: false,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/11",
            defaultShutterLabel: "1/125"
        )
    )

    // MARK: - C. Special Cameras

    /// DIGICAM 2003 — Early-2000s 3.2MP metallic digicam with cool cyan LCD palette and pronounced Bayer noise.
    public static let digicam2003 = CameraProfile(
        id: ExtendedCameraID.digicam2003,
        schemaVersion: 2,
        displayName: "DIGICAM 2003",
        subtitle: "Early-2000s 3.2MP Compact",
        storyBlurb: "Silver pocket digicam from 2003: punchy cool-blue highlights, crisp digital edge sharpening, visible 2×2 Bayer chroma noise, and unmistakable Y2K flash energy.",
        category: .ccdDigital,
        accessTier: .subscriptionOnly,
        sortOrder: 30,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 4920,
            tint: 4,
            saturation: 1.18,
            vibrance: 0.14,
            colorMatrix: ColorMatrix3x3(values: [
                1.02, -0.05,  0.03,
               -0.02,  1.05, -0.03,
                0.05, -0.04,  0.99
            ]),
            shadowTint: RGBVector(r: -0.012, g: 0.004, b: 0.024),
            highlightTint: RGBVector(r: 0.002, g: 0.010, b: 0.020),
            skinToneProtection: 0.38
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.20,
            highlightRolloff: 0.12,
            highlightCompressionKnee: 0.90,
            shadowLift: -0.06,
            fadeBlackPoint: 0.0,
            toneCurvePoints: [0.00, 0.20, 0.50, 0.82, 1.00]
        ),
        texture: TextureProfile(
            grainModel: .ccdDigitalNoise,
            filmGrainIntensity: 0.0,
            filmGrainSizeNormalized: 0.0010,
            filmGrainRoughness: 0.30,
            digitalNoiseIntensity: 0.42,
            digitalChromaNoiseRatio: 0.54,
            sharpness: 0.72
        ),
        optics: OpticalProfile(
            halationIntensity: 0.0,
            halationThreshold: 0.95,
            halationRadiusRatio: 0.0,
            bloomIntensity: 0.24,
            bloomThreshold: 0.80,
            bloomRadiusRatio: 0.016,
            vignetteIntensity: 0.18,
            vignetteFalloff: 0.78,
            chromaticAberrationRatio: 0.0015,
            edgeSoftness: 0.08
        ),
        flash: FlashProfile(
            defaultMode: .on,
            flashColorShiftKelvin: 380,
            flashFalloffStrength: 0.70,
            flashSpecularBoost: 0.56
        ),
        framing: FramingProfile(
            defaultAspectRatio: .fourByThree,
            allowedAspectRatios: [.fourByThree, .threeByTwo, .sixteenByNine],
            defaultDateStamp: .ccdRed,
            viewfinderOverlay: .ccdLCD
        ),
        experience: ExperienceProfile(
            shutterStyle: .compactElectronic,
            accentHex: "#6D8DA6",
            focalLengthHintMM: 35,
            isoLabel: "CCD 200",
            filmStockCode: "Y2K-03",
            bodyStyle: .earlyDigicam,
            shootingMode: .special,
            collectionGroup: .special,
            supportsFilmRollSelection: false,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/2.8",
            defaultShutterLabel: "1/60"
        )
    )

    /// RETRO FLASH — Xenon strobe party camera with warm foreground pop, dark background falloff & golden flare.
    public static let retroFlash = CameraProfile(
        id: ExtendedCameraID.retroFlash,
        schemaVersion: 2,
        displayName: "RETRO FLASH",
        subtitle: "Xenon Strobe Party Camera",
        storyBlurb: "Engineered for late-night flash portraits: bright warm foreground pop, rapid inverse-square background dropoff, crimson date stamp, and lively party grain.",
        category: .disposable,
        accessTier: .subscriptionOnly,
        sortOrder: 31,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5840,
            tint: 6,
            saturation: 1.12,
            vibrance: 0.08,
            colorMatrix: ColorMatrix3x3(values: [
                1.06, -0.02, -0.04,
                0.00,  1.01, -0.01,
               -0.01,  0.03,  0.98
            ]),
            shadowTint: RGBVector(r: -0.008, g: 0.004, b: 0.010),
            highlightTint: RGBVector(r: 0.032, g: 0.018, b: -0.006),
            skinToneProtection: 0.62
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: -0.02,
            contrast: 1.22,
            highlightRolloff: 0.52,
            highlightCompressionKnee: 0.78,
            shadowLift: -0.10,
            fadeBlackPoint: 0.016,
            toneCurvePoints: [0.02, 0.19, 0.50, 0.81, 0.99]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.44,
            filmGrainSizeNormalized: 0.0016,
            filmGrainRoughness: 0.60,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.18
        ),
        optics: OpticalProfile(
            halationIntensity: 0.30,
            halationThreshold: 0.78,
            halationRadiusRatio: 0.022,
            bloomIntensity: 0.28,
            bloomThreshold: 0.76,
            bloomRadiusRatio: 0.022,
            vignetteIntensity: 0.42,
            vignetteFalloff: 0.56,
            chromaticAberrationRatio: 0.0014,
            edgeSoftness: 0.18,
            lightLeakIntensity: 0.16,
            lightLeakTint: RGBVector(r: 0.98, g: 0.42, b: 0.16)
        ),
        flash: FlashProfile(
            defaultMode: .on,
            flashColorShiftKelvin: 220,
            flashFalloffStrength: 0.82,
            flashSpecularBoost: 0.62
        ),
        framing: FramingProfile(
            defaultAspectRatio: .threeByTwo,
            allowedAspectRatios: [.threeByTwo, .fourByThree, .oneByOne],
            defaultDateStamp: .ccdRed,
            viewfinderOverlay: .disposableMark
        ),
        experience: ExperienceProfile(
            shutterStyle: .disposableSnap,
            accentHex: "#D98E43",
            focalLengthHintMM: 32,
            isoLabel: "FLASH 400",
            filmStockCode: "XENON",
            bodyStyle: .retroFlash,
            shootingMode: .special,
            collectionGroup: .special,
            supportsFilmRollSelection: false,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/4.5",
            defaultShutterLabel: "1/125"
        )
    )

    /// SOFT FOCUS — Vintage diffusion portrait lens with ethereal highlight bloom and low-contrast glow.
    public static let softFocus = CameraProfile(
        id: ExtendedCameraID.softFocus,
        schemaVersion: 2,
        displayName: "SOFT FOCUS",
        subtitle: "Dreamy Diffusion Portrait Optic",
        storyBlurb: "Reproduces vintage uncoated soft-focus glass and 1/2 Black Pro-Mist diffusion: glowing specular halos, delicate pastel tones, and romantic low contrast.",
        category: .experimental,
        accessTier: .subscriptionOnly,
        sortOrder: 32,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5960,
            tint: 8,
            saturation: 0.90,
            vibrance: 0.12,
            colorMatrix: ColorMatrix3x3(values: [
                0.98, 0.04, -0.02,
                0.02, 0.97,  0.01,
                0.02, 0.04,  0.94
            ]),
            shadowTint: RGBVector(r: 0.014, g: 0.010, b: 0.016),
            highlightTint: RGBVector(r: 0.028, g: 0.018, b: 0.014),
            skinToneProtection: 0.94
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.08,
            contrast: 0.84,
            highlightRolloff: 0.94,
            highlightCompressionKnee: 0.58,
            shadowLift: 0.11,
            fadeBlackPoint: 0.046,
            toneCurvePoints: [0.05, 0.29, 0.53, 0.76, 0.93]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.18,
            filmGrainSizeNormalized: 0.0010,
            filmGrainRoughness: 0.24,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: -0.36
        ),
        optics: OpticalProfile(
            halationIntensity: 0.20,
            halationThreshold: 0.82,
            halationRadiusRatio: 0.024,
            bloomIntensity: 0.52,
            bloomThreshold: 0.68,
            bloomRadiusRatio: 0.036,
            vignetteIntensity: 0.20,
            vignetteFalloff: 0.86,
            chromaticAberrationRatio: 0.0005,
            edgeSoftness: 0.30
        ),
        flash: FlashProfile(
            defaultMode: .off,
            flashColorShiftKelvin: -100,
            flashFalloffStrength: 0.16,
            flashSpecularBoost: 0.12
        ),
        framing: FramingProfile(
            defaultAspectRatio: .fourByFive,
            allowedAspectRatios: [.fourByFive, .oneByOne, .threeByTwo, .fourByThree],
            defaultDateStamp: .none,
            viewfinderOverlay: .portraitGrid
        ),
        experience: ExperienceProfile(
            shutterStyle: .leafShutter,
            accentHex: "#CFA5B5",
            focalLengthHintMM: 50,
            isoLabel: "SOFT 160",
            filmStockCode: "MIST-50",
            bodyStyle: .softFocus,
            shootingMode: .special,
            collectionGroup: .special,
            supportsFilmRollSelection: true,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/1.8",
            defaultShutterLabel: "1/125"
        )
    )

    /// NIGHT FILM 800T — Tungsten-balanced after-hours street camera with intense red-orange halation around lights.
    public static let nightFilm800T = CameraProfile(
        id: ExtendedCameraID.nightFilm800T,
        schemaVersion: 2,
        displayName: "NIGHT FILM 800T",
        subtitle: "Tungsten Neon Halation Body",
        storyBlurb: "Purpose-built for midnight streets and neon signage: cool tungsten color balance, dramatic crimson-orange specular halation, and expressive ISO 800 silver grain.",
        category: .experimental,
        accessTier: .subscriptionOnly,
        sortOrder: 33,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 4320,
            tint: -6,
            saturation: 1.14,
            vibrance: 0.14,
            colorMatrix: ColorMatrix3x3(values: [
                1.05, -0.03, -0.02,
               -0.02,  1.03, -0.01,
               -0.02,  0.07,  0.95
            ]),
            shadowTint: RGBVector(r: -0.016, g: 0.012, b: 0.026),
            highlightTint: RGBVector(r: 0.034, g: 0.012, b: -0.008),
            skinToneProtection: 0.56
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: -0.06,
            contrast: 1.19,
            highlightRolloff: 0.66,
            highlightCompressionKnee: 0.72,
            shadowLift: -0.06,
            fadeBlackPoint: 0.018,
            toneCurvePoints: [0.02, 0.20, 0.49, 0.80, 0.98]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.54,
            filmGrainSizeNormalized: 0.0018,
            filmGrainRoughness: 0.70,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.12
        ),
        optics: OpticalProfile(
            halationIntensity: 0.72,
            halationThreshold: 0.70,
            halationRadiusRatio: 0.032,
            bloomIntensity: 0.26,
            bloomThreshold: 0.74,
            bloomRadiusRatio: 0.022,
            vignetteIntensity: 0.34,
            vignetteFalloff: 0.62,
            chromaticAberrationRatio: 0.0010,
            edgeSoftness: 0.12
        ),
        flash: FlashProfile(
            defaultMode: .off,
            flashColorShiftKelvin: 140,
            flashFalloffStrength: 0.40,
            flashSpecularBoost: 0.26
        ),
        framing: FramingProfile(
            defaultAspectRatio: .threeByTwo,
            allowedAspectRatios: [.threeByTwo, .sixteenByNine, .panoramicXPan, .fourByThree],
            defaultDateStamp: .none,
            viewfinderOverlay: .nightMeter
        ),
        experience: ExperienceProfile(
            shutterStyle: .slrMechanical,
            accentHex: "#C9483B",
            focalLengthHintMM: 35,
            isoLabel: "800T",
            filmStockCode: "NF-800T",
            bodyStyle: .nightFilm,
            shootingMode: .special,
            collectionGroup: .special,
            supportsFilmRollSelection: true,
            supportsFilmSimulations: false,
            defaultApertureLabel: "f/1.4",
            defaultShutterLabel: "1/60"
        )
    )

    /// CINEMA 16MM — Widescreen motion-picture emulsion inspired by 16mm film gates and anamorphic latitude.
    public static let cinema16mm = CameraProfile(
        id: ExtendedCameraID.cinema16mm,
        schemaVersion: 2,
        displayName: "CINEMA 16MM",
        subtitle: "Widescreen 16mm Motion Stock",
        storyBlurb: "Cinematic 16:9 and 65:24 widescreen framing with muted teal shadows, golden highlights, deep dynamic range roll-off, and organic 16mm motion-picture grain.",
        category: .videoCinema,
        accessTier: .subscriptionOnly,
        sortOrder: 34,
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5280,
            tint: -4,
            saturation: 0.84,
            vibrance: -0.04,
            colorMatrix: ColorMatrix3x3(values: [
                0.96, 0.04,  0.00,
                0.01, 0.96,  0.03,
               -0.01, 0.08,  0.93
            ]),
            shadowTint: RGBVector(r: -0.012, g: 0.010, b: 0.018),
            highlightTint: RGBVector(r: 0.024, g: 0.018, b: -0.006),
            skinToneProtection: 0.80
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 0.92,
            highlightRolloff: 0.90,
            highlightCompressionKnee: 0.64,
            shadowLift: 0.06,
            fadeBlackPoint: 0.034,
            toneCurvePoints: [0.03, 0.26, 0.51, 0.75, 0.94]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.42,
            filmGrainSizeNormalized: 0.0016,
            filmGrainRoughness: 0.56,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: -0.04
        ),
        optics: OpticalProfile(
            halationIntensity: 0.36,
            halationThreshold: 0.78,
            halationRadiusRatio: 0.024,
            bloomIntensity: 0.20,
            bloomThreshold: 0.78,
            bloomRadiusRatio: 0.022,
            vignetteIntensity: 0.30,
            vignetteFalloff: 0.68,
            chromaticAberrationRatio: 0.0008,
            edgeSoftness: 0.14
        ),
        flash: FlashProfile(
            defaultMode: .off,
            flashColorShiftKelvin: 0,
            flashFalloffStrength: 0.20,
            flashSpecularBoost: 0.10
        ),
        framing: FramingProfile(
            defaultAspectRatio: .sixteenByNine,
            allowedAspectRatios: [.sixteenByNine, .panoramicXPan, .threeByTwo, .fourByThree],
            defaultDateStamp: .none,
            viewfinderOverlay: .super8Gate
        ),
        experience: ExperienceProfile(
            shutterStyle: .slrMechanical,
            accentHex: "#556E78",
            focalLengthHintMM: 35,
            isoLabel: "500T · 16MM",
            filmStockCode: "CINE-16",
            bodyStyle: .cinema16mm,
            shootingMode: .special,
            collectionGroup: .special,
            supportsFilmRollSelection: true,
            supportsFilmSimulations: false,
            defaultApertureLabel: "T2.0",
            defaultShutterLabel: "1/48"
        )
    )

    /// Full 21-camera collection spanning Digital (Fujifilm-inspired), Analog Film, and Special cameras.
    public static let fullCollection: [CameraProfile] = [
        // Founding 5 preserved (order keeps milkAndCream as default!)
        milkAndCream,
        goldenSummer,
        ccdFlash,
        softPortrait,
        nightSnapshot,
        // Digital Cameras (Fujifilm-inspired)
        x100Vintage,
        xProRange,
        xTClassic,
        gfxMedium,
        // Analog Film Cameras
        compact35,
        disposable400,
        vintageCompact,
        classicSLR,
        halfFrame72,
        mediumFormat6x6,
        instant600,
        // Special Cameras
        digicam2003,
        retroFlash,
        softFocus,
        nightFilm800T,
        cinema16mm
    ]
}
