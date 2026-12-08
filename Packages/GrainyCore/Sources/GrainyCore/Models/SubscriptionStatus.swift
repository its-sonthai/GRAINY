import Foundation

public enum SubscriptionPlan: String, Codable, Hashable, Sendable {
    case free
    case monthly
    case annual

    public var displayName: String {
        switch self {
        case .free: "Free Tier"
        case .monthly: "GRAINY Pro Monthly"
        case .annual: "GRAINY Pro Annual"
        }
    }
}

/// Authoritative snapshot of the user's verified entitlements.
/// Always defaults to `.free` until RevenueCat (Phase 9) validates active transactions.
public struct SubscriptionState: Codable, Hashable, Sendable {
    public static let freeTierCustomRecipeLimit = 3

    public let plan: SubscriptionPlan
    public let isProActive: Bool
    public let unlockedPackIDs: Set<String>
    public let expirationDate: Date?
    public let lastSyncedAt: Date?

    public init(
        plan: SubscriptionPlan = .free,
        isProActive: Bool = false,
        unlockedPackIDs: Set<String> = [],
        expirationDate: Date? = nil,
        lastSyncedAt: Date? = nil
    ) {
        self.plan = plan
        self.isProActive = isProActive
        self.unlockedPackIDs = unlockedPackIDs
        self.expirationDate = expirationDate
        self.lastSyncedAt = lastSyncedAt
    }

    public static let free = SubscriptionState()

    public func canAccess(_ tier: AccessTier) -> Bool {
        switch tier {
        case .free:
            return true
        case .subscriptionOnly:
            return isProActive
        case .cameraPack(let packID):
            return isProActive || unlockedPackIDs.contains(packID)
        }
    }

    public func canCreateCustomRecipe(existingCount: Int) -> Bool {
        if isProActive { return true }
        return existingCount < Self.freeTierCustomRecipeLimit
    }

    /// Free tier supports 12-exposure rolls; GRAINY Pro unlocks 24 and 36-exposure rolls.
    public func canUseFilmRollCapacity(_ capacity: FilmRollCapacity) -> Bool {
        if isProActive { return true }
        return capacity == .twelve
    }

    /// Darkroom Lock (Blind Roll) mode is an Advanced Film Roll feature unlocked with GRAINY Pro.
    public var canUseBlindFilmRoll: Bool {
        isProActive
    }
}

public struct EditorialStory: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let kicker: String
    public let title: String
    public let subtitle: String
    public let bodySummary: String
    public let featuredCameraID: String
    public let seasonTag: String
    public let readMinutes: Int
    public let accentHex: String

    public init(
        id: String,
        kicker: String,
        title: String,
        subtitle: String,
        bodySummary: String,
        featuredCameraID: String,
        seasonTag: String,
        readMinutes: Int,
        accentHex: String
    ) {
        self.id = id
        self.kicker = kicker
        self.title = title
        self.subtitle = subtitle
        self.bodySummary = bodySummary
        self.featuredCameraID = featuredCameraID
        self.seasonTag = seasonTag
        self.readMinutes = readMinutes
        self.accentHex = accentHex
    }
}

/// Editorial curated recipe featured in Explore seasonal collections that users can shoot or save.
public struct CuratedRecipeSpotlight: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let seasonTag: String
    public let recipe: CameraRecipe

    public init(
        id: String,
        title: String,
        subtitle: String,
        seasonTag: String,
        recipe: CameraRecipe
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.seasonTag = seasonTag
        self.recipe = recipe
    }
}

/// Editorial release highlight for newly launched or upcoming virtual cameras in Explore.
public struct CameraReleaseHighlight: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let cameraID: String
    public let title: String
    public let subtitle: String
    public let category: CameraCategory
    public let badgeLabel: String
    public let releaseNotes: String

    public init(
        id: String,
        cameraID: String,
        title: String,
        subtitle: String,
        category: CameraCategory,
        badgeLabel: String,
        releaseNotes: String
    ) {
        self.id = id
        self.cameraID = cameraID
        self.title = title
        self.subtitle = subtitle
        self.category = category
        self.badgeLabel = badgeLabel
        self.releaseNotes = releaseNotes
    }
}

/// Aggregated payload served to Explore from Supabase (with offline disk cache + built-in fallback).
public struct ExploreFeedPayload: Codable, Hashable, Sendable {
    public let stories: [EditorialStory]
    public let curatedRecipes: [CuratedRecipeSpotlight]
    public let cameraReleases: [CameraReleaseHighlight]
    public let fetchedAt: Date
    public let isFromRemote: Bool

    public init(
        stories: [EditorialStory],
        curatedRecipes: [CuratedRecipeSpotlight],
        cameraReleases: [CameraReleaseHighlight],
        fetchedAt: Date = Date(),
        isFromRemote: Bool = false
    ) {
        self.stories = stories
        self.curatedRecipes = curatedRecipes
        self.cameraReleases = cameraReleases
        self.fetchedAt = fetchedAt
        self.isFromRemote = isFromRemote
    }
}

public enum ExportFormat: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case heif = "HEIF"
    case jpeg = "JPEG"

    public var id: String { rawValue }
}

public enum ExportQuality: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case standard = "Standard"
    case highResolution = "High Resolution"

    public var id: String { rawValue }
}

public struct AppSettings: Codable, Hashable, Sendable {
    public var saveOriginalPhotos: Bool
    public var exportFormat: ExportFormat
    public var exportQuality: ExportQuality
    public var includeLocationMetadata: Bool
    public var shutterHapticsEnabled: Bool
    public var shutterSoundEnabled: Bool
    public var analyticsEnabled: Bool
    public var showFramelines: Bool

    public init(
        saveOriginalPhotos: Bool = true,
        exportFormat: ExportFormat = .heif,
        exportQuality: ExportQuality = .standard,
        includeLocationMetadata: Bool = false,
        shutterHapticsEnabled: Bool = true,
        shutterSoundEnabled: Bool = true,
        analyticsEnabled: Bool = true,
        showFramelines: Bool = true
    ) {
        self.saveOriginalPhotos = saveOriginalPhotos
        self.exportFormat = exportFormat
        self.exportQuality = exportQuality
        self.includeLocationMetadata = includeLocationMetadata
        self.shutterHapticsEnabled = shutterHapticsEnabled
        self.shutterSoundEnabled = shutterSoundEnabled
        self.analyticsEnabled = analyticsEnabled
        self.showFramelines = showFramelines
    }
}
