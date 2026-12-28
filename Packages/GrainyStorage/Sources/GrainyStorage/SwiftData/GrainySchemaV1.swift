import Foundation
import GrainyCore
import SwiftData

/// Versioned SwiftData V1 schema isolating persistence models inside GrainyStorage.
public enum GrainySchemaV1: VersionedSchema {
    public static var versionIdentifier: Schema.Version {
        Schema.Version(1, 0, 0)
    }

    public static var models: [any PersistentModel.Type] {
        [
            CapturedPhotoEntity.self,
            CustomRecipeEntity.self,
            FilmRollEntity.self,
            AlbumEntity.self
        ]
    }
}

@Model
public final class CapturedPhotoEntity {
    @Attribute(.unique) public var id: UUID
    public var createdAt: Date
    public var cameraID: String
    public var cameraDisplayName: String
    public var recipeID: UUID?
    public var recipeName: String?
    public var aspectRatioRaw: String
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var originalRelativePath: String?
    public var processedRelativePath: String
    public var thumbnailRelativePath: String
    public var isFavorite: Bool
    public var filmRollID: UUID?
    public var frameNumber: Int?
    public var filmStockID: String?
    public var filmStockName: String?
    public var simulationName: String?
    public var focalLengthMM: Double?
    public var apertureFNumber: Double?
    public var iso: Int?
    public var shutterSpeedDescription: String?
    public var flashFired: Bool

    public init(from domain: CapturedPhoto) {
        self.id = domain.id
        self.createdAt = domain.createdAt
        self.cameraID = domain.cameraID
        self.cameraDisplayName = domain.cameraDisplayName
        self.recipeID = domain.recipeID
        self.recipeName = domain.recipeName
        self.aspectRatioRaw = domain.aspectRatio.rawValue
        self.pixelWidth = domain.pixelWidth
        self.pixelHeight = domain.pixelHeight
        self.originalRelativePath = domain.originalRelativePath
        self.processedRelativePath = domain.processedRelativePath
        self.thumbnailRelativePath = domain.thumbnailRelativePath
        self.isFavorite = domain.isFavorite
        self.filmRollID = domain.filmRollID
        self.frameNumber = domain.frameNumber
        self.filmStockID = domain.filmStockID
        self.filmStockName = domain.filmStockName
        self.simulationName = domain.simulationName
        self.focalLengthMM = domain.exif.focalLengthMM
        self.apertureFNumber = domain.exif.apertureFNumber
        self.iso = domain.exif.iso
        self.shutterSpeedDescription = domain.exif.shutterSpeedDescription
        self.flashFired = domain.exif.flashFired
    }

    public func toDomain() -> CapturedPhoto {
        CapturedPhoto(
            id: id,
            createdAt: createdAt,
            cameraID: cameraID,
            cameraDisplayName: cameraDisplayName,
            recipeID: recipeID,
            recipeName: recipeName,
            aspectRatio: AspectRatioPreset(rawValue: aspectRatioRaw) ?? .threeByTwo,
            pixelWidth: pixelWidth,
            pixelHeight: pixelHeight,
            originalRelativePath: originalRelativePath,
            processedRelativePath: processedRelativePath,
            thumbnailRelativePath: thumbnailRelativePath,
            isFavorite: isFavorite,
            filmRollID: filmRollID,
            frameNumber: frameNumber,
            filmStockID: filmStockID,
            filmStockName: filmStockName,
            simulationName: simulationName,
            exif: PhotoEXIFSummary(
                focalLengthMM: focalLengthMM,
                apertureFNumber: apertureFNumber,
                iso: iso,
                shutterSpeedDescription: shutterSpeedDescription,
                flashFired: flashFired
            )
        )
    }
}

@Model
public final class CustomRecipeEntity {
    @Attribute(.unique) public var id: UUID
    public var name: String
    public var baseCameraID: String
    public var createdAt: Date
    public var updatedAt: Date
    public var isFavorite: Bool

    public var exposure: Float
    public var contrast: Float
    public var saturation: Float
    public var temperature: Float
    public var tint: Float
    public var fade: Float
    public var grain: Float
    public var bloom: Float
    public var halation: Float
    public var vignette: Float
    public var sharpness: Float
    public var fujifilmSettingsJSON: String?
    public var authorNote: String?

    public init(from recipe: CameraRecipe) {
        self.id = recipe.id
        self.name = recipe.name
        self.baseCameraID = recipe.baseCameraID
        self.createdAt = recipe.createdAt
        self.updatedAt = recipe.updatedAt
        self.isFavorite = recipe.isFavorite
        self.exposure = recipe.exposure
        self.contrast = recipe.contrast
        self.saturation = recipe.saturation
        self.temperature = recipe.temperature
        self.tint = recipe.tint
        self.fade = recipe.fade
        self.grain = recipe.grain
        self.bloom = recipe.bloom
        self.halation = recipe.halation
        self.vignette = recipe.vignette
        self.sharpness = recipe.sharpness
        self.fujifilmSettingsJSON = Self.encodeFuji(recipe.fujifilmSettings)
        self.authorNote = recipe.authorNote
    }

    public func toDomain() -> CameraRecipe {
        CameraRecipe(
            id: id,
            name: name,
            baseCameraID: baseCameraID,
            createdAt: createdAt,
            updatedAt: updatedAt,
            isFavorite: isFavorite,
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
            fujifilmSettings: Self.decodeFuji(fujifilmSettingsJSON),
            authorNote: authorNote
        )
    }

    public static func encodeFuji(_ settings: FujifilmRecipeSettings?) -> String? {
        guard let settings,
              let data = try? JSONEncoder().encode(settings) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeFuji(_ json: String?) -> FujifilmRecipeSettings? {
        guard let json, let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(FujifilmRecipeSettings.self, from: data)
    }
}

@Model
public final class FilmRollEntity {
    @Attribute(.unique) public var id: UUID
    public var title: String
    public var cameraID: String
    public var cameraDisplayName: String
    public var recipeID: UUID?
    public var filmStockID: String?
    public var filmStockName: String?
    public var capacityRaw: Int
    public var capturedCount: Int
    public var isBlindMode: Bool
    public var stateRaw: String
    public var createdAt: Date
    public var developedAt: Date?

    public init(from roll: FilmRoll) {
        self.id = roll.id
        self.title = roll.title
        self.cameraID = roll.cameraID
        self.cameraDisplayName = roll.cameraDisplayName
        self.recipeID = roll.recipeID
        self.filmStockID = roll.filmStockID
        self.filmStockName = roll.filmStockName
        self.capacityRaw = roll.capacity.rawValue
        self.capturedCount = roll.capturedCount
        self.isBlindMode = roll.isBlindMode
        self.stateRaw = roll.state.rawValue
        self.createdAt = roll.createdAt
        self.developedAt = roll.developedAt
    }

    public func toDomain() -> FilmRoll {
        FilmRoll(
            id: id,
            title: title,
            cameraID: cameraID,
            cameraDisplayName: cameraDisplayName,
            recipeID: recipeID,
            filmStockID: filmStockID,
            filmStockName: filmStockName,
            capacity: FilmRollCapacity(rawValue: capacityRaw) ?? .twentyFour,
            capturedCount: capturedCount,
            isBlindMode: isBlindMode,
            state: FilmRollState(rawValue: stateRaw) ?? .active,
            createdAt: createdAt,
            developedAt: developedAt
        )
    }
}

@Model
public final class AlbumEntity {
    @Attribute(.unique) public var id: UUID
    public var title: String
    public var createdAt: Date
    public var photoIDs: [UUID]

    public init(id: UUID = UUID(), title: String, createdAt: Date = Date(), photoIDs: [UUID] = []) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.photoIDs = photoIDs
    }

    public func toDomain() -> PhotoAlbum {
        PhotoAlbum(
            id: id,
            title: title,
            createdAt: createdAt,
            photoCount: photoIDs.count
        )
    }
}
