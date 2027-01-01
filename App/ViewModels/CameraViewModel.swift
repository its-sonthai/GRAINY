import Foundation
import GrainyCamera
import GrainyCore
import GrainyStorage
import Observation

/// Manages live camera session lifecycle, permissions, lens/zoom/focus/exposure/flash/timer state,
/// active virtual camera profile switching, independent film stock loading, live Fujifilm-inspired
/// film simulations, realistic film-advance / flash-charging feedback, and full-resolution capture.
/// Contains zero direct AVFoundation/CoreImage/Metal imports; delegates hardware work to CameraCaptureServicing.
@Observable
@MainActor
public final class CameraViewModel {
    private let catalogService: any CameraCatalogServicing
    private let cameraService: any CameraCaptureServicing
    private let simulationService: any ImageSimulationServicing
    private let photoVault: any PhotoVaultServicing
    private let photoStore: (any PhotoRecordStoring)?
    private let photoExporter: (any PhotoLibraryExporting)?
    private let recipeStore: (any RecipeRecordStoring)?
    private let rollStore: (any FilmRollRecordStoring)?
    private let entitlementService: any EntitlementServicing
    private let analyticsService: any AnalyticsServicing
    private let settingsStore: AppSettingsStore

    public let liveFrameStore: LiveFrameStore?

    public private(set) var availableCameras: [CameraProfile]
    public private(set) var availableFilmStocks: [FilmStock]
    public private(set) var activeCamera: CameraProfile
    public private(set) var isNormalModeEnabled: Bool = false
    public private(set) var activeLensAttachment: OpticalLensAttachment = .standard
    public private(set) var activeInstantFrame: InstantFrameStyle = .none
    public private(set) var hardwareWBMode: HardwareWhiteBalanceMode = .auto
    public private(set) var hardwareWBCustomKelvin: Float = 5500
    public private(set) var activeFilmStock: FilmStock? = nil
    public private(set) var activeSimulation: FilmSimulationType = .proviaStandard
    public private(set) var activeRecipe: CameraRecipe? = nil
    public private(set) var savedRecipes: [CameraRecipe] = []
    public private(set) var activeFilmRoll: FilmRoll? = nil
    public var completedRollReadyToDevelop: FilmRoll? = nil
    public private(set) var subscriptionState: SubscriptionState = .free

    public private(set) var authorizationStatus: CameraAuthorizationStatus = .notDetermined
    public private(set) var sessionState: CameraSessionState = .idle
    public private(set) var capabilities: CameraCapabilities = .unavailable
    public private(set) var currentZoomFactor: Double = 1.0
    public private(set) var isCapturing: Bool = false
    public private(set) var shutterAnimationID: Int = 0
    public private(set) var isFilmAdvancing: Bool = false
    public private(set) var isFlashCharging: Bool = false
    public private(set) var countdownRemaining: Int? = nil
    public struct DevelopingInstantPrint: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let photo: CapturedPhoto
        public let imageData: Data
        public let frameStyle: InstantFrameStyle
        public let cameraName: String
    }

    public private(set) var lastCapturedPhoto: CapturedPhoto? = nil
    public private(set) var lastCapturedThumbnailData: Data? = nil
    public private(set) var lastLivePhotoMovieURL: URL? = nil
    public private(set) var lastRecordedVideoURL: URL? = nil
    public private(set) var isImportingPhoto: Bool = false

    // Flagship Creative & Pro Modes: Double Exposure, Live-Graded Retro Video, Polaroid Eject & Pro HUD
    public var captureMediaMode: CaptureMediaMode = .photo
    public private(set) var isRecordingVideo: Bool = false
    public private(set) var recordingDurationSeconds: Int = 0
    public var isDoubleExposureEnabled: Bool = false
    public var doubleExposureBlendMode: DoubleExposureBlendMode = .screen
    public private(set) var doubleExposureFirstFrame: CapturedPhotoPayload? = nil
    public private(set) var doubleExposureGhostData: Data? = nil
    public var developingInstantPrint: DevelopingInstantPrint? = nil
    public var isHorizonLevelEnabled: Bool = true
    public var isLiveHistogramEnabled: Bool = false

    public var selectedCategoryFilter: CameraCategory? = nil
    public var selectedCollectionGroupFilter: CameraCollectionGroup? = nil
    public var flashMode: FlashMode
    public var aspectRatio: AspectRatioPreset
    public var dateStampStyle: DateStampStyle
    public var timerDuration: TimerDuration = .off
    public var selectedLens: CameraLensChoice = .wide
    public var exposureBiasEV: Double
    public var isExposureDialVisible: Bool = false
    public var isQuickControlDrawerVisible: Bool = false
    public var isCameraSwitcherPresented: Bool = false
    public var isCameraShelfManagerPresented: Bool = false
    public var isWatermarkConfigPresented: Bool = false
    public var isFilmSelectorPresented: Bool = false
    public var isCameraSpecsPresented: Bool = false
    public var isCalibrationMatrixPresented: Bool = false
    public var isCameraLabPresented: Bool = false
    public var isFilmRollSheetPresented: Bool = false
    public var statusNotice: String? = nil

    private var countdownTask: Task<Void, Never>? = nil
    private var recordingTimerTask: Task<Void, Never>? = nil
    private var hardwareSyncTailTask: Task<Void, Never>? = nil

    /// Serializes asynchronous hardware & live viewfinder updates in strict FIFO order so rapid
    /// user changes (e.g., switching cameras followed immediately by WB/EV/Lens/Film Stock tweaks)
    /// can never arrive out of order on AVFoundation or LiveFrameStore and clobber newer selections.
    private func enqueueHardwareSync(_ operation: @escaping @MainActor () async -> Void) {
        let previous = hardwareSyncTailTask
        let next = Task { @MainActor in
            await previous?.value
            await operation()
        }
        hardwareSyncTailTask = next
    }

    /// Awaits all queued asynchronous hardware and live viewfinder synchronization work.
    public func flushHardwareSync() async {
        await hardwareSyncTailTask?.value
    }

    public init(
        catalogService: any CameraCatalogServicing,
        cameraService: any CameraCaptureServicing,
        liveFrameStore: LiveFrameStore? = nil,
        simulationService: any ImageSimulationServicing = PassThroughSimulationService(),
        photoVault: any PhotoVaultServicing = PhotoFileVault.makeDefault(),
        photoStore: (any PhotoRecordStoring)? = nil,
        photoExporter: (any PhotoLibraryExporting)? = nil,
        recipeStore: (any RecipeRecordStoring)? = nil,
        rollStore: (any FilmRollRecordStoring)? = nil,
        entitlementService: any EntitlementServicing,
        analyticsService: any AnalyticsServicing,
        settingsStore: AppSettingsStore = AppSettingsStore()
    ) {
        self.catalogService = catalogService
        self.cameraService = cameraService
        self.liveFrameStore = liveFrameStore
        self.simulationService = simulationService
        self.photoVault = photoVault
        self.photoStore = photoStore
        self.photoExporter = photoExporter
        self.recipeStore = recipeStore
        self.rollStore = rollStore
        self.entitlementService = entitlementService
        self.analyticsService = analyticsService
        self.settingsStore = settingsStore

        let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let profiles = catalogService.allProfiles()
        let savedCam = isRunningTests
            ? nil
            : settingsStore.settings.lastSelectedCameraID.flatMap { catalogService.profile(for: $0) }
        let initial = savedCam ?? catalogService.defaultProfile()
        self.availableCameras = profiles
        self.availableFilmStocks = catalogService.allFilmStocks()
        self.activeCamera = initial
        self.flashMode = initial.flash.defaultMode
        self.aspectRatio = initial.framing.defaultAspectRatio
        self.dateStampStyle = initial.framing.defaultDateStamp
        self.activeInstantFrame = initial.experience.shootingMode == .instant ? .classicWhite : .none
        self.exposureBiasEV = Double(initial.toneResponse.exposureEV)

        if !isRunningTests,
           let savedSimRaw = settingsStore.settings.lastSelectedSimulationRaw,
           let savedSim = FilmSimulationType(rawValue: savedSimRaw) {
            self.activeSimulation = savedSim
        } else if let defaultSim = initial.experience.defaultSimulation {
            self.activeSimulation = defaultSim
        }

        if !isRunningTests,
           initial.experience.supportsFilmRollSelection,
           let savedStockID = settingsStore.settings.lastSelectedFilmStockID,
           let savedStock = catalogService.filmStock(for: savedStockID) {
            self.activeFilmStock = savedStock
        }
    }

    public var filteredCameras: [CameraProfile] {
        var list = availableCameras
        if let group = selectedCollectionGroupFilter {
            list = list.filter { $0.experience.collectionGroup == group }
        }
        if let filter = selectedCategoryFilter {
            list = list.filter { $0.category == filter }
        }
        return list
    }

    public var dateStampFormat: DateStampFormat {
        settingsStore.settings.dateStampFormat
    }

    public var dateStampPosition: DateStampPosition {
        settingsStore.settings.dateStampPosition
    }

    public var activeCustomLUT: ImportedCubeLUT? {
        guard let activeID = settingsStore.settings.activeLUTID else { return nil }
        return settingsStore.settings.importedLUTs.first(where: { $0.id == activeID })
    }

    public var activeCustomLUTURL: URL? {
        activeCustomLUT.map { CubeLUTManager.fileURL(for: $0) }
    }

    public var activeCustomLUTStrength: Float {
        settingsStore.settings.activeLUTStrength
    }

    /// All cameras sorted according to user's custom Camera Shelf Manager order.
    public var allShelfOrderedCameras: [CameraProfile] {
        let savedOrder = settingsStore.settings.cameraShelfOrderIDs
        guard !savedOrder.isEmpty else { return availableCameras }
        let byID = Dictionary(uniqueKeysWithValues: availableCameras.map { ($0.id, $0) })
        var ordered: [CameraProfile] = savedOrder.compactMap { byID[$0] }
        let included = Set(ordered.map(\.id))
        for cam in availableCameras where !included.contains(cam.id) {
            ordered.append(cam)
        }
        return ordered
    }

    /// Favorite cameras pinned by user (excluding hidden cameras).
    public var favoriteShelfCameras: [CameraProfile] {
        let favs = Set(settingsStore.settings.favoriteCameraIDs)
        let hidden = Set(settingsStore.settings.hiddenCameraIDs)
        return allShelfOrderedCameras.filter { favs.contains($0.id) && !hidden.contains($0.id) }
    }

    /// Visible cameras in a collection group following user's custom shelf order & visibility toggles.
    public func shelfCameras(in group: CameraCollectionGroup) -> [CameraProfile] {
        let hidden = Set(settingsStore.settings.hiddenCameraIDs)
        let visible = allShelfOrderedCameras.filter { $0.experience.collectionGroup == group && !hidden.contains($0.id) }
        return visible
    }

    public func isCameraFavorite(_ cameraID: String) -> Bool {
        settingsStore.settings.favoriteCameraIDs.contains(cameraID)
    }

    public func isCameraHidden(_ cameraID: String) -> Bool {
        settingsStore.settings.hiddenCameraIDs.contains(cameraID)
    }

    public func toggleCameraFavorite(_ cameraID: String) {
        var favs = settingsStore.settings.favoriteCameraIDs
        if let idx = favs.firstIndex(of: cameraID) {
            favs.remove(at: idx)
        } else {
            favs.append(cameraID)
        }
        settingsStore.settings.favoriteCameraIDs = favs
    }

    public func toggleCameraHidden(_ cameraID: String) {
        var hidden = Set(settingsStore.settings.hiddenCameraIDs)
        if hidden.contains(cameraID) {
            hidden.remove(cameraID)
        } else {
            // Always keep at least 1 camera visible on the shelf
            let remainingVisible = availableCameras.count - (hidden.count + 1)
            guard remainingVisible >= 1 else {
                statusNotice = "Keep at least one camera visible on your shelf."
                return
            }
            hidden.insert(cameraID)
        }
        settingsStore.settings.hiddenCameraIDs = Array(hidden)
    }

    public func moveCameraShelf(fromOffsets source: IndexSet, toOffset destination: Int) {
        var ids = allShelfOrderedCameras.map(\.id)
        let moving = source.sorted().map { ids[$0] }
        for index in source.sorted(by: >) {
            ids.remove(at: index)
        }
        let adjustedDest = destination - source.filter { $0 < destination }.count
        let clampedDest = min(max(adjustedDest, 0), ids.count)
        ids.insert(contentsOf: moving, at: clampedDest)
        settingsStore.settings.cameraShelfOrderIDs = ids
    }

    public func resetCameraShelfOrder() {
        settingsStore.settings.cameraShelfOrderIDs = []
        settingsStore.settings.favoriteCameraIDs = []
        settingsStore.settings.hiddenCameraIDs = []
    }

    public var isDigitalSimulationMode: Bool {
        !isNormalModeEnabled && activeCamera.experience.supportsFilmSimulations
    }

    public var isAnalogFilmMode: Bool {
        !isNormalModeEnabled && (activeCamera.experience.shootingMode == .analogFilm || activeCamera.experience.supportsFilmRollSelection)
    }

    public var compatibleFilmStocks: [FilmStock] {
        guard activeCamera.experience.supportsFilmRollSelection else { return [] }
        let allowed = Set(activeCamera.experience.supportedFilmStockCategories)
        return availableFilmStocks.filter { allowed.contains($0.category) }
    }

    public var activeDigitalFujifilmSettings: FujifilmRecipeSettings {
        if let existing = activeRecipe?.fujifilmSettings {
            return existing
        }
        return FujifilmRecipeSettings(
            filmSimulation: activeSimulation,
            dynamicRange: .dr200,
            grainStrength: .weak,
            grainSize: .small
        )
    }

    public var activeISODisplayLabel: String {
        if let customISO = activeRecipe?.fujifilmSettings?.targetISO {
            return "ISO \(customISO)"
        }
        if let stock = activeFilmStock {
            return stock.isoLabel
        }
        return activeCamera.experience.isoLabel
    }

    public var activeStockOrSimulationLabel: String {
        if isNormalModeEnabled {
            return "NORMAL · NEUTRAL"
        }
        if let recipe = activeRecipe {
            if let fuji = recipe.fujifilmSettings {
                return "\(fuji.filmSimulation.shortCode) · \(recipe.name.uppercased())"
            }
            return recipe.name.uppercased()
        }
        if isDigitalSimulationMode {
            return activeSimulation.displayName.uppercased()
        }
        if let stock = activeFilmStock {
            return stock.name.uppercased()
        }
        return activeCamera.experience.filmStockCode
    }

    public var formattedZoomLabel: String {
        if selectedLens == .front { return "FRONT" }
        if abs(currentZoomFactor - 0.5) < 0.08 { return "0.5x" }
        if abs(currentZoomFactor - currentZoomFactor.rounded()) < 0.08 {
            return "\(Int(currentZoomFactor.rounded()))x"
        }
        return String(format: "%.1fx", currentZoomFactor)
    }

    public var canCaptureNow: Bool {
        sessionState == .running && !isCapturing && !isFlashCharging
    }

    /// True while a Darkroom Lock / Blind Roll is loaded and not yet developed — conceals filmstrip previews.
    public var isFilmstripSealedByBlindRoll: Bool {
        guard let roll = activeFilmRoll else { return false }
        return !roll.canPreviewPhotos
    }

    // MARK: - Lifecycle & Permissions

    public func onCameraAppear() async {
        subscriptionState = await entitlementService.currentState()
        refreshSavedRecipes()
        syncActiveFilmRoll()
        await loadLatestFilmstripThumbnail()

        authorizationStatus = await cameraService.authorizationStatus()
        await cameraService.setFrontCameraMirrored(settingsStore.settings.mirrorFrontCamera)
        await cameraService.updateActiveProfile(activeCamera)
        await cameraService.updateActiveFilmStock(activeFilmStock)
        await cameraService.updateActiveRecipe(activeRecipe)
        await cameraService.updateActiveLensAttachment(activeLensAttachment)
        await cameraService.updateCustomLUT(fileURL: activeCustomLUTURL, strength: activeCustomLUTStrength)
        await cameraService.updateNormalMode(isNormalModeEnabled)

        if authorizationStatus == .authorized {
            await startCameraSession()
        }
    }

    public func syncActiveFilmRoll() {
        activeFilmRoll = try? rollStore?.activeRoll()
        if let roll = activeFilmRoll {
            applyFilmRollCameraLock(roll)
        }
    }

    public func loadFilmRoll(_ roll: FilmRoll) {
        activeFilmRoll = roll
        applyFilmRollCameraLock(roll)
        if !roll.canPreviewPhotos {
            lastCapturedThumbnailData = nil
        }
        let stockSuffix = roll.filmStockName.map { " · \($0)" } ?? ""
        statusNotice = "Loaded \"\(roll.title)\"\(stockSuffix) (\(roll.capacity.displayLabel)\(roll.isBlindMode ? " · Blind Roll" : ""))."
    }

    public func unloadActiveRollFromViewfinder() {
        activeFilmRoll = nil
        statusNotice = "Switched back to freestyle shooting."
    }

    private func applyFilmRollCameraLock(_ roll: FilmRoll) {
        if let recipeID = roll.recipeID,
           let recipe = try? recipeStore?.recipe(id: recipeID) {
            selectCustomRecipe(recipe, ignoreRollLock: true)
        } else if let profile = catalogService.profile(for: roll.cameraID) {
            selectCamera(profile, ignoreRollLock: true)
        }
        if let stockID = roll.filmStockID,
           let stock = catalogService.filmStock(for: stockID) {
            activeFilmStock = stock
            let service = cameraService
            enqueueHardwareSync {
                await service.updateActiveFilmStock(stock)
            }
        }
    }

    public func refreshSavedRecipes() {
        savedRecipes = (try? recipeStore?.allRecipes()) ?? []
    }

    public func onCameraDisappear() async {
        cancelCountdown()
        if isRecordingVideo {
            await toggleVideoRecording()
        }
        await flushHardwareSync()
        await cameraService.stopSession()
        sessionState = .idle
    }

    public func handleSceneActiveChange(_ isActive: Bool) async {
        if isActive {
            if authorizationStatus == .authorized, sessionState != .running {
                await startCameraSession()
            }
        } else {
            cancelCountdown()
            if sessionState == .running {
                await cameraService.stopSession()
                sessionState = .idle
            }
        }
    }

    public func requestCameraPermission() async {
        let granted = await cameraService.requestAuthorization()
        authorizationStatus = await cameraService.authorizationStatus()
        if granted {
            await startCameraSession()
        }
    }

    public func receiveSessionState(_ newState: CameraSessionState) {
        sessionState = newState
    }

    private var hardwareExposureBiasDelta: Float {
        if isNormalModeEnabled {
            return Float(exposureBiasEV)
        }
        let baselineEV = Double(activeRecipe?.exposure ?? activeFilmStock?.toneResponse.exposureEV ?? activeCamera.toneResponse.exposureEV)
        return Float(exposureBiasEV - baselineEV)
    }

    private func startCameraSession() async {
        sessionState = .configuring
        do {
            await flushHardwareSync()
            let caps = try await cameraService.startSession()
            capabilities = caps
            currentZoomFactor = selectedLens.zoomFactor
            sessionState = .running
            statusNotice = nil
            await cameraService.setFrontCameraMirrored(settingsStore.settings.mirrorFrontCamera)
            await cameraService.updateActiveProfile(activeCamera)
            await cameraService.updateActiveFilmStock(activeFilmStock)
            await cameraService.updateActiveRecipe(activeRecipe)
            await cameraService.updateActiveLensAttachment(activeLensAttachment)
            await cameraService.updateCustomLUT(fileURL: activeCustomLUTURL, strength: activeCustomLUTStrength)
            await cameraService.updateNormalMode(isNormalModeEnabled)
            try? await cameraService.setExposureBias(hardwareExposureBiasDelta)
            try? await cameraService.setHardwareWhiteBalance(hardwareWBMode, customKelvin: hardwareWBCustomKelvin)
        } catch let error as GrainyError {
            switch error {
            case .cameraHardwareUnavailable:
                sessionState = .hardwareUnavailable
            case .cameraPermissionDenied:
                authorizationStatus = .denied
                sessionState = .idle
            default:
                sessionState = .failed
                statusNotice = error.localizedDescription
            }
        } catch {
            sessionState = .failed
            statusNotice = error.localizedDescription
        }
    }

    // MARK: - Virtual Camera, Film Stock & Film Simulation Selection

    public func refreshEntitlements() async {
        subscriptionState = await entitlementService.currentState()
    }

    public func isCameraLocked(_ profile: CameraProfile) -> Bool {
        !subscriptionState.canAccess(profile.accessTier)
    }

    public func isFilmStockLocked(_ stock: FilmStock) -> Bool {
        !subscriptionState.canAccessFilmStock(stock)
    }

    public func isSimulationLocked(_ simulation: FilmSimulationType) -> Bool {
        !subscriptionState.canAccessSimulation(simulation)
    }

    /// Switches into true neutral Normal Mode: disables all creative film effects, resets exposure bias
    /// cleanly to 0.0 EV, and routes live preview & still capture strictly through Stage A technical color management.
    public func selectNormalMode(ignoreRollLock: Bool = false) {
        if !ignoreRollLock, let roll = activeFilmRoll {
            statusNotice = "Roll \"\(roll.title)\" is loaded. Finish or unload the roll to shoot in Normal mode."
            return
        }

        saveCurrentCameraSnapshotIfNeeded()

        isNormalModeEnabled = true
        activeRecipe = nil
        activeFilmStock = nil
        activeLensAttachment = .standard
        activeInstantFrame = .none
        hardwareWBMode = .auto
        dateStampStyle = .none
        exposureBiasEV = 0.0
        isQuickControlDrawerVisible = false
        statusNotice = nil

        let service = cameraService
        let analytics = analyticsService
        let isRunning = (sessionState == .running)

        enqueueHardwareSync {
            await service.updateNormalMode(true)
            await service.updateActiveFilmStock(nil)
            await service.updateActiveRecipe(nil)
            await service.updateActiveLensAttachment(.standard)
            await service.updateCustomLUT(fileURL: nil, strength: 0.0)
            if isRunning {
                try? await service.setExposureBias(0.0)
                try? await service.setHardwareWhiteBalance(.auto, customKelvin: 5500)
            }
            await analytics.track(event: "normal_mode_selected", parameters: [:])
        }
    }

    /// Toggles between neutral Normal Mode and the currently selected film camera without exposure drift.
    public func toggleNormalMode() {
        if isNormalModeEnabled {
            selectCamera(activeCamera, ignoreRollLock: true)
        } else {
            selectNormalMode()
        }
    }

    private func saveCurrentCameraSnapshotIfNeeded() {
        guard !isNormalModeEnabled else { return }
        settingsStore.settings.cameraSnapshots[activeCamera.id] = CameraSavedSnapshot(
            exposureBiasEV: exposureBiasEV,
            lensAttachment: activeLensAttachment,
            instantFrame: activeInstantFrame,
            aspectRatio: aspectRatio,
            hardwareWBMode: hardwareWBMode,
            hardwareWBCustomKelvin: hardwareWBCustomKelvin
        )
    }

    public func selectCamera(_ profile: CameraProfile, ignoreRollLock: Bool = false) {
        if !ignoreRollLock, let roll = activeFilmRoll, roll.cameraID != profile.id {
            statusNotice = "Roll \"\(roll.title)\" is locked to \(roll.cameraDisplayName). Finish or unload the roll to switch cameras."
            return
        }
        guard subscriptionState.canAccess(profile.accessTier) else {
            statusNotice = "\(profile.displayName) requires GRAINY Pro or its Camera Pack."
            return
        }

        saveCurrentCameraSnapshotIfNeeded()

        isNormalModeEnabled = false
        activeCamera = profile
        activeRecipe = nil
        if !profile.experience.supportsFilmRollSelection {
            activeFilmStock = nil
            settingsStore.settings.lastSelectedFilmStockID = nil
        }
        if let defaultSim = profile.experience.defaultSimulation {
            activeSimulation = defaultSim
            settingsStore.settings.lastSelectedSimulationRaw = defaultSim.rawValue
        }
        flashMode = profile.flash.defaultMode
        aspectRatio = profile.framing.defaultAspectRatio
        dateStampStyle = profile.framing.defaultDateStamp

        // Apply per-camera Retain Settings if user enabled them; otherwise apply clean profile defaults.
        let snapshot = settingsStore.settings.cameraSnapshots[profile.id]
        exposureBiasEV = (settingsStore.settings.retainExposure ? snapshot?.exposureBiasEV : nil)
            ?? Double(profile.toneResponse.exposureEV)
        activeLensAttachment = (settingsStore.settings.retainLensAttachment ? snapshot?.lensAttachment : nil)
            ?? .standard
        let defaultFrame: InstantFrameStyle = profile.experience.shootingMode == .instant ? .classicWhite : .none
        activeInstantFrame = (settingsStore.settings.retainInstantFrame ? snapshot?.instantFrame : nil)
            ?? defaultFrame
        if settingsStore.settings.retainWhiteBalance, let snap = snapshot {
            hardwareWBMode = snap.hardwareWBMode
            hardwareWBCustomKelvin = snap.hardwareWBCustomKelvin
        } else {
            hardwareWBMode = .auto
            hardwareWBCustomKelvin = 5500
        }

        settingsStore.settings.lastSelectedCameraID = profile.id
        statusNotice = nil

        let service = cameraService
        let analytics = analyticsService
        let cameraID = profile.id
        let stock = activeFilmStock
        let lens = activeLensAttachment
        let lutURL = activeCustomLUTURL
        let lutStrength = activeCustomLUTStrength
        let ev = hardwareExposureBiasDelta
        let wbMode = hardwareWBMode
        let wbKelvin = hardwareWBCustomKelvin
        let isRunning = (sessionState == .running)

        enqueueHardwareSync {
            await service.updateNormalMode(false)
            await service.updateActiveProfile(profile)
            await service.updateActiveFilmStock(stock)
            await service.updateActiveRecipe(nil)
            await service.updateActiveLensAttachment(lens)
            await service.updateCustomLUT(fileURL: lutURL, strength: lutStrength)
            if isRunning {
                try? await service.setExposureBias(ev)
                try? await service.setHardwareWhiteBalance(wbMode, customKelvin: wbKelvin)
            }
            await analytics.track(event: "camera_selected", parameters: ["camera_id": cameraID])
        }
    }

    /// Loads an independent Film Stock into the active analog camera (or switches to Classic SLR if the current body
    /// does not accept film rolls) and updates the live Metal viewfinder immediately.
    public func selectFilmStock(_ stock: FilmStock?, ignoreRollLock: Bool = false) {
        if !ignoreRollLock, let roll = activeFilmRoll, roll.filmStockID != stock?.id {
            statusNotice = "Roll \"\(roll.title)\" is loaded with \(roll.filmStockName ?? roll.cameraDisplayName). Finish or unload the roll to swap film stocks."
            return
        }
        if let stock {
            guard subscriptionState.canAccessFilmStock(stock) else {
                statusNotice = "\(stock.name) is included with GRAINY Pro."
                return
            }
            if !activeCamera.experience.supportsFilmRollSelection {
                if let fallbackAnalog = availableCameras.first(where: { $0.experience.supportsFilmRollSelection && !isCameraLocked($0) }) {
                    selectCamera(fallbackAnalog, ignoreRollLock: true)
                }
            }
        }

        isNormalModeEnabled = false
        activeFilmStock = stock
        activeRecipe = nil
        exposureBiasEV = Double(stock?.toneResponse.exposureEV ?? activeCamera.toneResponse.exposureEV)
        settingsStore.settings.lastSelectedFilmStockID = stock?.id
        statusNotice = stock.map { "Loaded \($0.name) (\($0.isoLabel)) into \(activeCamera.displayName)." }

        let service = cameraService
        let analytics = analyticsService
        let stockID = stock?.id ?? "native"
        let ev = hardwareExposureBiasDelta
        let isRunning = (sessionState == .running)
        enqueueHardwareSync {
            await service.updateNormalMode(false)
            await service.updateActiveFilmStock(stock)
            await service.updateActiveRecipe(nil)
            if isRunning {
                try? await service.setExposureBias(ev)
            }
            await analytics.track(event: "film_stock_loaded", parameters: ["stock_id": stockID])
        }
    }

    /// Switches Fujifilm-inspired Film Simulation live in the viewfinder (activating X100 Vintage if current camera isn't digital).
    public func selectFilmSimulation(_ simulation: FilmSimulationType) {
        guard subscriptionState.canAccessSimulation(simulation) else {
            statusNotice = "\(simulation.displayName) requires GRAINY Pro."
            return
        }

        if !activeCamera.experience.supportsFilmSimulations {
            if let digitalCam = availableCameras.first(where: { $0.experience.supportsFilmSimulations && !isCameraLocked($0) }) {
                selectCamera(digitalCam, ignoreRollLock: true)
            }
        }

        isNormalModeEnabled = false
        activeSimulation = simulation
        settingsStore.settings.lastSelectedSimulationRaw = simulation.rawValue

        var recipe = activeRecipe ?? CameraRecipe.baseline(from: activeCamera, name: simulation.displayName)
        var settings = recipe.fujifilmSettings ?? FujifilmRecipeSettings(filmSimulation: simulation)
        settings.filmSimulation = simulation
        recipe.fujifilmSettings = settings
        recipe.name = simulation.displayName
        activeRecipe = recipe
        activeFilmStock = nil
        exposureBiasEV = Double(recipe.exposure)
        statusNotice = nil

        let service = cameraService
        let analytics = analyticsService
        let simID = simulation.rawValue
        let ev = hardwareExposureBiasDelta
        let isRunning = (sessionState == .running)
        let updatedRecipe = recipe
        enqueueHardwareSync {
            await service.updateNormalMode(false)
            await service.updateActiveFilmStock(nil)
            await service.updateActiveRecipe(updatedRecipe)
            if isRunning {
                try? await service.setExposureBias(ev)
            }
            await analytics.track(event: "simulation_selected", parameters: ["simulation": simID])
        }
    }

    /// Live-updates any Fujifilm quick-control drawer parameter (DR, WB, Tone, Color Chrome, Grain) directly in the viewfinder.
    public func updateQuickFujifilmSetting(_ mutate: (inout FujifilmRecipeSettings) -> Void) {
        var recipe = activeRecipe ?? CameraRecipe.baseline(from: activeCamera, name: activeSimulation.displayName)
        var fuji = recipe.fujifilmSettings ?? FujifilmRecipeSettings(filmSimulation: activeSimulation)
        mutate(&fuji)
        recipe.fujifilmSettings = fuji
        recipe.updatedAt = Date()
        isNormalModeEnabled = false
        activeSimulation = fuji.filmSimulation
        activeRecipe = recipe

        let service = cameraService
        let updatedRecipe = recipe
        enqueueHardwareSync {
            await service.updateNormalMode(false)
            await service.updateActiveRecipe(updatedRecipe)
        }
    }

    /// Loads a Camera Lab custom recipe together with its base camera profile live into the Metal viewfinder.
    public func selectCustomRecipe(_ recipe: CameraRecipe, ignoreRollLock: Bool = false) {
        if !ignoreRollLock, let roll = activeFilmRoll, roll.cameraID != recipe.baseCameraID {
            statusNotice = "Roll \"\(roll.title)\" is locked to \(roll.cameraDisplayName). Finish or unload the roll first."
            return
        }
        guard let baseProfile = catalogService.profile(for: recipe.baseCameraID) else {
            statusNotice = "Base camera for recipe \"\(recipe.name)\" is unavailable."
            return
        }
        guard subscriptionState.canAccess(baseProfile.accessTier) else {
            statusNotice = "\(baseProfile.displayName) requires GRAINY Pro or its Camera Pack."
            return
        }

        isNormalModeEnabled = false
        activeCamera = baseProfile
        activeRecipe = recipe
        activeFilmStock = nil
        if let sim = recipe.fujifilmSettings?.filmSimulation {
            activeSimulation = sim
        }
        flashMode = baseProfile.flash.defaultMode
        aspectRatio = baseProfile.framing.defaultAspectRatio
        dateStampStyle = baseProfile.framing.defaultDateStamp
        exposureBiasEV = Double(recipe.exposure)
        settingsStore.settings.lastSelectedCameraID = baseProfile.id
        statusNotice = nil

        let service = cameraService
        let analytics = analyticsService
        let cameraID = baseProfile.id
        let ev = hardwareExposureBiasDelta
        let isRunning = (sessionState == .running)

        enqueueHardwareSync {
            await service.updateNormalMode(false)
            await service.updateActiveProfile(baseProfile)
            await service.updateActiveFilmStock(nil)
            await service.updateActiveRecipe(recipe)
            if isRunning {
                try? await service.setExposureBias(ev)
            }
            await analytics.track(event: "recipe_loaded_in_camera", parameters: ["camera_id": cameraID])
        }
    }

    /// Loads an independent Film Stock together with live color adjustments (from Film Selector tuning).
    public func selectFilmStockWithTunedRecipe(_ stock: FilmStock, recipe: CameraRecipe) {
        guard subscriptionState.canAccessFilmStock(stock) else {
            statusNotice = "\(stock.name) is included with GRAINY Pro."
            return
        }
        isNormalModeEnabled = false
        activeFilmStock = stock
        activeRecipe = recipe
        exposureBiasEV = Double(recipe.exposure)
        settingsStore.settings.lastSelectedFilmStockID = stock.id
        statusNotice = "Loaded \(stock.name) with custom color tuning."

        let service = cameraService
        let ev = hardwareExposureBiasDelta
        let isRunning = (sessionState == .running)
        enqueueHardwareSync {
            await service.updateNormalMode(false)
            await service.updateActiveFilmStock(stock)
            await service.updateActiveRecipe(recipe)
            if isRunning {
                try? await service.setExposureBias(ev)
            }
        }
    }

    public func clearActiveRecipe() {
        activeRecipe = nil
        exposureBiasEV = Double(activeCamera.toneResponse.exposureEV)
        let service = cameraService
        let ev = hardwareExposureBiasDelta
        let isRunning = (sessionState == .running)
        enqueueHardwareSync {
            await service.updateActiveRecipe(nil)
            if isRunning {
                try? await service.setExposureBias(ev)
            }
        }
    }

    public func cycleFlashMode() {
        flashMode = flashMode.next
    }

    public func cycleAspectRatio() {
        let allowed = activeCamera.framing.allowedAspectRatios
        guard !allowed.isEmpty else { return }
        if let index = allowed.firstIndex(of: aspectRatio) {
            let nextIndex = (index + 1) % allowed.count
            aspectRatio = allowed[nextIndex]
        } else {
            aspectRatio = activeCamera.framing.defaultAspectRatio
        }
        saveCurrentCameraSnapshotIfNeeded()
    }

    public func cycleTimer() {
        timerDuration = timerDuration.next
    }

    public func cycleDateStampStyle() {
        dateStampStyle = dateStampStyle.next
    }

    public func selectDateStampStyle(_ style: DateStampStyle) {
        dateStampStyle = style
    }

    public func selectDateStampFormat(_ format: DateStampFormat) {
        settingsStore.settings.dateStampFormat = format
    }

    public func cycleDateStampFormat() {
        settingsStore.settings.dateStampFormat = settingsStore.settings.dateStampFormat.next
    }

    public func selectDateStampPosition(_ position: DateStampPosition) {
        settingsStore.settings.dateStampPosition = position
    }

    public func cycleDateStampPosition() {
        settingsStore.settings.dateStampPosition = settingsStore.settings.dateStampPosition.next
    }

    /// Selects a GPU optical lens attachment (Fisheye circular, Wide Fisheye, ND Filter, Vintage Glass, Prism) live.
    public func selectLensAttachment(_ lens: OpticalLensAttachment) {
        let exitedNormalMode = isNormalModeEnabled && lens != .standard
        if exitedNormalMode {
            isNormalModeEnabled = false
        }
        activeLensAttachment = lens
        saveCurrentCameraSnapshotIfNeeded()
        let service = cameraService
        enqueueHardwareSync {
            if exitedNormalMode {
                await service.updateNormalMode(false)
            }
            await service.updateActiveLensAttachment(lens)
        }
    }

    /// Selects or cycles a physical Polaroid / Instant print frame.
    public func selectInstantFrame(_ style: InstantFrameStyle) {
        activeInstantFrame = style
        saveCurrentCameraSnapshotIfNeeded()
    }

    public func cycleInstantFrame() {
        selectInstantFrame(activeInstantFrame.next)
    }

    /// Locks or unlocks physical iPhone camera ISP white balance.
    public func selectHardwareWhiteBalance(_ mode: HardwareWhiteBalanceMode, customKelvin: Float? = nil) {
        hardwareWBMode = mode
        if let customKelvin {
            hardwareWBCustomKelvin = min(max(customKelvin, 2500), 8000)
        }
        saveCurrentCameraSnapshotIfNeeded()
        guard sessionState == .running else { return }
        let service = cameraService
        let k = hardwareWBCustomKelvin
        enqueueHardwareSync {
            try? await service.setHardwareWhiteBalance(mode, customKelvin: k)
        }
    }

    public func cycleHardwareWhiteBalance() {
        selectHardwareWhiteBalance(hardwareWBMode.next)
    }

    /// Updates front-camera selfie mirror setting immediately on AVFoundation connections.
    public func setFrontCameraMirrored(_ mirrored: Bool) {
        settingsStore.settings.mirrorFrontCamera = mirrored
        let service = cameraService
        enqueueHardwareSync {
            await service.setFrontCameraMirrored(mirrored)
        }
    }

    /// Toggles Double Exposure (`2× EXP`) mode with live ghost-frame alignment on the viewfinder.
    public func toggleDoubleExposure() {
        isDoubleExposureEnabled.toggle()
        if isDoubleExposureEnabled {
            captureMediaMode = .photo
            statusNotice = "Double Exposure ON · Shoot 2 frames to blend them in Linear Display P3."
        } else {
            doubleExposureFirstFrame = nil
            doubleExposureGhostData = nil
            statusNotice = nil
        }
    }

    public func cycleDoubleExposureBlendMode() {
        doubleExposureBlendMode = doubleExposureBlendMode.next
    }

    public func cancelDoubleExposureFirstFrame() {
        doubleExposureFirstFrame = nil
        doubleExposureGhostData = nil
        statusNotice = "Cleared Frame 1/2."
    }

    public func selectCaptureMediaMode(_ mode: CaptureMediaMode) {
        guard captureMediaMode != mode else { return }
        if isRecordingVideo {
            Task { await toggleVideoRecording() }
        }
        captureMediaMode = mode
        if mode == .video {
            isDoubleExposureEnabled = false
            doubleExposureFirstFrame = nil
            doubleExposureGhostData = nil
        }
    }

    public func toggleHorizonLevel() {
        isHorizonLevelEnabled.toggle()
    }

    public func toggleLiveHistogram() {
        isLiveHistogramEnabled.toggle()
    }

    public func dismissDevelopingInstantPrint() {
        developingInstantPrint = nil
    }

    /// Starts or stops live Metal-graded Retro Cinema Video recording (`.mov` exported directly to Apple Photos).
    public func toggleVideoRecording() async {
        guard sessionState == .running else {
            statusNotice = "Camera sensor is not ready yet."
            return
        }
        if isRecordingVideo {
            recordingTimerTask?.cancel()
            recordingTimerTask = nil
            isRecordingVideo = false
            let elapsed = recordingDurationSeconds
            do {
                let videoURL = try await cameraService.stopVideoRecording()
                lastRecordedVideoURL = videoURL
                if let exporter = photoExporter {
                    try await exporter.exportVideoToLibrary(videoURL: videoURL)
                    let mm = elapsed / 60
                    let ss = elapsed % 60
                    statusNotice = String(format: "Saved %02d:%02d film video to Apple Photos.", mm, ss)
                } else {
                    statusNotice = "Retro film video saved."
                }
            } catch {
                statusNotice = error.localizedDescription
            }
            recordingDurationSeconds = 0
        } else {
            do {
                await flushHardwareSync()
                try await cameraService.startVideoRecording()
                isRecordingVideo = true
                recordingDurationSeconds = 0
                statusNotice = nil
                recordingTimerTask?.cancel()
                recordingTimerTask = Task { @MainActor [weak self] in
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(1))
                        guard !Task.isCancelled, let self, self.isRecordingVideo else { break }
                        self.recordingDurationSeconds += 1
                    }
                }
            } catch {
                isRecordingVideo = false
                statusNotice = error.localizedDescription
            }
        }
    }

    /// Toggles Live Photo capture mode.
    public func toggleLivePhoto() {
        settingsStore.settings.livePhotoEnabled.toggle()
        statusNotice = settingsStore.settings.livePhotoEnabled
            ? "Live Photo enabled (paired motion video graded in Metal)."
            : "Live Photo disabled."
    }

    /// Imports an Adobe `.cube` 3D LUT file, validates it, stores it locally, and activates it live in Metal.
    public func importCubeLUT(from url: URL) {
        do {
            let imported = try CubeLUTManager.importCubeFile(from: url)
            settingsStore.settings.importedLUTs.insert(imported, at: 0)
            selectActiveLUT(imported)
            statusNotice = "Imported 3D LUT \"\(imported.name)\" (\(imported.gridSize)³)."
        } catch {
            statusNotice = error.localizedDescription
        }
    }

    public func selectActiveLUT(_ lut: ImportedCubeLUT?) {
        settingsStore.settings.activeLUTID = lut?.id
        let url = lut.map { CubeLUTManager.fileURL(for: $0) }
        let strength = settingsStore.settings.activeLUTStrength
        let service = cameraService
        enqueueHardwareSync {
            await service.updateCustomLUT(fileURL: url, strength: url == nil ? 0.0 : strength)
        }
    }

    public func setActiveLUTStrength(_ strength: Float) {
        let clamped = min(max(strength, 0.0), 1.0)
        settingsStore.settings.activeLUTStrength = clamped
        guard let url = activeCustomLUTURL else { return }
        let service = cameraService
        enqueueHardwareSync {
            await service.updateCustomLUT(fileURL: url, strength: clamped)
        }
    }

    public func deleteImportedLUT(_ lut: ImportedCubeLUT) {
        CubeLUTManager.deleteLUT(lut)
        settingsStore.settings.importedLUTs.removeAll { $0.id == lut.id }
        if settingsStore.settings.activeLUTID == lut.id {
            selectActiveLUT(nil)
        }
    }

    /// Imports an existing photograph from Apple Photos directly on the Camera screen,
    /// renders it through the active camera / lens / frame / date stamp / LUT / Normal pipeline, and saves it to the Vault.
    public func importPhotoFromLibrary(data: Data) async {
        guard !data.isEmpty, !isImportingPhoto else { return }
        isImportingPhoto = true
        defer { isImportingPhoto = false }

        let extracted = EXIFMetadataExtractor.extract(from: data, fallbackFlashFired: false)
        let originalPayload = CapturedPhotoPayload(
            data: data,
            fileExtension: "jpg",
            pixelWidth: extracted.pixelWidth,
            pixelHeight: extracted.pixelHeight,
            exif: extracted.exif,
            capturedAt: Date()
        )

        let renderOptions = CaptureRenderOptions(
            lensAttachment: activeLensAttachment,
            instantFrame: activeInstantFrame,
            dateStampFormat: dateStampFormat,
            dateStampPosition: dateStampPosition,
            customLUTURL: activeCustomLUTURL,
            customLUTStrength: activeCustomLUTStrength
        )

        do {
            let processedPayload = try await simulationService.renderStyledFinalPhoto(
                from: originalPayload,
                profile: activeCamera,
                filmStock: activeFilmStock,
                recipe: activeRecipe,
                aspectRatio: aspectRatio,
                dateStampOverride: dateStampStyle,
                options: renderOptions,
                isNormalMode: isNormalModeEnabled
            )

            let resolvedSimulationName: String? = if isNormalModeEnabled {
                "Normal (Neutral)"
            } else if let fuji = activeRecipe?.fujifilmSettings {
                fuji.filmSimulation.displayName
            } else if isDigitalSimulationMode {
                activeSimulation.displayName
            } else {
                nil
            }

            let savedPhoto = try await photoVault.persistCapture(
                originalPayload: originalPayload,
                processedPayload: processedPayload,
                camera: activeCamera,
                recipe: isNormalModeEnabled ? nil : activeRecipe,
                aspectRatio: aspectRatio,
                saveOriginal: settingsStore.settings.saveOriginalPhotos,
                filmRollID: nil,
                frameNumber: nil,
                filmStock: isNormalModeEnabled ? nil : activeFilmStock,
                simulationName: resolvedSimulationName
            )

            try photoStore?.insert(savedPhoto)
            lastCapturedPhoto = savedPhoto
            lastCapturedThumbnailData = await photoVault.loadData(for: savedPhoto.thumbnailRelativePath)
            let label = isNormalModeEnabled ? "Normal (Neutral)" : activeCamera.displayName
            statusNotice = "Developed imported photo with \(label)."
        } catch {
            statusNotice = error.localizedDescription
        }
    }

    public func applyExposureBias(_ ev: Double) {
        exposureBiasEV = ev
        saveCurrentCameraSnapshotIfNeeded()
        guard sessionState == .running else { return }
        let service = cameraService
        let hardwareEV = hardwareExposureBiasDelta
        enqueueHardwareSync {
            try? await service.setExposureBias(hardwareEV)
        }
    }

    public func cycleRearLens() {
        let rearChoices = capabilities.availableRearLenses.isEmpty
            ? [CameraLensChoice.ultraWide, .wide, .telephoto]
            : capabilities.availableRearLenses

        let nextLens: CameraLensChoice
        if let index = rearChoices.firstIndex(of: selectedLens) {
            nextLens = rearChoices[(index + 1) % rearChoices.count]
        } else {
            nextLens = .wide
        }
        selectLens(nextLens)
    }

    public func toggleFrontRearCamera() {
        let target: CameraLensChoice = (selectedLens == .front) ? .wide : .front
        selectLens(target)
    }

    public func selectLens(_ lens: CameraLensChoice) {
        selectedLens = lens
        currentZoomFactor = lens.zoomFactor
        guard sessionState == .running else { return }

        let service = cameraService
        enqueueHardwareSync { [weak self] in
            guard let self else { return }
            do {
                let updatedCaps = try await service.selectLens(lens)
                self.capabilities = updatedCaps
                self.currentZoomFactor = lens.zoomFactor
            } catch {
                self.statusNotice = error.localizedDescription
            }
        }
    }

    public func updatePinchZoom(_ displayFactor: Double) {
        guard sessionState == .running, selectedLens != .front else { return }
        currentZoomFactor = displayFactor
        let service = cameraService
        enqueueHardwareSync { [weak self] in
            guard let self else { return }
            if let applied = try? await service.setZoomFactor(displayFactor) {
                self.currentZoomFactor = applied
            }
        }
    }

    public func focusAndExpose(at normalizedPoint: NormalizedPoint) {
        guard sessionState == .running else { return }
        let service = cameraService
        enqueueHardwareSync {
            try? await service.focusAndExpose(at: normalizedPoint)
        }
    }

    // MARK: - Timer & Photo Capture

    public func handleShutterTap(onTimerTick: @escaping @MainActor () -> Void = {}) {
        if countdownTask != nil {
            cancelCountdown()
            return
        }

        guard sessionState == .running else {
            if sessionState == .hardwareUnavailable {
                statusNotice = GrainyError.cameraHardwareUnavailable.localizedDescription
            } else {
                statusNotice = "Camera sensor is not ready yet."
            }
            return
        }

        guard !isCapturing && !isFlashCharging else { return }

        if captureMediaMode == .video {
            Task { await toggleVideoRecording() }
            return
        }

        if timerDuration == .off {
            Task { await performPhotoCapture() }
        } else {
            startCountdown(seconds: timerDuration.rawValue, onTimerTick: onTimerTick)
        }
    }

    public func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
        countdownRemaining = nil
    }

    public func dismissNotice() {
        statusNotice = nil
    }

    private func startCountdown(seconds: Int, onTimerTick: @escaping @MainActor () -> Void) {
        countdownTask?.cancel()
        countdownTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for remaining in stride(from: seconds, through: 1, by: -1) {
                if Task.isCancelled { return }
                self.countdownRemaining = remaining
                onTimerTick()
                try? await Task.sleep(for: .seconds(1))
            }
            if Task.isCancelled { return }
            self.countdownRemaining = nil
            self.countdownTask = nil
            await self.performPhotoCapture()
        }
    }

    public func performPhotoCapture() async {
        guard sessionState == .running, !isCapturing else { return }
        isCapturing = true
        shutterAnimationID &+= 1
        defer { isCapturing = false }

        let request = PhotoCaptureRequest(
            cameraProfile: activeCamera,
            aspectRatio: aspectRatio,
            flashMode: capabilities.isFlashSupported ? flashMode : .off,
            dateStampStyle: dateStampStyle,
            preferredFormat: settingsStore.settings.exportFormat,
            includeLocationMetadata: settingsStore.settings.includeLocationMetadata,
            captureLivePhoto: settingsStore.settings.livePhotoEnabled && capabilities.isLivePhotoSupported
        )

        let renderOptions = CaptureRenderOptions(
            lensAttachment: activeLensAttachment,
            instantFrame: activeInstantFrame,
            dateStampFormat: dateStampFormat,
            dateStampPosition: dateStampPosition,
            customLUTURL: activeCustomLUTURL,
            customLUTStrength: activeCustomLUTStrength
        )

        do {
            await flushHardwareSync()
            let capturedPayload = try await cameraService.capturePhoto(request)

            // Double Exposure (2× EXP): hold Frame 1 as live translucent ghost overlay until Frame 2 is captured
            let originalPayload: CapturedPhotoPayload
            if isDoubleExposureEnabled {
                if let firstFrame = doubleExposureFirstFrame {
                    originalPayload = try await simulationService.blendDoubleExposure(
                        firstFrame: firstFrame,
                        secondFrame: capturedPayload,
                        blendMode: doubleExposureBlendMode
                    )
                    doubleExposureFirstFrame = nil
                    doubleExposureGhostData = nil
                } else {
                    doubleExposureFirstFrame = capturedPayload
                    doubleExposureGhostData = capturedPayload.data
                    statusNotice = "EXP 1/2 captured · Align translucent ghost & shoot Frame 2 (\(doubleExposureBlendMode.displayLabel))."
                    return
                }
            } else {
                originalPayload = capturedPayload
            }

            let processedPayload = try await simulationService.renderStyledFinalPhoto(
                from: originalPayload,
                profile: activeCamera,
                filmStock: activeFilmStock,
                recipe: activeRecipe,
                aspectRatio: aspectRatio,
                dateStampOverride: dateStampStyle,
                options: renderOptions,
                isNormalMode: isNormalModeEnabled
            )
            lastLivePhotoMovieURL = processedPayload.livePhotoMovieURL

            let rollForCapture = isNormalModeEnabled ? nil : activeFilmRoll
            let nextFrameNumber = rollForCapture.map { $0.capturedCount + 1 }
            let resolvedSimulationName: String? = if isNormalModeEnabled {
                "Normal (Neutral)"
            } else if let fuji = activeRecipe?.fujifilmSettings {
                fuji.filmSimulation.displayName
            } else if isDigitalSimulationMode {
                activeSimulation.displayName
            } else {
                nil
            }

            let savedPhoto = try await photoVault.persistCapture(
                originalPayload: originalPayload,
                processedPayload: processedPayload,
                camera: activeCamera,
                recipe: isNormalModeEnabled ? nil : activeRecipe,
                aspectRatio: aspectRatio,
                saveOriginal: settingsStore.settings.saveOriginalPhotos,
                filmRollID: rollForCapture?.id,
                frameNumber: nextFrameNumber,
                filmStock: isNormalModeEnabled ? nil : activeFilmStock,
                simulationName: resolvedSimulationName
            )

            try photoStore?.insert(savedPhoto)
            lastCapturedPhoto = savedPhoto

            if let roll = rollForCapture {
                let updatedRoll = try rollStore?.recordExposure(for: roll.id)
                if let updatedRoll {
                    if updatedRoll.state == .readyToDevelop {
                        activeFilmRoll = nil
                        completedRollReadyToDevelop = updatedRoll
                    } else {
                        activeFilmRoll = updatedRoll
                    }
                }
                if roll.isBlindMode {
                    lastCapturedThumbnailData = nil
                } else {
                    lastCapturedThumbnailData = await photoVault.loadData(for: savedPhoto.thumbnailRelativePath)
                }
            } else {
                lastCapturedThumbnailData = await photoVault.loadData(for: savedPhoto.thumbnailRelativePath)
            }
            statusNotice = nil

            // Analog tactile feedback: realistic film advance animation, Polaroid eject chemical develop & flash recharge cue
            if !isNormalModeEnabled, activeInstantFrame != .none || activeCamera.experience.shootingMode == .instant {
                let effectiveFrame: InstantFrameStyle = activeInstantFrame == .none ? .classicWhite : activeInstantFrame
                developingInstantPrint = DevelopingInstantPrint(
                    id: savedPhoto.id,
                    photo: savedPhoto,
                    imageData: processedPayload.data,
                    frameStyle: effectiveFrame,
                    cameraName: activeCamera.displayName
                )
            }
            if !isNormalModeEnabled, isAnalogFilmMode || activeCamera.experience.shootingMode == .instant {
                triggerFilmAdvanceFeedback()
            }
            if !isNormalModeEnabled, request.flashMode == .on && (activeCamera.category == .disposable || activeCamera.experience.shootingMode == .instant || activeCamera.experience.bodyStyle == .retroFlash) {
                triggerFlashRechargeFeedback()
            }

            let analytics = analyticsService
            let cameraID = isNormalModeEnabled ? "normal" : activeCamera.id
            let ratio = aspectRatio.displayLabel
            let flash = request.flashMode.displayLabel
            let stockID = isNormalModeEnabled ? "none" : (activeFilmStock?.id ?? "none")
            Task {
                await analytics.track(
                    event: "photo_captured",
                    parameters: [
                        "camera_id": cameraID,
                        "aspect_ratio": ratio,
                        "flash_mode": flash,
                        "film_stock": stockID
                    ]
                )
            }
        } catch {
            statusNotice = error.localizedDescription
        }
    }

    private func triggerFilmAdvanceFeedback() {
        isFilmAdvancing = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(420))
            self?.isFilmAdvancing = false
        }
    }

    private func triggerFlashRechargeFeedback() {
        isFlashCharging = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(850))
            self?.isFlashCharging = false
        }
    }

    private func loadLatestFilmstripThumbnail() async {
        guard !isFilmstripSealedByBlindRoll else {
            lastCapturedPhoto = nil
            lastCapturedThumbnailData = nil
            return
        }
        guard let latest = try? photoStore?.latestPhoto() else {
            lastCapturedPhoto = nil
            lastCapturedThumbnailData = nil
            return
        }
        if let rollID = latest.filmRollID,
           let sealed = try? rollStore?.sealedBlindRollIDs(),
           sealed.contains(rollID) {
            lastCapturedPhoto = nil
            lastCapturedThumbnailData = nil
            return
        }
        lastCapturedPhoto = latest
        lastCapturedThumbnailData = await photoVault.loadData(for: latest.thumbnailRelativePath)
    }
}
