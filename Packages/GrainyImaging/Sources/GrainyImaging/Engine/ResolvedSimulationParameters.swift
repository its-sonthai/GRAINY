import Foundation
import GrainyCore

/// Immutable, engine-ready photographic parameter set composited cleanly from:
/// 1. Base CameraProfile (sensor/body optics, lens vignette, CA, edge softness, flash, light leaks)
/// 2. Optional independent FilmStock (emulsion color science, tone curve, grain physics, halation)
/// 3. Optional CameraRecipe + FujifilmRecipeSettings (film simulation, DR, tone, Color Chrome, clarity, WB shift)
/// 4. Capture flash state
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

    // Fujifilm-inspired tonal & chrome parameters
    public let highlightTone: Float          // -2.0 ... +4.0
    public let shadowTone: Float             // -2.0 ... +4.0
    public let colorChromeStrength: Float    // 0.0 ... 1.0
    public let colorChromeBlueStrength: Float // 0.0 ... 1.0
    public let clarity: Float                // -1.0 ... +1.0
    public let highISONoiseReduction: Float  // -1.0 ... +1.0
    public let monochromeWeight: Float       // 0.0 ... 1.0
    public let sepiaAmount: Float            // 0.0 ... 1.0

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
    public let lightLeakIntensity: Float
    public let lightLeakTint: RGBVector

    // Flash physics (active when flash fired)
    public let flashFalloffStrength: Float
    public let flashSpecularBoost: Float

    // Framing / stamp
    public let dateStampStyle: DateStampStyle

    public static func resolve(
        profile: CameraProfile,
        filmStock: FilmStock? = nil,
        recipe: CameraRecipe? = nil,
        flashFired: Bool = false
    ) -> ResolvedSimulationParameters {
        // Layer 1 + Layer 2: Base camera profile composited with optional loaded Film Stock emulsion.
        // Camera body retains its lens optics (vignette, CA, edge softness, bloom, flash),
        // while the loaded film stock governs emulsion color matrix, tone curve, grain, and halation.
        let baseColorScience = filmStock?.colorScience ?? profile.colorScience
        let baseTone = filmStock?.toneResponse ?? profile.toneResponse
        let baseTexture = filmStock?.texture ?? profile.texture

        var baseKelvin = recipe?.temperature ?? baseColorScience.whiteBalanceKelvin
        var effectiveTint = recipe?.tint ?? baseColorScience.tint
        var effectiveSaturation = recipe?.saturation ?? baseColorScience.saturation
        var effectiveVibrance = baseColorScience.vibrance
        var effectiveMatrix = baseColorScience.colorMatrix.isValid
            ? baseColorScience.colorMatrix.values
            : ColorMatrix3x3.identity.values
        var effectiveShadowTint = baseColorScience.shadowTint
        var effectiveHighlightTint = baseColorScience.highlightTint

        var effectiveExposure = recipe?.exposure ?? baseTone.exposureEV
        var effectiveContrast = recipe?.contrast ?? baseTone.contrast
        var effectiveHighlightRolloff = baseTone.highlightRolloff
        var effectiveHighlightKnee = baseTone.highlightCompressionKnee
        var effectiveShadowLift = baseTone.shadowLift
        var effectiveFade = recipe?.fade ?? baseTone.fadeBlackPoint
        var effectiveCurve = baseTone.toneCurvePoints.count == 5
            ? baseTone.toneCurvePoints
            : [0.0, 0.25, 0.5, 0.75, 1.0]

        var effectiveSharpness = recipe?.sharpness ?? baseTexture.sharpness
        var effectiveGrainModel = baseTexture.grainModel
        var effectiveFilmGrain = baseTexture.filmGrainIntensity
        var effectiveGrainSize = baseTexture.filmGrainSizeNormalized
        var effectiveGrainRoughness = baseTexture.filmGrainRoughness
        var effectiveDigitalNoise = baseTexture.digitalNoiseIntensity

        let stockHalation = filmStock.map { max(profile.optics.halationIntensity, $0.halationBoost) }
            ?? profile.optics.halationIntensity
        let effectiveBloom = recipe?.bloom ?? profile.optics.bloomIntensity
        let effectiveHalation = recipe?.halation ?? stockHalation
        var effectiveVignette = recipe?.vignette ?? profile.optics.vignetteIntensity
        var effectiveEdgeSoftness = profile.optics.edgeSoftness
        var effectiveLightLeak = max(profile.optics.lightLeakIntensity, filmStock?.lightLeakIntensity ?? 0.0)
        let effectiveLightLeakTint = (filmStock?.lightLeakIntensity ?? 0.0) > profile.optics.lightLeakIntensity
            ? (filmStock?.lightLeakTint ?? profile.optics.lightLeakTint)
            : profile.optics.lightLeakTint

        var highlightTone: Float = 0.0
        var shadowTone: Float = 0.0
        var colorChromeStrength: Float = 0.0
        var colorChromeBlueStrength: Float = 0.0
        var clarity: Float = 0.0
        var highISONR: Float = 0.0
        var monochromeWeight: Float = (filmStock?.isMonochrome == true) ? 1.0 : 0.0
        var sepiaAmount: Float = filmStock?.sepiaAmount ?? 0.0
        var wbShiftRed: Int = 0
        var wbShiftBlue: Int = 0

        // Standard Camera Lab grain override when no Fujifilm settings are attached
        if let recipe, recipe.fujifilmSettings == nil {
            switch effectiveGrainModel {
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
        }

        // Layer 3: Fujifilm-inspired Simulation & Full Recipe Settings
        // Applied whenever a recipe carries fujifilmSettings, OR a digital camera defines a defaultSimulation
        let activeFujiSettings: FujifilmRecipeSettings? = recipe?.fujifilmSettings
        let implicitSimulation: FilmSimulationType? = (activeFujiSettings == nil && recipe == nil && filmStock == nil)
            ? profile.experience.defaultSimulation
            : nil

        if let fuji = activeFujiSettings {
            let sim = fuji.filmSimulation.baselineProfile

            // Blend simulation baseline cleanly onto sensor matrix & curve
            effectiveMatrix = sim.colorMatrix.values
            effectiveCurve = sim.toneCurvePoints
            effectiveShadowTint = sim.shadowTint
            effectiveHighlightTint = sim.highlightTint
            monochromeWeight = sim.monochromeWeight
            sepiaAmount = sim.sepiaAmount

            // Dynamic Range DR100 / DR200 / DR400
            effectiveHighlightRolloff = min(0.98, max(effectiveHighlightRolloff, sim.highlightRolloff) + fuji.dynamicRange.highlightRolloffBoost)
            effectiveHighlightKnee = max(0.42, effectiveHighlightKnee - fuji.dynamicRange.kneeDrop)

            // Color (-4...+4) modulates simulation saturation
            let colorScale = max(0.0, 1.0 + (fuji.color * 0.11))
            effectiveSaturation = max(0.0, sim.saturation * colorScale)
            effectiveVibrance = sim.vibrance + (fuji.color * 0.025)

            // Contrast & shadow lift
            effectiveContrast = max(0.5, min(1.7, sim.contrast * (recipe?.contrast ?? 1.0) / max(profile.toneResponse.contrast, 0.5)))
            effectiveShadowLift = sim.shadowLift

            // Highlight & Shadow Tone (-2...+4)
            highlightTone = min(max(fuji.highlightTone, -2.0), 4.0)
            shadowTone = min(max(fuji.shadowTone, -2.0), 4.0)

            // Color Chrome & Color Chrome FX Blue
            colorChromeStrength = fuji.colorChromeEffect.shaderWeight
            colorChromeBlueStrength = fuji.colorChromeFXBlue.shaderWeight

            // Clarity (-5...+5 -> normalized -1...+1) & Sharpness (-4...+4) & High ISO NR (-4...+4)
            clarity = min(max(fuji.clarity / 5.0, -1.0), 1.0)
            effectiveSharpness = min(max(profile.texture.sharpness + fuji.sharpnessStep * 0.16, -0.5), 1.2)
            highISONR = min(max(fuji.highISONoiseReduction / 4.0, -1.0), 1.0)

            // Grain Effect Strength (Off/Weak/Strong) & Size (Small/Large)
            if fuji.grainStrength == .off {
                effectiveFilmGrain = 0.0
                effectiveDigitalNoise = 0.0
            } else {
                effectiveGrainModel = sim.monochromeWeight > 0.5 ? .silverHalideMonochrome : .silverHalideColor
                effectiveFilmGrain = fuji.grainStrength.intensityValue
                effectiveGrainSize = fuji.grainSize.normalizedParticleSize
                effectiveGrainRoughness = fuji.grainSize.roughness
                effectiveDigitalNoise = 0.0
            }

            // White Balance Preset + Custom Kelvin + Simulation tint offset + R/B Shift
            let presetK = fuji.whiteBalancePreset.resolvedKelvin(customKelvin: fuji.customKelvin)
            baseKelvin = presetK + sim.warmthDeltaK
            effectiveTint = fuji.whiteBalancePreset.tintOffset + sim.tintDelta
            wbShiftRed = min(max(fuji.wbShiftRed, -9), 9)
            wbShiftBlue = min(max(fuji.wbShiftBlue, -9), 9)

            // Light leak override if user dialed one in
            if fuji.lightLeakIntensity > 0.001 {
                effectiveLightLeak = max(effectiveLightLeak, fuji.lightLeakIntensity)
            }

            // Simulated Aperture optical cue (subtle wide-open vignette & edge falloff at f/1.4-f/2.0, sharper at f/8+)
            if let simF = fuji.simulatedApertureF {
                let wideOpenFactor = Float(max(0.0, min(1.0, (4.0 - simF) / 2.6)))
                effectiveVignette = min(0.85, effectiveVignette + wideOpenFactor * 0.14)
                effectiveEdgeSoftness = min(0.55, effectiveEdgeSoftness + wideOpenFactor * 0.10)
            }

            if let recipe {
                effectiveExposure = recipe.exposure
                effectiveFade = max(sim.fadeBlackPoint, recipe.fade)
            }
        } else if let simType = implicitSimulation {
            let sim = simType.baselineProfile
            effectiveMatrix = sim.colorMatrix.values
            effectiveCurve = sim.toneCurvePoints
            effectiveSaturation = sim.saturation
            effectiveVibrance = sim.vibrance
            effectiveContrast = sim.contrast
            effectiveHighlightRolloff = max(effectiveHighlightRolloff, sim.highlightRolloff)
            effectiveShadowLift = sim.shadowLift
            effectiveFade = max(effectiveFade, sim.fadeBlackPoint)
            effectiveShadowTint = sim.shadowTint
            effectiveHighlightTint = sim.highlightTint
            monochromeWeight = sim.monochromeWeight
            sepiaAmount = sim.sepiaAmount
            baseKelvin += sim.warmthDeltaK
            effectiveTint += sim.tintDelta
        }

        let effectiveKelvin = baseKelvin + (flashFired ? profile.flash.flashColorShiftKelvin : 0.0)
        let wbGains = computeWhiteBalanceGains(
            kelvin: effectiveKelvin,
            tint: effectiveTint,
            wbShiftRed: wbShiftRed,
            wbShiftBlue: wbShiftBlue
        )

        let resolvedGrainModel: TextureProfile.GrainModel = if effectiveGrainModel == .none, effectiveFilmGrain > 0.001 {
            monochromeWeight > 0.5 ? .silverHalideMonochrome : .silverHalideColor
        } else if monochromeWeight > 0.5 && effectiveGrainModel == .silverHalideColor {
            .silverHalideMonochrome
        } else {
            effectiveGrainModel
        }

        return ResolvedSimulationParameters(
            whiteBalanceKelvin: effectiveKelvin,
            tint: effectiveTint,
            wbGainR: wbGains.r,
            wbGainG: wbGains.g,
            wbGainB: wbGains.b,
            saturation: effectiveSaturation,
            vibrance: effectiveVibrance,
            colorMatrix: effectiveMatrix,
            shadowTint: effectiveShadowTint,
            highlightTint: effectiveHighlightTint,
            skinToneProtection: baseColorScience.skinToneProtection,
            exposureEV: effectiveExposure,
            contrast: effectiveContrast,
            highlightRolloff: effectiveHighlightRolloff,
            highlightCompressionKnee: effectiveHighlightKnee,
            shadowLift: effectiveShadowLift,
            fadeBlackPoint: effectiveFade,
            toneCurvePoints: effectiveCurve,
            highlightTone: highlightTone,
            shadowTone: shadowTone,
            colorChromeStrength: colorChromeStrength,
            colorChromeBlueStrength: colorChromeBlueStrength,
            clarity: clarity,
            highISONoiseReduction: highISONR,
            monochromeWeight: monochromeWeight,
            sepiaAmount: sepiaAmount,
            grainModel: resolvedGrainModel,
            filmGrainIntensity: effectiveFilmGrain,
            filmGrainSizeNormalized: effectiveGrainSize,
            filmGrainRoughness: effectiveGrainRoughness,
            digitalNoiseIntensity: effectiveDigitalNoise,
            digitalChromaNoiseRatio: baseTexture.digitalChromaNoiseRatio,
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
            edgeSoftness: effectiveEdgeSoftness,
            lightLeakIntensity: effectiveLightLeak,
            lightLeakTint: effectiveLightLeakTint,
            flashFalloffStrength: flashFired ? profile.flash.flashFalloffStrength : 0.0,
            flashSpecularBoost: flashFired ? profile.flash.flashSpecularBoost : 0.0,
            dateStampStyle: profile.framing.defaultDateStamp
        )
    }

    /// Computes luminance-neutral linear RGB white balance gains relative to 5500K daylight using reciprocal mireds
    /// plus optional Fujifilm-style Red/Cyan (-9...+9) and Blue/Yellow (-9...+9) fine color shifts.
    public static func computeWhiteBalanceGains(
        kelvin: Float,
        tint: Float,
        wbShiftRed: Int = 0,
        wbShiftBlue: Int = 0
    ) -> (r: Float, g: Float, b: Float) {
        let clampedK = min(max(kelvin, 2500.0), 10000.0)
        let neutralMired: Float = 1_000_000.0 / 5500.0
        let targetMired: Float = 1_000_000.0 / clampedK
        let miredDelta = neutralMired - targetMired
        let tempShift = min(max(miredDelta / 120.0, -1.0), 1.0)
        let tintShift = min(max(tint / 100.0, -1.0), 1.0)

        let rShift = Float(min(max(wbShiftRed, -9), 9)) * 0.022
        let bShift = Float(min(max(wbShiftBlue, -9), 9)) * 0.024

        let rawR = max(0.45, 1.0 + tempShift * 0.24 + rShift - bShift * 0.35)
        let rawG = max(0.45, 1.0 - tintShift * 0.14 - rShift * 0.28 - bShift * 0.15)
        let rawB = max(0.45, 1.0 - tempShift * 0.26 + bShift - rShift * 0.25)

        // Normalize by Display P3 luminance so WB shifts do not alter overall exposure.
        let luma = 0.22897456 * rawR + 0.69173852 * rawG + 0.07928691 * rawB
        guard luma > 0.001 else { return (1, 1, 1) }
        return (rawR / luma, rawG / luma, rawB / luma)
    }
}
