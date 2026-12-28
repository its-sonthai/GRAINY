import Foundation
import GrainyCore

/// Canonical IDs for all 19 independent film stocks in the GRAINY Film Library.
public enum BuiltInFilmStockID {
    // Color Negative
    public static let portra160 = "grainy.stock.portra_160"
    public static let portra400 = "grainy.stock.portra_400"
    public static let gold200 = "grainy.stock.gold_200"
    public static let ultramax400 = "grainy.stock.ultramax_400"
    public static let fuji200 = "grainy.stock.fujifilm_200"
    public static let fuji400 = "grainy.stock.fujifilm_400"
    public static let cinestill800T = "grainy.stock.cinestill_800t"
    // Slide Film
    public static let velvia50 = "grainy.stock.velvia_50"
    public static let provia100F = "grainy.stock.provia_100f"
    public static let astia100F = "grainy.stock.astia_100f"
    // Black & White
    public static let triX400 = "grainy.stock.trix_400"
    public static let hp5Plus = "grainy.stock.hp5_plus"
    public static let delta3200 = "grainy.stock.delta_3200"
    // Experimental
    public static let expiredFilm = "grainy.stock.expired_film"
    public static let crossProcess = "grainy.stock.cross_process"
    public static let vintageWarm = "grainy.stock.vintage_warm"
    public static let fadedSummer = "grainy.stock.faded_summer"
    public static let coldBlue = "grainy.stock.cold_blue"
    public static let dreamyPastel = "grainy.stock.dreamy_pastel"
}

/// Complete library of 19 mathematically calibrated analog & experimental film stocks.
/// Film stock emulsions are decoupled from camera body optics so compatible analog cameras
/// can load any stock as a physical 12/24/36-exposure roll.
public enum BuiltInFilmStocks {

    // MARK: - Color Negative

    public static let portra160 = FilmStock(
        id: BuiltInFilmStockID.portra160,
        name: "Kodak Portra 160",
        brand: "KODAK-INSPIRED",
        code: "P160",
        category: .colorNegative,
        iso: 160,
        defaultExposures: .thirtySix,
        accessTier: .free,
        shortDescription: "Ultra-fine portrait negative with luminous pastel skin rendering and soft highlight latitude.",
        dynamicRangeNote: "Wide · Creamy shoulder",
        contrastNote: "Low-Medium · Gentle toe",
        grainNote: "Ultra-fine T-grain",
        accentHex: "#D9B99B",
        canisterHex: "#C7A07A",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5680,
            tint: 3,
            saturation: 0.90,
            vibrance: 0.08,
            colorMatrix: ColorMatrix3x3(values: [
                0.97, 0.04, -0.01,
                0.01, 0.99,  0.00,
                0.00, 0.03,  0.97
            ]),
            shadowTint: RGBVector(r: 0.008, g: 0.006, b: 0.006),
            highlightTint: RGBVector(r: 0.014, g: 0.010, b: 0.004),
            skinToneProtection: 0.95
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.05,
            contrast: 0.92,
            highlightRolloff: 0.90,
            highlightCompressionKnee: 0.62,
            shadowLift: 0.07,
            fadeBlackPoint: 0.024,
            toneCurvePoints: [0.02, 0.27, 0.52, 0.76, 0.95]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.16,
            filmGrainSizeNormalized: 0.0008,
            filmGrainRoughness: 0.20,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: -0.05
        ),
        halationBoost: 0.05
    )

    public static let portra400 = FilmStock(
        id: BuiltInFilmStockID.portra400,
        name: "Kodak Portra 400",
        brand: "KODAK-INSPIRED",
        code: "P400",
        category: .colorNegative,
        iso: 400,
        defaultExposures: .thirtySix,
        accessTier: .free,
        shortDescription: "Versatile daylight portrait film prized for warm highlights, rich skin tones, and refined ISO 400 grain.",
        dynamicRangeNote: "Very Wide · +3 EV headroom",
        contrastNote: "Medium · Balanced S-curve",
        grainNote: "Fine organic emulsion",
        accentHex: "#D4A373",
        canisterHex: "#BE8B5A",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5860,
            tint: 4,
            saturation: 0.98,
            vibrance: 0.10,
            colorMatrix: ColorMatrix3x3(values: [
                1.01, 0.02, -0.03,
                0.01, 1.00, -0.01,
               -0.01, 0.04,  0.97
            ]),
            shadowTint: RGBVector(r: 0.006, g: 0.008, b: 0.004),
            highlightTint: RGBVector(r: 0.022, g: 0.015, b: -0.004),
            skinToneProtection: 0.92
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.05,
            contrast: 0.98,
            highlightRolloff: 0.86,
            highlightCompressionKnee: 0.65,
            shadowLift: 0.05,
            fadeBlackPoint: 0.020,
            toneCurvePoints: [0.02, 0.25, 0.51, 0.76, 0.95]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.28,
            filmGrainSizeNormalized: 0.0011,
            filmGrainRoughness: 0.36,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.0
        ),
        halationBoost: 0.12
    )

    public static let gold200 = FilmStock(
        id: BuiltInFilmStockID.gold200,
        name: "Kodak Gold 200",
        brand: "KODAK-INSPIRED",
        code: "G200",
        category: .colorNegative,
        iso: 200,
        defaultExposures: .thirtySix,
        accessTier: .free,
        shortDescription: "Nostalgic golden-amber warmth, sunlit yellows, and punchy summer afternoon nostalgia.",
        dynamicRangeNote: "Good · Warm shoulder",
        contrastNote: "Medium-High · Crisp warmth",
        grainNote: "Classic medium-fine",
        accentHex: "#D49B38",
        canisterHex: "#C98C27",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 6280,
            tint: 3,
            saturation: 1.10,
            vibrance: 0.14,
            colorMatrix: ColorMatrix3x3(values: [
                1.06, 0.02, -0.08,
                0.02, 1.01, -0.03,
               -0.02, 0.06,  0.96
            ]),
            shadowTint: RGBVector(r: -0.004, g: 0.008, b: 0.004),
            highlightTint: RGBVector(r: 0.038, g: 0.024, b: -0.014),
            skinToneProtection: 0.72
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.08,
            highlightRolloff: 0.72,
            highlightCompressionKnee: 0.72,
            shadowLift: 0.0,
            fadeBlackPoint: 0.018,
            toneCurvePoints: [0.02, 0.23, 0.50, 0.78, 0.96]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.30,
            filmGrainSizeNormalized: 0.0012,
            filmGrainRoughness: 0.40,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.06
        ),
        halationBoost: 0.18
    )

    public static let ultramax400 = FilmStock(
        id: BuiltInFilmStockID.ultramax400,
        name: "Kodak Ultramax 400",
        brand: "KODAK-INSPIRED",
        code: "UM400",
        category: .colorNegative,
        iso: 400,
        defaultExposures: .thirtySix,
        accessTier: .free,
        shortDescription: "Lively everyday 400-speed color negative with bold blues, energetic reds, and tactile street grain.",
        dynamicRangeNote: "Medium-Wide · Punchy",
        contrastNote: "High · Vibrant shadows",
        grainNote: "Distinct 400-speed texture",
        accentHex: "#CF6A3A",
        canisterHex: "#B54F24",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5720,
            tint: 2,
            saturation: 1.18,
            vibrance: 0.16,
            colorMatrix: ColorMatrix3x3(values: [
                1.07, -0.03, -0.04,
               -0.01,  1.03, -0.02,
                0.02, -0.04,  1.02
            ]),
            shadowTint: RGBVector(r: -0.006, g: 0.004, b: 0.014),
            highlightTint: RGBVector(r: 0.024, g: 0.012, b: -0.006),
            skinToneProtection: 0.65
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.15,
            highlightRolloff: 0.62,
            highlightCompressionKnee: 0.76,
            shadowLift: -0.04,
            fadeBlackPoint: 0.014,
            toneCurvePoints: [0.01, 0.21, 0.50, 0.80, 0.98]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.42,
            filmGrainSizeNormalized: 0.0015,
            filmGrainRoughness: 0.56,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.10
        ),
        halationBoost: 0.14
    )

    public static let fuji200 = FilmStock(
        id: BuiltInFilmStockID.fuji200,
        name: "Fujifilm 200",
        brand: "FUJI-INSPIRED",
        code: "C200",
        category: .colorNegative,
        iso: 200,
        defaultExposures: .thirtySix,
        accessTier: .free,
        shortDescription: "Fresh daylight negative with signature emerald foliage, cool-clean shadows, and crisp natural clarity.",
        dynamicRangeNote: "Wide · Neutral roll-off",
        contrastNote: "Medium · Clean toe",
        grainNote: "Fine daylight grain",
        accentHex: "#5D8A66",
        canisterHex: "#3D6B48",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5460,
            tint: -6,
            saturation: 1.05,
            vibrance: 0.10,
            colorMatrix: ColorMatrix3x3(values: [
                0.98,  0.02,  0.00,
               -0.02,  1.06, -0.04,
               -0.01,  0.04,  0.97
            ]),
            shadowTint: RGBVector(r: -0.010, g: 0.014, b: 0.008),
            highlightTint: RGBVector(r: 0.010, g: 0.010, b: 0.002),
            skinToneProtection: 0.78
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.04,
            highlightRolloff: 0.74,
            highlightCompressionKnee: 0.72,
            shadowLift: 0.01,
            fadeBlackPoint: 0.016,
            toneCurvePoints: [0.02, 0.24, 0.50, 0.77, 0.97]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.26,
            filmGrainSizeNormalized: 0.0011,
            filmGrainRoughness: 0.34,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.08
        ),
        halationBoost: 0.08
    )

    public static let fuji400 = FilmStock(
        id: BuiltInFilmStockID.fuji400,
        name: "Fujifilm 400",
        brand: "FUJI-INSPIRED",
        code: "S400",
        category: .colorNegative,
        iso: 400,
        defaultExposures: .thirtySix,
        accessTier: .subscriptionOnly,
        shortDescription: "Four-color-layer inspired street film delivering cool magenta-teal shadows and punchy urban greens.",
        dynamicRangeNote: "Wide · Mixed-light friendly",
        contrastNote: "Medium-High · Deep teal toe",
        grainNote: "Organic street 400",
        accentHex: "#4A7C6F",
        canisterHex: "#2F5C52",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5340,
            tint: -4,
            saturation: 1.08,
            vibrance: 0.12,
            colorMatrix: ColorMatrix3x3(values: [
                1.01, -0.02,  0.01,
               -0.02,  1.07, -0.05,
                0.01,  0.03,  0.96
            ]),
            shadowTint: RGBVector(r: -0.012, g: 0.016, b: 0.012),
            highlightTint: RGBVector(r: 0.012, g: 0.006, b: 0.008),
            skinToneProtection: 0.74
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.12,
            highlightRolloff: 0.70,
            highlightCompressionKnee: 0.74,
            shadowLift: -0.03,
            fadeBlackPoint: 0.020,
            toneCurvePoints: [0.02, 0.22, 0.50, 0.79, 0.97]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.38,
            filmGrainSizeNormalized: 0.0014,
            filmGrainRoughness: 0.48,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.06
        ),
        halationBoost: 0.16
    )

    public static let cinestill800T = FilmStock(
        id: BuiltInFilmStockID.cinestill800T,
        name: "CineStill 800T",
        brand: "MOTION-INSPIRED",
        code: "800T",
        category: .colorNegative,
        iso: 800,
        defaultExposures: .thirtySix,
        accessTier: .subscriptionOnly,
        shortDescription: "Tungsten-balanced 500T motion-picture emulsion without remjet: icy cyan nights and vivid red-orange halation.",
        dynamicRangeNote: "Cinematic · Highlight glow",
        contrastNote: "Medium-High · Cool shadows",
        grainNote: "Rich ISO 800 cinema grain",
        accentHex: "#C9483B",
        canisterHex: "#2F5068",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 4350,
            tint: -5,
            saturation: 1.12,
            vibrance: 0.14,
            colorMatrix: ColorMatrix3x3(values: [
                1.04, -0.02, -0.02,
               -0.02,  1.02,  0.00,
               -0.02,  0.06,  0.96
            ]),
            shadowTint: RGBVector(r: -0.014, g: 0.010, b: 0.024),
            highlightTint: RGBVector(r: 0.030, g: 0.010, b: -0.008),
            skinToneProtection: 0.58
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: -0.05,
            contrast: 1.16,
            highlightRolloff: 0.68,
            highlightCompressionKnee: 0.72,
            shadowLift: -0.05,
            fadeBlackPoint: 0.018,
            toneCurvePoints: [0.02, 0.21, 0.49, 0.79, 0.97]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.48,
            filmGrainSizeNormalized: 0.0017,
            filmGrainRoughness: 0.64,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.08
        ),
        halationBoost: 0.62
    )

    // MARK: - Slide Film

    public static let velvia50 = FilmStock(
        id: BuiltInFilmStockID.velvia50,
        name: "Fujifilm Velvia 50",
        brand: "SLIDE E-6",
        code: "RVP50",
        category: .slideFilm,
        iso: 50,
        defaultExposures: .thirtySix,
        accessTier: .subscriptionOnly,
        shortDescription: "Legendary ISO 50 reversal slide film with ultra-saturated greens, dramatic magenta sunsets, and razor sharpness.",
        dynamicRangeNote: "Narrow · Punchy slide",
        contrastNote: "High · Deep ink blacks",
        grainNote: "Micro-fine ISO 50",
        accentHex: "#3C8F59",
        canisterHex: "#2D6B42",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5620,
            tint: 7,
            saturation: 1.34,
            vibrance: 0.24,
            colorMatrix: ColorMatrix3x3(values: [
                1.14, -0.09, -0.05,
               -0.06,  1.12, -0.06,
                0.03, -0.07,  1.04
            ]),
            shadowTint: RGBVector(r: 0.006, g: -0.004, b: 0.014),
            highlightTint: RGBVector(r: 0.014, g: 0.004, b: 0.008),
            skinToneProtection: 0.48
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: -0.05,
            contrast: 1.24,
            highlightRolloff: 0.42,
            highlightCompressionKnee: 0.82,
            shadowLift: -0.10,
            fadeBlackPoint: 0.0,
            toneCurvePoints: [0.00, 0.18, 0.50, 0.82, 1.00]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.10,
            filmGrainSizeNormalized: 0.0007,
            filmGrainRoughness: 0.14,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.24
        ),
        halationBoost: 0.04
    )

    public static let provia100F = FilmStock(
        id: BuiltInFilmStockID.provia100F,
        name: "Fujifilm Provia 100F",
        brand: "SLIDE E-6",
        code: "RDP III",
        category: .slideFilm,
        iso: 100,
        defaultExposures: .thirtySix,
        accessTier: .free,
        shortDescription: "Reference daylight transparency film offering true-to-life color precision, clean whites, and silky ISO 100 grain.",
        dynamicRangeNote: "Medium · Clean slide",
        contrastNote: "Medium-High · Crisp",
        grainNote: "Very fine ISO 100",
        accentHex: "#6F93B0",
        canisterHex: "#4E6E8A",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5480,
            tint: 1,
            saturation: 1.12,
            vibrance: 0.10,
            colorMatrix: ColorMatrix3x3(values: [
                1.03, -0.02, -0.01,
               -0.01,  1.03, -0.02,
                0.01, -0.02,  1.01
            ]),
            shadowTint: RGBVector(r: -0.004, g: 0.002, b: 0.010),
            highlightTint: RGBVector(r: 0.004, g: 0.004, b: 0.006),
            skinToneProtection: 0.78
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.10,
            highlightRolloff: 0.56,
            highlightCompressionKnee: 0.80,
            shadowLift: -0.03,
            fadeBlackPoint: 0.004,
            toneCurvePoints: [0.00, 0.22, 0.50, 0.79, 0.99]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.14,
            filmGrainSizeNormalized: 0.0008,
            filmGrainRoughness: 0.18,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.18
        ),
        halationBoost: 0.04
    )

    public static let astia100F = FilmStock(
        id: BuiltInFilmStockID.astia100F,
        name: "Fujifilm Astia 100F",
        brand: "SLIDE E-6",
        code: "RAP100",
        category: .slideFilm,
        iso: 100,
        defaultExposures: .thirtySix,
        accessTier: .subscriptionOnly,
        shortDescription: "Soft-gradation fashion & portrait slide film blending luminous skin warmth with refined transparency clarity.",
        dynamicRangeNote: "Soft slide latitude",
        contrastNote: "Gentle · Velvety midtones",
        grainNote: "Silky micro-fine",
        accentHex: "#C79682",
        canisterHex: "#9E6E5B",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5640,
            tint: 3,
            saturation: 1.04,
            vibrance: 0.09,
            colorMatrix: ColorMatrix3x3(values: [
                1.00, 0.02, -0.02,
                0.01, 1.00, -0.01,
                0.00, 0.02,  0.98
            ]),
            shadowTint: RGBVector(r: 0.006, g: 0.004, b: 0.008),
            highlightTint: RGBVector(r: 0.014, g: 0.010, b: 0.006),
            skinToneProtection: 0.92
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 0.95,
            highlightRolloff: 0.80,
            highlightCompressionKnee: 0.68,
            shadowLift: 0.05,
            fadeBlackPoint: 0.012,
            toneCurvePoints: [0.01, 0.26, 0.51, 0.76, 0.96]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.13,
            filmGrainSizeNormalized: 0.0008,
            filmGrainRoughness: 0.18,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.08
        ),
        halationBoost: 0.06
    )

    // MARK: - Black & White

    public static let triX400 = FilmStock(
        id: BuiltInFilmStockID.triX400,
        name: "Kodak Tri-X 400",
        brand: "B&W SILVER",
        code: "400TX",
        category: .blackAndWhite,
        iso: 400,
        defaultExposures: .thirtySix,
        accessTier: .free,
        shortDescription: "Iconic photojournalism monochrome with dramatic S-curve punch, deep blacks, and classic cubic silver grain.",
        dynamicRangeNote: "Wide · Sculpted shadows",
        contrastNote: "High · Iconic press punch",
        grainNote: "Classic cubic silver",
        accentHex: "#D4B65C",
        canisterHex: "#2B2926",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5500,
            tint: 0,
            saturation: 0.0,
            vibrance: 0.0,
            colorMatrix: ColorMatrix3x3.identity,
            shadowTint: RGBVector(r: 0.0, g: 0.0, b: 0.004),
            highlightTint: RGBVector(r: 0.004, g: 0.004, b: 0.002),
            skinToneProtection: 0.0
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.28,
            highlightRolloff: 0.70,
            highlightCompressionKnee: 0.72,
            shadowLift: -0.10,
            fadeBlackPoint: 0.012,
            toneCurvePoints: [0.01, 0.18, 0.50, 0.81, 0.98]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideMonochrome,
            filmGrainIntensity: 0.46,
            filmGrainSizeNormalized: 0.0015,
            filmGrainRoughness: 0.62,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.18
        ),
        halationBoost: 0.05,
        isMonochrome: true
    )

    public static let hp5Plus = FilmStock(
        id: BuiltInFilmStockID.hp5Plus,
        name: "Ilford HP5 Plus",
        brand: "B&W SILVER",
        code: "HP5+",
        category: .blackAndWhite,
        iso: 400,
        defaultExposures: .thirtySix,
        accessTier: .free,
        shortDescription: "Generous midtone gray scale with forgiving shadow latitude and smooth documentary silver texture.",
        dynamicRangeNote: "Very Wide · Open grays",
        contrastNote: "Medium · Smooth midtones",
        grainNote: "Balanced organic grain",
        accentHex: "#B5B2AA",
        canisterHex: "#3C3B38",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5500,
            tint: 0,
            saturation: 0.0,
            vibrance: 0.0,
            colorMatrix: ColorMatrix3x3.identity,
            shadowTint: .zero,
            highlightTint: RGBVector(r: 0.003, g: 0.003, b: 0.003),
            skinToneProtection: 0.0
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.04,
            highlightRolloff: 0.82,
            highlightCompressionKnee: 0.68,
            shadowLift: 0.04,
            fadeBlackPoint: 0.024,
            toneCurvePoints: [0.02, 0.25, 0.51, 0.76, 0.96]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideMonochrome,
            filmGrainIntensity: 0.38,
            filmGrainSizeNormalized: 0.0014,
            filmGrainRoughness: 0.48,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.06
        ),
        halationBoost: 0.04,
        isMonochrome: true
    )

    public static let delta3200 = FilmStock(
        id: BuiltInFilmStockID.delta3200,
        name: "Ilford Delta 3200",
        brand: "B&W HIGH-ISO",
        code: "D3200",
        category: .blackAndWhite,
        iso: 3200,
        defaultExposures: .thirtySix,
        accessTier: .subscriptionOnly,
        shortDescription: "Expressive ultra-fast night monochrome famed for large sculpted grain clusters and atmospheric concert mood.",
        dynamicRangeNote: "Atmospheric · Matte toe",
        contrastNote: "Medium-High · Gritty",
        grainNote: "Bold ISO 3200 popcorn grain",
        accentHex: "#8C8983",
        canisterHex: "#1E1D1B",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5500,
            tint: 0,
            saturation: 0.0,
            vibrance: 0.0,
            colorMatrix: ColorMatrix3x3.identity,
            shadowTint: RGBVector(r: 0.004, g: 0.004, b: 0.006),
            highlightTint: .zero,
            skinToneProtection: 0.0
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.08,
            contrast: 1.18,
            highlightRolloff: 0.74,
            highlightCompressionKnee: 0.70,
            shadowLift: -0.02,
            fadeBlackPoint: 0.038,
            toneCurvePoints: [0.04, 0.22, 0.50, 0.79, 0.96]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideMonochrome,
            filmGrainIntensity: 0.78,
            filmGrainSizeNormalized: 0.0024,
            filmGrainRoughness: 0.90,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.04
        ),
        halationBoost: 0.08,
        isMonochrome: true
    )

    // MARK: - Experimental

    public static let expiredFilm = FilmStock(
        id: BuiltInFilmStockID.expiredFilm,
        name: "Expired Film",
        brand: "LAB SERIES",
        code: "EXP-98",
        category: .experimental,
        iso: 400,
        defaultExposures: .twentyFour,
        accessTier: .free,
        shortDescription: "Attic-aged emulsion with lifted magenta-green base fog, softened contrast, and subtle edge light leaks.",
        dynamicRangeNote: "Compressed · Fogged blacks",
        contrastNote: "Low · Faded base fog",
        grainNote: "Coarse aged silver",
        accentHex: "#B87E62",
        canisterHex: "#7A5240",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 6100,
            tint: 14,
            saturation: 0.84,
            vibrance: 0.04,
            colorMatrix: ColorMatrix3x3(values: [
                1.02, 0.06, -0.08,
                0.03, 0.96,  0.01,
               -0.02, 0.10,  0.92
            ]),
            shadowTint: RGBVector(r: 0.020, g: 0.022, b: 0.010),
            highlightTint: RGBVector(r: 0.034, g: 0.018, b: -0.010),
            skinToneProtection: 0.45
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: -0.05,
            contrast: 0.88,
            highlightRolloff: 0.86,
            highlightCompressionKnee: 0.64,
            shadowLift: 0.08,
            fadeBlackPoint: 0.068,
            toneCurvePoints: [0.07, 0.28, 0.52, 0.75, 0.92]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.56,
            filmGrainSizeNormalized: 0.0019,
            filmGrainRoughness: 0.76,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: -0.10
        ),
        halationBoost: 0.24,
        lightLeakIntensity: 0.28,
        lightLeakTint: RGBVector(r: 0.96, g: 0.36, b: 0.12)
    )

    public static let crossProcess = FilmStock(
        id: BuiltInFilmStockID.crossProcess,
        name: "Cross Process",
        brand: "LAB SERIES",
        code: "XPRO",
        category: .experimental,
        iso: 200,
        defaultExposures: .twentyFour,
        accessTier: .subscriptionOnly,
        shortDescription: "E-6 slide developed in C-41 chemistry: electric turquoise shadows, acidic yellow highlights, and high contrast.",
        dynamicRangeNote: "Dramatic · Steep curve",
        contrastNote: "Very High · Chemical shift",
        grainNote: "Crisp cross-processed",
        accentHex: "#4FA39B",
        canisterHex: "#2C6B67",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5400,
            tint: -16,
            saturation: 1.28,
            vibrance: 0.20,
            colorMatrix: ColorMatrix3x3(values: [
                1.08,  0.04, -0.12,
               -0.06,  1.12, -0.06,
               -0.04,  0.14,  0.90
            ]),
            shadowTint: RGBVector(r: -0.024, g: 0.022, b: 0.032),
            highlightTint: RGBVector(r: 0.038, g: 0.036, b: -0.028),
            skinToneProtection: 0.25
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.0,
            contrast: 1.30,
            highlightRolloff: 0.48,
            highlightCompressionKnee: 0.80,
            shadowLift: -0.08,
            fadeBlackPoint: 0.012,
            toneCurvePoints: [0.01, 0.17, 0.50, 0.83, 0.99]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.34,
            filmGrainSizeNormalized: 0.0013,
            filmGrainRoughness: 0.48,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.16
        ),
        halationBoost: 0.18
    )

    public static let vintageWarm = FilmStock(
        id: BuiltInFilmStockID.vintageWarm,
        name: "Vintage Warm",
        brand: "LAB SERIES",
        code: "VW-75",
        category: .experimental,
        iso: 200,
        defaultExposures: .twentyFour,
        accessTier: .free,
        shortDescription: "1970s shoebox-print warmth with honey-gold highlights, terracotta midtones, and velvety matte shadows.",
        dynamicRangeNote: "Soft · Warm shoulder",
        contrastNote: "Medium-Low · Matte print",
        grainNote: "Gentle analog grain",
        accentHex: "#C98548",
        canisterHex: "#8C5427",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 6650,
            tint: 7,
            saturation: 0.96,
            vibrance: 0.08,
            colorMatrix: ColorMatrix3x3(values: [
                1.08, 0.03, -0.11,
                0.02, 1.00, -0.02,
               -0.02, 0.07,  0.95
            ]),
            shadowTint: RGBVector(r: 0.022, g: 0.010, b: -0.006),
            highlightTint: RGBVector(r: 0.044, g: 0.028, b: -0.016),
            skinToneProtection: 0.72
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.04,
            contrast: 0.96,
            highlightRolloff: 0.84,
            highlightCompressionKnee: 0.66,
            shadowLift: 0.06,
            fadeBlackPoint: 0.042,
            toneCurvePoints: [0.04, 0.26, 0.51, 0.76, 0.94]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.34,
            filmGrainSizeNormalized: 0.0014,
            filmGrainRoughness: 0.45,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: -0.06
        ),
        halationBoost: 0.22,
        lightLeakIntensity: 0.14
    )

    public static let fadedSummer = FilmStock(
        id: BuiltInFilmStockID.fadedSummer,
        name: "Faded Summer",
        brand: "LAB SERIES",
        code: "FS-82",
        category: .experimental,
        iso: 400,
        defaultExposures: .twentyFour,
        accessTier: .subscriptionOnly,
        shortDescription: "Sun-bleached coastal film with lifted cream blacks, pastel seafoam blues, and sun-kissed highlights.",
        dynamicRangeNote: "Airy · Lifted matte toe",
        contrastNote: "Low · Bleached sunlit",
        grainNote: "Warm sunlit grain",
        accentHex: "#DFB883",
        canisterHex: "#A88B5E",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 6320,
            tint: 2,
            saturation: 0.84,
            vibrance: 0.06,
            colorMatrix: ColorMatrix3x3(values: [
                1.03, 0.04, -0.07,
                0.02, 1.00, -0.02,
                0.01, 0.06,  0.93
            ]),
            shadowTint: RGBVector(r: 0.012, g: 0.018, b: 0.014),
            highlightTint: RGBVector(r: 0.036, g: 0.026, b: 0.002),
            skinToneProtection: 0.78
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.10,
            contrast: 0.86,
            highlightRolloff: 0.90,
            highlightCompressionKnee: 0.62,
            shadowLift: 0.10,
            fadeBlackPoint: 0.064,
            toneCurvePoints: [0.06, 0.29, 0.53, 0.76, 0.93]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.36,
            filmGrainSizeNormalized: 0.0014,
            filmGrainRoughness: 0.44,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: -0.10
        ),
        halationBoost: 0.28,
        lightLeakIntensity: 0.18,
        lightLeakTint: RGBVector(r: 0.98, g: 0.58, b: 0.18)
    )

    public static let coldBlue = FilmStock(
        id: BuiltInFilmStockID.coldBlue,
        name: "Cold Blue",
        brand: "LAB SERIES",
        code: "CB-400",
        category: .experimental,
        iso: 400,
        defaultExposures: .twentyFour,
        accessTier: .subscriptionOnly,
        shortDescription: "Nordic twilight emulsion with glacial cobalt shadows, muted silver whites, and crisp winter air.",
        dynamicRangeNote: "Crisp · Cool shoulder",
        contrastNote: "Medium-High · Steely",
        grainNote: "Clean cool grain",
        accentHex: "#6B8EAD",
        canisterHex: "#39526B",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 4280,
            tint: -4,
            saturation: 0.88,
            vibrance: 0.04,
            colorMatrix: ColorMatrix3x3(values: [
                0.92,  0.04, 0.04,
                0.00,  0.98, 0.02,
                0.02,  0.04, 0.94
            ]),
            shadowTint: RGBVector(r: -0.012, g: 0.006, b: 0.032),
            highlightTint: RGBVector(r: -0.004, g: 0.008, b: 0.022),
            skinToneProtection: 0.62
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: -0.05,
            contrast: 1.12,
            highlightRolloff: 0.72,
            highlightCompressionKnee: 0.74,
            shadowLift: -0.02,
            fadeBlackPoint: 0.024,
            toneCurvePoints: [0.02, 0.22, 0.49, 0.78, 0.96]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.34,
            filmGrainSizeNormalized: 0.0013,
            filmGrainRoughness: 0.44,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.12
        ),
        halationBoost: 0.10
    )

    public static let dreamyPastel = FilmStock(
        id: BuiltInFilmStockID.dreamyPastel,
        name: "Dreamy Pastel",
        brand: "LAB SERIES",
        code: "DP-160",
        category: .experimental,
        iso: 160,
        defaultExposures: .twentyFour,
        accessTier: .subscriptionOnly,
        shortDescription: "Ethereal overexposed pastel emulsion with blush-rose highlights, lavender shadows, and airy glow.",
        dynamicRangeNote: "Airy · Luminous pastel",
        contrastNote: "Low · Soft clouds",
        grainNote: "Delicate misty grain",
        accentHex: "#D4A5B5",
        canisterHex: "#8F6A78",
        colorScience: ColorScienceProfile(
            whiteBalanceKelvin: 5900,
            tint: 10,
            saturation: 0.86,
            vibrance: 0.12,
            colorMatrix: ColorMatrix3x3(values: [
                0.98, 0.04, -0.02,
                0.02, 0.96,  0.02,
                0.03, 0.04,  0.93
            ]),
            shadowTint: RGBVector(r: 0.016, g: 0.010, b: 0.024),
            highlightTint: RGBVector(r: 0.028, g: 0.018, b: 0.018),
            skinToneProtection: 0.88
        ),
        toneResponse: ToneResponseProfile(
            exposureEV: 0.14,
            contrast: 0.84,
            highlightRolloff: 0.94,
            highlightCompressionKnee: 0.60,
            shadowLift: 0.12,
            fadeBlackPoint: 0.052,
            toneCurvePoints: [0.05, 0.30, 0.54, 0.77, 0.94]
        ),
        texture: TextureProfile(
            grainModel: .silverHalideColor,
            filmGrainIntensity: 0.20,
            filmGrainSizeNormalized: 0.0010,
            filmGrainRoughness: 0.25,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: -0.22
        ),
        halationBoost: 0.22
    )

    public static let allStocks: [FilmStock] = [
        // Color Negative (7)
        portra160,
        portra400,
        gold200,
        ultramax400,
        fuji200,
        fuji400,
        cinestill800T,
        // Slide Film (3)
        velvia50,
        provia100F,
        astia100F,
        // Black & White (3)
        triX400,
        hp5Plus,
        delta3200,
        // Experimental (6)
        expiredFilm,
        crossProcess,
        vintageWarm,
        fadedSummer,
        coldBlue,
        dreamyPastel
    ]
}
