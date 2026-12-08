import Foundation
import GrainyCore
import Observation

/// Coordinates live GPU-rendered previews across the 5 launch cameras for side-by-side calibration
/// comparison and camera switcher swatches. Contains zero CoreImage or Metal imports.
@Observable
@MainActor
public final class CalibrationViewModel {
    private let catalogService: any CameraCatalogServicing
    private let previewRenderer: (any CameraPreviewRendering)?

    public var selectedScene: CalibrationSceneKind = .goldenHour
    public private(set) var launchCameras: [CameraProfile]
    public private(set) var originalImageData: Data? = nil
    public private(set) var simulatedImagesByCameraID: [String: Data] = [:]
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

    public func selectScene(_ scene: CalibrationSceneKind) {
        guard selectedScene != scene else { return }
        selectedScene = scene
        Task { await loadCurrentScene() }
    }
}
