import CoreGraphics
import Foundation
@testable import GRAINY
import GrainyCamera
import GrainyCameraCatalog
import GrainyCore
import GrainyImaging
import GrainyStorage
import ImageIO
import Metal
import UniformTypeIdentifiers
import XCTest

private final class ConfigurableEntitlementService: EntitlementServicing {
    private let state: SubscriptionState

    init(state: SubscriptionState) {
        self.state = state
    }

    func currentState() async -> SubscriptionState { state }
    func refreshEntitlements() async throws -> SubscriptionState { state }
    func restorePurchases() async throws -> SubscriptionState { state }
}

final class Phase6CameraLabTests: XCTestCase {

    @MainActor
    func testSwiftDataRecipeStoreSupportsFullCRUDAndFavorites() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = SwiftDataRecipeStore(modelContainer: container)

        var recipe = CameraRecipe.baseline(from: BuiltInCameraProfiles.goldenSummer, name: "Warm Amber 400")
        recipe.halation = 0.62
        recipe.grain = 0.48
        try store.upsert(recipe)

        XCTAssertEqual(try store.recipeCount(), 1)
        let fetched = try store.recipe(id: recipe.id)
        XCTAssertEqual(fetched?.name, "Warm Amber 400")
        XCTAssertEqual(fetched?.halation ?? 0, 0.62, accuracy: 0.001)

        // Rename
        try store.rename(id: recipe.id, newName: "Sunset Walk")
        XCTAssertEqual(try store.recipe(id: recipe.id)?.name, "Sunset Walk")

        // Favorite
        try store.setFavorite(true, for: recipe.id)
        XCTAssertEqual(try store.favoriteRecipes().count, 1)

        // Update existing values via upsert
        var updated = try XCTUnwrap(try store.recipe(id: recipe.id))
        updated.fade = 0.14
        try store.upsert(updated)
        XCTAssertEqual(try store.recipeCount(), 1)
        XCTAssertEqual(try store.recipe(id: recipe.id)?.fade ?? 0, 0.14, accuracy: 0.001)

        // Delete
        try store.delete(id: recipe.id)
        XCTAssertEqual(try store.recipeCount(), 0)
    }

    @MainActor
    func testCameraLabEnforcesFreeTierThreeRecipeQuotaAndAllowsUpdatingExisting() async throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let recipeStore = SwiftDataRecipeStore(modelContainer: container)
        let photoStore = SwiftDataPhotoStore(modelContainer: container)
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyLabQuota-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let vm = CameraLabViewModel(
            baseCamera: BuiltInCameraProfiles.milkAndCream,
            catalogService: CameraCatalogRepository(),
            previewRenderer: nil,
            simulationService: PassThroughSimulationService(),
            recipeStore: recipeStore,
            photoVault: PhotoFileVault(baseDirectory: tempDir),
            photoStore: photoStore,
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        await vm.onAppear()
        XCTAssertEqual(vm.remainingFreeRecipeSlots, 3)

        // Save 3 distinct recipes cleanly on Free tier
        for i in 1...3 {
            vm.selectBaseCamera(BuiltInCameraProfiles.milkAndCream)
            vm.saveRecipeNameInput = "Recipe \(i)"
            let saved = vm.saveDraftRecipe(asNewCopy: false)
            XCTAssertNotNil(saved)
        }
        XCTAssertEqual(vm.savedRecipes.count, 3)
        XCTAssertEqual(vm.remainingFreeRecipeSlots, 0)

        // 4th new recipe must be blocked on Free tier
        vm.selectBaseCamera(BuiltInCameraProfiles.goldenSummer)
        vm.saveRecipeNameInput = "Recipe 4"
        XCTAssertNil(vm.saveDraftRecipe(asNewCopy: false))
        XCTAssertEqual(vm.savedRecipes.count, 3)
        XCTAssertNotNil(vm.statusMessage)

        // Updating an already-saved recipe (not adding a 4th slot) must still succeed
        let existing = try XCTUnwrap(vm.savedRecipes.first)
        vm.loadSavedRecipe(existing)
        vm.updateParameter { $0.grain = 0.72 }
        vm.saveRecipeNameInput = existing.name
        XCTAssertNotNil(vm.saveDraftRecipe(asNewCopy: false))
        XCTAssertEqual(vm.savedRecipes.count, 3)
    }

    @MainActor
    func testCameraLabAllowsUnlimitedRecipesWhenProEntitlementIsActive() async throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let recipeStore = SwiftDataRecipeStore(modelContainer: container)
        let photoStore = SwiftDataPhotoStore(modelContainer: container)
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyLabPro-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let proEntitlements = ConfigurableEntitlementService(
            state: SubscriptionState(plan: .annual, isProActive: true)
        )

        let vm = CameraLabViewModel(
            baseCamera: BuiltInCameraProfiles.softPortrait,
            catalogService: CameraCatalogRepository(),
            previewRenderer: nil,
            simulationService: PassThroughSimulationService(),
            recipeStore: recipeStore,
            photoVault: PhotoFileVault(baseDirectory: tempDir),
            photoStore: photoStore,
            entitlementService: proEntitlements,
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        await vm.onAppear()
        XCTAssertNil(vm.remainingFreeRecipeSlots)

        for i in 1...4 {
            vm.selectBaseCamera(BuiltInCameraProfiles.softPortrait)
            vm.saveRecipeNameInput = "Pro Stock \(i)"
            XCTAssertNotNil(vm.saveDraftRecipe(asNewCopy: false))
        }
        XCTAssertEqual(vm.savedRecipes.count, 4)
    }

    @MainActor
    func testCameraLabNonDestructivelyReRendersGalleryPhotoWithoutAlteringOriginal() async throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal GPU device available in test environment.")
        }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyLabReRender-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let engine = CameraSimulationEngine(metalDevice: device)
        let renderer = CameraPreviewRenderer(engine: engine)
        guard let originalBytes = await renderer.renderOriginalSceneData(preset: .daylightPortrait, width: 600, height: 450) else {
            XCTFail("Failed to generate calibration JPEG")
            return
        }

        let vault = PhotoFileVault(baseDirectory: tempDir)
        let modelContainer = try ModelContainerFactory.makeContainer(inMemory: true)
        let photoStore = SwiftDataPhotoStore(modelContainer: modelContainer)
        let recipeStore = SwiftDataRecipeStore(modelContainer: modelContainer)

        let originalPayload = CapturedPhotoPayload(
            data: originalBytes,
            fileExtension: "jpg",
            pixelWidth: 600,
            pixelHeight: 450,
            exif: PhotoEXIFSummary(focalLengthMM: 35, iso: 200)
        )

        let initialProcessed = try await engine.renderFinalPhoto(
            from: originalPayload,
            profile: BuiltInCameraProfiles.milkAndCream,
            recipe: nil,
            aspectRatio: .fourByThree,
            dateStampOverride: DateStampStyle.none
        )

        let savedPhoto = try await vault.persistCapture(
            originalPayload: originalPayload,
            processedPayload: initialProcessed,
            camera: BuiltInCameraProfiles.milkAndCream,
            recipe: nil,
            aspectRatio: .fourByThree,
            saveOriginal: true
        )
        try photoStore.insert(savedPhoto)

        let labVM = CameraLabViewModel(
            baseCamera: BuiltInCameraProfiles.goldenSummer,
            targetPhoto: savedPhoto,
            catalogService: CameraCatalogRepository(),
            previewRenderer: GPUCameraPreviewAdapter(engine: engine),
            simulationService: engine,
            recipeStore: recipeStore,
            photoVault: vault,
            photoStore: photoStore,
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        await labVM.onAppear()
        labVM.updateParameter {
            $0.temperature = 7200
            $0.halation = 0.70
            $0.fade = 0.15
            $0.vignette = 0.55
        }

        let updatedPhoto = await labVM.applyToTargetPhoto()
        XCTAssertNotNil(updatedPhoto)
        XCTAssertEqual(updatedPhoto?.cameraID, LaunchCameraID.goldenSummer)

        // Untouched original bytes must remain 100% identical; processed bytes must have updated!
        let originalPath = try XCTUnwrap(savedPhoto.originalRelativePath)
        let storedOriginalAfter = await vault.loadData(for: originalPath)
        let storedProcessedAfter = await vault.loadData(for: savedPhoto.processedRelativePath)

        XCTAssertEqual(storedOriginalAfter, originalBytes, "Untouched original must never be modified during Lab re-renders.")
        XCTAssertNotEqual(storedProcessedAfter, initialProcessed.data, "Processed render should reflect new Lab recipe.")
    }

    @MainActor
    func testCameraViewModelLoadsAndClearsCustomRecipeLive() async {
        let mockCamera = MockCameraCaptureService()
        let vm = CameraViewModel(
            catalogService: CameraCatalogRepository(),
            cameraService: mockCamera,
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        var custom = CameraRecipe.baseline(from: BuiltInCameraProfiles.nightSnapshot, name: "Neon Grain")
        custom.exposure = 0.4
        vm.selectCustomRecipe(custom)

        XCTAssertEqual(vm.activeCamera.id, LaunchCameraID.nightSnapshot)
        XCTAssertEqual(vm.activeRecipe?.id, custom.id)
        XCTAssertEqual(vm.exposureBiasEV, 0.4, accuracy: 0.01)

        vm.clearActiveRecipe()
        XCTAssertNil(vm.activeRecipe)
    }
}
