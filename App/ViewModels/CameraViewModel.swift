import Foundation
import GrainyCamera
import GrainyCore
import GrainyStorage
import Observation

/// Manages live camera session lifecycle, permissions, lens/zoom/focus/exposure/flash/timer state,
/// active virtual camera profile switching, and full-resolution photo capture persistence.
/// Contains zero direct AVFoundation/CoreImage/Metal imports; delegates hardware work to CameraCaptureServicing.
@Observable
@MainActor
public final class CameraViewModel {
    private let catalogService: any CameraCatalogServicing
    private let cameraService: any CameraCaptureServicing
    private let simulationService: any ImageSimulationServicing
    private let photoVault: any PhotoVaultServicing
    private let photoStore: (any PhotoRecordStoring)?
    private let recipeStore: (any RecipeRecordStoring)?
    private let rollStore: (any FilmRollRecordStoring)?
    private let entitlementService: any EntitlementServicing
    private let analyticsService: any AnalyticsServicing
    private let settingsStore: AppSettingsStore

    public let liveFrameStore: LiveFrameStore?

    public private(set) var availableCameras: [CameraProfile]
    public private(set) var activeCamera: CameraProfile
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
    public private(set) var countdownRemaining: Int? = nil
    public private(set) var lastCapturedPhoto: CapturedPhoto? = nil
    public private(set) var lastCapturedThumbnailData: Data? = nil

    public var selectedCategoryFilter: CameraCategory? = nil
    public var flashMode: FlashMode
    public var aspectRatio: AspectRatioPreset
    public var dateStampStyle: DateStampStyle
    public var timerDuration: TimerDuration = .off
    public var selectedLens: CameraLensChoice = .wide
    public var exposureBiasEV: Double
    public var isExposureDialVisible: Bool = false
    public var isCameraSwitcherPresented: Bool = false
    public var isCameraSpecsPresented: Bool = false
    public var isCalibrationMatrixPresented: Bool = false
    public var isCameraLabPresented: Bool = false
    public var isFilmRollSheetPresented: Bool = false
    public var statusNotice: String? = nil

    private var countdownTask: Task<Void, Never>? = nil

    public init(
        catalogService: any CameraCatalogServicing,
        cameraService: any CameraCaptureServicing,
        liveFrameStore: LiveFrameStore? = nil,
        simulationService: any ImageSimulationServicing = PassThroughSimulationService(),
        photoVault: any PhotoVaultServicing = PhotoFileVault.makeDefault(),
        photoStore: (any PhotoRecordStoring)? = nil,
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
        self.recipeStore = recipeStore
        self.rollStore = rollStore
        self.entitlementService = entitlementService
        self.analyticsService = analyticsService
        self.settingsStore = settingsStore

        let profiles = catalogService.allProfiles()
        let initial = catalogService.defaultProfile()
        self.availableCameras = profiles
        self.activeCamera = initial
        self.flashMode = initial.flash.defaultMode
        self.aspectRatio = initial.framing.defaultAspectRatio
        self.dateStampStyle = initial.framing.defaultDateStamp
        self.exposureBiasEV = Double(initial.toneResponse.exposureEV)
    }

    public var filteredCameras: [CameraProfile] {
        guard let filter = selectedCategoryFilter else { return availableCameras }
        return availableCameras.filter { $0.category == filter }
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
        sessionState == .running && !isCapturing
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
        await cameraService.updateActiveProfile(activeCamera)
        await cameraService.updateActiveRecipe(activeRecipe)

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
        statusNotice = "Loaded \"\(roll.title)\" (\(roll.capacity.displayLabel)\(roll.isBlindMode ? " · Blind Roll" : ""))."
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
    }

    public func refreshSavedRecipes() {
        savedRecipes = (try? recipeStore?.allRecipes()) ?? []
        if let current = activeRecipe, !savedRecipes.contains(where: { $0.id == current.id }) {
            // Keep unsaved in-memory Lab recipe if user explicitly loaded it from Lab
        }
    }

    public func onCameraDisappear() async {
        cancelCountdown()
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

    /// Delta sent to hardware AVCaptureDevice exposure metering so the film profile's own
    /// calibrated exposureEV is applied once in the GPU shader rather than doubled in hardware.
    private var hardwareExposureBiasDelta: Float {
        let baselineEV = Double(activeRecipe?.exposure ?? activeCamera.toneResponse.exposureEV)
        return Float(exposureBiasEV - baselineEV)
    }

    private func startCameraSession() async {
        sessionState = .configuring
        do {
            let caps = try await cameraService.startSession()
            capabilities = caps
            currentZoomFactor = selectedLens.zoomFactor
            sessionState = .running
            statusNotice = nil
            await cameraService.updateActiveProfile(activeCamera)
            try? await cameraService.setExposureBias(hardwareExposureBiasDelta)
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

    // MARK: - Virtual Camera Selection & Controls

    public func refreshEntitlements() async {
        subscriptionState = await entitlementService.currentState()
    }

    public func isCameraLocked(_ profile: CameraProfile) -> Bool {
        !subscriptionState.canAccess(profile.accessTier)
    }

    public func selectCamera(_ profile: CameraProfile, ignoreRollLock: Bool = false) {
        if !ignoreRollLock, let roll = activeFilmRoll, roll.cameraID != profile.id {
            statusNotice = "Roll \"\(roll.title)\" is locked to \(roll.cameraDisplayName). Finish or unload the roll to switch cameras."
            return
        }
        guard subscriptionState.canAccess(profile.accessTier) else {
            statusNotice = "\(profile.displayName) requires GRAINY Pro or its Camera Pack (RevenueCat activates in Phase 9)."
            return
        }

        activeCamera = profile
        activeRecipe = nil
        flashMode = profile.flash.defaultMode
        aspectRatio = profile.framing.defaultAspectRatio
        dateStampStyle = profile.framing.defaultDateStamp
        exposureBiasEV = Double(profile.toneResponse.exposureEV)
        statusNotice = nil

        let service = cameraService
        let analytics = analyticsService
        let cameraID = profile.id
        let ev = hardwareExposureBiasDelta
        let isRunning = (sessionState == .running)

        Task {
            await service.updateActiveProfile(profile)
            await service.updateActiveRecipe(nil)
            if isRunning {
                try? await service.setExposureBias(ev)
            }
            await analytics.track(event: "camera_selected", parameters: ["camera_id": cameraID])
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

        activeCamera = baseProfile
        activeRecipe = recipe
        flashMode = baseProfile.flash.defaultMode
        aspectRatio = baseProfile.framing.defaultAspectRatio
        dateStampStyle = baseProfile.framing.defaultDateStamp
        exposureBiasEV = Double(recipe.exposure)
        statusNotice = nil

        let service = cameraService
        let analytics = analyticsService
        let cameraID = baseProfile.id
        let ev = hardwareExposureBiasDelta
        let isRunning = (sessionState == .running)

        Task {
            await service.updateActiveProfile(baseProfile)
            await service.updateActiveRecipe(recipe)
            if isRunning {
                try? await service.setExposureBias(ev)
            }
            await analytics.track(event: "recipe_loaded_in_camera", parameters: ["camera_id": cameraID])
        }
    }

    public func clearActiveRecipe() {
        activeRecipe = nil
        exposureBiasEV = Double(activeCamera.toneResponse.exposureEV)
        let service = cameraService
        let ev = hardwareExposureBiasDelta
        let isRunning = (sessionState == .running)
        Task {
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
    }

    public func cycleTimer() {
        timerDuration = timerDuration.next
    }

    public func cycleDateStampStyle() {
        dateStampStyle = dateStampStyle.next
    }

    public func applyExposureBias(_ ev: Double) {
        exposureBiasEV = ev
        guard sessionState == .running else { return }
        let service = cameraService
        let hardwareEV = hardwareExposureBiasDelta
        Task {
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
        Task { @MainActor [weak self] in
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
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let applied = try? await service.setZoomFactor(displayFactor) {
                self.currentZoomFactor = applied
            }
        }
    }

    public func focusAndExpose(at normalizedPoint: NormalizedPoint) {
        guard sessionState == .running else { return }
        let service = cameraService
        Task {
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

        guard !isCapturing else { return }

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
            includeLocationMetadata: settingsStore.settings.includeLocationMetadata
        )

        do {
            let originalPayload = try await cameraService.capturePhoto(request)
            let processedPayload = try await simulationService.renderFinalPhoto(
                from: originalPayload,
                profile: activeCamera,
                recipe: activeRecipe,
                aspectRatio: aspectRatio,
                dateStampOverride: dateStampStyle
            )

            let rollForCapture = activeFilmRoll
            let nextFrameNumber = rollForCapture.map { $0.capturedCount + 1 }

            let savedPhoto = try await photoVault.persistCapture(
                originalPayload: originalPayload,
                processedPayload: processedPayload,
                camera: activeCamera,
                recipe: activeRecipe,
                aspectRatio: aspectRatio,
                saveOriginal: settingsStore.settings.saveOriginalPhotos,
                filmRollID: rollForCapture?.id,
                frameNumber: nextFrameNumber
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
                    // Strictly conceal captured thumbnail until roll completes and is developed.
                    lastCapturedThumbnailData = nil
                } else {
                    lastCapturedThumbnailData = await photoVault.loadData(for: savedPhoto.thumbnailRelativePath)
                }
            } else {
                lastCapturedThumbnailData = await photoVault.loadData(for: savedPhoto.thumbnailRelativePath)
            }
            statusNotice = nil

            let analytics = analyticsService
            let cameraID = activeCamera.id
            let ratio = aspectRatio.displayLabel
            let flash = request.flashMode.displayLabel
            Task {
                await analytics.track(
                    event: "photo_captured",
                    parameters: [
                        "camera_id": cameraID,
                        "aspect_ratio": ratio,
                        "flash_mode": flash
                    ]
                )
            }
        } catch {
            statusNotice = error.localizedDescription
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
