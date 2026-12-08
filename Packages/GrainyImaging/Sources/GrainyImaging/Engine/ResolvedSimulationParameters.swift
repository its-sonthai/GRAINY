import Foundation
import GrainyCore

/// Immutable, engine-ready photographic parameter set resolved from a base CameraProfile,
/// an optional Camera Lab CameraRecipe override, and capture flash state.
public struct ResolvedSimulationParameters: Sendable, Equatable {
    // Color science
    public let whiteBalanceKelvin: Float
    public let tint: Float
    public let wbGainR: Float
    public let wbGainG: Float
    public let wbGainB: Float
    public let saturation: Float
    public let vibrance: Float
    public let colorMatrix: [Float]          // 9 elements guaranteed
    public let shadowTint: RGBVector
    public let highlightTint: RGBVector
    public let skinToneProtection: Float

    // Tone response
    public let exposureEV: Float
    public let contrast: Float
    public let highlightRolloff: Float
    public let highlightCompressionKnee: Float
    public let shadowLift: Float
    public let fadeBlackPoint: Float
    public let toneCurvePoints: [Float]      // 5 elements guaranteed

    // Texture
    public let grainModel: TextureProfile.GrainModel
    public let filmGrainIntensity: Float
    public let filmGrainSizeNormalized: Float
    public let filmGrainRoughness: Float
    public let digitalNoiseIntensity: Float
    public let digitalChromaNoiseRatio: Float
    public let sharpness: Float

    // Optics
    public let halationIntensity: Float
    public let halationThreshold: Float
    public let halationRadiusRatio: Float
    public let bloomIntensity: Float
    public let bloomThreshold: Float
    public let bloomRadiusRatio: Float
    public let vignetteIntensity: Float
    public let vignetteFalloff: Float
    public let chromaticAberrationRatio: Float
    public let edgeSoftness: Float

    // Flash physics (active when flash fired)
    public let flashFalloffStrength: Float
    public let flashSpecularBoost: Float

    // Framing / stamp
    public let dateStampStyle: DateStampStyle

    public static func resolve(
        profile: CameraProfile,
        recipe: CameraRecipe? = nil,
        flashFired: Bool = false
    ) -> ResolvedSimulationParameters {
        let baseKelvin = recipe?.temperature ?? profile.colorScience.whiteBalanceKelvin
        let effectiveKelvin = baseKelvin + (flashFired ? profile.flash.flashColorShiftKelvin : 0.0)
        let effectiveTint = recipe?.tint ?? profile.colorScience.tint
        let wbGains = computeWhiteBalanceGains(kelvin: effectiveKelvin, tint: effectiveTint)

        let effectiveExposure = recipe?.exposure ?? profile.toneResponse.exposureEV
        let effectiveContrast = recipe?.contrast ?? profile.toneResponse.contrast
        let effectiveSaturation = recipe?.saturation ?? profile.colorScience.saturation
        let effectiveFade = recipe?.fade ?? profile.toneResponse.fadeBlackPoint
        let effectiveBloom = recipe?.bloom ?? profile.optics.bloomIntensity
        let effectiveHalation = recipe?.halation ?? profile.optics.halationIntensity
        let effectiveVignette = recipe?.vignette ?? profile.optics.vignetteIntensity
        let effectiveSharpness = recipe?.sharpness ?? profile.texture.sharpness

        let effectiveFilmGrain: Float
        let effectiveDigitalNoise: Float
        if let recipe {
            switch profile.texture.grainModel {
            case .ccdDigitalNoise:
                effectiveFilmGrain = 0.0
                effectiveDigitalNoise = recipe.grain
            case .none:
                effectiveFilmGrain = recipe.grain
                effectiveDigitalNoise = 0.0
            case .silverHalideColor, .silverHalideMonochrome:
                effectiveFilmGrain = recipe.grain
                effectiveDigitalNoise = 0.0
            }
        } else {
            effectiveFilmGrain = profile.texture.filmGrainIntensity
            effectiveDigitalNoise = profile.texture.digitalNoiseIntensity
        }

        let matrix = profile.colorScience.colorMatrix.isValid
            ? profile.colorScience.colorMatrix.values
            : ColorMatrix3x3.identity.values

        let curve = profile.toneResponse.toneCurvePoints.count == 5
            ? profile.toneResponse.toneCurvePoints
            : [0.0, 0.25, 0.5, 0.75, 1.0]

        let resolvedGrainModel: TextureProfile.GrainModel = if profile.texture.grainModel == .none, effectiveFilmGrain > 0.001 {
            .silverHalideColor
        } else {
            profile.texture.grainModel
        }

        return ResolvedSimulationParameters(
            whiteBalanceKelvin: effectiveKelvin,
            tint: effectiveTint,
            wbGainR: wbGains.r,
            wbGainG: wbGains.g,
            wbGainB: wbGains.b,
            saturation: effectiveSaturation,
            vibrance: profile.colorScience.vibrance,
            colorMatrix: matrix,
            shadowTint: profile.colorScience.shadowTint,
            highlightTint: profile.colorScience.highlightTint,
            skinToneProtection: profile.colorScience.skinToneProtection,
            exposureEV: effectiveExposure,
            contrast: effectiveContrast,
            highlightRolloff: profile.toneResponse.highlightRolloff,
            highlightCompressionKnee: profile.toneResponse.highlightCompressionKnee,
            shadowLift: profile.toneResponse.shadowLift,
            fadeBlackPoint: effectiveFade,
            toneCurvePoints: curve,
            grainModel: resolvedGrainModel,
            filmGrainIntensity: effectiveFilmGrain,
            filmGrainSizeNormalized: profile.texture.filmGrainSizeNormalized,
            filmGrainRoughness: profile.texture.filmGrainRoughness,
            digitalNoiseIntensity: effectiveDigitalNoise,
            digitalChromaNoiseRatio: profile.texture.digitalChromaNoiseRatio,
            sharpness: effectiveSharpness,
            halationIntensity: effectiveHalation,
            halationThreshold: profile.optics.halationThreshold,
            halationRadiusRatio: profile.optics.halationRadiusRatio,
            bloomIntensity: effectiveBloom,
            bloomThreshold: profile.optics.bloomThreshold,
            bloomRadiusRatio: profile.optics.bloomRadiusRatio,
            vignetteIntensity: effectiveVignette,
            vignetteFalloff: profile.optics.vignetteFalloff,
            chromaticAberrationRatio: profile.optics.chromaticAberrationRatio,
            edgeSoftness: profile.optics.edgeSoftness,
            flashFalloffStrength: flashFired ? profile.flash.flashFalloffStrength : 0.0,
            flashSpecularBoost: flashFired ? profile.flash.flashSpecularBoost : 0.0,
            dateStampStyle: profile.framing.defaultDateStamp
        )
    }

    /// Computes luminance-neutral linear RGB white balance gains relative to 5500K daylight using reciprocal mireds.
    public static func computeWhiteBalanceGains(kelvin: Float, tint: Float) -> (r: Float, g: Float, b: Float) {
        let clampedK = min(max(kelvin, 2500.0), 10000.0)
        let neutralMired: Float = 1_000_000.0 / 5500.0
        let targetMired: Float = 1_000_000.0 / clampedK
        let miredDelta = neutralMired - targetMired
        let tempShift = min(max(miredDelta / 120.0, -1.0), 1.0)
        let tintShift = min(max(tint / 100.0, -1.0), 1.0)

        let rawR = max(0.5, 1.0 + tempShift * 0.24)
        let rawG = max(0.5, 1.0 - tintShift * 0.14)
        let rawB = max(0.5, 1.0 - tempShift * 0.26)

        // Normalize by Display P3 luminance so WB shifts do not alter overall exposure.
        let luma = 0.22897456 * rawR + 0.69173852 * rawG + 0.07928691 * rawB
        guard luma > 0.001 else { return (1, 1, 1) }
        return (rawR / luma, rawG / luma, rawB / luma)
    }
}
