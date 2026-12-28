import Foundation
import GrainyCore
import Observation

/// Coordinates cached GPU-rendered sample previews across cameras, independent film stocks,
/// Fujifilm-inspired film simulations, and recipe cards. Contains zero CoreImage or Metal imports.
@Observable
@MainActor
public final class CalibrationViewModel {
    private let catalogService: any CameraCatalogServicing
    private let previewRenderer: (any CameraPreviewRendering)?

    public var selectedScene: CalibrationSceneKind = .goldenHour
    public private(set) var launchCameras: [CameraProfile]
    public private(set) var originalImageData: Data? = nil
    public private(set) var simulatedImagesByCameraID: [String: Data] = [:]
    public private(set) var filmStockImagesByID: [String: Data] = [:]
    public private(set) var simulationImagesByType: [FilmSimulationType: Data] = [:]
    public private(set) var recipeImagesByID: [String: Data] = [:]
    public private(set) var isRendering: Bool = false

    public init(
        catalogService: any CameraCatalogServicing,
        previewRenderer: (any CameraPreviewRendering)?
    ) {
        self.catalogService = catalogService
        self.previewRenderer = previewRenderer
        self.launchCameras = catalogService.allProfiles()
    }

    public func loadCurrentScene() async {
        guard let renderer = previewRenderer else { return }
        isRendering = true
        let scene = selectedScene
        let cameras = launchCameras

        let original = await renderer.renderOriginalPreview(scene: scene)
        var renderedMap: [String: Data] = [:]
        for camera in cameras {
            if let data = await renderer.renderSimulatedPreview(profile: camera, scene: scene) {
                renderedMap[camera.id] = data
            }
        }

        // Guard against stale async completion if user switched scenes mid-render
        guard selectedScene == scene else { return }
        originalImageData = original
        simulatedImagesByCameraID = renderedMap
        isRendering = false
    }

    public func loadPreviewIfNeeded(for profile: CameraProfile, scene: CalibrationSceneKind? = nil) async {
        guard let renderer = previewRenderer else { return }
        let targetScene = scene ?? selectedScene
        if targetScene == selectedScene, simulatedImagesByCameraID[profile.id] != nil { return }
        if let data = await renderer.renderSimulatedPreview(profile: profile, scene: targetScene) {
            if targetScene == selectedScene {
                simulatedImagesByCameraID[profile.id] = data
            }
        }
    }

    public func renderPreview(for profile: CameraProfile, scene: CalibrationSceneKind) async -> Data? {
        guard let renderer = previewRenderer else { return nil }
        return await renderer.renderSimulatedPreview(profile: profile, scene: scene)
    }

    public func loadFilmStockPreviewsIfNeeded() async {
        guard let renderer = previewRenderer else { return }
        let stocks = catalogService.allFilmStocks()
        let neutralBody = catalogService.allProfiles().first(where: { $0.experience.bodyStyle == .classicSLR })
            ?? catalogService.defaultProfile()
        let scene = selectedScene

        for stock in stocks {
            if filmStockImagesByID[stock.id] != nil { continue }
            if let data = await renderer.renderFilmStockPreview(stock: stock, baseProfile: neutralBody, scene: scene) {
                filmStockImagesByID[stock.id] = data
            }
        }
    }

    public func loadSimulationPreviewsIfNeeded() async {
        guard let renderer = previewRenderer else { return }
        let digitalBody = catalogService.allProfiles().first(where: { $0.experience.supportsFilmSimulations })
            ?? catalogService.defaultProfile()
        let scene = selectedScene

        for sim in FilmSimulationType.allCases {
            if simulationImagesByType[sim] != nil { continue }
            if let data = await renderer.renderSimulationPreview(simulation: sim, baseProfile: digitalBody, scene: scene) {
                simulationImagesByType[sim] = data
            }
        }
    }

    public func loadRecipePreviewsIfNeeded() async {
        guard let renderer = previewRenderer else { return }
        let presets = catalogService.builtInRecipePresets()
        let scene = selectedScene

        for preset in presets {
            if recipeImagesByID[preset.id] != nil { continue }
            let base = catalogService.profile(for: preset.recipe.baseCameraID) ?? catalogService.defaultProfile()
            if let data = await renderer.renderRecipePreview(recipe: preset.recipe, baseProfile: base, scene: scene) {
                recipeImagesByID[preset.id] = data
            }
        }
    }

    public func selectScene(_ scene: CalibrationSceneKind) {
        guard selectedScene != scene else { return }
        selectedScene = scene
        filmStockImagesByID.removeAll()
        simulationImagesByType.removeAll()
        recipeImagesByID.removeAll()
        Task { await loadCurrentScene() }
    }
}
