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
///
/// Rendering is strictly separated into two stages:
/// - Stage A (Technical Color Management): accurate color-space decoding, SDR [0, 1] fidelity,
///   and smooth HDR-to-SDR highlight headroom protection when extended linear peaks exceed 1.0.
/// - Stage B (Creative Film Processing): film simulation, color matrix, tone curve, Color Chrome,
///   bloom/halation, lens optics, sharpness/clarity, and silver-halide/CCD texture.
///   In Normal Mode (or when all creative controls are neutral), Stage B is bypassed completely.
public final class CameraSimulationEngine: ImageSimulationServicing, @unchecked Sendable {
    public struct DiagnosticsPair: Sendable, Equatable {
        public let source: ImageDiagnosticReport
        public let output: ImageDiagnosticReport
    }

    public let isEngineReady: Bool

    public let ciContext: CIContext
    private let hasMetalDevice: Bool
    private let fullResGate = FullResolutionRenderGate()
    private let liveSeedLock = OSAllocatedUnfairLock<UInt32>(initialState: 1)
    private let diagnosticsLock = OSAllocatedUnfairLock<DiagnosticsPair?>(initialState: nil)
    private let signposter = OSSignposter(logger: AppLogger.imaging)

    /// Most recent full-resolution capture diagnostic snapshot (source vs. final output).
    public var latestCaptureDiagnostics: DiagnosticsPair? {
        diagnosticsLock.withLock { $0 }
    }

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

    // MARK: - Stage A: Technical Color Management (Normal Mode Baseline)

    /// Executes ONLY Stage A technical color management with zero creative film effects.
    /// Valid SDR `[0, 1]` pixels pass through mathematically untouched; extended linear peaks `> 1.0`
    /// receive smooth exponential highlight roll-off instead of hard clipping to flat white.
    public func renderNeutralImage(
        _ input: CIImage,
        hdrHeadroom: Float = 1.0
    ) -> CIImage {
        let extent = input.extent
        guard extent.width > 1, extent.height > 1 else { return input }
        guard hasMetalDevice else { return input }

        do {
            return try applyTechnicalColorManagement(
                input: input,
                extent: extent,
                hdrHeadroom: hdrHeadroom
            )
        } catch {
            AppLogger.imaging.error("Technical color management fallback to source frame: \(error.localizedDescription)")
            return input
        }
    }

    // MARK: - Unified Core Image + Metal Pipeline (Stage A + Stage B)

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
        let params = ResolvedSimulationParameters.resolve(
            profile: profile,
            filmStock: filmStock,
            recipe: recipe,
            flashFired: flashFired
        )
        return renderImage(
            input,
            parameters: params,
            hdrHeadroom: 1.0,
            mode: mode,
            seed: seed
        )
    }

    /// Executes separated Stage A (Technical Color Management) followed by optional Stage B
    /// (Creative Image Processing). When `parameters.isCreativeNeutral` is true, Stage B is bypassed entirely.
    public func renderImage(
        _ input: CIImage,
        parameters params: ResolvedSimulationParameters,
        hdrHeadroom: Float = 1.0,
        mode: RenderQualityMode = .fullResolution,
        seed: Float = 17.0
    ) -> CIImage {
        let extent = input.extent
        guard extent.width > 1, extent.height > 1 else { return input }
        guard hasMetalDevice else { return input }

        do {
            // Stage A: Technical Color Management (accurate color space + SDR/HDR headroom guard)
            let technicalBase = try applyTechnicalColorManagement(
                input: input,
                extent: extent,
                hdrHeadroom: hdrHeadroom
            )

            // Bypass Stage B completely for strictly neutral / Normal Mode baseline
            if params.isCreativeNeutral {
                return technicalBase
            }

            // Stage B: Creative Film Processing applied cleanly on top of the technically calibrated base
            return try buildCreativeSimulationGraph(
                input: technicalBase,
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

    public func renderNormalFinalPhoto(
        from original: CapturedPhotoPayload,
        aspectRatio: AspectRatioPreset,
        dateStampOverride: DateStampStyle? = nil
    ) async throws -> CapturedPhotoPayload {
        try await fullResGate.run { [self] in
            let signpostID = self.signposter.makeSignpostID()
            let intervalState = self.signposter.beginInterval("FullResNormalCapture", id: signpostID)
            defer { self.signposter.endInterval("FullResNormalCapture", intervalState) }

            return try autoreleasepool {
                let inspection = ImagePipelineDiagnostics.inspectEncodedData(original.data)
                // Decode strictly as SDR (do not set .expandToHDR: true) so Apple HDR gain maps
                // cannot push SDR Display P3 rendering into over-bright clipped highlights.
                guard let decodedImage = CIImage(
                    data: original.data,
                    options: [.applyOrientationProperty: true]
                ) else {
                    throw GrainyError.photoCaptureFailed(reason: "Unable to decode original capture for Normal mode.")
                }

                let sourceReport = ImagePipelineDiagnostics.analyze(
                    ciImage: decodedImage,
                    using: self.ciContext,
                    stageName: "NormalSource",
                    sourceInspection: inspection,
                    exif: original.exif,
                    whiteBalanceKelvin: 5500,
                    appliedExposureEV: 0.0,
                    appliedToneMapping: "none",
                    isNormalModeBypass: true
                )

                // Engage smooth HDR-to-SDR shoulder only if decoded linear peaks genuinely exceed SDR 1.0
                let effectiveHeadroom: Float = sourceReport.maxLinearChannel > 1.02
                    ? Float(min(sourceReport.maxLinearChannel, 8.0))
                    : 1.0
                let toneMapLabel = effectiveHeadroom > 1.01
                    ? String(format: "technical_hdr_shoulder(%.2f)", effectiveHeadroom)
                    : "sdr_exact_passthrough"

                let neutralImage = self.renderNeutralImage(decodedImage, hdrHeadroom: effectiveHeadroom)

                let effectiveDateStamp = dateStampOverride ?? .none
                var framed = FramingAndDateStampStage.crop(neutralImage, to: aspectRatio)
                framed = FramingAndDateStampStage.applyDateStamp(
                    to: framed,
                    style: effectiveDateStamp,
                    date: original.capturedAt
                )

                let outputReport = ImagePipelineDiagnostics.analyze(
                    ciImage: framed,
                    using: self.ciContext,
                    stageName: "NormalOutput",
                    sourceInspection: inspection,
                    exif: original.exif,
                    whiteBalanceKelvin: 5500,
                    appliedExposureEV: 0.0,
                    appliedToneMapping: toneMapLabel,
                    isNormalModeBypass: true
                )
                ImagePipelineDiagnostics.log(sourceReport)
                ImagePipelineDiagnostics.log(outputReport)
                self.diagnosticsLock.withLock {
                    $0 = DiagnosticsPair(source: sourceReport, output: outputReport)
                }

                let encoded = try FinalPhotoEncoder.encode(
                    ciImage: framed,
                    using: self.ciContext,
                    originalData: original.data,
                    preferredExtension: original.fileExtension,
                    profile: nil,
                    recipe: nil,
                    isNormalMode: true
                )

                AppLogger.imaging.info(
                    "Rendered Normal (Neutral) photo (\(encoded.pixelWidth)x\(encoded.pixelHeight), toneMap=\(toneMapLabel, privacy: .public), hiClip=\(outputReport.highlightClippedPercent, format: .fixed(precision: 2))%)"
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
                let inspection = ImagePipelineDiagnostics.inspectEncodedData(original.data)
                // Decode strictly as SDR (do not expand HDR gain map into SDR Display P3 processing).
                guard let decodedImage = CIImage(
                    data: original.data,
                    options: [.applyOrientationProperty: true]
                ) else {
                    throw GrainyError.photoCaptureFailed(reason: "Unable to decode original capture for simulation.")
                }

                let resolvedParams = ResolvedSimulationParameters.resolve(
                    profile: profile,
                    filmStock: filmStock,
                    recipe: recipe,
                    flashFired: original.exif.flashFired
                )

                let sourceReport = ImagePipelineDiagnostics.analyze(
                    ciImage: decodedImage,
                    using: self.ciContext,
                    stageName: "CreativeSource",
                    sourceInspection: inspection,
                    exif: original.exif,
                    whiteBalanceKelvin: resolvedParams.whiteBalanceKelvin,
                    appliedExposureEV: 0.0,
                    appliedToneMapping: "none",
                    isNormalModeBypass: false
                )

                let effectiveHeadroom: Float = sourceReport.maxLinearChannel > 1.02
                    ? Float(min(sourceReport.maxLinearChannel, 8.0))
                    : 1.0

                // Deterministic seed derived from capture timestamp so re-renders are reproducible.
                let deterministicSeed = Float(abs(original.capturedAt.timeIntervalSince1970.truncatingRemainder(dividingBy: 997.0))) + 3.0

                let simulated = self.renderImage(
                    decodedImage,
                    parameters: resolvedParams,
                    hdrHeadroom: effectiveHeadroom,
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

                let toneMapLabel = resolvedParams.isCreativeNeutral
                    ? "neutral_bypass"
                    : "film_shoulder(rolloff=\(String(format: "%.2f", resolvedParams.highlightRolloff)))"

                let outputReport = ImagePipelineDiagnostics.analyze(
                    ciImage: framed,
                    using: self.ciContext,
                    stageName: "CreativeOutput(\(profile.displayName))",
                    sourceInspection: inspection,
                    exif: original.exif,
                    whiteBalanceKelvin: resolvedParams.whiteBalanceKelvin,
                    appliedExposureEV: resolvedParams.exposureEV,
                    appliedToneMapping: toneMapLabel,
                    isNormalModeBypass: resolvedParams.isCreativeNeutral
                )
                ImagePipelineDiagnostics.log(sourceReport)
                ImagePipelineDiagnostics.log(outputReport)
                self.diagnosticsLock.withLock {
                    $0 = DiagnosticsPair(source: sourceReport, output: outputReport)
                }

                let encoded = try FinalPhotoEncoder.encode(
                    ciImage: framed,
                    using: self.ciContext,
                    originalData: original.data,
                    preferredExtension: original.fileExtension,
                    profile: profile,
                    recipe: recipe,
                    isNormalMode: false
                )

                AppLogger.imaging.info(
                    "Simulated final photo with \(profile.displayName, privacy: .public) (\(encoded.pixelWidth)x\(encoded.pixelHeight), flash=\(original.exif.flashFired), avgLuma=\(outputReport.averageLuminance, format: .fixed(precision: 3)), hiClip=\(outputReport.highlightClippedPercent, format: .fixed(precision: 2))%)"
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

    // MARK: - Private Stage A (Technical) & Stage B (Creative) GPU Graph Construction

    private func applyTechnicalColorManagement(
        input: CIImage,
        extent: CGRect,
        hdrHeadroom: Float
    ) throws -> CIImage {
        try TechnicalSDRGuardProcessorKernel.apply(
            withExtent: extent,
            inputs: [input],
            arguments: ["hdrHeadroom": hdrHeadroom]
        )
    }

    private func buildCreativeSimulationGraph(
        input: CIImage,
        extent: CGRect,
        params: ResolvedSimulationParameters,
        mode: RenderQualityMode,
        seed: Float
    ) throws -> CIImage {
        let shortEdge = Float(min(extent.width, extent.height))

        // Creative Stage 1: Exposure, White Balance, 3x3 Color Matrix, Highlight Roll-Off, Tone Curve, Split Tints, Fade
        var current = try ColorToneProcessorKernel.apply(
            withExtent: extent,
            inputs: [input],
            arguments: ["params": params]
        )

        // Creative Stage 2: Highlight-Preserving Linear Specular Halation & Optical Diffusion Bloom
        current = try HalationAndBloomStage.apply(
            to: current,
            params: params,
            mode: mode
        )

        // Creative Stage 3: Lateral Chromatic Aberration, Peripheral Lens Softness, Direct Flash Falloff, Light Leaks & Vignette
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

        // Creative Stage 4: Micro-Contrast Sharpening, Local Clarity & High ISO Noise Reduction
        current = SharpnessStage.apply(
            to: current,
            sharpness: params.sharpness,
            clarity: params.clarity,
            highISONoiseReduction: params.highISONoiseReduction,
            mode: mode
        )

        // Creative Stage 5: Procedural Silver-Halide Film Grain or Early-2000s CCD Sensor Noise (post-optics)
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
