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

    public func canAccessFilmStock(_ stock: FilmStock) -> Bool {
        canAccess(stock.accessTier)
    }

    public func canAccessSimulation(_ simulation: FilmSimulationType) -> Bool {
        canAccess(simulation.accessTier)
    }

    /// Recipe JSON import/export & advanced WB/Color Chrome controls unlock with GRAINY Pro.
    public var canUseRecipeImportExport: Bool {
        isProActive
    }

    public var canUseAdvancedRecipeControls: Bool {
        isProActive
    }

    public var canUseWatermarkFreeExport: Bool {
        true
    }
}

/// Editorial context describing why the user opened the Paywall so messaging highlights photographic craft.
public enum PaywallContext: Hashable, Sendable, Identifiable {
    case generalMembership
    case lockedCamera(cameraName: String, packID: String?)
    case lockedFilmStock(stockName: String)
    case lockedSimulation(simulationName: String)
    case cameraLabRecipeLimit
    case recipeStudioPro
    case advancedFilmRoll
    case highResolutionExport

    public var id: String {
        switch self {
        case .generalMembership: "general"
        case .lockedCamera(let name, let pack): "camera-\(name)-\(pack ?? "pro")"
        case .lockedFilmStock(let name): "stock-\(name)"
        case .lockedSimulation(let name): "sim-\(name)"
        case .cameraLabRecipeLimit: "lab-limit"
        case .recipeStudioPro: "recipe-studio-pro"
        case .advancedFilmRoll: "film-roll"
        case .highResolutionExport: "full-res-export"
        }
    }

    public var editorialKicker: String {
        switch self {
        case .generalMembership: "GRAINY PRO MEMBERSHIP"
        case .lockedCamera: "COLLECTOR'S CAMERA BAG"
        case .lockedFilmStock: "FILM STOCK ARCHIVE"
        case .lockedSimulation: "FILM SIMULATION STUDIO"
        case .cameraLabRecipeLimit: "DARKROOM RECIPE ARCHIVE"
        case .recipeStudioPro: "FUJIFILM-INSPIRED RECIPE STUDIO"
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
        case .lockedFilmStock(let stockName):
            "Load \(stockName) & All 19 Analog Film Stocks."
        case .lockedSimulation(let simulationName):
            "Unlock \(simulationName) & Every Film Simulation."
        case .cameraLabRecipeLimit:
            "Build an Unlimited Personal Film Recipe Library."
        case .recipeStudioPro:
            "Master Every Tone, Color Chrome & White Balance Shift."
        case .advancedFilmRoll:
            "Load Full 24 & 36-Exposure Rolls With Darkroom Lock."
        case .highResolutionExport:
            "Preserve Every 12MP–48MP Grain & Highlight Detail."
        }
    }

    public var editorialSubheadline: String {
        switch self {
        case .generalMembership:
            "Unlock every digital simulation body, analog film camera, 19 film stocks, all 11 film simulations, unlimited custom recipes, 36-exposure Blind Rolls, and full native Display P3 exports."
        case .lockedCamera:
            "Collect individual camera packs or unlock the entire expanding digital, analog, and specialty camera bag with GRAINY Pro."
        case .lockedFilmStock:
            "Load rare slide, high-ISO monochrome, cinema 800T, and experimental stocks into any compatible analog camera body."
        case .lockedSimulation:
            "Access Classic Negative, Nostalgic Negative, ETERNA, ETERNA Bleach Bypass, ACROS, and full manual recipe sharing."
        case .cameraLabRecipeLimit:
            "Your Free tier includes \(SubscriptionState.freeTierCustomRecipeLimit) custom recipes. Upgrade to craft, duplicate, import/export, and cloud-sync unlimited stocks."
        case .recipeStudioPro:
            "Import, export, and share custom Fujifilm-inspired recipes with full Color Chrome, WB Shift, Clarity, and Dynamic Range controls."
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

/// Per-camera retained shooting state persisted when Retain Settings toggles are enabled.
public struct CameraSavedSnapshot: Codable, Hashable, Sendable {
    public var exposureBiasEV: Double
    public var lensAttachment: OpticalLensAttachment
    public var instantFrame: InstantFrameStyle
    public var aspectRatio: AspectRatioPreset
    public var hardwareWBMode: HardwareWhiteBalanceMode
    public var hardwareWBCustomKelvin: Float

    public init(
        exposureBiasEV: Double = 0.0,
        lensAttachment: OpticalLensAttachment = .standard,
        instantFrame: InstantFrameStyle = .none,
        aspectRatio: AspectRatioPreset = .threeByTwo,
        hardwareWBMode: HardwareWhiteBalanceMode = .auto,
        hardwareWBCustomKelvin: Float = 5500
    ) {
        self.exposureBiasEV = exposureBiasEV
        self.lensAttachment = lensAttachment
        self.instantFrame = instantFrame
        self.aspectRatio = aspectRatio
        self.hardwareWBMode = hardwareWBMode
        self.hardwareWBCustomKelvin = hardwareWBCustomKelvin
    }
}

/// Optional user-imported `.cube` 3D LUT metadata persisted in settings.
public struct ImportedCubeLUT: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public var name: String
    public var fileName: String
    public var gridSize: Int
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        fileName: String,
        gridSize: Int,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.fileName = fileName
        self.gridSize = gridSize
        self.createdAt = createdAt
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
    public var mirrorFrontCamera: Bool
    public var livePhotoEnabled: Bool
    public var dateStampFormat: DateStampFormat
    public var dateStampPosition: DateStampPosition
    public var retainExposure: Bool
    public var retainLensAttachment: Bool
    public var retainInstantFrame: Bool
    public var retainWhiteBalance: Bool
    public var cameraShelfOrderIDs: [String]
    public var favoriteCameraIDs: [String]
    public var hiddenCameraIDs: [String]
    public var cameraSnapshots: [String: CameraSavedSnapshot]
    public var importedLUTs: [ImportedCubeLUT]
    public var activeLUTID: UUID?
    public var activeLUTStrength: Float
    public var language: AppLanguage
    public var lastSelectedCameraID: String?
    public var lastSelectedFilmStockID: String?
    public var lastSelectedSimulationRaw: String?
    public var testProUnlocked: Bool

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
        mirrorFrontCamera: Bool = true,
        livePhotoEnabled: Bool = false,
        dateStampFormat: DateStampFormat = .apostropheYMD,
        dateStampPosition: DateStampPosition = .bottomRight,
        retainExposure: Bool = false,
        retainLensAttachment: Bool = false,
        retainInstantFrame: Bool = true,
        retainWhiteBalance: Bool = false,
        cameraShelfOrderIDs: [String] = [],
        favoriteCameraIDs: [String] = [],
        hiddenCameraIDs: [String] = [],
        cameraSnapshots: [String: CameraSavedSnapshot] = [:],
        importedLUTs: [ImportedCubeLUT] = [],
        activeLUTID: UUID? = nil,
        activeLUTStrength: Float = 0.85,
        language: AppLanguage = .english,
        lastSelectedCameraID: String? = nil,
        lastSelectedFilmStockID: String? = nil,
        lastSelectedSimulationRaw: String? = nil,
        testProUnlocked: Bool = true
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
        self.mirrorFrontCamera = mirrorFrontCamera
        self.livePhotoEnabled = livePhotoEnabled
        self.dateStampFormat = dateStampFormat
        self.dateStampPosition = dateStampPosition
        self.retainExposure = retainExposure
        self.retainLensAttachment = retainLensAttachment
        self.retainInstantFrame = retainInstantFrame
        self.retainWhiteBalance = retainWhiteBalance
        self.cameraShelfOrderIDs = cameraShelfOrderIDs
        self.favoriteCameraIDs = favoriteCameraIDs
        self.hiddenCameraIDs = hiddenCameraIDs
        self.cameraSnapshots = cameraSnapshots
        self.importedLUTs = importedLUTs
        self.activeLUTID = activeLUTID
        self.activeLUTStrength = activeLUTStrength
        self.language = language
        self.lastSelectedCameraID = lastSelectedCameraID
        self.lastSelectedFilmStockID = lastSelectedFilmStockID
        self.lastSelectedSimulationRaw = lastSelectedSimulationRaw
        self.testProUnlocked = testProUnlocked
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
        case mirrorFrontCamera
        case livePhotoEnabled
        case dateStampFormat
        case dateStampPosition
        case retainExposure
        case retainLensAttachment
        case retainInstantFrame
        case retainWhiteBalance
        case cameraShelfOrderIDs
        case favoriteCameraIDs
        case hiddenCameraIDs
        case cameraSnapshots
        case importedLUTs
        case activeLUTID
        case activeLUTStrength
        case language
        case lastSelectedCameraID
        case lastSelectedFilmStockID
        case lastSelectedSimulationRaw
        case testProUnlocked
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
        self.mirrorFrontCamera = try container.decodeIfPresent(Bool.self, forKey: .mirrorFrontCamera) ?? true
        self.livePhotoEnabled = try container.decodeIfPresent(Bool.self, forKey: .livePhotoEnabled) ?? false
        self.dateStampFormat = try container.decodeIfPresent(DateStampFormat.self, forKey: .dateStampFormat) ?? .apostropheYMD
        self.dateStampPosition = try container.decodeIfPresent(DateStampPosition.self, forKey: .dateStampPosition) ?? .bottomRight
        self.retainExposure = try container.decodeIfPresent(Bool.self, forKey: .retainExposure) ?? false
        self.retainLensAttachment = try container.decodeIfPresent(Bool.self, forKey: .retainLensAttachment) ?? false
        self.retainInstantFrame = try container.decodeIfPresent(Bool.self, forKey: .retainInstantFrame) ?? true
        self.retainWhiteBalance = try container.decodeIfPresent(Bool.self, forKey: .retainWhiteBalance) ?? false
        self.cameraShelfOrderIDs = try container.decodeIfPresent([String].self, forKey: .cameraShelfOrderIDs) ?? []
        self.favoriteCameraIDs = try container.decodeIfPresent([String].self, forKey: .favoriteCameraIDs) ?? []
        self.hiddenCameraIDs = try container.decodeIfPresent([String].self, forKey: .hiddenCameraIDs) ?? []
        self.cameraSnapshots = try container.decodeIfPresent([String: CameraSavedSnapshot].self, forKey: .cameraSnapshots) ?? [:]
        self.importedLUTs = try container.decodeIfPresent([ImportedCubeLUT].self, forKey: .importedLUTs) ?? []
        self.activeLUTID = try container.decodeIfPresent(UUID.self, forKey: .activeLUTID)
        self.activeLUTStrength = try container.decodeIfPresent(Float.self, forKey: .activeLUTStrength) ?? 0.85
        self.language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .english
        self.lastSelectedCameraID = try container.decodeIfPresent(String.self, forKey: .lastSelectedCameraID)
        self.lastSelectedFilmStockID = try container.decodeIfPresent(String.self, forKey: .lastSelectedFilmStockID)
        self.lastSelectedSimulationRaw = try container.decodeIfPresent(String.self, forKey: .lastSelectedSimulationRaw)
        self.testProUnlocked = try container.decodeIfPresent(Bool.self, forKey: .testProUnlocked) ?? true
    }
}
