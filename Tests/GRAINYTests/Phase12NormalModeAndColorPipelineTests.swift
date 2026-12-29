import CoreGraphics
import CoreImage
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

final class Phase12NormalModeAndColorPipelineTests: XCTestCase {

    private func requireEngine() throws -> CameraSimulationEngine {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal GPU device available in test environment.")
        }
        return CameraSimulationEngine(metalDevice: device)
    }

    /// Creates a Display P3 JPEG test image with EXIF metadata.
    private func encodeDisplayP3JPEG(_ ciImage: CIImage, using context: CIContext) throws -> Data {
        let extent = ciImage.extent.integral
        let displayP3 = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let cgImage = context.createCGImage(ciImage, from: extent, format: .RGBA8, colorSpace: displayP3) else {
            throw GrainyError.storageOperationFailed(reason: "Failed to rasterize test CGImage")
        }
        let mutable = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutable as CFMutableData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            throw GrainyError.storageOperationFailed(reason: "Failed to create JPEG destination")
        }
        let metadata: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.98,
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifFocalLenIn35mmFilm: 26,
                kCGImagePropertyExifFNumber: 1.6,
                kCGImagePropertyExifISOSpeedRatings: [100],
                kCGImagePropertyExifExposureTime: 0.002,
                kCGImagePropertyExifExposureBiasValue: 0.0,
                kCGImagePropertyExifFlash: 0
            ]
        ]
        CGImageDestinationAddImage(dest, cgImage, metadata as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return mutable as Data
    }

    /// Builds a 32-bit float linear Extended Display P3 test image containing 6 vertical bands
    /// of exact linear RGB intensities (useful for testing SDR passthrough and HDR >1.0 shoulder roll-off).
    private func makeLinearBandsCIImage(bandValues: [Float], bandWidth: Int = 32, height: Int = 64) -> CIImage {
        let width = bandValues.count * bandWidth
        var floats = [Float](repeating: 1.0, count: width * height * 4)
        for y in 0..<height {
            for (bandIdx, value) in bandValues.enumerated() {
                let startX = bandIdx * bandWidth
                for x in startX..<(startX + bandWidth) {
                    let i = (y * width + x) * 4
                    floats[i] = value
                    floats[i + 1] = value
                    floats[i + 2] = value
                    floats[i + 3] = 1.0
                }
            }
        }
        let data = floats.withUnsafeBytes { Data($0) }
        let linearP3 = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3) ?? CGColorSpaceCreateDeviceRGB()
        return CIImage(
            bitmapData: data,
            bytesPerRow: width * 16,
            size: CGSize(width: width, height: height),
            format: .RGBAf,
            colorSpace: linearP3
        )
    }

    private func sampleLinearBandMean(
        _ image: CIImage,
        bandIndex: Int,
        bandWidth: Int = 32,
        height: Int = 64,
        using context: CIContext
    ) -> (r: Float, g: Float, b: Float, a: Float) {
        let rect = CGRect(x: bandIndex * bandWidth + 8, y: 16, width: bandWidth - 16, height: height - 32)
        let w = Int(rect.width)
        let h = Int(rect.height)
        var rgba = [Float](repeating: 0, count: w * h * 4)
        let linearP3 = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3) ?? CGColorSpaceCreateDeviceRGB()
        context.render(
            image,
            toBitmap: &rgba,
            rowBytes: w * 16,
            bounds: rect,
            format: .RGBAf,
            colorSpace: linearP3
        )
        var sumR: Float = 0
        var sumG: Float = 0
        var sumB: Float = 0
        var sumA: Float = 0
        let count = Float(w * h)
        for i in stride(from: 0, to: rgba.count, by: 4) {
            sumR += rgba[i]
            sumG += rgba[i + 1]
            sumB += rgba[i + 2]
            sumA += rgba[i + 3]
        }
        return (sumR / count, sumG / count, sumB / count, sumA / count)
    }

    // MARK: - 1. Neutral Normal Mode Baseline Tests

    func testNeutralParametersDetectCreativeBypassAccurately() {
        XCTAssertTrue(ResolvedSimulationParameters.neutral.isCreativeNeutral)
        XCTAssertFalse(ResolvedSimulationParameters.resolve(profile: BuiltInCameraProfiles.milkAndCream).isCreativeNeutral)
        XCTAssertFalse(ResolvedSimulationParameters.resolve(profile: BuiltInCameraProfiles.goldenSummer).isCreativeNeutral)
        XCTAssertFalse(ResolvedSimulationParameters.resolve(profile: BuiltInCameraProfiles.x100Vintage).isCreativeNeutral)
    }

    func testNormalModePreservesNaturalExposureAndColorAcrossAllCalibrationScenes() throws {
        let engine = try requireEngine()

        for preset in CalibrationScenePreset.allCases {
            guard let source = CalibrationSceneGenerator.makeCIImage(preset: preset, width: 240, height: 180) else {
                XCTFail("Failed to generate scene \(preset.rawValue)")
                continue
            }

            let neutralDirect = engine.renderNeutralImage(source)
            let neutralViaParams = engine.renderImage(source, parameters: .neutral, mode: .fullResolution, seed: 7.0)

            let srcMetrics = CameraPreviewRenderer.analyzeMetrics(of: source, using: engine.ciContext)
            let directMetrics = CameraPreviewRenderer.analyzeMetrics(of: neutralDirect, using: engine.ciContext)
            let paramsMetrics = CameraPreviewRenderer.analyzeMetrics(of: neutralViaParams, using: engine.ciContext)

            let srcDiag = ImagePipelineDiagnostics.analyze(ciImage: source, using: engine.ciContext, stageName: "src")
            let outDiag = ImagePipelineDiagnostics.analyze(ciImage: neutralDirect, using: engine.ciContext, stageName: "out", isNormalModeBypass: true)

            // Exact neutral exposure, natural saturation, zero cast, zero vignette, zero grain
            XCTAssertEqual(directMetrics.meanR, srcMetrics.meanR, accuracy: 0.005, "\(preset.rawValue) R drift")
            XCTAssertEqual(directMetrics.meanG, srcMetrics.meanG, accuracy: 0.005, "\(preset.rawValue) G drift")
            XCTAssertEqual(directMetrics.meanB, srcMetrics.meanB, accuracy: 0.005, "\(preset.rawValue) B drift")
            XCTAssertEqual(directMetrics.warmthIndex, srcMetrics.warmthIndex, accuracy: 0.005, "\(preset.rawValue) WB cast")
            XCTAssertEqual(directMetrics.cornerToCenterRatio, srcMetrics.cornerToCenterRatio, accuracy: 0.005, "\(preset.rawValue) unexpected vignette")
            XCTAssertEqual(directMetrics.midtoneNoiseStdDev, srcMetrics.midtoneNoiseStdDev, accuracy: 0.005, "\(preset.rawValue) unexpected grain")
            XCTAssertEqual(outDiag.averageLuminance, srcDiag.averageLuminance, accuracy: 0.005)
            XCTAssertEqual(outDiag.medianLuminance, srcDiag.medianLuminance, accuracy: 0.008)
            XCTAssertLessThanOrEqual(outDiag.highlightClippedPercent, srcDiag.highlightClippedPercent + 0.1)

            // renderImage(..., parameters: .neutral) must match renderNeutralImage identically
            XCTAssertEqual(paramsMetrics.meanR, directMetrics.meanR, accuracy: 0.003)
            XCTAssertEqual(paramsMetrics.meanG, directMetrics.meanG, accuracy: 0.003)
            XCTAssertEqual(paramsMetrics.meanB, directMetrics.meanB, accuracy: 0.003)
        }
    }

    // MARK: - 2. Catmull-Rom Identity Tone Curve Fix

    func testIdentityToneCurveDoesNotBowUpperHighlightsTowardWhite() throws {
        let engine = try requireEngine()

        // Exercise ColorToneProcessorKernel directly with an identity curve [0, 0.25, 0.5, 0.75, 1.0]
        // by setting a negligible 0.0002 EV delta (just above the 1e-4 bypass epsilon -> multiplier 1.00014).
        let base = ResolvedSimulationParameters.neutral
        let curveProbe = ResolvedSimulationParameters(
            whiteBalanceKelvin: base.whiteBalanceKelvin,
            tint: base.tint,
            wbGainR: 1.0,
            wbGainG: 1.0,
            wbGainB: 1.0,
            saturation: 1.0,
            vibrance: 0.0,
            colorMatrix: ColorMatrix3x3.identity.values,
            shadowTint: .zero,
            highlightTint: .zero,
            skinToneProtection: 0.0,
            exposureEV: 0.0002,
            contrast: 1.0,
            highlightRolloff: 0.0,
            highlightCompressionKnee: 1.0,
            shadowLift: 0.0,
            fadeBlackPoint: 0.0,
            toneCurvePoints: [0.0, 0.25, 0.5, 0.75, 1.0],
            highlightTone: 0.0,
            shadowTone: 0.0,
            colorChromeStrength: 0.0,
            colorChromeBlueStrength: 0.0,
            clarity: 0.0,
            highISONoiseReduction: 0.0,
            monochromeWeight: 0.0,
            sepiaAmount: 0.0,
            grainModel: .none,
            filmGrainIntensity: 0.0,
            filmGrainSizeNormalized: 0.0,
            filmGrainRoughness: 0.0,
            digitalNoiseIntensity: 0.0,
            digitalChromaNoiseRatio: 0.0,
            sharpness: 0.0,
            halationIntensity: 0.0,
            halationThreshold: 1.0,
            halationRadiusRatio: 0.0,
            bloomIntensity: 0.0,
            bloomThreshold: 1.0,
            bloomRadiusRatio: 0.0,
            vignetteIntensity: 0.0,
            vignetteFalloff: 1.0,
            chromaticAberrationRatio: 0.0,
            edgeSoftness: 0.0,
            lightLeakIntensity: 0.0,
            lightLeakTint: .zero,
            flashFalloffStrength: 0.0,
            flashSpecularBoost: 0.0,
            dateStampStyle: .none
        )

        // Perceptual 0.125 -> linear 0.01444; perceptual 0.50 -> linear 0.21404; perceptual 0.875 -> linear 0.74007
        let bandLinear: [Float] = [0.01444, 0.21404, 0.74007]
        let input = makeLinearBandsCIImage(bandValues: bandLinear)
        let output = engine.renderImage(input, parameters: curveProbe, mode: .fullResolution, seed: 1.0)

        for (idx, expected) in bandLinear.enumerated() {
            let sampled = sampleLinearBandMean(output, bandIndex: idx, using: engine.ciContext)
            // Previously, band 2 (0.875 perceptual / 0.740 linear) bowed upward to ~0.771 linear (+4.2% brightness inflation).
            XCTAssertEqual(sampled.r, expected, accuracy: 0.008, "Identity curve distorted band \(idx)")
            XCTAssertEqual(sampled.g, expected, accuracy: 0.008, "Identity curve distorted band \(idx)")
            XCTAssertEqual(sampled.b, expected, accuracy: 0.008, "Identity curve distorted band \(idx)")
        }
    }

    // MARK: - 3. Technical Stage A HDR Headroom Protection

    func testTechnicalSDRGuardPreservesSDRAndSmoothlyToneMapsExtendedHDRPeaks() throws {
        let engine = try requireEngine()

        let bands: [Float] = [0.10, 0.35, 0.70, 1.20, 1.80, 2.60]
        let hdrInput = makeLinearBandsCIImage(bandValues: bands)
        let guarded = engine.renderNeutralImage(hdrInput, hdrHeadroom: 2.6)

        let sdr0 = sampleLinearBandMean(guarded, bandIndex: 0, using: engine.ciContext)
        let sdr1 = sampleLinearBandMean(guarded, bandIndex: 1, using: engine.ciContext)
        let sdr2 = sampleLinearBandMean(guarded, bandIndex: 2, using: engine.ciContext)
        let hdr3 = sampleLinearBandMean(guarded, bandIndex: 3, using: engine.ciContext)
        let hdr4 = sampleLinearBandMean(guarded, bandIndex: 4, using: engine.ciContext)
        let hdr5 = sampleLinearBandMean(guarded, bandIndex: 5, using: engine.ciContext)

        // Shadows and midtones below knee (0.82) must remain completely unaltered
        XCTAssertEqual(sdr0.r, 0.10, accuracy: 0.005)
        XCTAssertEqual(sdr1.r, 0.35, accuracy: 0.005)
        XCTAssertEqual(sdr2.r, 0.70, accuracy: 0.005)

        // Extended HDR peaks (>1.0) must be smoothly bounded <= 1.0 while preserving highlight separation
        XCTAssertGreaterThan(hdr3.r, sdr2.r)
        XCTAssertGreaterThan(hdr4.r, hdr3.r + 0.01, "HDR 1.8 must stay brighter than HDR 1.2 without flat clipping")
        XCTAssertGreaterThan(hdr5.r, hdr4.r + 0.005, "HDR 2.6 must stay separated from HDR 1.8 without flat clipping")
        XCTAssertLessThanOrEqual(hdr5.r, 1.005)
    }

    // MARK: - 4. Highlight-Preserving Bloom / Halation Composite

    func testBloomAndHalationCompositePreservesHighlightHeadroomAndUnitAlpha() throws {
        let engine = try requireEngine()

        // High-brightness SDR highlights (0.90 linear) + dark surround
        let input = makeLinearBandsCIImage(bandValues: [0.08, 0.50, 0.90, 0.90])
        var recipe = CameraRecipe.baseline(from: BuiltInCameraProfiles.milkAndCream, name: "High Bloom Check")
        recipe.exposure = 0.0
        recipe.bloom = 0.40
        recipe.halation = 0.30
        recipe.grain = 0.0
        recipe.vignette = 0.0

        let rendered = engine.renderImage(
            input,
            profile: BuiltInCameraProfiles.milkAndCream,
            recipe: recipe,
            mode: .fullResolution,
            seed: 5.0
        )

        let hiBand = sampleLinearBandMean(rendered, bandIndex: 2, using: engine.ciContext)
        XCTAssertLessThanOrEqual(hiBand.r, 1.01, "Bloom/halation must remain smoothly energy-bounded instead of blowing out >1.0")
        XCTAssertLessThanOrEqual(hiBand.g, 1.01)
        XCTAssertLessThanOrEqual(hiBand.b, 1.01)
        XCTAssertEqual(hiBand.a, 1.0, accuracy: 0.01, "Glow composite must never inflate premultiplied alpha beyond 1.0")
    }

    // MARK: - 5. Normal Mode Live Preview vs. Saved Output Parity & Diagnostics

    func testNormalModePreviewAndSavedOutputMatchWithPreservedEXIFAndDiagnostics() async throws {
        let engine = try requireEngine()
        guard let sourceCI = CalibrationSceneGenerator.makeCIImage(preset: .daylightPortrait, width: 640, height: 480) else {
            XCTFail("Failed to build daylight portrait scene")
            return
        }

        let sourceJPEG = try encodeDisplayP3JPEG(sourceCI, using: engine.ciContext)
        let originalPayload = CapturedPhotoPayload(
            data: sourceJPEG,
            fileExtension: "jpg",
            pixelWidth: 640,
            pixelHeight: 480,
            exif: PhotoEXIFSummary(
                focalLengthMM: 26,
                apertureFNumber: 1.6,
                iso: 100,
                shutterSpeedDescription: "1/500",
                flashFired: false
            )
        )

        let savedNormal = try await engine.renderNormalFinalPhoto(
            from: originalPayload,
            aspectRatio: .fourByThree,
            dateStampOverride: DateStampStyle.none
        )

        guard let decodedSaved = CIImage(data: savedNormal.data, options: [.applyOrientationProperty: true]),
              let decodedOriginal = CIImage(data: sourceJPEG, options: [.applyOrientationProperty: true]) else {
            XCTFail("Could not decode saved Normal capture")
            return
        }

        let liveAdapter = SimulationLiveFrameAdapter(engine: engine)
        let liveNormal = liveAdapter.renderNormalLiveFrame(decodedOriginal)

        let savedDiag = ImagePipelineDiagnostics.analyze(ciImage: decodedSaved, using: engine.ciContext, stageName: "saved")
        let liveDiag = ImagePipelineDiagnostics.analyze(ciImage: liveNormal, using: engine.ciContext, stageName: "live")

        XCTAssertEqual(savedDiag.averageLuminance, liveDiag.averageLuminance, accuracy: 0.01)
        XCTAssertEqual(savedDiag.medianLuminance, liveDiag.medianLuminance, accuracy: 0.012)
        XCTAssertEqual(savedDiag.meanR, liveDiag.meanR, accuracy: 0.01)
        XCTAssertEqual(savedDiag.meanG, liveDiag.meanG, accuracy: 0.01)
        XCTAssertEqual(savedDiag.meanB, liveDiag.meanB, accuracy: 0.01)

        // Confirm EXIF survived clean Display P3 encoding
        let extracted = EXIFMetadataExtractor.extract(from: savedNormal.data)
        XCTAssertEqual(extracted.exif.iso, 100)
        XCTAssertEqual(extracted.exif.apertureFNumber, 1.6)
        XCTAssertEqual(extracted.exif.shutterSpeedDescription, "1/500")

        // Confirm structured diagnostics were recorded on the engine
        let pair = try XCTUnwrap(engine.latestCaptureDiagnostics)
        XCTAssertTrue(pair.output.isNormalModeBypass)
        XCTAssertEqual(pair.output.appliedExposureEV, 0.0, accuracy: 0.001)
        XCTAssertEqual(pair.output.bitDepth, 8)
        XCTAssertFalse(pair.output.formattedSummary.isEmpty)
    }

    // MARK: - 6. Diagnostics Histogram & Clipping Verification

    func testImagePipelineDiagnosticsMeasuresHistogramAndClippingAccurately() throws {
        let engine = try requireEngine()

        // 4 equal-width vertical bands: 25% black (0.0), 50% mid-gray (0.50 perceptual -> ~0.214 linear), 25% white (1.0)
        let synthetic = makeLinearBandsCIImage(bandValues: [0.0, 0.21404, 0.21404, 1.0], bandWidth: 32, height: 64)
        let jpeg = try encodeDisplayP3JPEG(synthetic, using: engine.ciContext)

        let inspection = ImagePipelineDiagnostics.inspectEncodedData(jpeg)
        XCTAssertEqual(inspection.bitDepth, 8)
        XCTAssertFalse(inspection.hasHDRGainMap)
        XCTAssertFalse(inspection.isHDRColorSpace)

        let report = ImagePipelineDiagnostics.analyze(
            ciImage: synthetic,
            using: engine.ciContext,
            stageName: "HistogramCheck",
            sourceInspection: inspection,
            isNormalModeBypass: true
        )

        XCTAssertEqual(report.highlightClippedPercent, 25.0, accuracy: 2.0)
        XCTAssertEqual(report.shadowClippedPercent, 25.0, accuracy: 2.0)
        XCTAssertEqual(report.medianLuminance, 0.50, accuracy: 0.03)
        XCTAssertEqual(report.maxLinearChannel, 1.0, accuracy: 0.02)
        XCTAssertEqual(report.extendedRangePixelPercent, 0.0, accuracy: 0.1)
    }

    // MARK: - 7. ViewModel Mode Switching Without Exposure Drift

    @MainActor
    func testSwitchingBetweenNormalModeAndFilmRecipesNeverLeavesExposureBiasDrift() async throws {
        let engine = try requireEngine()
        guard let sourceCI = CalibrationSceneGenerator.makeCIImage(preset: .goldenHour, width: 320, height: 240) else {
            XCTFail("Failed to create golden hour scene")
            return
        }
        let sampleJPEG = try encodeDisplayP3JPEG(sourceCI, using: engine.ciContext)
        let samplePayload = CapturedPhotoPayload(
            data: sampleJPEG,
            fileExtension: "jpg",
            pixelWidth: 320,
            pixelHeight: 240,
            exif: PhotoEXIFSummary(iso: 100, shutterSpeedDescription: "1/500", flashFired: false)
        )

        let mockCamera = MockCameraCaptureService(samplePayload: samplePayload)
        let tempVaultURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyNormalTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempVaultURL) }

        let vm = CameraViewModel(
            catalogService: CameraCatalogRepository(),
            cameraService: mockCamera,
            simulationService: engine,
            photoVault: PhotoFileVault(baseDirectory: tempVaultURL),
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        await vm.onCameraAppear()
        XCTAssertEqual(vm.sessionState, .running)

        // Dial positive EV on a film camera, then switch to Normal mode -> must cleanly reset to 0.0 EV
        vm.applyExposureBias(1.2)
        try? await Task.sleep(for: .milliseconds(40))
        let biasBeforeNormal = await mockCamera.lastExposureBias
        XCTAssertEqual(Double(biasBeforeNormal ?? -99), 1.2, accuracy: 0.05)

        vm.selectNormalMode()
        try? await Task.sleep(for: .milliseconds(40))
        XCTAssertTrue(vm.isNormalModeEnabled)
        XCTAssertEqual(vm.exposureBiasEV, 0.0, accuracy: 0.001)
        XCTAssertEqual(vm.activeStockOrSimulationLabel, "NORMAL · NEUTRAL")
        let normalFlag = await mockCamera.lastNormalMode
        let normalBias = await mockCamera.lastExposureBias
        XCTAssertEqual(normalFlag, true)
        XCTAssertEqual(Double(normalBias ?? -99), 0.0, accuracy: 0.001)

        // Capture in Normal mode -> must persist Normal (Neutral) without film emulation
        await vm.performPhotoCapture()
        let saved = try XCTUnwrap(vm.lastCapturedPhoto)
        XCTAssertEqual(saved.simulationName, "Normal (Neutral)")
        XCTAssertNil(saved.recipeID)
        XCTAssertNil(saved.filmStockID)

        // Switch repeatedly between Film Simulation, Film Stock, and Normal Mode
        vm.selectCamera(BuiltInCameraProfiles.x100Vintage)
        vm.applyExposureBias(0.9)
        vm.selectFilmSimulation(.classicChrome)
        try? await Task.sleep(for: .milliseconds(40))
        XCTAssertFalse(vm.isNormalModeEnabled)
        let simBias = await mockCamera.lastExposureBias
        XCTAssertEqual(Double(simBias ?? -99), 0.0, accuracy: 0.05, "Switching film simulation must clear stale hardware EV bias")

        vm.applyExposureBias(1.1)
        vm.selectFilmStock(BuiltInFilmStocks.portra400)
        try? await Task.sleep(for: .milliseconds(40))
        XCTAssertFalse(vm.isNormalModeEnabled)
        let stockBias = await mockCamera.lastExposureBias
        XCTAssertEqual(Double(stockBias ?? -99), 0.0, accuracy: 0.05, "Switching film stock must clear stale hardware EV bias")

        vm.toggleNormalMode()
        try? await Task.sleep(for: .milliseconds(40))
        XCTAssertTrue(vm.isNormalModeEnabled)
        let returnedBias = await mockCamera.lastExposureBias
        XCTAssertEqual(Double(returnedBias ?? -99), 0.0, accuracy: 0.001)
    }
}
