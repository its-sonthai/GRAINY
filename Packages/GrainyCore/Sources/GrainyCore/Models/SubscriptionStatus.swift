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

    /// Full native 12MP-48MP sensor export without 2400px standard downscaling requires GRAINY Pro.
    public var canExportFullResolution: Bool {
        isProActive
    }
}

/// Editorial context describing why the user opened the Paywall so messaging highlights photographic craft.
public enum PaywallContext: Hashable, Sendable, Identifiable {
    case generalMembership
    case lockedCamera(cameraName: String, packID: String?)
    case cameraLabRecipeLimit
    case advancedFilmRoll
    case highResolutionExport

    public var id: String {
        switch self {
        case .generalMembership: "general"
        case .lockedCamera(let name, let pack): "camera-\(name)-\(pack ?? "pro")"
        case .cameraLabRecipeLimit: "lab-limit"
        case .advancedFilmRoll: "film-roll"
        case .highResolutionExport: "full-res-export"
        }
    }

    public var editorialKicker: String {
        switch self {
        case .generalMembership: "GRAINY PRO MEMBERSHIP"
        case .lockedCamera: "COLLECTOR'S CAMERA BAG"
        case .cameraLabRecipeLimit: "DARKROOM RECIPE ARCHIVE"
        case .advancedFilmRoll: "ADVANCED FILM ROLLS"
        case .highResolutionExport: "PRINT-GRADE RESOLUTION"
        }
    }

    public var editorialHeadline: String {
        switch self {
        case .generalMembership:
            "Every Camera Tells a Different Story."
        case .lockedCamera(let cameraName, _):
            "Shoot With \(cameraName) & the Complete Collection."
        case .cameraLabRecipeLimit:
            "Build an Unlimited Personal Film Recipe Library."
        case .advancedFilmRoll:
            "Load Full 24 & 36-Exposure Rolls With Darkroom Lock."
        case .highResolutionExport:
            "Preserve Every 12MP–48MP Grain & Highlight Detail."
        }
    }

    public var editorialSubheadline: String {
        switch self {
        case .generalMembership:
            "Unlock every virtual film body, CCD compact, experimental optic, unlimited Camera Lab recipes, 36-exposure Blind Rolls, and full native Display P3 exports."
        case .lockedCamera:
            "Collect individual camera packs or unlock the entire expanding catalog with GRAINY Pro."
        case .cameraLabRecipeLimit:
            "Your Free tier includes \(SubscriptionState.freeTierCustomRecipeLimit) custom recipes. Upgrade to craft, duplicate, and cloud-sync unlimited stocks."
        case .advancedFilmRoll:
            "Experience true analog discipline: seal your roll in Blind Mode until the final 24th or 36th frame, then develop a full high-res contact sheet."
        case .highResolutionExport:
            "Export untouched native sensor dimensions in Display P3 with full EXIF metadata for archival prints and large displays."
        }
    }
}

public enum MonetizationProductKind: Codable, Hashable, Sendable {
    case monthlySubscription
    case annualSubscription
    case cameraPack(packID: String)
}

/// Display-ready subscription or individual camera pack offering surfaced on the Paywall.
public struct MonetizationOfferingItem: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let packageIdentifier: String
    public let title: String
    public let subtitle: String
    public let displayPrice: String
    public let billingPeriodLabel: String
    public let badgeText: String?
    public let kind: MonetizationProductKind
    public let highlights: [String]
    public let isStorePurchasable: Bool

    public init(
        id: String,
        packageIdentifier: String,
        title: String,
        subtitle: String,
        displayPrice: String,
        billingPeriodLabel: String,
        badgeText: String? = nil,
        kind: MonetizationProductKind,
        highlights: [String] = [],
        isStorePurchasable: Bool = false
    ) {
        self.id = id
        self.packageIdentifier = packageIdentifier
        self.title = title
        self.subtitle = subtitle
        self.displayPrice = displayPrice
        self.billingPeriodLabel = billingPeriodLabel
        self.badgeText = badgeText
        self.kind = kind
        self.highlights = highlights
        self.isStorePurchasable = isStorePurchasable
    }
}

public struct MonetizationOfferingsSnapshot: Equatable, Sendable {
    public let subscriptions: [MonetizationOfferingItem]
    public let cameraPacks: [MonetizationOfferingItem]
    public let isStoreConfigured: Bool
    public let isLiveStorePricing: Bool

    public init(
        subscriptions: [MonetizationOfferingItem],
        cameraPacks: [MonetizationOfferingItem],
        isStoreConfigured: Bool,
        isLiveStorePricing: Bool
    ) {
        self.subscriptions = subscriptions
        self.cameraPacks = cameraPacks
        self.isStoreConfigured = isStoreConfigured
        self.isLiveStorePricing = isLiveStorePricing
    }
}

public enum PurchaseOutcome: Equatable, Sendable {
    case purchased(SubscriptionState)
    case cancelled
    case pendingApproval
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

public enum AppLanguage: String, Codable, CaseIterable, Hashable, Sendable, Identifiable {
    case english = "en"
    case vietnamese = "vi"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .english: "English"
        case .vietnamese: "Tiếng Việt"
        }
    }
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
    public var showCompositionGrid: Bool
    public var language: AppLanguage

    public init(
        saveOriginalPhotos: Bool = true,
        exportFormat: ExportFormat = .heif,
        exportQuality: ExportQuality = .standard,
        includeLocationMetadata: Bool = false,
        shutterHapticsEnabled: Bool = true,
        shutterSoundEnabled: Bool = true,
        analyticsEnabled: Bool = true,
        showFramelines: Bool = true,
        showCompositionGrid: Bool = false,
        language: AppLanguage = .english
    ) {
        self.saveOriginalPhotos = saveOriginalPhotos
        self.exportFormat = exportFormat
        self.exportQuality = exportQuality
        self.includeLocationMetadata = includeLocationMetadata
        self.shutterHapticsEnabled = shutterHapticsEnabled
        self.shutterSoundEnabled = shutterSoundEnabled
        self.analyticsEnabled = analyticsEnabled
        self.showFramelines = showFramelines
        self.showCompositionGrid = showCompositionGrid
        self.language = language
    }

    private enum CodingKeys: String, CodingKey {
        case saveOriginalPhotos
        case exportFormat
        case exportQuality
        case includeLocationMetadata
        case shutterHapticsEnabled
        case shutterSoundEnabled
        case analyticsEnabled
        case showFramelines
        case showCompositionGrid
        case language
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.saveOriginalPhotos = try container.decodeIfPresent(Bool.self, forKey: .saveOriginalPhotos) ?? true
        self.exportFormat = try container.decodeIfPresent(ExportFormat.self, forKey: .exportFormat) ?? .heif
        self.exportQuality = try container.decodeIfPresent(ExportQuality.self, forKey: .exportQuality) ?? .standard
        self.includeLocationMetadata = try container.decodeIfPresent(Bool.self, forKey: .includeLocationMetadata) ?? false
        self.shutterHapticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .shutterHapticsEnabled) ?? true
        self.shutterSoundEnabled = try container.decodeIfPresent(Bool.self, forKey: .shutterSoundEnabled) ?? true
        self.analyticsEnabled = try container.decodeIfPresent(Bool.self, forKey: .analyticsEnabled) ?? true
        self.showFramelines = try container.decodeIfPresent(Bool.self, forKey: .showFramelines) ?? true
        self.showCompositionGrid = try container.decodeIfPresent(Bool.self, forKey: .showCompositionGrid) ?? false
        self.language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .english
    }
}
