import Foundation
import GrainyCamera
import GrainyCore
import Observation

public enum LabParameterGroup: String, CaseIterable, Identifiable, Hashable, Sendable {
    case film = "FILM"
    case color = "COLOR"
    case tone = "TONE"
    case image = "IMAGE"

    public var id: String { rawValue }
}

/// Manages the Fujifilm-Inspired Recipe Studio & Camera Lab:
/// - All 11 Fujifilm-inspired Film Simulations
/// - Complete Fujifilm recipe controls (Dynamic Range, Highlight/Shadow Tone, Color, Sharpness,
///   High ISO NR, Clarity, Grain Strength/Size, Color Chrome Effect, Color Chrome FX Blue,
///   White Balance Preset + Custom Kelvin + Red/Blue Shift, Simulated Aperture, Light Leak)
/// - Classic 11-parameter darkroom tuning for analog/special cameras
/// - Coalesced GPU live previews, Before/After split compare, PhotosPicker sample import
/// - SwiftData CRUD (save, rename, duplicate, favorite, delete) + JSON Import/Export & Share Card
/// - Non-destructive full-resolution re-rendering of Gallery originals.
@Observable
@MainActor
public final class CameraLabViewModel {
    private let catalogService: any CameraCatalogServicing
    private let previewRenderer: (any CameraPreviewRendering)?
    private let simulationService: any ImageSimulationServicing
    private let recipeStore: (any RecipeRecordStoring)?
    private let photoVault: any PhotoVaultServicing
    private let photoStore: (any PhotoRecordStoring)?
    private let entitlementService: any EntitlementServicing
    private let analyticsService: any AnalyticsServicing

    public private(set) var availableCameras: [CameraProfile]
    public private(set) var selectedBaseCamera: CameraProfile
    public var draftRecipe: CameraRecipe
    public private(set) var baselineRecipe: CameraRecipe

    public private(set) var savedRecipes: [CameraRecipe] = []
    public private(set) var subscriptionState: SubscriptionState = .free

    public var selectedGroup: LabParameterGroup = .film
    public var previewScene: CalibrationSceneKind = .goldenHour
    public var isSplitCompareActive: Bool = false

    public let liveFrameStore: LiveFrameStore?
    public let isLiveCameraAvailable: Bool
    public var isLiveCameraMode: Bool

    public private(set) var targetPhoto: CapturedPhoto? = nil
    public private(set) var sourceImageData: Data? = nil
    public private(set) var originalPreviewData: Data? = nil
    public private(set) var simulatedPreviewData: Data? = nil
    public private(set) var isRenderingPreview: Bool = false
    public private(set) var isApplyingFullRes: Bool = false

    public var isSaveSheetPresented: Bool = false
    public var saveRecipeNameInput: String = ""
    public var renamingRecipe: CameraRecipe? = nil
    public var renameInput: String = ""
    public var isImportSheetPresented: Bool = false
    public var importJSONInput: String = ""
    public var exportedRecipeJSON: String? = nil
    public var statusMessage: String? = nil

    private var previewRenderTask: Task<Void, Never>? = nil
    private var priorLiveSnapshot: (profile: CameraProfile?, stock: FilmStock?, recipe: CameraRecipe?, isNormalMode: Bool)? = nil
    private var didCommitRecipeToCamera: Bool = false

    public init(
        baseCamera: CameraProfile,
        initialRecipe: CameraRecipe? = nil,
        targetPhoto: CapturedPhoto? = nil,
        liveFrameStore: LiveFrameStore? = nil,
        isLiveCameraAvailable: Bool = false,
        catalogService: any CameraCatalogServicing,
        previewRenderer: (any CameraPreviewRendering)?,
        simulationService: any ImageSimulationServicing,
        recipeStore: (any RecipeRecordStoring)?,
        photoVault: any PhotoVaultServicing,
        photoStore: (any PhotoRecordStoring)?,
        entitlementService: any EntitlementServicing,
        analyticsService: any AnalyticsServicing
    ) {
        self.catalogService = catalogService
        self.previewRenderer = previewRenderer
        self.simulationService = simulationService
        self.recipeStore = recipeStore
        self.photoVault = photoVault
        self.photoStore = photoStore
        self.entitlementService = entitlementService
        self.analyticsService = analyticsService
        self.liveFrameStore = liveFrameStore
        self.isLiveCameraAvailable = isLiveCameraAvailable
        self.isLiveCameraMode = (liveFrameStore != nil && isLiveCameraAvailable && targetPhoto == nil)

        self.availableCameras = catalogService.allProfiles()
        self.selectedBaseCamera = baseCamera
        self.baselineRecipe = CameraRecipe.baseline(from: baseCamera)
        self.draftRecipe = initialRecipe ?? CameraRecipe.baseline(from: baseCamera)
        self.targetPhoto = targetPhoto
    }

    public var isEditingExistingSavedRecipe: Bool {
        savedRecipes.contains { $0.id == draftRecipe.id }
    }

    public var remainingFreeRecipeSlots: Int? {
        if subscriptionState.isProActive { return nil }
        return max(0, SubscriptionState.freeTierCustomRecipeLimit - savedRecipes.count)
    }

    public var canApplyToTargetPhoto: Bool {
        targetPhoto?.originalRelativePath != nil && !isApplyingFullRes
    }

    public var isFujifilmRecipeActive: Bool {
        draftRecipe.fujifilmSettings != nil || selectedBaseCamera.experience.supportsFilmSimulations
    }

    public var activeFujifilmSettings: FujifilmRecipeSettings {
        draftRecipe.fujifilmSettings ?? FujifilmRecipeSettings(
            filmSimulation: selectedBaseCamera.experience.defaultSimulation ?? .proviaStandard,
            dynamicRange: .dr200,
            grainStrength: draftRecipe.grain < 0.05 ? .off : (draftRecipe.grain > 0.45 ? .strong : .weak),
            grainSize: .small,
            whiteBalancePreset: .customKelvin,
            customKelvin: draftRecipe.temperature
        )
    }

    public var shareableRecipeCardText: String {
        draftRecipe.formattedRecipeCard()
    }

    // MARK: - Lifecycle

    public func onAppear() async {
        subscriptionState = await entitlementService.currentState()
        reloadSavedRecipes()

        if let store = liveFrameStore, priorLiveSnapshot == nil {
            let snap = store.snapshot()
            priorLiveSnapshot = (snap.activeProfile, snap.activeFilmStock, snap.activeRecipe, snap.isNormalMode)
        }
        syncLiveCameraPreviewIfNeeded()

        if let targetPhoto, let originalPath = targetPhoto.originalRelativePath {
            sourceImageData = await photoVault.loadData(for: originalPath)
        } else if sourceImageData == nil, let renderer = previewRenderer {
            // Load curated online sample photo for the selected lighting scene (offline fallback automatic).
            if let onlineData = await OnlineSamplePhotoService.shared.photoData(for: previewScene) {
                renderer.setCustomScenePhotoData(onlineData, for: previewScene)
            }
        }

        await refreshOriginalAndSimulatedPreviews()
    }

    public func markCommittedToCamera() {
        didCommitRecipeToCamera = true
    }

    public func setLiveCameraMode(_ enabled: Bool) {
        guard liveFrameStore != nil && isLiveCameraAvailable && targetPhoto == nil else {
            isLiveCameraMode = false
            return
        }
        isLiveCameraMode = enabled
        if enabled {
            isSplitCompareActive = false
            syncLiveCameraPreviewIfNeeded()
        } else {
            schedulePreviewRender(immediate: true)
        }
    }

    public func onDisappear() {
        previewRenderTask?.cancel()
        if !didCommitRecipeToCamera, let store = liveFrameStore, let prior = priorLiveSnapshot {
            store.updateNormalMode(prior.isNormalMode)
            if let profile = prior.profile {
                store.updateActiveProfile(profile)
            }
            store.updateActiveFilmStock(prior.stock)
            store.updateActiveRecipe(prior.recipe)
        }
    }

    private func syncLiveCameraPreviewIfNeeded() {
        guard let store = liveFrameStore, isLiveCameraMode else { return }
        store.updateNormalMode(false)
        store.updateActiveProfile(selectedBaseCamera)
        store.updateActiveFilmStock(nil)
        store.updateActiveRecipe(draftRecipe)
    }

    // MARK: - Base Camera, Film Simulation & Parameter Editing

    public func selectBaseCamera(_ profile: CameraProfile) {
        guard subscriptionState.canAccess(profile.accessTier) else {
            statusMessage = "\(profile.displayName) requires GRAINY Pro or its Camera Pack."
            return
        }
        selectedBaseCamera = profile
        baselineRecipe = CameraRecipe.baseline(from: profile)
        draftRecipe = CameraRecipe.baseline(from: profile)
        schedulePreviewRender()
    }

    public func loadSavedRecipe(_ recipe: CameraRecipe) {
        if let base = catalogService.profile(for: recipe.baseCameraID) {
            selectedBaseCamera = base
            baselineRecipe = CameraRecipe.baseline(from: base)
        }
        draftRecipe = recipe
        schedulePreviewRender()
    }

    public func selectFilmSimulation(_ simulation: FilmSimulationType) {
        guard subscriptionState.canAccessSimulation(simulation) else {
            statusMessage = "\(simulation.displayName) is unlocked with GRAINY Pro."
            return
        }
        updateFujifilmSetting { settings in
            settings.filmSimulation = simulation
        }
    }

    public func updateFujifilmSetting(_ mutation: (inout FujifilmRecipeSettings) -> Void) {
        var current = activeFujifilmSettings
        mutation(&current)
        draftRecipe.fujifilmSettings = current
        // Keep mirrored top-level temperature/grain aligned for summary cards & cloud sync
        draftRecipe.temperature = current.whiteBalancePreset.resolvedKelvin(customKelvin: current.customKelvin)
        draftRecipe.grain = current.grainStrength.intensityValue
        draftRecipe.updatedAt = Date()
        schedulePreviewRender()
    }

    public func toggleFujifilmRecipeMode(_ enabled: Bool) {
        if enabled {
            if draftRecipe.fujifilmSettings == nil {
                draftRecipe.fujifilmSettings = activeFujifilmSettings
            }
        } else {
            draftRecipe.fujifilmSettings = nil
        }
        draftRecipe.updatedAt = Date()
        schedulePreviewRender()
    }

    public func resetToBaseCamera() {
        let preservedID = draftRecipe.id
        let preservedName = draftRecipe.name
        let preservedFav = draftRecipe.isFavorite
        let base = CameraRecipe.baseline(from: selectedBaseCamera, name: preservedName)
        draftRecipe = CameraRecipe(
            id: preservedID,
            name: preservedName,
            baseCameraID: selectedBaseCamera.id,
            createdAt: draftRecipe.createdAt,
            updatedAt: Date(),
            isFavorite: preservedFav,
            exposure: base.exposure,
            contrast: base.contrast,
            saturation: base.saturation,
            temperature: base.temperature,
            tint: base.tint,
            fade: base.fade,
            grain: base.grain,
            bloom: base.bloom,
            halation: base.halation,
            vignette: base.vignette,
            sharpness: base.sharpness,
            fujifilmSettings: base.fujifilmSettings,
            authorNote: nil
        )
        schedulePreviewRender()
    }

    public func selectPreviewScene(_ scene: CalibrationSceneKind) {
        previewScene = scene
        sourceImageData = nil
        isLiveCameraMode = false
        Task {
            if let renderer = previewRenderer,
               let onlineData = await OnlineSamplePhotoService.shared.photoData(for: scene) {
                renderer.setCustomScenePhotoData(onlineData, for: scene)
            }
            await refreshOriginalAndSimulatedPreviews()
        }
    }

    public func loadImportedPhotoData(_ data: Data) {
        sourceImageData = data
        isLiveCameraMode = false
        Task { await refreshOriginalAndSimulatedPreviews() }
    }

    /// Updates any of the 11 Camera Lab parameters and coalesces the GPU preview render.
    public func updateParameter(_ mutation: (inout CameraRecipe) -> Void) {
        mutation(&draftRecipe)
        draftRecipe.updatedAt = Date()
        schedulePreviewRender()
    }

    // MARK: - Recipe Import / Export / Share

    @discardableResult
    public func prepareExportJSON() -> String? {
        guard subscriptionState.canUseRecipeImportExport else {
            statusMessage = "Recipe JSON Export & Import is included with GRAINY Pro."
            return nil
        }
        do {
            let json = try draftRecipe.exportRecipeJSON()
            exportedRecipeJSON = json
            statusMessage = "Recipe JSON ready to copy or share."
            return json
        } catch {
            statusMessage = error.localizedDescription
            return nil
        }
    }

    @discardableResult
    public func importRecipeFromJSON(_ rawJSON: String) -> CameraRecipe? {
        guard subscriptionState.canUseRecipeImportExport else {
            statusMessage = "Recipe JSON Import is included with GRAINY Pro."
            return nil
        }
        do {
            let imported = try CameraRecipe.importRecipeJSON(rawJSON)
            if let base = catalogService.profile(for: imported.baseCameraID) {
                selectedBaseCamera = base
                baselineRecipe = CameraRecipe.baseline(from: base)
            }
            draftRecipe = imported
            try recipeStore?.upsert(imported)
            reloadSavedRecipes()
            importJSONInput = ""
            isImportSheetPresented = false
            schedulePreviewRender()
            statusMessage = "Imported recipe \"\(imported.name)\"."
            return imported
        } catch {
            statusMessage = "Invalid recipe JSON: \(error.localizedDescription)"
            return nil
        }
    }

    // MARK: - Recipe CRUD (Save, Rename, Duplicate, Favorite, Delete)

    public func presentSaveDialog() {
        saveRecipeNameInput = draftRecipe.name
        isSaveSheetPresented = true
    }

    @discardableResult
    public func saveDraftRecipe(asNewCopy: Bool = false) -> CameraRecipe? {
        let trimmed = saveRecipeNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            statusMessage = "Please enter a name for your recipe."
            return nil
        }

        let isNewEntry = asNewCopy || !isEditingExistingSavedRecipe
        if isNewEntry && !subscriptionState.canCreateCustomRecipe(existingCount: savedRecipes.count) {
            statusMessage = "Free tier includes up to \(SubscriptionState.freeTierCustomRecipeLimit) custom recipes. Upgrade to GRAINY Pro for unlimited recipes, or edit/delete an existing recipe."
            return nil
        }

        var recipeToPersist = asNewCopy ? draftRecipe.duplicated(newName: trimmed) : draftRecipe
        recipeToPersist.name = trimmed
        recipeToPersist.updatedAt = Date()

        do {
            try recipeStore?.upsert(recipeToPersist)
            draftRecipe = recipeToPersist
            reloadSavedRecipes()
            isSaveSheetPresented = false
            statusMessage = "Saved recipe \"\(trimmed)\"."

            let analytics = analyticsService
            let baseID = selectedBaseCamera.id
            Task {
                await analytics.track(event: "recipe_saved", parameters: ["base_camera": baseID])
            }
            return recipeToPersist
        } catch {
            statusMessage = error.localizedDescription
            return nil
        }
    }

    public func beginRenaming(_ recipe: CameraRecipe) {
        renamingRecipe = recipe
        renameInput = recipe.name
    }

    public func commitRename() {
        guard let target = renamingRecipe else { return }
        let trimmed = renameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try recipeStore?.rename(id: target.id, newName: trimmed)
            if draftRecipe.id == target.id {
                draftRecipe.name = trimmed
            }
            renamingRecipe = nil
            renameInput = ""
            reloadSavedRecipes()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func duplicateRecipe(_ recipe: CameraRecipe) {
        guard subscriptionState.canCreateCustomRecipe(existingCount: savedRecipes.count) else {
            statusMessage = "Free tier limit reached (\(SubscriptionState.freeTierCustomRecipeLimit) custom recipes). Delete a recipe or upgrade to GRAINY Pro."
            return
        }
        let copy = recipe.duplicated()
        do {
            try recipeStore?.upsert(copy)
            reloadSavedRecipes()
            draftRecipe = copy
            schedulePreviewRender()
            statusMessage = "Duplicated as \"\(copy.name)\"."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func toggleFavorite(_ recipe: CameraRecipe) {
        let next = !recipe.isFavorite
        do {
            try recipeStore?.setFavorite(next, for: recipe.id)
            if draftRecipe.id == recipe.id {
                draftRecipe.isFavorite = next
            }
            reloadSavedRecipes()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func deleteRecipe(_ recipe: CameraRecipe) {
        do {
            try recipeStore?.delete(id: recipe.id)
            reloadSavedRecipes()
            if draftRecipe.id == recipe.id {
                draftRecipe = CameraRecipe.baseline(from: selectedBaseCamera)
                schedulePreviewRender()
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    // MARK: - Non-Destructive Full-Resolution Re-Render for Gallery Photos

    @discardableResult
    public func applyToTargetPhoto() async -> CapturedPhoto? {
        guard let photo = targetPhoto,
              let originalPath = photo.originalRelativePath else {
            statusMessage = "Original capture is required for non-destructive re-rendering."
            return nil
        }

        isApplyingFullRes = true
        defer { isApplyingFullRes = false }

        guard let originalBytes = await photoVault.loadData(for: originalPath) else {
            statusMessage = "Could not load untouched original from vault."
            return nil
        }

        let ext = (originalPath as NSString).pathExtension
        let originalPayload = CapturedPhotoPayload(
            data: originalBytes,
            fileExtension: ext.isEmpty ? "heic" : ext,
            pixelWidth: photo.pixelWidth,
            pixelHeight: photo.pixelHeight,
            exif: photo.exif,
            capturedAt: photo.createdAt
        )

        do {
            let reRendered = try await simulationService.renderFinalPhoto(
                from: originalPayload,
                profile: selectedBaseCamera,
                filmStock: nil,
                recipe: draftRecipe,
                aspectRatio: photo.aspectRatio,
                dateStampOverride: nil
            )

            try await photoVault.replaceProcessedRender(for: photo, processedPayload: reRendered)

            let recipeIDForRecord: UUID? = isEditingExistingSavedRecipe ? draftRecipe.id : nil
            let recipeNameForRecord: String? = isEditingExistingSavedRecipe ? draftRecipe.name : "\(selectedBaseCamera.displayName) Lab"

            try photoStore?.updateRenderedRecipe(
                for: photo.id,
                cameraID: selectedBaseCamera.id,
                cameraDisplayName: selectedBaseCamera.displayName,
                recipeID: recipeIDForRecord,
                recipeName: recipeNameForRecord,
                pixelWidth: reRendered.pixelWidth,
                pixelHeight: reRendered.pixelHeight
            )

            let updated = CapturedPhoto(
                id: photo.id,
                createdAt: photo.createdAt,
                cameraID: selectedBaseCamera.id,
                cameraDisplayName: selectedBaseCamera.displayName,
                recipeID: recipeIDForRecord,
                recipeName: recipeNameForRecord,
                aspectRatio: photo.aspectRatio,
                pixelWidth: reRendered.pixelWidth,
                pixelHeight: reRendered.pixelHeight,
                originalRelativePath: photo.originalRelativePath,
                processedRelativePath: photo.processedRelativePath,
                thumbnailRelativePath: photo.thumbnailRelativePath,
                isFavorite: photo.isFavorite,
                filmRollID: photo.filmRollID,
                frameNumber: photo.frameNumber,
                exif: photo.exif
            )
            targetPhoto = updated
            statusMessage = "Re-rendered at full resolution (\(reRendered.pixelWidth)×\(reRendered.pixelHeight)). Original untouched."
            return updated
        } catch {
            statusMessage = error.localizedDescription
            return nil
        }
    }

    // MARK: - Private Preview Coalescing

    private func reloadSavedRecipes() {
        savedRecipes = (try? recipeStore?.allRecipes()) ?? []
    }

    private func refreshOriginalAndSimulatedPreviews() async {
        guard let renderer = previewRenderer else { return }
        originalPreviewData = await renderer.renderLabOriginal(
            sourceImageData: sourceImageData,
            fallbackScene: previewScene
        )
        schedulePreviewRender(immediate: true)
    }

    private func schedulePreviewRender(immediate: Bool = false) {
        syncLiveCameraPreviewIfNeeded()
        previewRenderTask?.cancel()
        guard let renderer = previewRenderer else { return }

        let sourceData = sourceImageData
        let scene = previewScene
        let camera = selectedBaseCamera
        let recipeSnapshot = draftRecipe

        previewRenderTask = Task { @MainActor [weak self] in
            if !immediate {
                try? await Task.sleep(for: .milliseconds(18))
            }
            guard !Task.isCancelled, let self else { return }
            self.isRenderingPreview = true
            let rendered = await renderer.renderLabPreview(
                sourceImageData: sourceData,
                fallbackScene: scene,
                profile: camera,
                recipe: recipeSnapshot
            )
            guard !Task.isCancelled else { return }
            self.simulatedPreviewData = rendered
            self.isRenderingPreview = false
        }
    }
}
