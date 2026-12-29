import CoreGraphics
import CoreImage
import Foundation
@testable import GRAINY
import GrainyCamera
import GrainyCameraCatalog
import GrainyCore
import GrainyImaging
import GrainyStorage
import Metal
import XCTest

private final class ProTestEntitlementService: EntitlementServicing {
    let state: SubscriptionState
    init(isPro: Bool) {
        self.state = SubscriptionState(plan: isPro ? .annual : .free, isProActive: isPro)
    }
    func currentState() async -> SubscriptionState { state }
    func refreshEntitlements() async throws -> SubscriptionState { state }
    func restorePurchases() async throws -> SubscriptionState { state }
}

final class Phase11VintageAndRecipeUpgradeTests: XCTestCase {

    func testFullCameraCollectionCoversDigitalAnalogAndSpecialAndPassesValidation() throws {
        let catalog = CameraCatalogRepository()
        let all = catalog.allProfiles()
        XCTAssertEqual(all.count, 21)

        for profile in all {
            XCTAssertNoThrow(try profile.validate(), "Camera \(profile.id) failed validation")
        }

        let digital = catalog.profiles(inGroup: .digital)
        let analog = catalog.profiles(inGroup: .analog)
        let special = catalog.profiles(inGroup: .special)

        XCTAssertEqual(digital.count, 4, "Expected X100, X-Pro, X-T, and GFX digital simulation cameras.")
        XCTAssertGreaterThanOrEqual(analog.count, 9)
        XCTAssertGreaterThanOrEqual(special.count, 6)
        XCTAssertTrue(digital.allSatisfy { $0.experience.supportsFilmSimulations })

        // Verify Codable round-trip for every expanded camera profile
        let encoded = try JSONEncoder().encode(all)
        let decoded = try JSONDecoder().decode([CameraProfile].self, from: encoded)
        XCTAssertEqual(decoded.count, all.count)
    }

    func testFilmStockCatalogCoversAllFourCategoriesWith19DistinctStocks() throws {
        let catalog = CameraCatalogRepository()
        let stocks = catalog.allFilmStocks()
        XCTAssertEqual(stocks.count, 19)

        XCTAssertEqual(catalog.filmStocks(in: .colorNegative).count, 7)
        XCTAssertEqual(catalog.filmStocks(in: .slideFilm).count, 3)
        XCTAssertEqual(catalog.filmStocks(in: .blackAndWhite).count, 3)
        XCTAssertEqual(catalog.filmStocks(in: .experimental).count, 6)

        // Verify loading different film stocks onto the same camera produces distinct simulation parameters
        let baseCamera = BuiltInCameraProfiles.classicSLR
        let portraParams = ResolvedSimulationParameters.resolve(profile: baseCamera, filmStock: BuiltInFilmStocks.portra400)
        let velviaParams = ResolvedSimulationParameters.resolve(profile: baseCamera, filmStock: BuiltInFilmStocks.velvia50)
        let triXParams = ResolvedSimulationParameters.resolve(profile: baseCamera, filmStock: BuiltInFilmStocks.triX400)
        let expiredParams = ResolvedSimulationParameters.resolve(profile: baseCamera, filmStock: BuiltInFilmStocks.expiredFilm)

        XCTAssertGreaterThan(velviaParams.saturation, portraParams.saturation)
        XCTAssertEqual(triXParams.monochromeWeight, 1.0, accuracy: 0.001)
        XCTAssertGreaterThan(expiredParams.lightLeakIntensity, 0.2)
    }

    func testFujifilmRecipeParametersAffectResolvedSimulationParameters() {
        let base = BuiltInCameraProfiles.x100Vintage

        var settingsA = FujifilmRecipeSettings(
            filmSimulation: .classicChrome,
            dynamicRange: .dr400,
            highlightTone: -1.5,
            shadowTone: 2.0,
            color: 2.0,
            sharpnessStep: 1.0,
            highISONoiseReduction: -2.0,
            clarity: 3.0,
            grainStrength: .strong,
            grainSize: .large,
            colorChromeEffect: .strong,
            colorChromeFXBlue: .weak,
            whiteBalancePreset: .daylight,
            customKelvin: 5600,
            wbShiftRed: 4,
            wbShiftBlue: -5,
            lightLeakIntensity: 0.2,
            simulatedApertureF: 1.4
        )
        var recipeA = CameraRecipe.baseline(from: base, name: "Recipe A")
        recipeA.fujifilmSettings = settingsA

        settingsA.filmSimulation = .acros
        settingsA.dynamicRange = .dr100
        settingsA.colorChromeEffect = .off
        settingsA.grainStrength = .off
        settingsA.wbShiftRed = -4
        settingsA.wbShiftBlue = 5
        var recipeB = CameraRecipe.baseline(from: base, name: "Recipe B")
        recipeB.fujifilmSettings = settingsA

        let paramsA = ResolvedSimulationParameters.resolve(profile: base, recipe: recipeA)
        let paramsB = ResolvedSimulationParameters.resolve(profile: base, recipe: recipeB)

        XCTAssertEqual(paramsA.highlightTone, -1.5, accuracy: 0.001)
        XCTAssertEqual(paramsA.shadowTone, 2.0, accuracy: 0.001)
        XCTAssertEqual(paramsA.colorChromeStrength, 1.0, accuracy: 0.001)
        XCTAssertEqual(paramsA.colorChromeBlueStrength, 0.5, accuracy: 0.001)
        XCTAssertGreaterThan(paramsA.clarity, 0.5)
        XCTAssertGreaterThan(paramsA.filmGrainIntensity, 0.5)
        XCTAssertGreaterThan(paramsA.wbGainR, paramsB.wbGainR)
        XCTAssertGreaterThan(paramsB.wbGainB, paramsA.wbGainB)
        XCTAssertEqual(paramsB.monochromeWeight, 1.0, accuracy: 0.001)
        XCTAssertEqual(paramsB.filmGrainIntensity, 0.0, accuracy: 0.001)
        XCTAssertGreaterThan(paramsA.highlightRolloff, paramsB.highlightRolloff)
    }

    @MainActor
    func testRecipeJSONExportImportAndSwiftDataPersistencePreservesFujifilmSettings() throws {
        let modelContainer = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = SwiftDataRecipeStore(modelContainer: modelContainer)

        let preset = try XCTUnwrap(BuiltInRecipeCatalog.presets.first)
        let json = try preset.recipe.exportRecipeJSON()
        XCTAssertTrue(json.contains("classicChrome"))

        let imported = try CameraRecipe.importRecipeJSON(json)
        XCTAssertNotEqual(imported.id, preset.recipe.id)
        XCTAssertEqual(imported.fujifilmSettings?.filmSimulation, .classicChrome)
        XCTAssertEqual(imported.fujifilmSettings?.wbShiftRed, 2)
        XCTAssertEqual(imported.fujifilmSettings?.wbShiftBlue, -5)

        try store.upsert(imported)
        let loaded = try XCTUnwrap(try store.recipe(id: imported.id))
        XCTAssertEqual(loaded.fujifilmSettings, imported.fujifilmSettings)
        XCTAssertFalse(loaded.formattedRecipeCard().isEmpty)
    }

    @MainActor
    func testCameraViewModelSwitchesDigitalSimulationsAndAnalogFilmStocksAndEnforcesEntitlements() async {
        let freeVM = CameraViewModel(
            catalogService: CameraCatalogRepository(),
            cameraService: MockCameraCaptureService(),
            entitlementService: ProTestEntitlementService(isPro: false),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )
        await freeVM.refreshEntitlements()

        // Free user can select X100 Vintage and free Classic Chrome simulation
        freeVM.selectCamera(BuiltInCameraProfiles.x100Vintage)
        XCTAssertEqual(freeVM.activeCamera.id, ExtendedCameraID.x100Vintage)
        XCTAssertTrue(freeVM.isDigitalSimulationMode)

        freeVM.selectFilmSimulation(.velviaVivid)
        XCTAssertEqual(freeVM.activeSimulation, .velviaVivid)

        // Pro-only simulation is blocked for Free user
        freeVM.selectFilmSimulation(.classicNegative)
        XCTAssertEqual(freeVM.activeSimulation, .velviaVivid)
        XCTAssertNotNil(freeVM.statusNotice)

        // Free user can load Portra 400 on Classic SLR, while Pro-only CineStill 800T is blocked
        freeVM.selectCamera(BuiltInCameraProfiles.classicSLR)
        freeVM.selectFilmStock(BuiltInFilmStocks.portra400)
        XCTAssertEqual(freeVM.activeFilmStock?.id, BuiltInFilmStockID.portra400)

        freeVM.selectFilmStock(BuiltInFilmStocks.cinestill800T)
        XCTAssertEqual(freeVM.activeFilmStock?.id, BuiltInFilmStockID.portra400)

        // Pro user unlocks everything
        let proVM = CameraViewModel(
            catalogService: CameraCatalogRepository(),
            cameraService: MockCameraCaptureService(),
            entitlementService: ProTestEntitlementService(isPro: true),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )
        await proVM.refreshEntitlements()
        proVM.selectCamera(BuiltInCameraProfiles.xProRange)
        XCTAssertEqual(proVM.activeCamera.id, ExtendedCameraID.xProRange)
        proVM.selectFilmSimulation(.classicNegative)
        XCTAssertEqual(proVM.activeSimulation, .classicNegative)
    }

    func testMetalPipelineRendersDistinctOutputsForFilmSimulationsAndFilmStocks() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal GPU device available in test environment.")
        }

        let engine = CameraSimulationEngine(metalDevice: device)
        guard let portraitScene = CalibrationSceneGenerator.makeCIImage(preset: .daylightPortrait, width: 240, height: 180),
              let goldenScene = CalibrationSceneGenerator.makeCIImage(preset: .goldenHour, width: 240, height: 180) else {
            XCTFail("Failed to build calibration scenes")
            return
        }

        var velviaRecipe = CameraRecipe.baseline(from: BuiltInCameraProfiles.x100Vintage, name: "Velvia")
        velviaRecipe.fujifilmSettings = FujifilmRecipeSettings(filmSimulation: .velviaVivid, colorChromeFXBlue: .strong)

        var acrosRecipe = CameraRecipe.baseline(from: BuiltInCameraProfiles.x100Vintage, name: "ACROS")
        acrosRecipe.fujifilmSettings = FujifilmRecipeSettings(filmSimulation: .acros)

        // Daylight portrait has warm skin & walls (no opposing blue sky cancelling mean R-B),
        // clearly separating vivid color (Velvia) from pure monochrome (ACROS).
        let velviaOut = engine.renderImage(portraitScene, profile: BuiltInCameraProfiles.x100Vintage, recipe: velviaRecipe, mode: .fullResolution, seed: 7)
        let acrosOut = engine.renderImage(portraitScene, profile: BuiltInCameraProfiles.x100Vintage, recipe: acrosRecipe, mode: .fullResolution, seed: 7)

        let vMetrics = CameraPreviewRenderer.analyzeMetrics(of: velviaOut, using: engine.ciContext)
        let aMetrics = CameraPreviewRenderer.analyzeMetrics(of: acrosOut, using: engine.ciContext)

        XCTAssertLessThan(abs(aMetrics.warmthIndex), 0.015, "ACROS monochrome should stay neutral grayscale.")
        XCTAssertGreaterThan(abs(vMetrics.warmthIndex - aMetrics.warmthIndex), 0.05)

        // Film stocks on Classic SLR produce measurably different renders
        let goldOut = engine.renderImage(goldenScene, profile: BuiltInCameraProfiles.classicSLR, filmStock: BuiltInFilmStocks.gold200, mode: .fullResolution, seed: 7)
        let coldOut = engine.renderImage(goldenScene, profile: BuiltInCameraProfiles.classicSLR, filmStock: BuiltInFilmStocks.coldBlue, mode: .fullResolution, seed: 7)
        let gMetrics = CameraPreviewRenderer.analyzeMetrics(of: goldOut, using: engine.ciContext)
        let cMetrics = CameraPreviewRenderer.analyzeMetrics(of: coldOut, using: engine.ciContext)

        XCTAssertGreaterThan(gMetrics.warmthIndex, cMetrics.warmthIndex + 0.05)
    }

    func testPhotoVaultPersistsFilmStockAndSimulationMetadata() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyVaultMetaTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let vault = PhotoFileVault(baseDirectory: tempDir)
        let payload = CapturedPhotoPayload(
            data: Data([0xFF, 0xD8, 0xFF, 0xD9]),
            fileExtension: "jpg",
            pixelWidth: 800,
            pixelHeight: 600,
            exif: PhotoEXIFSummary(focalLengthMM: 35, iso: 400)
        )

        let saved = try await vault.persistCapture(
            originalPayload: payload,
            processedPayload: payload,
            camera: BuiltInCameraProfiles.classicSLR,
            recipe: nil,
            aspectRatio: .threeByTwo,
            saveOriginal: false,
            filmRollID: nil,
            frameNumber: nil,
            filmStock: BuiltInFilmStocks.portra400,
            simulationName: FilmSimulationType.classicChrome.displayName
        )

        XCTAssertEqual(saved.filmStockID, BuiltInFilmStockID.portra400)
        XCTAssertEqual(saved.filmStockName, "Kodak Portra 400")
        XCTAssertEqual(saved.simulationName, "Classic Chrome")
    }
}
