import CoreGraphics
import CoreImage
import Foundation
import GrainyCore
import Metal
import OSLog
import os

/// Serializes full-resolution 12MP–48MP renders to keep peak memory safely bounded on all iPhones.
private actor FullResolutionRenderGate {
    func run<T: Sendable>(_ operation: @Sendable () throws -> T) throws -> T {
        try operation()
    }
}

/// GPU-accelerated, resolution-independent camera simulation engine powering BOTH
/// 60fps live viewfinder previews and full-resolution final captures in Extended Linear Display P3.
public final class CameraSimulationEngine: ImageSimulationServicing, @unchecked Sendable {
    public let isEngineReady: Bool

    public let ciContext: CIContext
    private let hasMetalDevice: Bool
    private let fullResGate = FullResolutionRenderGate()
    private let liveSeedLock = OSAllocatedUnfairLock<UInt32>(initialState: 1)
    private let signposter = OSSignposter(logger: AppLogger.imaging)

    public init(metalDevice: (any MTLDevice)? = MTLCreateSystemDefaultDevice()) {
        let linearP3 = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
            ?? CGColorSpaceCreateDeviceRGB()

        let options: [CIContextOption: Any] = [
            .workingColorSpace: linearP3,
            .workingFormat: CIFormat.RGBAh,
            .cacheIntermediates: false
        ]

        if let metalDevice {
            self.hasMetalDevice = true
            self.isEngineReady = true
            self.ciContext = CIContext(mtlDevice: metalDevice, options: options)
            MetalShaderLibrary.shared.prewarmDefaultDeviceInBackground()
        } else {
            self.hasMetalDevice = false
            self.isEngineReady = false
            self.ciContext = CIContext(options: options)
        }
    }

    // MARK: - Unified Core Image + Metal Pipeline

    /// Real-time 60fps viewfinder entry point. Runs the exact same normalized GPU graph as final export.
    public func simulateLiveFrame(
        _ input: CIImage,
        profile: CameraProfile,
        filmStock: FilmStock? = nil,
        recipe: CameraRecipe? = nil
    ) -> CIImage {
        let nextSeed = liveSeedLock.withLock { counter -> Float in
            counter = (counter &+ 1) % 1024
            return Float(counter) + 1.0
        }
        return renderImage(
            input,
            profile: profile,
            filmStock: filmStock,
            recipe: recipe,
            flashFired: false,
            mode: .livePreview,
            seed: nextSeed
        )
    }

    /// Direct CIImage simulation entry point shared by live preview, Camera Lab, full-res capture, and unit tests.
    public func renderImage(
        _ input: CIImage,
        profile: CameraProfile,
        filmStock: FilmStock? = nil,
        recipe: CameraRecipe? = nil,
        flashFired: Bool = false,
        mode: RenderQualityMode = .fullResolution,
        seed: Float = 17.0
    ) -> CIImage {
        let extent = input.extent
        guard extent.width > 1, extent.height > 1 else { return input }
        guard hasMetalDevice else { return input }

        let params = ResolvedSimulationParameters.resolve(
            profile: profile,
            filmStock: filmStock,
            recipe: recipe,
            flashFired: flashFired
        )

        do {
            return try buildSimulationGraph(
                input: input,
                extent: extent,
                params: params,
                mode: mode,
                seed: seed
            )
        } catch {
            AppLogger.imaging.error("CameraSimulationEngine fallback to source frame: \(error.localizedDescription)")
            return input
        }
    }

    // MARK: - ImageSimulationServicing (Full-Resolution Capture & Export)

    public func renderFinalPhoto(
        from original: CapturedPhotoPayload,
        profile: CameraProfile,
        recipe: CameraRecipe?,
        aspectRatio: AspectRatioPreset,
        dateStampOverride: DateStampStyle? = nil
    ) async throws -> CapturedPhotoPayload {
        try await renderFinalPhoto(
            from: original,
            profile: profile,
            filmStock: nil,
            recipe: recipe,
            aspectRatio: aspectRatio,
            dateStampOverride: dateStampOverride
        )
    }

    public func renderFinalPhoto(
        from original: CapturedPhotoPayload,
        profile: CameraProfile,
        filmStock: FilmStock?,
        recipe: CameraRecipe?,
        aspectRatio: AspectRatioPreset,
        dateStampOverride: DateStampStyle? = nil
    ) async throws -> CapturedPhotoPayload {
        try await fullResGate.run { [self] in
            let signpostID = self.signposter.makeSignpostID()
            let intervalState = self.signposter.beginInterval("FullResPhotoSimulation", id: signpostID)
            defer { self.signposter.endInterval("FullResPhotoSimulation", intervalState) }

            return try autoreleasepool {
                guard let decodedImage = CIImage(
                    data: original.data,
                    options: [.applyOrientationProperty: true]
                ) else {
                    throw GrainyError.photoCaptureFailed(reason: "Unable to decode original capture for simulation.")
                }

                // Deterministic seed derived from capture timestamp so re-renders are reproducible.
                let deterministicSeed = Float(abs(original.capturedAt.timeIntervalSince1970.truncatingRemainder(dividingBy: 997.0))) + 3.0

                let simulated = self.renderImage(
                    decodedImage,
                    profile: profile,
                    filmStock: filmStock,
                    recipe: recipe,
                    flashFired: original.exif.flashFired,
                    mode: .fullResolution,
                    seed: deterministicSeed
                )

                let effectiveDateStamp = dateStampOverride ?? profile.framing.defaultDateStamp
                var framed = FramingAndDateStampStage.crop(simulated, to: aspectRatio)
                framed = FramingAndDateStampStage.applyDateStamp(
                    to: framed,
                    style: effectiveDateStamp,
                    date: original.capturedAt
                )

                let encoded = try FinalPhotoEncoder.encode(
                    ciImage: framed,
                    using: self.ciContext,
                    originalData: original.data,
                    preferredExtension: original.fileExtension,
                    profile: profile,
                    recipe: recipe
                )

                AppLogger.imaging.info(
                    "Simulated final photo with \(profile.displayName, privacy: .public) (\(encoded.pixelWidth)x\(encoded.pixelHeight), flash=\(original.exif.flashFired))"
                )

                return CapturedPhotoPayload(
                    data: encoded.data,
                    fileExtension: encoded.fileExtension,
                    pixelWidth: encoded.pixelWidth,
                    pixelHeight: encoded.pixelHeight,
                    exif: original.exif,
                    capturedAt: original.capturedAt
                )
            }
        }
    }

    // MARK: - Private Multi-Stage GPU Graph Construction

    private func buildSimulationGraph(
        input: CIImage,
        extent: CGRect,
        params: ResolvedSimulationParameters,
        mode: RenderQualityMode,
        seed: Float
    ) throws -> CIImage {
        let shortEdge = Float(min(extent.width, extent.height))

        // Stage 1: Exposure, White Balance, 3x3 Color Matrix, Highlight Roll-Off, Tone Curve, Split Tints, Fade
        var current = try ColorToneProcessorKernel.apply(
            withExtent: extent,
            inputs: [input],
            arguments: ["params": params]
        )

        // Stage 2: Linear-Light Specular Halation & Optical Diffusion Bloom
        current = try HalationAndBloomStage.apply(
            to: current,
            params: params,
            mode: mode
        )

        // Stage 3: Lateral Chromatic Aberration, Peripheral Lens Softness, Direct Flash Falloff, Light Leaks & Vignette
        let caShiftPx = params.chromaticAberrationRatio * shortEdge
        let needsOptics = caShiftPx > 0.05
            || params.edgeSoftness > 0.01
            || params.vignetteIntensity > 0.005
            || params.flashFalloffStrength > 0.01
            || params.lightLeakIntensity > 0.005

        if needsOptics {
            let opticsArgs = LensOpticsArgs(
                fullExtent: extent,
                caMaxShiftPixels: caShiftPx,
                edgeSoftness: params.edgeSoftness,
                vignetteIntensity: params.vignetteIntensity,
                vignetteFalloff: params.vignetteFalloff,
                flashFalloffStrength: params.flashFalloffStrength,
                flashSpecularBoost: params.flashSpecularBoost,
                lightLeakIntensity: params.lightLeakIntensity,
                lightLeakTint: params.lightLeakTint,
                lightLeakSeed: seed
            )
            current = try LensOpticsProcessorKernel.apply(
                withExtent: extent,
                inputs: [current],
                arguments: ["args": opticsArgs]
            )
        }

        // Stage 4: Micro-Contrast Sharpening, Local Clarity & High ISO Noise Reduction
        current = SharpnessStage.apply(
            to: current,
            sharpness: params.sharpness,
            clarity: params.clarity,
            highISONoiseReduction: params.highISONoiseReduction,
            mode: mode
        )

        // Stage 5: Procedural Silver-Halide Film Grain or Early-2000s CCD Sensor Noise (post-optics)
        let activeGrainAmp = max(params.filmGrainIntensity, params.digitalNoiseIntensity)
        if params.grainModel != .none, activeGrainAmp > 0.005 {
            let grainCellPx = max(0.8, params.filmGrainSizeNormalized * shortEdge)
            let grainArgs = GrainNoiseArgs(
                fullExtent: extent,
                grainModel: params.grainModel,
                grainIntensity: params.filmGrainIntensity,
                grainCellPixels: grainCellPx,
                grainRoughness: params.filmGrainRoughness,
                digitalNoiseIntensity: params.digitalNoiseIntensity,
                digitalChromaRatio: params.digitalChromaNoiseRatio,
                seed: seed
            )
            current = try GrainNoiseProcessorKernel.apply(
                withExtent: extent,
                inputs: [current],
                arguments: ["args": grainArgs]
            )
        }

        return current
    }
}
