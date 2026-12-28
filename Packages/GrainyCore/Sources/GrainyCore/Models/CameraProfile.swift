import Foundation
import simd

/// JSON-friendly linear RGB tint vector convertible to Metal/SIMD3<Float>.
public struct RGBVector: Codable, Hashable, Sendable {
    public var r: Float
    public var g: Float
    public var b: Float

    public init(r: Float, g: Float, b: Float) {
        self.r = r
        self.g = g
        self.b = b
    }

    public static let zero = RGBVector(r: 0, g: 0, b: 0)

    public var simd: SIMD3<Float> {
        SIMD3<Float>(r, g, b)
    }
}

/// Row-major 3x3 linear RGB color crosstalk matrix modeling film dye couplers or CCD Bayer responses.
public struct ColorMatrix3x3: Codable, Hashable, Sendable {
    public var values: [Float]

    public init(values: [Float]) {
        self.values = values
    }

    public static let identity = ColorMatrix3x3(values: [
        1.0, 0.0, 0.0,
        0.0, 1.0, 0.0,
        0.0, 0.0, 1.0
    ])

    public var isValid: Bool {
        values.count == 9 && values.allSatisfy(\.isFinite)
    }
}

public struct ColorScienceProfile: Codable, Hashable, Sendable {
    /// White balance target in Kelvin (5500K neutral daylight).
    public var whiteBalanceKelvin: Float
    /// Green (-100) to Magenta (+100) tint offset.
    public var tint: Float
    /// Chroma multiplier (0.0 monochrome, 1.0 neutral, >1.0 punchy).
    public var saturation: Float
    /// Skin-safe vibrance boost (-1.0 ... +1.0).
    public var vibrance: Float
    /// 3x3 linear-light channel crosstalk matrix.
    public var colorMatrix: ColorMatrix3x3
    /// Subtle additive color bias in shadow toe.
    public var shadowTint: RGBVector
    /// Subtle additive color bias in highlight shoulder.
    public var highlightTint: RGBVector
    /// 0.0 ... 1.0 degree of skin-tone hue/saturation preservation.
    public var skinToneProtection: Float

    public init(
        whiteBalanceKelvin: Float,
        tint: Float,
        saturation: Float,
        vibrance: Float,
        colorMatrix: ColorMatrix3x3,
        shadowTint: RGBVector,
        highlightTint: RGBVector,
        skinToneProtection: Float
    ) {
        self.whiteBalanceKelvin = whiteBalanceKelvin
        self.tint = tint
        self.saturation = saturation
        self.vibrance = vibrance
        self.colorMatrix = colorMatrix
        self.shadowTint = shadowTint
        self.highlightTint = highlightTint
        self.skinToneProtection = skinToneProtection
    }
}

public struct ToneResponseProfile: Codable, Hashable, Sendable {
    /// Baseline EV offset (-2.0 ... +2.0).
    public var exposureEV: Float
    /// Midtone slope (0.5 ... 1.6).
    public var contrast: Float
    /// 0.0 (hard small-sensor digital clip) ... 1.0 (creamy film shoulder compression).
    public var highlightRolloff: Float
    /// Linear luminance knee where highlight shoulder compression starts (0.50 ... 0.95).
    public var highlightCompressionKnee: Float
    /// Shadow density offset (-0.25 crushed ... +0.25 lifted).
    public var shadowLift: Float
    /// Matte black-point floor elevation (0.0 ... 0.18).
    public var fadeBlackPoint: Float
    /// 5-point characteristic tone curve Y values sampled at X = [0.0, 0.25, 0.5, 0.75, 1.0].
    public var toneCurvePoints: [Float]

    public init(
        exposureEV: Float,
        contrast: Float,
        highlightRolloff: Float,
        highlightCompressionKnee: Float,
        shadowLift: Float,
        fadeBlackPoint: Float,
        toneCurvePoints: [Float]
    ) {
        self.exposureEV = exposureEV
        self.contrast = contrast
        self.highlightRolloff = highlightRolloff
        self.highlightCompressionKnee = highlightCompressionKnee
        self.shadowLift = shadowLift
        self.fadeBlackPoint = fadeBlackPoint
        self.toneCurvePoints = toneCurvePoints
    }
}

public struct TextureProfile: Codable, Hashable, Sendable {
    public enum GrainModel: String, Codable, Hashable, Sendable {
        case none
        case silverHalideColor
        case silverHalideMonochrome
        case ccdDigitalNoise
    }

    public var grainModel: GrainModel
    /// Organic silver-halide grain amplitude (0.0 ... 1.0).
    public var filmGrainIntensity: Float
    /// Resolution-independent grain particle diameter expressed as fraction of image short edge.
    public var filmGrainSizeNormalized: Float
    /// Emulsion coarseness (0.0 fine ISO 100 ... 1.0 gritty ISO 1600).
    public var filmGrainRoughness: Float
    /// Electronic sensor luminance noise amplitude (0.0 ... 1.0).
    public var digitalNoiseIntensity: Float
    /// Ratio of Bayer chroma noise relative to digital luma noise (0.0 ... 1.0).
    public var digitalChromaNoiseRatio: Float
    /// Micro-contrast / unsharp mask intensity (-0.5 soft vintage ... +1.2 crisp CCD).
    public var sharpness: Float

    public init(
        grainModel: GrainModel,
        filmGrainIntensity: Float,
        filmGrainSizeNormalized: Float,
        filmGrainRoughness: Float,
        digitalNoiseIntensity: Float,
        digitalChromaNoiseRatio: Float,
        sharpness: Float
    ) {
        self.grainModel = grainModel
        self.filmGrainIntensity = filmGrainIntensity
        self.filmGrainSizeNormalized = filmGrainSizeNormalized
        self.filmGrainRoughness = filmGrainRoughness
        self.digitalNoiseIntensity = digitalNoiseIntensity
        self.digitalChromaNoiseRatio = digitalChromaNoiseRatio
        self.sharpness = sharpness
    }
}

public struct OpticalProfile: Codable, Hashable, Sendable {
    /// Film-base red-orange specular halation intensity (0.0 ... 1.0).
    public var halationIntensity: Float
    /// Linear luminance threshold triggering halation.
    public var halationThreshold: Float
    /// Halation spread radius normalized to image short edge.
    public var halationRadiusRatio: Float
    /// Optical diffusion / Pro-Mist bloom intensity (0.0 ... 1.0).
    public var bloomIntensity: Float
    /// Linear luminance threshold triggering bloom.
    public var bloomThreshold: Float
    /// Bloom blur radius normalized to image short edge.
    public var bloomRadiusRatio: Float
    /// Corner light falloff intensity (0.0 ... 1.0).
    public var vignetteIntensity: Float
    /// Vignette feather width (0.2 tight ... 1.0 broad natural).
    public var vignetteFalloff: Float
    /// Lateral R/B chromatic aberration shift normalized to short edge (0.0 ... 0.004).
    public var chromaticAberrationRatio: Float
    /// Vintage peripheral corner softness (0.0 ... 0.6).
    public var edgeSoftness: Float
    /// Edge-bleeding analog light leak intensity (0.0 ... 1.0).
    public var lightLeakIntensity: Float
    /// Additive RGB tint for analog light leaks (warm tungsten/red-orange default).
    public var lightLeakTint: RGBVector

    public init(
        halationIntensity: Float,
        halationThreshold: Float,
        halationRadiusRatio: Float,
        bloomIntensity: Float,
        bloomThreshold: Float,
        bloomRadiusRatio: Float,
        vignetteIntensity: Float,
        vignetteFalloff: Float,
        chromaticAberrationRatio: Float,
        edgeSoftness: Float,
        lightLeakIntensity: Float = 0.0,
        lightLeakTint: RGBVector = RGBVector(r: 0.96, g: 0.34, b: 0.12)
    ) {
        self.halationIntensity = halationIntensity
        self.halationThreshold = halationThreshold
        self.halationRadiusRatio = halationRadiusRatio
        self.bloomIntensity = bloomIntensity
        self.bloomThreshold = bloomThreshold
        self.bloomRadiusRatio = bloomRadiusRatio
        self.vignetteIntensity = vignetteIntensity
        self.vignetteFalloff = vignetteFalloff
        self.chromaticAberrationRatio = chromaticAberrationRatio
        self.edgeSoftness = edgeSoftness
        self.lightLeakIntensity = lightLeakIntensity
        self.lightLeakTint = lightLeakTint
    }

    private enum CodingKeys: String, CodingKey {
        case halationIntensity, halationThreshold, halationRadiusRatio
        case bloomIntensity, bloomThreshold, bloomRadiusRatio
        case vignetteIntensity, vignetteFalloff, chromaticAberrationRatio, edgeSoftness
        case lightLeakIntensity, lightLeakTint
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.halationIntensity = try c.decode(Float.self, forKey: .halationIntensity)
        self.halationThreshold = try c.decode(Float.self, forKey: .halationThreshold)
        self.halationRadiusRatio = try c.decode(Float.self, forKey: .halationRadiusRatio)
        self.bloomIntensity = try c.decode(Float.self, forKey: .bloomIntensity)
        self.bloomThreshold = try c.decode(Float.self, forKey: .bloomThreshold)
        self.bloomRadiusRatio = try c.decode(Float.self, forKey: .bloomRadiusRatio)
        self.vignetteIntensity = try c.decode(Float.self, forKey: .vignetteIntensity)
        self.vignetteFalloff = try c.decode(Float.self, forKey: .vignetteFalloff)
        self.chromaticAberrationRatio = try c.decode(Float.self, forKey: .chromaticAberrationRatio)
        self.edgeSoftness = try c.decode(Float.self, forKey: .edgeSoftness)
        self.lightLeakIntensity = try c.decodeIfPresent(Float.self, forKey: .lightLeakIntensity) ?? 0.0
        self.lightLeakTint = try c.decodeIfPresent(RGBVector.self, forKey: .lightLeakTint) ?? RGBVector(r: 0.96, g: 0.34, b: 0.12)
    }
}

public struct FlashProfile: Codable, Hashable, Sendable {
    public var defaultMode: FlashMode
    /// Color shift applied when hardware flash fires (Kelvin delta).
    public var flashColorShiftKelvin: Float
    /// Inverse-square foreground punch and background dropoff simulation (0.0 ... 1.0).
    public var flashFalloffStrength: Float
    /// Extra specular highlight pop under direct xenon flash (0.0 ... 1.0).
    public var flashSpecularBoost: Float

    public init(
        defaultMode: FlashMode,
        flashColorShiftKelvin: Float,
        flashFalloffStrength: Float,
        flashSpecularBoost: Float
    ) {
        self.defaultMode = defaultMode
        self.flashColorShiftKelvin = flashColorShiftKelvin
        self.flashFalloffStrength = flashFalloffStrength
        self.flashSpecularBoost = flashSpecularBoost
    }
}

public struct FramingProfile: Codable, Hashable, Sendable {
    public var defaultAspectRatio: AspectRatioPreset
    public var allowedAspectRatios: [AspectRatioPreset]
    public var defaultDateStamp: DateStampStyle
    public var viewfinderOverlay: ViewfinderOverlayStyle

    public init(
        defaultAspectRatio: AspectRatioPreset,
        allowedAspectRatios: [AspectRatioPreset],
        defaultDateStamp: DateStampStyle,
        viewfinderOverlay: ViewfinderOverlayStyle
    ) {
        self.defaultAspectRatio = defaultAspectRatio
        self.allowedAspectRatios = allowedAspectRatios
        self.defaultDateStamp = defaultDateStamp
        self.viewfinderOverlay = viewfinderOverlay
    }
}

public struct ExperienceProfile: Codable, Hashable, Sendable {
    public var shutterStyle: ShutterFeedbackStyle
    public var accentHex: String
    public var focalLengthHintMM: Int
    public var isoLabel: String
    public var filmStockCode: String
    public var bodyStyle: CameraBodyStyle
    public var shootingMode: CameraShootingMode
    public var collectionGroup: CameraCollectionGroup
    public var supportsFilmRollSelection: Bool
    public var supportsFilmSimulations: Bool
    public var supportedFilmStockCategories: [FilmStockCategory]
    public var defaultSimulation: FilmSimulationType?
    public var defaultApertureLabel: String
    public var defaultShutterLabel: String

    public init(
        shutterStyle: ShutterFeedbackStyle,
        accentHex: String,
        focalLengthHintMM: Int,
        isoLabel: String,
        filmStockCode: String,
        bodyStyle: CameraBodyStyle = .classicSLR,
        shootingMode: CameraShootingMode = .analogFilm,
        collectionGroup: CameraCollectionGroup = .analog,
        supportsFilmRollSelection: Bool = true,
        supportsFilmSimulations: Bool = false,
        supportedFilmStockCategories: [FilmStockCategory] = FilmStockCategory.allCases,
        defaultSimulation: FilmSimulationType? = nil,
        defaultApertureLabel: String = "f/2.8",
        defaultShutterLabel: String = "1/125"
    ) {
        self.shutterStyle = shutterStyle
        self.accentHex = accentHex
        self.focalLengthHintMM = focalLengthHintMM
        self.isoLabel = isoLabel
        self.filmStockCode = filmStockCode
        self.bodyStyle = bodyStyle
        self.shootingMode = shootingMode
        self.collectionGroup = collectionGroup
        self.supportsFilmRollSelection = supportsFilmRollSelection
        self.supportsFilmSimulations = supportsFilmSimulations
        self.supportedFilmStockCategories = supportedFilmStockCategories
        self.defaultSimulation = defaultSimulation
        self.defaultApertureLabel = defaultApertureLabel
        self.defaultShutterLabel = defaultShutterLabel
    }

    private enum CodingKeys: String, CodingKey {
        case shutterStyle, accentHex, focalLengthHintMM, isoLabel, filmStockCode
        case bodyStyle, shootingMode, collectionGroup
        case supportsFilmRollSelection, supportsFilmSimulations
        case supportedFilmStockCategories, defaultSimulation
        case defaultApertureLabel, defaultShutterLabel
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.shutterStyle = try c.decode(ShutterFeedbackStyle.self, forKey: .shutterStyle)
        self.accentHex = try c.decode(String.self, forKey: .accentHex)
        self.focalLengthHintMM = try c.decode(Int.self, forKey: .focalLengthHintMM)
        self.isoLabel = try c.decode(String.self, forKey: .isoLabel)
        self.filmStockCode = try c.decode(String.self, forKey: .filmStockCode)
        self.bodyStyle = try c.decodeIfPresent(CameraBodyStyle.self, forKey: .bodyStyle) ?? .classicSLR
        self.shootingMode = try c.decodeIfPresent(CameraShootingMode.self, forKey: .shootingMode) ?? .analogFilm
        self.collectionGroup = try c.decodeIfPresent(CameraCollectionGroup.self, forKey: .collectionGroup) ?? .analog
        self.supportsFilmRollSelection = try c.decodeIfPresent(Bool.self, forKey: .supportsFilmRollSelection) ?? true
        self.supportsFilmSimulations = try c.decodeIfPresent(Bool.self, forKey: .supportsFilmSimulations) ?? false
        self.supportedFilmStockCategories = try c.decodeIfPresent([FilmStockCategory].self, forKey: .supportedFilmStockCategories) ?? FilmStockCategory.allCases
        self.defaultSimulation = try c.decodeIfPresent(FilmSimulationType.self, forKey: .defaultSimulation)
        self.defaultApertureLabel = try c.decodeIfPresent(String.self, forKey: .defaultApertureLabel) ?? "f/2.8"
        self.defaultShutterLabel = try c.decodeIfPresent(String.self, forKey: .defaultShutterLabel) ?? "1/125"
    }
}

/// Complete, versioned, data-driven virtual camera simulation descriptor.
public struct CameraProfile: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let schemaVersion: Int
    public let displayName: String
    public let subtitle: String
    public let storyBlurb: String
    public let category: CameraCategory
    public let accessTier: AccessTier
    public let sortOrder: Int

    public let colorScience: ColorScienceProfile
    public let toneResponse: ToneResponseProfile
    public let texture: TextureProfile
    public let optics: OpticalProfile
    public let flash: FlashProfile
    public let framing: FramingProfile
    public let experience: ExperienceProfile

    public init(
        id: String,
        schemaVersion: Int = 1,
        displayName: String,
        subtitle: String,
        storyBlurb: String,
        category: CameraCategory,
        accessTier: AccessTier,
        sortOrder: Int,
        colorScience: ColorScienceProfile,
        toneResponse: ToneResponseProfile,
        texture: TextureProfile,
        optics: OpticalProfile,
        flash: FlashProfile,
        framing: FramingProfile,
        experience: ExperienceProfile
    ) {
        self.id = id
        self.schemaVersion = schemaVersion
        self.displayName = displayName
        self.subtitle = subtitle
        self.storyBlurb = storyBlurb
        self.category = category
        self.accessTier = accessTier
        self.sortOrder = sortOrder
        self.colorScience = colorScience
        self.toneResponse = toneResponse
        self.texture = texture
        self.optics = optics
        self.flash = flash
        self.framing = framing
        self.experience = experience
    }

    /// Validates mathematical invariants required by the GPU simulation engine.
    public func validate() throws {
        guard !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw GrainyError.invalidCameraProfile(reason: "Camera ID cannot be empty.")
        }
        guard colorScience.colorMatrix.isValid else {
            throw GrainyError.invalidCameraProfile(reason: "\(id): Color matrix must contain 9 finite values.")
        }
        guard toneResponse.toneCurvePoints.count == 5,
              toneResponse.toneCurvePoints.allSatisfy({ $0.isFinite && $0 >= 0.0 && $0 <= 1.25 }) else {
            throw GrainyError.invalidCameraProfile(reason: "\(id): Tone curve must contain 5 bounded control points.")
        }
        guard (2000...10000).contains(colorScience.whiteBalanceKelvin) else {
            throw GrainyError.invalidCameraProfile(reason: "\(id): White balance Kelvin out of valid range.")
        }
        guard texture.filmGrainSizeNormalized >= 0,
              optics.bloomRadiusRatio >= 0,
              optics.halationRadiusRatio >= 0,
              optics.chromaticAberrationRatio >= 0 else {
            throw GrainyError.invalidCameraProfile(reason: "\(id): Normalized spatial ratios must be non-negative.")
        }
        guard framing.allowedAspectRatios.contains(framing.defaultAspectRatio) else {
            throw GrainyError.invalidCameraProfile(reason: "\(id): Default aspect ratio must be included in allowed ratios.")
        }
    }
}
