import Foundation

public enum CameraAuthorizationStatus: String, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

public struct UserAccountSummary: Codable, Hashable, Sendable {
    public let userID: String
    public let displayName: String?
    public let email: String?
    public let isAnonymous: Bool

    public init(
        userID: String,
        displayName: String? = nil,
        email: String? = nil,
        isAnonymous: Bool
    ) {
        self.userID = userID
        self.displayName = displayName
        self.email = email
        self.isAnonymous = isAnonymous
    }

    public static let guest = UserAccountSummary(
        userID: "local-guest",
        displayName: nil,
        email: nil,
        isAnonymous: true
    )
}

/// Supplies built-in and remote camera profiles, independent film stocks, recipes & editorial stories.
public protocol CameraCatalogServicing: Sendable {
    func allProfiles() -> [CameraProfile]
    func profiles(in category: CameraCategory) -> [CameraProfile]
    func profiles(inGroup group: CameraCollectionGroup) -> [CameraProfile]
    func profile(for id: String) -> CameraProfile?
    func defaultProfile() -> CameraProfile
    func featuredStories() -> [EditorialStory]
    func allFilmStocks() -> [FilmStock]
    func filmStocks(in category: FilmStockCategory) -> [FilmStock]
    func filmStock(for id: String) -> FilmStock?
    func builtInRecipePresets() -> [BuiltInRecipePreset]
}

public extension CameraCatalogServicing {
    func profiles(inGroup group: CameraCollectionGroup) -> [CameraProfile] {
        allProfiles().filter { $0.experience.collectionGroup == group }
    }

    func allFilmStocks() -> [FilmStock] { [] }
    func filmStocks(in category: FilmStockCategory) -> [FilmStock] {
        allFilmStocks().filter { $0.category == category }
    }
    func filmStock(for id: String) -> FilmStock? {
        allFilmStocks().first { $0.id == id }
    }
    func builtInRecipePresets() -> [BuiltInRecipePreset] { [] }
}

/// Phase 2+ AVFoundation camera session boundary.
public protocol CameraCaptureServicing: Sendable {
    func authorizationStatus() async -> CameraAuthorizationStatus
    func requestAuthorization() async -> Bool
    func startSession() async throws -> CameraCapabilities
    func stopSession() async
    func selectLens(_ lens: CameraLensChoice) async throws -> CameraCapabilities
    func setZoomFactor(_ displayFactor: Double) async throws -> Double
    func setExposureBias(_ ev: Float) async throws
    func setHardwareWhiteBalance(_ mode: HardwareWhiteBalanceMode, customKelvin: Float) async throws
    func setFrontCameraMirrored(_ mirrored: Bool) async
    func focusAndExpose(at normalizedPoint: NormalizedPoint) async throws
    func updateActiveProfile(_ profile: CameraProfile) async
    func updateActiveFilmStock(_ filmStock: FilmStock?) async
    func updateActiveRecipe(_ recipe: CameraRecipe?) async
    func updateActiveLensAttachment(_ lens: OpticalLensAttachment) async
    func updateCustomLUT(fileURL: URL?, strength: Float) async
    func updateNormalMode(_ isNormalMode: Bool) async
    func capturePhoto(_ request: PhotoCaptureRequest) async throws -> CapturedPhotoPayload
    func startVideoRecording() async throws
    func stopVideoRecording() async throws -> URL
}

public extension CameraCaptureServicing {
    func setHardwareWhiteBalance(_ mode: HardwareWhiteBalanceMode, customKelvin: Float) async throws {}
    func setFrontCameraMirrored(_ mirrored: Bool) async {}
    func updateActiveFilmStock(_ filmStock: FilmStock?) async {}
    func updateActiveLensAttachment(_ lens: OpticalLensAttachment) async {}
    func updateCustomLUT(fileURL: URL?, strength: Float) async {}
    func updateNormalMode(_ isNormalMode: Bool) async {}
    func startVideoRecording() async throws {
        throw GrainyError.cameraHardwareUnavailable
    }
    func stopVideoRecording() async throws -> URL {
        throw GrainyError.cameraHardwareUnavailable
    }
}

/// Optional per-capture optical, physical print framing, watermark, and 3D `.cube` LUT modifiers.
public struct CaptureRenderOptions: Sendable, Hashable {
    public let lensAttachment: OpticalLensAttachment
    public let instantFrame: InstantFrameStyle
    public let dateStampFormat: DateStampFormat
    public let dateStampPosition: DateStampPosition
    public let customLUTURL: URL?
    public let customLUTStrength: Float

    public init(
        lensAttachment: OpticalLensAttachment = .standard,
        instantFrame: InstantFrameStyle = .none,
        dateStampFormat: DateStampFormat = .apostropheYMD,
        dateStampPosition: DateStampPosition = .bottomRight,
        customLUTURL: URL? = nil,
        customLUTStrength: Float = 0.85
    ) {
        self.lensAttachment = lensAttachment
        self.instantFrame = instantFrame
        self.dateStampFormat = dateStampFormat
        self.dateStampPosition = dateStampPosition
        self.customLUTURL = customLUTURL
        self.customLUTStrength = customLUTStrength
    }

    public static let `default` = CaptureRenderOptions()
}

/// Phase 3+ Core Image & Metal GPU rendering engine boundary.
public protocol ImageSimulationServicing: Sendable {
    var isEngineReady: Bool { get }
    func renderFinalPhoto(
        from original: CapturedPhotoPayload,
        profile: CameraProfile,
        filmStock: FilmStock?,
        recipe: CameraRecipe?,
        aspectRatio: AspectRatioPreset,
        dateStampOverride: DateStampStyle?
    ) async throws -> CapturedPhotoPayload

    func renderFinalPhoto(
        from original: CapturedPhotoPayload,
        profile: CameraProfile,
        recipe: CameraRecipe?,
        aspectRatio: AspectRatioPreset,
        dateStampOverride: DateStampStyle?
    ) async throws -> CapturedPhotoPayload

    /// Technical color-managed Normal Mode capture: preserves natural exposure, white balance,
    /// skin tones, and highlight detail with zero creative film effects or filter curves.
    func renderNormalFinalPhoto(
        from original: CapturedPhotoPayload,
        aspectRatio: AspectRatioPreset,
        dateStampOverride: DateStampStyle?
    ) async throws -> CapturedPhotoPayload

    /// Extended render entry point carrying lens attachment, Polaroid frame, date stamp format/position, and 3D `.cube` LUT.
    func renderStyledFinalPhoto(
        from original: CapturedPhotoPayload,
        profile: CameraProfile,
        filmStock: FilmStock?,
        recipe: CameraRecipe?,
        aspectRatio: AspectRatioPreset,
        dateStampOverride: DateStampStyle?,
        options: CaptureRenderOptions,
        isNormalMode: Bool
    ) async throws -> CapturedPhotoPayload

    /// Composites two raw sensor frames into an authentic film Double Exposure payload before creative film grading.
    func blendDoubleExposure(
        firstFrame: CapturedPhotoPayload,
        secondFrame: CapturedPhotoPayload,
        blendMode: DoubleExposureBlendMode
    ) async throws -> CapturedPhotoPayload
}

public extension ImageSimulationServicing {
    func blendDoubleExposure(
        firstFrame: CapturedPhotoPayload,
        secondFrame: CapturedPhotoPayload,
        blendMode: DoubleExposureBlendMode
    ) async throws -> CapturedPhotoPayload {
        secondFrame
    }
    func renderNormalFinalPhoto(
        from original: CapturedPhotoPayload,
        aspectRatio: AspectRatioPreset,
        dateStampOverride: DateStampStyle? = nil
    ) async throws -> CapturedPhotoPayload {
        original
    }

    func renderStyledFinalPhoto(
        from original: CapturedPhotoPayload,
        profile: CameraProfile,
        filmStock: FilmStock?,
        recipe: CameraRecipe?,
        aspectRatio: AspectRatioPreset,
        dateStampOverride: DateStampStyle?,
        options: CaptureRenderOptions,
        isNormalMode: Bool
    ) async throws -> CapturedPhotoPayload {
        if isNormalMode {
            return try await renderNormalFinalPhoto(
                from: original,
                aspectRatio: aspectRatio,
                dateStampOverride: dateStampOverride
            )
        }
        return try await renderFinalPhoto(
            from: original,
            profile: profile,
            filmStock: filmStock,
            recipe: recipe,
            aspectRatio: aspectRatio,
            dateStampOverride: dateStampOverride
        )
    }
    func renderFinalPhoto(
        from original: CapturedPhotoPayload,
        profile: CameraProfile,
        filmStock: FilmStock?,
        recipe: CameraRecipe?,
        aspectRatio: AspectRatioPreset,
        dateStampOverride: DateStampStyle?
    ) async throws -> CapturedPhotoPayload {
        try await renderFinalPhoto(
            from: original,
            profile: profile,
            recipe: recipe,
            aspectRatio: aspectRatio,
            dateStampOverride: dateStampOverride
        )
    }

    func renderFinalPhoto(
        from original: CapturedPhotoPayload,
        profile: CameraProfile,
        recipe: CameraRecipe?,
        aspectRatio: AspectRatioPreset
    ) async throws -> CapturedPhotoPayload {
        try await renderFinalPhoto(
            from: original,
            profile: profile,
            filmStock: nil,
            recipe: recipe,
            aspectRatio: aspectRatio,
            dateStampOverride: nil
        )
    }
}

public struct PhotoVaultStorageSummary: Equatable, Sendable {
    public let originalBytes: Int64
    public let processedBytes: Int64
    public let thumbnailBytes: Int64

    public init(originalBytes: Int64, processedBytes: Int64, thumbnailBytes: Int64) {
        self.originalBytes = originalBytes
        self.processedBytes = processedBytes
        self.thumbnailBytes = thumbnailBytes
    }

    public var totalBytes: Int64 {
        originalBytes + processedBytes + thumbnailBytes
    }
}

public enum PhotoExportVariant: String, CaseIterable, Identifiable, Sendable {
    case processedStandard
    case processedFullResolution
    case untouchedOriginal

    public var id: String { rawValue }

    public var displayTitle: String {
        switch self {
        case .processedStandard: "Standard Export (2400px Display P3)"
        case .processedFullResolution: "Full Native Resolution (Pro)"
        case .untouchedOriginal: "Untouched Original Capture"
        }
    }
}

public enum PhotoLibraryAuthorizationStatus: String, Sendable {
    case notDetermined
    case authorized
    case limited
    case denied
    case restricted
}

/// Disk-backed photo vault storing untouched originals, processed high-res renders, and thumbnails.
public protocol PhotoVaultServicing: Sendable {
    func persistCapture(
        originalPayload: CapturedPhotoPayload,
        processedPayload: CapturedPhotoPayload,
        camera: CameraProfile,
        recipe: CameraRecipe?,
        aspectRatio: AspectRatioPreset,
        saveOriginal: Bool,
        filmRollID: UUID?,
        frameNumber: Int?,
        filmStock: FilmStock?,
        simulationName: String?
    ) async throws -> CapturedPhoto

    func fileURL(for relativePath: String) -> URL
    func loadData(for relativePath: String) async -> Data?
    func fileSizeBytes(for relativePath: String) async -> Int64
    func storageSummary() async -> PhotoVaultStorageSummary
    func deleteOriginalFile(for photo: CapturedPhoto) async
    func deleteFiles(for photo: CapturedPhoto) async
    func replaceProcessedRender(
        for photo: CapturedPhoto,
        processedPayload: CapturedPhotoPayload
    ) async throws
}

public extension PhotoVaultServicing {
    func persistCapture(
        originalPayload: CapturedPhotoPayload,
        processedPayload: CapturedPhotoPayload,
        camera: CameraProfile,
        recipe: CameraRecipe?,
        aspectRatio: AspectRatioPreset,
        saveOriginal: Bool,
        filmRollID: UUID? = nil,
        frameNumber: Int? = nil
    ) async throws -> CapturedPhoto {
        try await persistCapture(
            originalPayload: originalPayload,
            processedPayload: processedPayload,
            camera: camera,
            recipe: recipe,
            aspectRatio: aspectRatio,
            saveOriginal: saveOriginal,
            filmRollID: filmRollID,
            frameNumber: frameNumber,
            filmStock: nil,
            simulationName: nil
        )
    }
}

/// SwiftData metadata persistence boundary for captured photos and album organization.
@MainActor
public protocol PhotoRecordStoring: AnyObject {
    func insert(_ photo: CapturedPhoto) throws
    func latestPhoto() throws -> CapturedPhoto?
    func photo(id: UUID) throws -> CapturedPhoto?
    func setFavorite(_ isFavorite: Bool, for photoID: UUID) throws
    func clearOriginalPath(for photoID: UUID) throws
    func updateRenderedRecipe(
        for photoID: UUID,
        cameraID: String,
        cameraDisplayName: String,
        recipeID: UUID?,
        recipeName: String?,
        pixelWidth: Int,
        pixelHeight: Int
    ) throws
    func deletePhoto(id: UUID) throws

    func allAlbums() throws -> [PhotoAlbum]
    func createAlbum(title: String) throws -> PhotoAlbum
    func renameAlbum(id: UUID, newTitle: String) throws
    func deleteAlbum(id: UUID) throws
    func addPhoto(_ photoID: UUID, toAlbum albumID: UUID) throws
    func removePhoto(_ photoID: UUID, fromAlbum albumID: UUID) throws
    func photoIDs(inAlbum albumID: UUID) throws -> [UUID]
    func albumIDs(containing photoID: UUID) throws -> Set<UUID>
}

/// Exports full-resolution processed or original photographs to Apple Photos with EXIF & Display P3 preserved.
public protocol PhotoLibraryExporting: Sendable {
    func authorizationStatus() -> PhotoLibraryAuthorizationStatus
    func requestAddOnlyAuthorization() async -> PhotoLibraryAuthorizationStatus
    func exportPhotoToLibrary(
        fileURL: URL,
        variant: PhotoExportVariant
    ) async throws
    func exportLivePhotoToLibrary(
        photoFileURL: URL,
        pairedMovieURL: URL
    ) async throws
    func exportVideoToLibrary(
        videoURL: URL
    ) async throws
    func exportImageDataToLibrary(
        _ data: Data,
        fileExtension: String
    ) async throws
    func prepareShareFileURL(
        sourceFileURL: URL,
        variant: PhotoExportVariant,
        suggestedFileName: String
    ) async throws -> URL
    func prepareShareDataURL(
        _ data: Data,
        suggestedFileName: String,
        fileExtension: String
    ) async throws -> URL
}

public extension PhotoLibraryExporting {
    func exportLivePhotoToLibrary(photoFileURL: URL, pairedMovieURL: URL) async throws {
        try await exportPhotoToLibrary(fileURL: photoFileURL, variant: .processedFullResolution)
    }

    func exportVideoToLibrary(videoURL: URL) async throws {
        throw GrainyError.photoExportFailed(reason: "Video export unavailable.")
    }
}

public struct ContactSheetFrameInput: Sendable {
    public let frameNumber: Int
    public let fileURL: URL

    public init(frameNumber: Int, fileURL: URL) {
        self.frameNumber = frameNumber
        self.fileURL = fileURL
    }
}

/// Renders memory-safe high-resolution 35mm contact sheets from completed film rolls.
public protocol ContactSheetRendering: Sendable {
    func renderContactSheet(
        roll: FilmRoll,
        frames: [ContactSheetFrameInput],
        stockCode: String
    ) async throws -> Data
}

/// SwiftData persistence boundary for virtual 12/24/36-exposure Film Rolls.
@MainActor
public protocol FilmRollRecordStoring: AnyObject {
    func allRolls() throws -> [FilmRoll]
    func activeRoll() throws -> FilmRoll?
    func roll(id: UUID) throws -> FilmRoll?
    func createRoll(_ roll: FilmRoll) throws
    func recordExposure(for rollID: UUID) throws -> FilmRoll?
    func markDeveloped(rollID: UUID, developedAt: Date) throws -> FilmRoll?
    func deleteRoll(id: UUID) throws
    func photos(inRoll rollID: UUID) throws -> [CapturedPhoto]
    func sealedBlindRollIDs() throws -> Set<UUID>
}

/// Reference lighting scenarios used to compare virtual cameras side-by-side.
public enum CalibrationSceneKind: String, CaseIterable, Identifiable, Hashable, Sendable {
    case daylightPortrait
    case goldenHour
    case directFlashIndoor
    case nightNeon

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .daylightPortrait: "Daylight Portrait"
        case .goldenHour: "Golden Hour"
        case .directFlashIndoor: "Direct Flash"
        case .nightNeon: "Night Neon"
        }
    }

    public var shortLabel: String {
        switch self {
        case .daylightPortrait: "PORTRAIT"
        case .goldenHour: "GOLDEN"
        case .directFlashIndoor: "FLASH"
        case .nightNeon: "NIGHT"
        }
    }

    public var descriptionText: String {
        switch self {
        case .daylightPortrait:
            "Evaluates skin-tone linearity, creamy highlight shoulder roll-off, and pastel warmth."
        case .goldenHour:
            "Evaluates amber sunlight warmth, shadow split toning, and solar specular halation."
        case .directFlashIndoor:
            "Evaluates direct xenon flash falloff, crisp CCD micro-contrast, and specular punch."
        case .nightNeon:
            "Evaluates deep shadow floor, ISO 800 grain texture, corner vignette, and neon halation."
        }
    }
}

/// Renders GPU-simulated lookbook previews for camera selection cards, film stocks, simulations, and calibration comparisons.
public protocol CameraPreviewRendering: Sendable {
    func renderOriginalPreview(scene: CalibrationSceneKind) async -> Data?
    func renderSimulatedPreview(profile: CameraProfile, scene: CalibrationSceneKind) async -> Data?
    func renderFilmStockPreview(stock: FilmStock, baseProfile: CameraProfile, scene: CalibrationSceneKind) async -> Data?
    func renderSimulationPreview(simulation: FilmSimulationType, baseProfile: CameraProfile, scene: CalibrationSceneKind) async -> Data?
    func renderRecipePreview(recipe: CameraRecipe, baseProfile: CameraProfile, scene: CalibrationSceneKind) async -> Data?
    func renderLabOriginal(sourceImageData: Data?, fallbackScene: CalibrationSceneKind) async -> Data?
    func renderLabPreview(
        sourceImageData: Data?,
        fallbackScene: CalibrationSceneKind,
        profile: CameraProfile,
        recipe: CameraRecipe
    ) async -> Data?
    func setCustomScenePhotoData(_ data: Data, for scene: CalibrationSceneKind)
}

public extension CameraPreviewRendering {
    func setCustomScenePhotoData(_ data: Data, for scene: CalibrationSceneKind) {}

    func renderFilmStockPreview(stock: FilmStock, baseProfile: CameraProfile, scene: CalibrationSceneKind) async -> Data? {
        nil
    }

    func renderSimulationPreview(simulation: FilmSimulationType, baseProfile: CameraProfile, scene: CalibrationSceneKind) async -> Data? {
        nil
    }

    func renderRecipePreview(recipe: CameraRecipe, baseProfile: CameraProfile, scene: CalibrationSceneKind) async -> Data? {
        nil
    }
}

/// SwiftData persistence boundary for Camera Lab custom recipes.
@MainActor
public protocol RecipeRecordStoring: AnyObject {
    func allRecipes() throws -> [CameraRecipe]
    func favoriteRecipes() throws -> [CameraRecipe]
    func recipe(id: UUID) throws -> CameraRecipe?
    func upsert(_ recipe: CameraRecipe) throws
    func rename(id: UUID, newName: String) throws
    func setFavorite(_ isFavorite: Bool, for id: UUID) throws
    func delete(id: UUID) throws
    func recipeCount() throws -> Int
}

/// Phase 9+ RevenueCat subscription & pack entitlement boundary.
public protocol EntitlementServicing: Sendable {
    var isMonetizationConfigured: Bool { get }
    func currentState() async -> SubscriptionState
    func refreshEntitlements() async throws -> SubscriptionState
    func restorePurchases() async throws -> SubscriptionState
    func fetchOfferings() async -> MonetizationOfferingsSnapshot
    func purchase(productID: String) async throws -> PurchaseOutcome
    func syncAccountIdentity(userID: String?) async -> SubscriptionState
}

public extension EntitlementServicing {
    var isMonetizationConfigured: Bool { false }

    func fetchOfferings() async -> MonetizationOfferingsSnapshot {
        MonetizationOfferingsSnapshot(
            subscriptions: [],
            cameraPacks: [],
            isStoreConfigured: false,
            isLiveStorePricing: false
        )
    }

    func purchase(productID: String) async throws -> PurchaseOutcome {
        throw GrainyError.entitlementVerificationUnavailable
    }

    func syncAccountIdentity(userID: String?) async -> SubscriptionState {
        await currentState()
    }
}

/// Credential material captured from Sign in with Apple and passed into AuthServicing.
public struct AppleSignInCredentialPayload: Sendable {
    public let identityToken: String
    public let rawNonce: String
    public let fullName: String?
    public let email: String?

    public init(
        identityToken: String,
        rawNonce: String,
        fullName: String?,
        email: String?
    ) {
        self.identityToken = identityToken
        self.rawNonce = rawNonce
        self.fullName = fullName
        self.email = email
    }
}

public struct RecipeSyncSummary: Equatable, Sendable {
    public let uploadedCount: Int
    public let downloadedCount: Int
    public let syncedAt: Date

    public init(uploadedCount: Int, downloadedCount: Int, syncedAt: Date = Date()) {
        self.uploadedCount = uploadedCount
        self.downloadedCount = downloadedCount
        self.syncedAt = syncedAt
    }
}

/// Phase 8+ Sign in with Apple & Supabase auth boundary.
public protocol AuthServicing: Sendable {
    var isBackendConfigured: Bool { get }
    func currentAccount() async -> UserAccountSummary
    func generateAppleSignInNonce() -> (rawNonce: String, sha256HashedNonce: String)
    func signInWithApple(_ credential: AppleSignInCredentialPayload) async throws -> UserAccountSummary
    func signOut() async throws
    func deleteAccountData() async throws
}

/// Syncs user custom recipes with Supabase (with strict RLS isolation).
public protocol CloudRecipeSyncing: Sendable {
    func syncRecipes(localRecipes: [CameraRecipe]) async throws -> (merged: [CameraRecipe], summary: RecipeSyncSummary)
    func deleteRemoteRecipe(id: UUID) async throws
}

/// Fetches editorial stories, seasonal curated recipes, and camera releases from Supabase with offline cache fallback.
public protocol ExploreFeedServicing: Sendable {
    func loadCachedOrBuiltInFeed() async -> ExploreFeedPayload
    func refreshRemoteFeed() async -> ExploreFeedPayload
}

/// Privacy-respecting analytics adapter (Firebase Analytics in Phase 8+).
public protocol AnalyticsServicing: Sendable {
    func track(event: String, parameters: [String: String]) async
    func setCollectionEnabled(_ enabled: Bool) async
}
