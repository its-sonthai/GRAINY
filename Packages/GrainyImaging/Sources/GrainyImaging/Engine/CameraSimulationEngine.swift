import AVFoundation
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
        recipe: CameraRecipe? = nil,
        lensAttachment: OpticalLensAttachment = .standard,
        customLUTURL: URL? = nil,
        customLUTStrength: Float = 0.0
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
            lensAttachment: lensAttachment,
            customLUTURL: customLUTURL,
            customLUTStrength: customLUTStrength,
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
        lensAttachment: OpticalLensAttachment = .standard,
        customLUTURL: URL? = nil,
        customLUTStrength: Float = 0.0,
        mode: RenderQualityMode = .fullResolution,
        seed: Float = 17.0
    ) -> CIImage {
        let params = ResolvedSimulationParameters.resolve(
            profile: profile,
            filmStock: filmStock,
            recipe: recipe,
            flashFired: flashFired,
            lensAttachment: lensAttachment,
            customLUTURL: customLUTURL,
            customLUTStrength: customLUTStrength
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
        try await renderStyledFinalPhoto(
            from: original,
            profile: profile,
            filmStock: filmStock,
            recipe: recipe,
            aspectRatio: aspectRatio,
            dateStampOverride: dateStampOverride,
            options: .default,
            isNormalMode: false
        )
    }

    public func renderStyledFinalPhoto(
        from original: CapturedPhotoPayload,
        profile: CameraProfile,
        filmStock: FilmStock?,
        recipe: CameraRecipe?,
        aspectRatio: AspectRatioPreset,
        dateStampOverride: DateStampStyle?,
        options: CaptureRenderOptions,
        isNormalMode: Bool
    ) async throws -> CapturedPhotoPayload {
        let styledPhotoPayload = try await fullResGate.run { [self] in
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

                let resolvedParams: ResolvedSimulationParameters = if isNormalMode {
                    .neutral
                } else {
                    ResolvedSimulationParameters.resolve(
                        profile: profile,
                        filmStock: filmStock,
                        recipe: recipe,
                        flashFired: original.exif.flashFired,
                        lensAttachment: options.lensAttachment,
                        customLUTURL: options.customLUTURL,
                        customLUTStrength: options.customLUTStrength
                    )
                }

                let sourceReport = ImagePipelineDiagnostics.analyze(
                    ciImage: decodedImage,
                    using: self.ciContext,
                    stageName: isNormalMode ? "NormalSource" : "CreativeSource",
                    sourceInspection: inspection,
                    exif: original.exif,
                    whiteBalanceKelvin: resolvedParams.whiteBalanceKelvin,
                    appliedExposureEV: 0.0,
                    appliedToneMapping: "none",
                    isNormalModeBypass: isNormalMode
                )

                let effectiveHeadroom: Float = sourceReport.maxLinearChannel > 1.02
                    ? Float(min(sourceReport.maxLinearChannel, 8.0))
                    : 1.0

                // Deterministic seed derived from capture timestamp so re-renders are reproducible.
                let deterministicSeed = Float(abs(original.capturedAt.timeIntervalSince1970.truncatingRemainder(dividingBy: 997.0))) + 3.0

                let simulated: CIImage = if isNormalMode {
                    self.renderNeutralImage(decodedImage, hdrHeadroom: effectiveHeadroom)
                } else {
                    self.renderImage(
                        decodedImage,
                        parameters: resolvedParams,
                        hdrHeadroom: effectiveHeadroom,
                        mode: .fullResolution,
                        seed: deterministicSeed
                    )
                }

                let effectiveDateStamp = dateStampOverride ?? (isNormalMode ? .none : profile.framing.defaultDateStamp)
                var framed = FramingAndDateStampStage.crop(simulated, to: aspectRatio)
                framed = FramingAndDateStampStage.applyDateStamp(
                    to: framed,
                    style: effectiveDateStamp,
                    date: original.capturedAt,
                    format: options.dateStampFormat,
                    position: options.dateStampPosition
                )
                if !isNormalMode, options.instantFrame != .none {
                    let caption = "\(profile.displayName) · \(options.dateStampFormat.format(original.capturedAt))"
                    framed = FramingAndDateStampStage.applyInstantFrame(
                        to: framed,
                        style: options.instantFrame,
                        caption: caption
                    )
                }

                let toneMapLabel = (isNormalMode || resolvedParams.isCreativeNeutral)
                    ? "neutral_bypass"
                    : "film_shoulder(rolloff=\(String(format: "%.2f", resolvedParams.highlightRolloff)))"

                let outputReport = ImagePipelineDiagnostics.analyze(
                    ciImage: framed,
                    using: self.ciContext,
                    stageName: isNormalMode ? "NormalOutput" : "CreativeOutput(\(profile.displayName))",
                    sourceInspection: inspection,
                    exif: original.exif,
                    whiteBalanceKelvin: resolvedParams.whiteBalanceKelvin,
                    appliedExposureEV: resolvedParams.exposureEV,
                    appliedToneMapping: toneMapLabel,
                    isNormalModeBypass: isNormalMode || resolvedParams.isCreativeNeutral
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
                    profile: isNormalMode ? nil : profile,
                    recipe: isNormalMode ? nil : recipe,
                    isNormalMode: isNormalMode
                )

                AppLogger.imaging.info(
                    "Simulated final photo with \((isNormalMode ? "NORMAL" : profile.displayName), privacy: .public) (\(encoded.pixelWidth)x\(encoded.pixelHeight), lens=\(options.lensAttachment.shortCode, privacy: .public), frame=\(options.instantFrame.shortCode, privacy: .public), hiClip=\(outputReport.highlightClippedPercent, format: .fixed(precision: 2))%)"
                )

                return CapturedPhotoPayload(
                    data: encoded.data,
                    fileExtension: encoded.fileExtension,
                    pixelWidth: encoded.pixelWidth,
                    pixelHeight: encoded.pixelHeight,
                    exif: original.exif,
                    capturedAt: original.capturedAt,
                    livePhotoMovieURL: original.livePhotoMovieURL
                )
            }
        }

        // If a Live Photo companion movie was captured, grade it asynchronously through the same Metal pipeline.
        if let inputMovieURL = original.livePhotoMovieURL, !isNormalMode {
            let gradedMovieURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("grainy_live_\(UUID().uuidString).mov")
            if let exportedURL = try? await renderLivePhotoVideo(
                inputURL: inputMovieURL,
                outputURL: gradedMovieURL,
                profile: profile,
                filmStock: filmStock,
                recipe: recipe,
                lensAttachment: options.lensAttachment,
                customLUTURL: options.customLUTURL,
                customLUTStrength: options.customLUTStrength,
                isNormalMode: false
            ) {
                try? FileManager.default.removeItem(at: inputMovieURL)
                return CapturedPhotoPayload(
                    data: styledPhotoPayload.data,
                    fileExtension: styledPhotoPayload.fileExtension,
                    pixelWidth: styledPhotoPayload.pixelWidth,
                    pixelHeight: styledPhotoPayload.pixelHeight,
                    exif: styledPhotoPayload.exif,
                    capturedAt: styledPhotoPayload.capturedAt,
                    livePhotoMovieURL: exportedURL
                )
            }
        }

        return styledPhotoPayload
    }

    /// Composites two raw sensor frames into an authentic film Double Exposure payload in Extended Linear Display P3
    /// (aligning aspect ratios cleanly and applying optical film-strip Screen, Lighten, or Soft Light compositing).
    public func blendDoubleExposure(
        firstFrame: CapturedPhotoPayload,
        secondFrame: CapturedPhotoPayload,
        blendMode: DoubleExposureBlendMode
    ) async throws -> CapturedPhotoPayload {
        try await fullResGate.run { [self] in
            autoreleasepool {
                guard let img1 = CIImage(data: firstFrame.data, options: [.applyOrientationProperty: true]),
                      let img2 = CIImage(data: secondFrame.data, options: [.applyOrientationProperty: true]) else {
                    return secondFrame
                }

                let targetExtent = img2.extent
                let ext1 = img1.extent
                guard targetExtent.width > 1, targetExtent.height > 1, ext1.width > 1, ext1.height > 1 else {
                    return secondFrame
                }

                // Aspect-fill align Frame 1 onto Frame 2's canvas
                let scale = max(targetExtent.width / ext1.width, targetExtent.height / ext1.height)
                let scaledW = ext1.width * scale
                let scaledH = ext1.height * scale
                let dx = targetExtent.origin.x + (targetExtent.width - scaledW) * 0.5 - ext1.origin.x * scale
                let dy = targetExtent.origin.y + (targetExtent.height - scaledH) * 0.5 - ext1.origin.y * scale
                let alignedFirst = img1
                    .transformed(by: CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale))
                    .cropped(to: targetExtent)

                // Softly attenuate each frame's exposure slightly in Screen mode just like real 35mm double-exposed silver halide
                let preparedFirst: CIImage
                let preparedSecond: CIImage
                let filterName: String
                switch blendMode {
                case .screen:
                    preparedFirst = alignedFirst.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: -0.45])
                    preparedSecond = img2.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: -0.45])
                    filterName = "CIScreenBlendMode"
                case .lighten:
                    preparedFirst = alignedFirst
                    preparedSecond = img2
                    filterName = "CILightenBlendMode"
                case .softBlend:
                    preparedFirst = alignedFirst
                    preparedSecond = img2
                    filterName = "CISoftLightBlendMode"
                }

                let composited = preparedSecond
                    .applyingFilter(filterName, parameters: [kCIInputBackgroundImageKey: preparedFirst])
                    .cropped(to: targetExtent)

                guard let encoded = try? FinalPhotoEncoder.encode(
                    ciImage: composited,
                    using: self.ciContext,
                    originalData: secondFrame.data,
                    preferredExtension: secondFrame.fileExtension,
                    profile: nil,
                    recipe: nil,
                    isNormalMode: true
                ) else {
                    return secondFrame
                }

                return CapturedPhotoPayload(
                    data: encoded.data,
                    fileExtension: encoded.fileExtension,
                    pixelWidth: encoded.pixelWidth,
                    pixelHeight: encoded.pixelHeight,
                    exif: secondFrame.exif,
                    capturedAt: secondFrame.capturedAt
                )
            }
        }
    }

    /// Grades a Live Photo companion `.mov` video through the unified Metal GPU pipeline so motion frames
    /// match the still photograph's color science and optical lens attachment.
    public func renderLivePhotoVideo(
        inputURL: URL,
        outputURL: URL,
        profile: CameraProfile,
        filmStock: FilmStock? = nil,
        recipe: CameraRecipe? = nil,
        lensAttachment: OpticalLensAttachment = .standard,
        customLUTURL: URL? = nil,
        customLUTStrength: Float = 0.0,
        isNormalMode: Bool = false
    ) async throws -> URL {
        let asset = AVURLAsset(url: inputURL)
        let params: ResolvedSimulationParameters = if isNormalMode {
            .neutral
        } else {
            ResolvedSimulationParameters.resolve(
                profile: profile,
                filmStock: filmStock,
                recipe: recipe,
                flashFired: false,
                lensAttachment: lensAttachment,
                customLUTURL: customLUTURL,
                customLUTStrength: customLUTStrength
            )
        }

        let engineRef = self
        let composition = try await AVMutableVideoComposition.videoComposition(
            with: asset,
            applyingCIFiltersWithHandler: { request in
                let source = request.sourceImage.clampedToExtent()
                let rendered: CIImage = if isNormalMode || params.isCreativeNeutral {
                    engineRef.renderNeutralImage(source)
                } else {
                    engineRef.renderImage(
                        source,
                        parameters: params,
                        mode: .livePreview,
                        seed: Float(request.compositionTime.seconds * 30.0) + 7.0
                    )
                }
                request.finish(with: rendered.cropped(to: request.sourceImage.extent), context: engineRef.ciContext)
            }
        )

        if FileManager.default.fileExists(atPath: outputURL.path) {
            try? FileManager.default.removeItem(at: outputURL)
        }

        guard let exportSession = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw GrainyError.photoCaptureFailed(reason: "Unable to create Live Photo video export session.")
        }
        exportSession.videoComposition = composition
        exportSession.shouldOptimizeForNetworkUse = false

        if #available(iOS 18.0, *) {
            try await exportSession.export(to: outputURL, as: .mov)
            return outputURL
        } else {
            exportSession.outputURL = outputURL
            exportSession.outputFileType = .mov
            await exportSession.export()
            if exportSession.status == .completed {
                return outputURL
            }
            throw GrainyError.photoCaptureFailed(
                reason: exportSession.error?.localizedDescription ?? "Live Photo video grading failed."
            )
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

        // Creative Stage 1B: Optional User-Imported 3D .cube LUT Grading
        if let lutURL = params.customLUTURL, params.customLUTStrength > 0.005 {
            if let lutGraded = try? LUT3DProcessorKernel.apply(
                withExtent: extent,
                inputs: [current],
                arguments: ["args": LUT3DArgs(lutURL: lutURL, strength: params.customLUTStrength)]
            ) {
                current = lutGraded
            }
        }

        // Creative Stage 2: Highlight-Preserving Linear Specular Halation & Optical Diffusion Bloom
        current = try HalationAndBloomStage.apply(
            to: current,
            params: params,
            mode: mode
        )

        // Creative Stage 3: Fisheye / Barrel Distortion, Starlight Cross Flare, Lateral CA, Peripheral Softness, Flash Falloff, Light Leaks & Vignette
        let caShiftPx = params.chromaticAberrationRatio * shortEdge
        let needsOptics = caShiftPx > 0.05
            || params.edgeSoftness > 0.01
            || params.vignetteIntensity > 0.005
            || params.flashFalloffStrength > 0.01
            || params.lightLeakIntensity > 0.005
            || params.fisheyeMode > 0
            || abs(params.barrelDistortion) > 0.005
            || params.starlightIntensity > 0.01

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
                lightLeakSeed: seed,
                fisheyeMode: params.fisheyeMode,
                barrelDistortion: params.barrelDistortion,
                starlightIntensity: params.starlightIntensity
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

        // Creative Stage 5: Procedural Silver-Halide Film Grain, CCD Noise & Emulsion Artifacts (post-optics)
        let activeGrainAmp = max(params.filmGrainIntensity, params.digitalNoiseIntensity)
        let hasArtifacts = params.dustAmount > 0.002
            || params.scratchAmount > 0.002
            || params.paperTextureAmount > 0.002
            || params.chemicalIrregularity > 0.002
        if (params.grainModel != .none && activeGrainAmp > 0.005) || hasArtifacts {
            let grainCellPx = max(0.8, params.filmGrainSizeNormalized * shortEdge)
            let grainArgs = GrainNoiseArgs(
                fullExtent: extent,
                grainModel: activeGrainAmp > 0.005 ? params.grainModel : .none,
                grainIntensity: params.filmGrainIntensity,
                grainCellPixels: grainCellPx,
                grainRoughness: params.filmGrainRoughness,
                digitalNoiseIntensity: params.digitalNoiseIntensity,
                digitalChromaRatio: params.digitalChromaNoiseRatio,
                seed: seed,
                dustAmount: params.dustAmount,
                scratchAmount: params.scratchAmount,
                paperTextureAmount: params.paperTextureAmount,
                chemicalIrregularity: params.chemicalIrregularity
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
