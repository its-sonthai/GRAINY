import Foundation

/// User-customizable film recipe built atop any base CameraProfile in Camera Lab / Recipe Studio.
/// Supports both classic 11-parameter darkroom tuning and full Fujifilm-inspired recipe configurations.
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

    // Optional Fujifilm-inspired detailed recipe configuration & notes
    public var fujifilmSettings: FujifilmRecipeSettings?
    public var authorNote: String?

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
        sharpness: Float,
        fujifilmSettings: FujifilmRecipeSettings? = nil,
        authorNote: String? = nil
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
        self.fujifilmSettings = fujifilmSettings
        self.authorNote = authorNote
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, baseCameraID, createdAt, updatedAt, isFavorite
        case exposure, contrast, saturation, temperature, tint, fade
        case grain, bloom, halation, vignette, sharpness
        case fujifilmSettings, authorNote
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.name = try c.decode(String.self, forKey: .name)
        self.baseCameraID = try c.decode(String.self, forKey: .baseCameraID)
        self.createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        self.isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        self.exposure = try c.decode(Float.self, forKey: .exposure)
        self.contrast = try c.decode(Float.self, forKey: .contrast)
        self.saturation = try c.decode(Float.self, forKey: .saturation)
        self.temperature = try c.decode(Float.self, forKey: .temperature)
        self.tint = try c.decode(Float.self, forKey: .tint)
        self.fade = try c.decode(Float.self, forKey: .fade)
        self.grain = try c.decode(Float.self, forKey: .grain)
        self.bloom = try c.decode(Float.self, forKey: .bloom)
        self.halation = try c.decode(Float.self, forKey: .halation)
        self.vignette = try c.decode(Float.self, forKey: .vignette)
        self.sharpness = try c.decode(Float.self, forKey: .sharpness)
        self.fujifilmSettings = try c.decodeIfPresent(FujifilmRecipeSettings.self, forKey: .fujifilmSettings)
        self.authorNote = try c.decodeIfPresent(String.self, forKey: .authorNote)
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

        let fujiSettings: FujifilmRecipeSettings? = if profile.experience.supportsFilmSimulations {
            FujifilmRecipeSettings(
                filmSimulation: profile.experience.defaultSimulation ?? .proviaStandard,
                dynamicRange: .dr200,
                grainStrength: grainValue < 0.05 ? .off : (grainValue > 0.42 ? .strong : .weak),
                grainSize: profile.texture.filmGrainSizeNormalized > 0.0015 ? .large : .small,
                whiteBalancePreset: .customKelvin,
                customKelvin: profile.colorScience.whiteBalanceKelvin,
                lightLeakIntensity: profile.optics.lightLeakIntensity
            )
        } else {
            nil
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
            sharpness: profile.texture.sharpness,
            fujifilmSettings: fujiSettings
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
            sharpness: sharpness,
            fujifilmSettings: fujifilmSettings,
            authorNote: authorNote
        )
    }

    /// Encodes this recipe into a clean, shareable JSON string for export/import between users.
    public func exportRecipeJSON() throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(self)
        guard let str = String(data: data, encoding: .utf8) else {
            throw GrainyError.storageOperationFailed(reason: "Failed to encode recipe as UTF-8 JSON.")
        }
        return str
    }

    /// Decodes a shared recipe JSON string and assigns a fresh local UUID so importing never overwrites existing recipes.
    public static func importRecipeJSON(_ jsonString: String) throws -> CameraRecipe {
        let cleaned = jsonString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = cleaned.data(using: .utf8) else {
            throw GrainyError.storageOperationFailed(reason: "Invalid recipe text encoding.")
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(CameraRecipe.self, from: data)
        return decoded.duplicated(newName: decoded.name)
    }

    /// Human-readable Fujifilm-style recipe summary card suitable for sharing via Messages, Notes, or AirDrop.
    public func formattedRecipeCard() -> String {
        var lines: [String] = ["GRAINY RECIPE — \(name.uppercased())"]
        if let f = fujifilmSettings {
            lines.append("Film Simulation: \(f.filmSimulation.displayName)")
            lines.append("Dynamic Range: \(f.dynamicRange.displayLabel)")
            lines.append("Highlight: \(formatSigned(f.highlightTone))  |  Shadow: \(formatSigned(f.shadowTone))")
            lines.append("Color: \(formatSigned(f.color))  |  Sharpness: \(formatSigned(f.sharpnessStep))")
            lines.append("Clarity: \(formatSigned(f.clarity))  |  High ISO NR: \(formatSigned(f.highISONoiseReduction))")
            lines.append("Grain: \(f.grainStrength.displayLabel) / \(f.grainSize.displayLabel)")
            lines.append("Color Chrome: \(f.colorChromeEffect.displayLabel)  |  FX Blue: \(f.colorChromeFXBlue.displayLabel)")
            lines.append("White Balance: \(f.whiteBalancePreset.displayName) (\(Int(f.whiteBalancePreset.resolvedKelvin(customKelvin: f.customKelvin)))K)  \(f.formattedWBShift)")
            lines.append("Exposure Comp: \(String(format: "%+.1f EV", exposure))")
        } else {
            lines.append("Exposure: \(String(format: "%+.1f EV", exposure))  |  Contrast: \(String(format: "%.2f×", contrast))")
            lines.append("WB: \(Int(temperature))K  |  Tint: \(String(format: "%+.0f", tint))  |  Sat: \(String(format: "%.2f×", saturation))")
            lines.append("Grain: \(Int(grain * 100))%  |  Halation: \(Int(halation * 100))%  |  Bloom: \(Int(bloom * 100))%")
        }
        if let note = authorNote, !note.isEmpty {
            lines.append("Notes: \(note)")
        }
        return lines.joined(separator: "\n")
    }

    private func formatSigned(_ value: Float) -> String {
        if abs(value) < 0.05 { return "0" }
        return String(format: "%+.1f", value)
    }
}
