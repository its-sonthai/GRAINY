import Foundation

/// User-customizable film recipe built atop any base CameraProfile in Camera Lab.
public struct CameraRecipe: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public let baseCameraID: String
    public let createdAt: Date
    public var updatedAt: Date
    public var isFavorite: Bool

    // All 11 Camera Lab configurable parameters
    public var exposure: Float       // -2.0 ... +2.0 EV
    public var contrast: Float       // 0.5 ... 1.6
    public var saturation: Float     // 0.0 ... 2.0
    public var temperature: Float    // 3200K ... 8000K
    public var tint: Float           // -50 ... +50
    public var fade: Float           // 0.0 ... 0.25
    public var grain: Float          // 0.0 ... 1.0
    public var bloom: Float          // 0.0 ... 1.0
    public var halation: Float       // 0.0 ... 1.0
    public var vignette: Float       // 0.0 ... 1.0
    public var sharpness: Float      // -0.5 ... +1.2

    public init(
        id: UUID = UUID(),
        name: String,
        baseCameraID: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isFavorite: Bool = false,
        exposure: Float,
        contrast: Float,
        saturation: Float,
        temperature: Float,
        tint: Float,
        fade: Float,
        grain: Float,
        bloom: Float,
        halation: Float,
        vignette: Float,
        sharpness: Float
    ) {
        self.id = id
        self.name = name
        self.baseCameraID = baseCameraID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isFavorite = isFavorite
        self.exposure = exposure
        self.contrast = contrast
        self.saturation = saturation
        self.temperature = temperature
        self.tint = tint
        self.fade = fade
        self.grain = grain
        self.bloom = bloom
        self.halation = halation
        self.vignette = vignette
        self.sharpness = sharpness
    }

    /// Creates a starting editable recipe seeded directly from a camera profile's calibrated baseline.
    public static func baseline(from profile: CameraProfile, name: String? = nil) -> CameraRecipe {
        let grainValue: Float = switch profile.texture.grainModel {
        case .ccdDigitalNoise:
            profile.texture.digitalNoiseIntensity
        case .none:
            0
        case .silverHalideColor, .silverHalideMonochrome:
            profile.texture.filmGrainIntensity
        }

        return CameraRecipe(
            name: name ?? "\(profile.displayName) Custom",
            baseCameraID: profile.id,
            exposure: profile.toneResponse.exposureEV,
            contrast: profile.toneResponse.contrast,
            saturation: profile.colorScience.saturation,
            temperature: profile.colorScience.whiteBalanceKelvin,
            tint: profile.colorScience.tint,
            fade: profile.toneResponse.fadeBlackPoint,
            grain: grainValue,
            bloom: profile.optics.bloomIntensity,
            halation: profile.optics.halationIntensity,
            vignette: profile.optics.vignetteIntensity,
            sharpness: profile.texture.sharpness
        )
    }

    /// Produces a duplicated copy with a new identifier and timestamp.
    public func duplicated(newName: String? = nil) -> CameraRecipe {
        CameraRecipe(
            id: UUID(),
            name: newName ?? "\(name) Copy",
            baseCameraID: baseCameraID,
            createdAt: Date(),
            updatedAt: Date(),
            isFavorite: false,
            exposure: exposure,
            contrast: contrast,
            saturation: saturation,
            temperature: temperature,
            tint: tint,
            fade: fade,
            grain: grain,
            bloom: bloom,
            halation: halation,
            vignette: vignette,
            sharpness: sharpness
        )
    }
}
