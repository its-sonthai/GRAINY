import Foundation

/// Categorizes independent analog & experimental film stocks in the Film Library.
public enum FilmStockCategory: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case colorNegative
    case slideFilm
    case blackAndWhite
    case experimental

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .colorNegative: "Color Negative"
        case .slideFilm: "Slide Film"
        case .blackAndWhite: "Black & White"
        case .experimental: "Experimental"
        }
    }

    public var shortLabel: String {
        switch self {
        case .colorNegative: "COLOR NEG"
        case .slideFilm: "SLIDE"
        case .blackAndWhite: "B&W"
        case .experimental: "LAB / EXP"
        }
    }

    public var description: String {
        switch self {
        case .colorNegative:
            "Wide-latitude C-41 emulsions with organic highlight roll-off and rich natural skin tones."
        case .slideFilm:
            "E-6 reversal stocks prized for saturated color density, crisp micro-contrast, and luminous skies."
        case .blackAndWhite:
            "Classic silver-halide monochrome emulsions ranging from fine studio tonality to gritty ISO 3200 grain."
        case .experimental:
            "Cross-processed, expired, and stylized creative emulsions with expressive color shifts and warm fades."
        }
    }
}

/// Complete, data-driven film stock emulsion profile separable from camera body optics.
/// Can be loaded independently into any compatible analog camera as a physical film roll.
public struct FilmStock: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let brand: String
    public let code: String
    public let category: FilmStockCategory
    public let iso: Int
    public let defaultExposures: FilmRollCapacity
    public let accessTier: AccessTier
    public let shortDescription: String
    public let dynamicRangeNote: String
    public let contrastNote: String
    public let grainNote: String
    public let accentHex: String
    public let canisterHex: String

    // Emulsion color science, tone curve, and texture physics
    public let colorScience: ColorScienceProfile
    public let toneResponse: ToneResponseProfile
    public let texture: TextureProfile
    public let halationBoost: Float
    public let lightLeakIntensity: Float
    public let lightLeakTint: RGBVector
    public let isMonochrome: Bool
    public let sepiaAmount: Float

    public init(
        id: String,
        name: String,
        brand: String,
        code: String,
        category: FilmStockCategory,
        iso: Int,
        defaultExposures: FilmRollCapacity = .thirtySix,
        accessTier: AccessTier = .free,
        shortDescription: String,
        dynamicRangeNote: String,
        contrastNote: String,
        grainNote: String,
        accentHex: String,
        canisterHex: String,
        colorScience: ColorScienceProfile,
        toneResponse: ToneResponseProfile,
        texture: TextureProfile,
        halationBoost: Float = 0.0,
        lightLeakIntensity: Float = 0.0,
        lightLeakTint: RGBVector = RGBVector(r: 0.95, g: 0.34, b: 0.14),
        isMonochrome: Bool = false,
        sepiaAmount: Float = 0.0
    ) {
        self.id = id
        self.name = name
        self.brand = brand
        self.code = code
        self.category = category
        self.iso = iso
        self.defaultExposures = defaultExposures
        self.accessTier = accessTier
        self.shortDescription = shortDescription
        self.dynamicRangeNote = dynamicRangeNote
        self.contrastNote = contrastNote
        self.grainNote = grainNote
        self.accentHex = accentHex
        self.canisterHex = canisterHex
        self.colorScience = colorScience
        self.toneResponse = toneResponse
        self.texture = texture
        self.halationBoost = halationBoost
        self.lightLeakIntensity = lightLeakIntensity
        self.lightLeakTint = lightLeakTint
        self.isMonochrome = isMonochrome
        self.sepiaAmount = sepiaAmount
    }

    public var isoLabel: String {
        "ISO \(iso)"
    }
}
