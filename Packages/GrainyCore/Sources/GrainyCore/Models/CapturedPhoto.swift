import Foundation

public struct PhotoEXIFSummary: Codable, Hashable, Sendable {
    public let focalLengthMM: Double?
    public let apertureFNumber: Double?
    public let iso: Int?
    public let shutterSpeedDescription: String?
    public let flashFired: Bool

    public init(
        focalLengthMM: Double? = nil,
        apertureFNumber: Double? = nil,
        iso: Int? = nil,
        shutterSpeedDescription: String? = nil,
        flashFired: Bool = false
    ) {
        self.focalLengthMM = focalLengthMM
        self.apertureFNumber = apertureFNumber
        self.iso = iso
        self.shutterSpeedDescription = shutterSpeedDescription
        self.flashFired = flashFired
    }
}

/// Immutable value representation of a captured photo managed in GRAINY's vault.
public struct CapturedPhoto: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let cameraID: String
    public let cameraDisplayName: String
    public let recipeID: UUID?
    public let recipeName: String?
    public let aspectRatio: AspectRatioPreset
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let originalRelativePath: String?
    public let processedRelativePath: String
    public let thumbnailRelativePath: String
    public var isFavorite: Bool
    public let filmRollID: UUID?
    public let frameNumber: Int?
    public let filmStockID: String?
    public let filmStockName: String?
    public let simulationName: String?
    public let exif: PhotoEXIFSummary

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        cameraID: String,
        cameraDisplayName: String,
        recipeID: UUID? = nil,
        recipeName: String? = nil,
        aspectRatio: AspectRatioPreset,
        pixelWidth: Int,
        pixelHeight: Int,
        originalRelativePath: String? = nil,
        processedRelativePath: String,
        thumbnailRelativePath: String,
        isFavorite: Bool = false,
        filmRollID: UUID? = nil,
        frameNumber: Int? = nil,
        filmStockID: String? = nil,
        filmStockName: String? = nil,
        simulationName: String? = nil,
        exif: PhotoEXIFSummary = PhotoEXIFSummary()
    ) {
        self.id = id
        self.createdAt = createdAt
        self.cameraID = cameraID
        self.cameraDisplayName = cameraDisplayName
        self.recipeID = recipeID
        self.recipeName = recipeName
        self.aspectRatio = aspectRatio
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.originalRelativePath = originalRelativePath
        self.processedRelativePath = processedRelativePath
        self.thumbnailRelativePath = thumbnailRelativePath
        self.isFavorite = isFavorite
        self.filmRollID = filmRollID
        self.frameNumber = frameNumber
        self.filmStockID = filmStockID
        self.filmStockName = filmStockName
        self.simulationName = simulationName
        self.exif = exif
    }
}

public struct PhotoAlbum: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public let createdAt: Date
    public var photoCount: Int

    public init(
        id: UUID = UUID(),
        title: String,
        createdAt: Date = Date(),
        photoCount: Int = 0
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.photoCount = photoCount
    }
}

public enum FilmRollCapacity: Int, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case twelve = 12
    case twentyFour = 24
    case thirtySix = 36

    public var id: Int { rawValue }
    public var displayLabel: String { "\(rawValue) EXP" }
}

public enum FilmRollState: String, Codable, Hashable, Sendable {
    case active
    case readyToDevelop
    case developed
}

/// Virtual 12/24/36-exposure Film Roll supporting optional Blind / Darkroom Lock mode
/// and independent Film Stock selection.
public struct FilmRoll: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public let cameraID: String
    public let cameraDisplayName: String
    public let recipeID: UUID?
    public let filmStockID: String?
    public let filmStockName: String?
    public let capacity: FilmRollCapacity
    public var capturedCount: Int
    public let isBlindMode: Bool
    public var state: FilmRollState
    public let createdAt: Date
    public var developedAt: Date?

    public init(
        id: UUID = UUID(),
        title: String,
        cameraID: String,
        cameraDisplayName: String,
        recipeID: UUID? = nil,
        filmStockID: String? = nil,
        filmStockName: String? = nil,
        capacity: FilmRollCapacity,
        capturedCount: Int = 0,
        isBlindMode: Bool = false,
        state: FilmRollState = .active,
        createdAt: Date = Date(),
        developedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.cameraID = cameraID
        self.cameraDisplayName = cameraDisplayName
        self.recipeID = recipeID
        self.filmStockID = filmStockID
        self.filmStockName = filmStockName
        self.capacity = capacity
        self.capturedCount = capturedCount
        self.isBlindMode = isBlindMode
        self.state = state
        self.createdAt = createdAt
        self.developedAt = developedAt
    }

    public var remainingExposures: Int {
        max(0, capacity.rawValue - capturedCount)
    }

    public var isComplete: Bool {
        capturedCount >= capacity.rawValue
    }

    /// Blind rolls conceal captured images until developed.
    public var canPreviewPhotos: Bool {
        !isBlindMode || state == .developed
    }
}
