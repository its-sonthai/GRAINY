import CoreImage
import Foundation
import GrainyCamera
import GrainyCore
import GrainyImaging

/// Connects CameraSimulationEngine into GrainyCamera's LiveFrameFiltering seam at the app composition root,
/// keeping GrainyCamera and GrainyImaging independently reusable with zero cyclic package dependencies.
public final class SimulationLiveFrameAdapter: LiveFrameFiltering {
    private let engine: CameraSimulationEngine

    public init(engine: CameraSimulationEngine) {
        self.engine = engine
    }

    public func renderNormalLiveFrame(_ input: CIImage) -> CIImage {
        engine.renderNeutralImage(input)
    }

    public func renderLiveFrame(
        _ input: CIImage,
        profile: CameraProfile,
        recipe: CameraRecipe?
    ) -> CIImage {
        engine.simulateLiveFrame(input, profile: profile, filmStock: nil, recipe: recipe)
    }

    public func renderLiveFrame(
        _ input: CIImage,
        profile: CameraProfile,
        filmStock: FilmStock?,
        recipe: CameraRecipe?
    ) -> CIImage {
        engine.simulateLiveFrame(input, profile: profile, filmStock: filmStock, recipe: recipe)
    }

    public func renderLiveFrame(
        _ input: CIImage,
        profile: CameraProfile,
        filmStock: FilmStock?,
        recipe: CameraRecipe?,
        lensAttachment: OpticalLensAttachment,
        customLUTURL: URL?,
        customLUTStrength: Float
    ) -> CIImage {
        engine.simulateLiveFrame(
            input,
            profile: profile,
            filmStock: filmStock,
            recipe: recipe,
            lensAttachment: lensAttachment,
            customLUTURL: customLUTURL,
            customLUTStrength: customLUTStrength
        )
    }
}

/// Bridges GrainyImaging's GPU CameraPreviewRenderer to GrainyCore's CameraPreviewRendering protocol
/// so SwiftUI Views and ViewModels remain decoupled from CoreImage and Metal.
public final class GPUCameraPreviewAdapter: CameraPreviewRendering {
    private let renderer: CameraPreviewRenderer

    public init(engine: CameraSimulationEngine) {
        self.renderer = CameraPreviewRenderer(engine: engine)
    }

    public func setCustomScenePhotoData(_ data: Data, for scene: CalibrationSceneKind) {
        renderer.setCustomScenePhotoData(data, for: mapPreset(scene))
    }

    public func renderOriginalPreview(scene: CalibrationSceneKind) async -> Data? {
        await renderer.renderOriginalSceneData(preset: mapPreset(scene))
    }

    public func renderSimulatedPreview(profile: CameraProfile, scene: CalibrationSceneKind) async -> Data? {
        await renderer.renderCameraPreviewData(
            profile: profile,
            preset: mapPreset(scene),
            includeDateStamp: true
        )
    }

    public func renderFilmStockPreview(stock: FilmStock, baseProfile: CameraProfile, scene: CalibrationSceneKind) async -> Data? {
        await renderer.renderFilmStockPreviewData(
            stock: stock,
            baseProfile: baseProfile,
            preset: mapPreset(scene)
        )
    }

    public func renderSimulationPreview(simulation: FilmSimulationType, baseProfile: CameraProfile, scene: CalibrationSceneKind) async -> Data? {
        await renderer.renderSimulationPreviewData(
            simulation: simulation,
            baseProfile: baseProfile,
            preset: mapPreset(scene)
        )
    }

    public func renderRecipePreview(recipe: CameraRecipe, baseProfile: CameraProfile, scene: CalibrationSceneKind) async -> Data? {
        await renderer.renderRecipeCardPreviewData(
            recipe: recipe,
            baseProfile: baseProfile,
            preset: mapPreset(scene)
        )
    }

    public func renderLabOriginal(sourceImageData: Data?, fallbackScene: CalibrationSceneKind) async -> Data? {
        await renderer.renderLabOriginalData(
            sourceImageData: sourceImageData,
            fallbackPreset: mapPreset(fallbackScene)
        )
    }

    public func renderLabPreview(
        sourceImageData: Data?,
        fallbackScene: CalibrationSceneKind,
        profile: CameraProfile,
        recipe: CameraRecipe
    ) async -> Data? {
        await renderer.renderLabPreviewData(
            sourceImageData: sourceImageData,
            fallbackPreset: mapPreset(fallbackScene),
            profile: profile,
            recipe: recipe
        )
    }

    private func mapPreset(_ kind: CalibrationSceneKind) -> CalibrationScenePreset {
        switch kind {
        case .daylightPortrait: .daylightPortrait
        case .goldenHour: .goldenHour
        case .directFlashIndoor: .directFlashIndoor
        case .nightNeon: .nightNeon
        }
    }
}
