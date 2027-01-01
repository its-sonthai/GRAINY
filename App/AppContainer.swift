import Foundation
import GrainyAnalytics
import GrainyAuth
import GrainyCamera
import GrainyCameraCatalog
import GrainyCore
import GrainyImaging
import GrainyMonetization
import GrainyStorage
import Observation

/// Minimal 4-tab photography navigation: Camera (primary), Collection, Gallery, Profile.
public enum RootTab: Int, CaseIterable, Hashable, Sendable, Identifiable {
    case camera = 0
    case collection = 1
    case gallery = 2
    case profile = 3

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .camera: "Camera"
        case .collection: "Collection"
        case .gallery: "Gallery"
        case .profile: "Profile"
        }
    }

    public var symbolName: String {
        switch self {
        case .camera: "camera.aperture"
        case .collection: "square.stack.3d.up"
        case .gallery: "photo"
        case .profile: "person"
        }
    }
}

/// Top-level sections inside the unified Collection tab.
public enum CollectionSection: String, CaseIterable, Hashable, Sendable, Identifiable {
    case cameras = "Cameras"
    case film = "Film"
    case recipes = "Recipes"

    public var id: String { rawValue }
}

/// Cross-tab navigation coordinator keeping routing logic out of SwiftUI views.
@Observable
@MainActor
public final class AppRouter {
    public var selectedTab: RootTab = .camera
    public var selectedCollectionSection: CollectionSection = .cameras
    public var activePaywallContext: PaywallContext? = nil

    public init(initialTab: RootTab = .camera) {
        self.selectedTab = initialTab
    }

    public func presentPaywall(_ context: PaywallContext = .generalMembership) {
        activePaywallContext = context
    }

    public func dismissPaywall() {
        activePaywallContext = nil
    }

    public func openCamera() {
        selectedTab = .camera
    }

    public func openCollection(section: CollectionSection = .cameras) {
        selectedCollectionSection = section
        selectedTab = .collection
    }

    public func openCameras() {
        selectedCollectionSection = .cameras
        selectedTab = .collection
    }

    public func openFilm() {
        selectedCollectionSection = .film
        selectedTab = .collection
    }

    public func openRecipes() {
        selectedCollectionSection = .recipes
        selectedTab = .collection
    }

    public func openGallery() {
        selectedTab = .gallery
    }

    public func openExplore() {
        selectedCollectionSection = .recipes
        selectedTab = .collection
    }

    public func openProfile() {
        selectedTab = .profile
    }
}

/// Composition root injecting concrete services and ViewModels across the application.
@MainActor
public final class AppContainer {
    public let catalogService: any CameraCatalogServicing
    public let cameraService: any CameraCaptureServicing
    public let simulationService: any ImageSimulationServicing
    public let previewRenderer: (any CameraPreviewRendering)?
    public let photoVault: any PhotoVaultServicing
    public let photoStore: (any PhotoRecordStoring)?
    public let recipeStore: (any RecipeRecordStoring)?
    public let rollStore: (any FilmRollRecordStoring)?
    public let photoExporter: any PhotoLibraryExporting
    public let contactSheetRenderer: any ContactSheetRendering
    public let entitlementService: any EntitlementServicing
    public let authService: any AuthServicing
    public let cloudRecipeSync: (any CloudRecipeSyncing)?
    public let exploreFeedService: any ExploreFeedServicing
    public let analyticsService: any AnalyticsServicing
    public let settingsStore: AppSettingsStore
    public let router: AppRouter

    public let cameraViewModel: CameraViewModel
    public let calibrationViewModel: CalibrationViewModel
    public let filmRollViewModel: FilmRollViewModel
    public let galleryViewModel: GalleryViewModel
    public let exploreViewModel: ExploreViewModel
    public let profileViewModel: ProfileViewModel

    public init(
        catalogService: any CameraCatalogServicing = CameraCatalogRepository(),
        cameraService: (any CameraCaptureServicing)? = nil,
        simulationService: (any ImageSimulationServicing)? = nil,
        previewRenderer: (any CameraPreviewRendering)? = nil,
        photoVault: any PhotoVaultServicing = PhotoFileVault.makeDefault(),
        photoStore: (any PhotoRecordStoring)? = nil,
        recipeStore: (any RecipeRecordStoring)? = nil,
        rollStore: (any FilmRollRecordStoring)? = nil,
        photoExporter: any PhotoLibraryExporting = PhotoLibraryExporter(),
        contactSheetRenderer: any ContactSheetRendering = ContactSheetRenderer(),
        entitlementService: (any EntitlementServicing)? = nil,
        authService: (any AuthServicing)? = nil,
        cloudRecipeSync: (any CloudRecipeSyncing)? = nil,
        exploreFeedService: any ExploreFeedServicing = SupabaseExploreFeedService(),
        analyticsService: (any AnalyticsServicing)? = nil,
        settingsStore: AppSettingsStore = AppSettingsStore()
    ) {
        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let defaultSupabaseAuth = SupabaseAuthService()
        let resolvedAuthService = authService ?? defaultSupabaseAuth
        let resolvedCloudSync: (any CloudRecipeSyncing)? = cloudRecipeSync ?? (resolvedAuthService as? any CloudRecipeSyncing)
        let resolvedAnalytics = analyticsService ?? GrainyAnalyticsService(isEnabled: settingsStore.settings.analyticsEnabled)
        let resolvedEntitlements: any EntitlementServicing = if let entitlementService {
            entitlementService
        } else if isRunningTests {
            RevenueCatEntitlementService()
        } else {
            TestingEntitlementService(base: RevenueCatEntitlementService(), settingsStore: settingsStore)
        }

        let resolvedSimulationService = simulationService ?? CameraSimulationEngine()
        let resolvedPreviewRenderer: (any CameraPreviewRendering)? = if let previewRenderer {
            previewRenderer
        } else if let engine = resolvedSimulationService as? CameraSimulationEngine {
            GPUCameraPreviewAdapter(engine: engine)
        } else {
            nil
        }
        let liveFilter: any LiveFrameFiltering = if let engine = resolvedSimulationService as? CameraSimulationEngine {
            SimulationLiveFrameAdapter(engine: engine)
        } else {
            PassThroughLiveFrameFilter()
        }
        let resolvedCameraService = cameraService ?? CameraSessionController(
            frameStore: LiveFrameStore(filter: liveFilter)
        )
        let liveFrameStore = (resolvedCameraService as? CameraSessionController)?.frameStore

        self.catalogService = catalogService
        self.cameraService = resolvedCameraService
        self.simulationService = resolvedSimulationService
        self.previewRenderer = resolvedPreviewRenderer
        self.photoVault = photoVault
        self.photoStore = photoStore
        self.recipeStore = recipeStore
        self.rollStore = rollStore
        self.photoExporter = photoExporter
        self.contactSheetRenderer = contactSheetRenderer
        self.entitlementService = resolvedEntitlements
        self.authService = resolvedAuthService
        self.cloudRecipeSync = resolvedCloudSync
        self.exploreFeedService = exploreFeedService
        self.analyticsService = resolvedAnalytics
        self.settingsStore = settingsStore
        self.router = AppRouter(initialTab: .camera)

        self.cameraViewModel = CameraViewModel(
            catalogService: catalogService,
            cameraService: resolvedCameraService,
            liveFrameStore: liveFrameStore,
            simulationService: resolvedSimulationService,
            photoVault: photoVault,
            photoStore: photoStore,
            photoExporter: photoExporter,
            recipeStore: recipeStore,
            rollStore: rollStore,
            entitlementService: resolvedEntitlements,
            analyticsService: resolvedAnalytics,
            settingsStore: settingsStore
        )
        self.calibrationViewModel = CalibrationViewModel(
            catalogService: catalogService,
            previewRenderer: resolvedPreviewRenderer
        )
        self.filmRollViewModel = FilmRollViewModel(
            rollStore: rollStore,
            catalogService: catalogService,
            recipeStore: recipeStore,
            photoVault: photoVault,
            photoExporter: photoExporter,
            contactSheetRenderer: contactSheetRenderer,
            entitlementService: resolvedEntitlements,
            analyticsService: resolvedAnalytics
        )

        self.galleryViewModel = GalleryViewModel(
            photoVault: photoVault,
            photoStore: photoStore,
            rollStore: rollStore,
            photoExporter: photoExporter,
            catalogService: catalogService,
            entitlementService: resolvedEntitlements,
            analyticsService: resolvedAnalytics
        )
        self.exploreViewModel = ExploreViewModel(
            catalogService: catalogService,
            exploreFeedService: exploreFeedService,
            recipeStore: recipeStore,
            entitlementService: resolvedEntitlements
        )
        self.profileViewModel = ProfileViewModel(
            catalogService: catalogService,
            entitlementService: resolvedEntitlements,
            authService: resolvedAuthService,
            cloudRecipeSync: resolvedCloudSync,
            analyticsService: resolvedAnalytics,
            photoVault: photoVault,
            recipeStore: recipeStore,
            settingsStore: settingsStore
        )

        if let sessionController = resolvedCameraService as? CameraSessionController {
            let cameraVM = self.cameraViewModel
            sessionController.setSessionStateHandler { [weak cameraVM] newState in
                Task { @MainActor in
                    cameraVM?.receiveSessionState(newState)
                }
            }
        }
    }

    /// Handles `grainy://` deep links from Home Screen WidgetKit launchers and Shortcuts:
    /// - `grainy://camera?id=<cameraID>`
    /// - `grainy://normal`
    /// - `grainy://gallery`
    /// - `grainy://lab`
    public func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "grainy" else { return }
        let host = url.host?.lowercased() ?? ""
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let queryItems = components?.queryItems ?? []

        switch host {
        case "normal":
            cameraViewModel.selectNormalMode(ignoreRollLock: true)
            router.openCamera()
        case "camera":
            if let cameraID = queryItems.first(where: { $0.name == "id" || $0.name == "cameraId" })?.value,
               let profile = catalogService.profile(for: cameraID) {
                if cameraViewModel.isCameraLocked(profile) {
                    let packID: String? = if case .cameraPack(let id) = profile.accessTier { id } else { nil }
                    router.openCamera()
                    router.presentPaywall(.lockedCamera(cameraName: profile.displayName, packID: packID))
                } else {
                    activateCameraInViewfinder(profile)
                }
            } else {
                router.openCamera()
            }
        case "gallery":
            router.openGallery()
        case "lab":
            router.openCamera()
            cameraViewModel.isCameraLabPresented = true
        default:
            router.openCamera()
        }
    }

    /// Deep-link helper allowing Cameras, Film, or Profile to activate a camera profile and jump straight to the viewfinder.
    public func activateCameraInViewfinder(_ profile: CameraProfile) {
        cameraViewModel.selectCamera(profile)
        router.openCamera()
    }

    /// Deep-link helper allowing Film Library to load a Film Stock into a compatible analog camera (optionally as a tracked roll).
    public func activateFilmStockInViewfinder(_ stock: FilmStock, asRoll: Bool = false) {
        if cameraViewModel.isFilmStockLocked(stock) {
            router.presentPaywall(.lockedFilmStock(stockName: stock.name))
            return
        }
        cameraViewModel.selectFilmStock(stock)
        if asRoll {
            filmRollViewModel.selectedCamera = cameraViewModel.activeCamera
            filmRollViewModel.selectedFilmStock = stock
            filmRollViewModel.selectedCapacity = filmRollViewModel.canSelectCapacity(stock.defaultExposures)
                ? stock.defaultExposures
                : .twelve
            filmRollViewModel.newRollTitle = stock.name
            filmRollViewModel.isBlindModeEnabled = false
            if let roll = filmRollViewModel.createAndLoadRoll() {
                cameraViewModel.loadFilmRoll(roll)
            }
        }
        router.openCamera()
    }

    /// Deep-link helper allowing Film Library to activate a Fujifilm-inspired Film Simulation live in the viewfinder.
    public func activateSimulationInViewfinder(_ simulation: FilmSimulationType) {
        if cameraViewModel.isSimulationLocked(simulation) {
            router.presentPaywall(.lockedSimulation(simulationName: simulation.displayName))
            return
        }
        cameraViewModel.selectFilmSimulation(simulation)
        router.openCamera()
    }

    /// Deep-link helper allowing Recipe Studio, Film Library, or Profile to load a custom recipe live into the viewfinder.
    public func activateCustomRecipeInViewfinder(_ recipe: CameraRecipe) {
        cameraViewModel.selectCustomRecipe(recipe)
        router.openCamera()
    }

    /// Factory creating a CameraLabViewModel seeded with either the current camera/recipe or a Gallery photo.
    public func makeCameraLabViewModel(
        baseCamera: CameraProfile? = nil,
        initialRecipe: CameraRecipe? = nil,
        targetPhoto: CapturedPhoto? = nil
    ) -> CameraLabViewModel {
        let resolvedCamera: CameraProfile = if let baseCamera {
            baseCamera
        } else if let photo = targetPhoto, let cam = catalogService.profile(for: photo.cameraID) {
            cam
        } else {
            cameraViewModel.activeCamera
        }

        return CameraLabViewModel(
            baseCamera: resolvedCamera,
            initialRecipe: initialRecipe ?? cameraViewModel.activeRecipe,
            targetPhoto: targetPhoto,
            liveFrameStore: targetPhoto == nil ? cameraViewModel.liveFrameStore : nil,
            isLiveCameraAvailable: targetPhoto == nil && cameraViewModel.sessionState == .running,
            catalogService: catalogService,
            previewRenderer: previewRenderer,
            simulationService: simulationService,
            recipeStore: recipeStore,
            photoVault: photoVault,
            photoStore: photoStore,
            entitlementService: entitlementService,
            analyticsService: analyticsService
        )
    }

    /// Toggles Test Pro Mode (all 21 cameras, 19 film stocks, 11 simulations, unlimited recipes & native 48MP exports)
    /// and immediately refreshes every tab ViewModel.
    public func setTestProUnlocked(_ enabled: Bool) async {
        settingsStore.settings.testProUnlocked = enabled
        await refreshAllEntitlements()
    }

    /// Factory creating the editorial GRAINY Pro & Camera Pack paywall ViewModel.
    public func makePaywallViewModel(context: PaywallContext) -> PaywallViewModel {
        PaywallViewModel(
            context: context,
            entitlementService: entitlementService,
            analyticsService: analyticsService,
            onEntitlementsUpdated: { [weak self] in
                await self?.refreshAllEntitlements()
            }
        )
    }

    /// Refreshes verified subscription & camera pack entitlements across every tab ViewModel.
    public func refreshAllEntitlements() async {
        await cameraViewModel.refreshEntitlements()
        await filmRollViewModel.refresh()
        await exploreViewModel.loadFeed()
        await profileViewModel.loadAccountAndEntitlements()
    }
}
