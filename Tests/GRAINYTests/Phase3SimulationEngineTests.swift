import CoreGraphics
import CoreImage
import Foundation
import GrainyCamera
import GrainyCameraCatalog
import GrainyCore
import GrainyImaging
import ImageIO
import Metal
import UniformTypeIdentifiers
import XCTest

final class Phase3SimulationEngineTests: XCTestCase {

    // MARK: - Helpers

    /// Generates a deterministic 4-quadrant calibration scene (deep shadow, warm skin tone,
    /// sunlit foliage/midtone, and bright specular highlight patch) for objective imaging validation.
    private func makeCalibrationCIImage(width: Int = 320, height: Int = 240) throws -> CIImage {
        let colorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw GrainyError.storageOperationFailed(reason: "Failed to create calibration CGContext")
        }

        let hw = CGFloat(width) * 0.5
        let hh = CGFloat(height) * 0.5

        // Deep shadow quadrant
        ctx.setFillColor(CGColor(srgbRed: 0.08, green: 0.09, blue: 0.11, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: hw, height: hh))

        // Natural warm skin quadrant
        ctx.setFillColor(CGColor(srgbRed: 0.78, green: 0.58, blue: 0.46, alpha: 1.0))
        ctx.fill(CGRect(x: hw, y: 0, width: hw, height: hh))

        // Foliage & sky midtone quadrant
        ctx.setFillColor(CGColor(srgbRed: 0.28, green: 0.52, blue: 0.42, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: hh, width: hw, height: hh))

        // Bright sunlit highlight quadrant + specular hotspot
        ctx.setFillColor(CGColor(srgbRed: 0.92, green: 0.89, blue: 0.82, alpha: 1.0))
        ctx.fill(CGRect(x: hw, y: hh, width: hw, height: hh))

        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: hw + hw * 0.35, y: hh + hh * 0.35, width: hw * 0.3, height: hh * 0.3))

        guard let cgImage = ctx.makeImage() else {
            throw GrainyError.storageOperationFailed(reason: "Failed to build calibration CGImage")
        }
        return CIImage(cgImage: cgImage)
    }

    private func makeCalibrationJPEGData(width: Int = 1200, height: Int = 900) throws -> Data {
        let ciImage = try makeCalibrationCIImage(width: width, height: height)
        let context = CIContext()
        let displayP3 = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let cgImage = context.createCGImage(ciImage, from: ciImage.extent, format: .RGBA8, colorSpace: displayP3) else {
            throw GrainyError.storageOperationFailed(reason: "Failed to rasterize calibration JPEG")
        }

        let mutable = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutable as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw GrainyError.storageOperationFailed(reason: "Failed to create JPEG destination")
        }

        let metadata: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifFocalLenIn35mmFilm: 35.0,
                kCGImagePropertyExifFNumber: 1.8,
                kCGImagePropertyExifISOSpeedRatings: [200],
                kCGImagePropertyExifExposureTime: 0.004,
                kCGImagePropertyExifFlash: 1
            ]
        ]
        CGImageDestinationAddImage(dest, cgImage, metadata as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return mutable as Data
    }

    private func meanRGB(of image: CIImage, using context: CIContext) throws -> (r: Double, g: Double, b: Double) {
        let extent = image.extent.integral
        let width = Int(extent.width)
        let height = Int(extent.height)
        var bitmap = [UInt8](repeating: 0, count: width * height * 4)
        let displayP3 = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()

        context.render(
            image,
            toBitmap: &bitmap,
            rowBytes: width * 4,
            bounds: extent,
            format: .RGBA8,
            colorSpace: displayP3
        )

        var sumR = 0.0
        var sumG = 0.0
        var sumB = 0.0
        let count = Double(width * height)
        for i in stride(from: 0, to: bitmap.count, by: 4) {
            sumR += Double(bitmap[i]) / 255.0
            sumG += Double(bitmap[i + 1]) / 255.0
            sumB += Double(bitmap[i + 2]) / 255.0
        }
        return (sumR / count, sumG / count, sumB / count)
    }

    // MARK: - Tests

    func testWhiteBalanceGainsAreNeutralAt5500KAndLuminancePreserving() {
        let neutral = ResolvedSimulationParameters.computeWhiteBalanceGains(kelvin: 5500, tint: 0)
        XCTAssertEqual(neutral.r, 1.0, accuracy: 0.001)
        XCTAssertEqual(neutral.g, 1.0, accuracy: 0.001)
        XCTAssertEqual(neutral.b, 1.0, accuracy: 0.001)

        let warm = ResolvedSimulationParameters.computeWhiteBalanceGains(kelvin: 6400, tint: 4)
        XCTAssertGreaterThan(warm.r, warm.b)
        let warmLuma = 0.22897456 * warm.r + 0.69173852 * warm.g + 0.07928691 * warm.b
        XCTAssertEqual(warmLuma, 1.0, accuracy: 0.002)

        let cool = ResolvedSimulationParameters.computeWhiteBalanceGains(kelvin: 4800, tint: -6)
        XCTAssertGreaterThan(cool.b, cool.r)
        let coolLuma = 0.22897456 * cool.r + 0.69173852 * cool.g + 0.07928691 * cool.b
        XCTAssertEqual(coolLuma, 1.0, accuracy: 0.002)
    }

    func testResolvedParametersMergesRecipeOverridesAndFlashPhysics() {
        var recipe = CameraRecipe.baseline(from: BuiltInCameraProfiles.ccdFlash, name: "Warm CCD")
        recipe.temperature = 6100
        recipe.vignette = 0.42
        recipe.grain = 0.55

        let noFlash = ResolvedSimulationParameters.resolve(
            profile: BuiltInCameraProfiles.ccdFlash,
            recipe: recipe,
            flashFired: false
        )
        XCTAssertEqual(noFlash.whiteBalanceKelvin, 6100)
        XCTAssertEqual(noFlash.vignetteIntensity, 0.42)
        XCTAssertEqual(noFlash.digitalNoiseIntensity, 0.55)
        XCTAssertEqual(noFlash.flashFalloffStrength, 0.0)

        let withFlash = ResolvedSimulationParameters.resolve(
            profile: BuiltInCameraProfiles.ccdFlash,
            recipe: recipe,
            flashFired: true
        )
        XCTAssertEqual(
            withFlash.whiteBalanceKelvin,
            6100 + BuiltInCameraProfiles.ccdFlash.flash.flashColorShiftKelvin
        )
        XCTAssertGreaterThan(withFlash.flashFalloffStrength, 0.5)
        XCTAssertGreaterThan(withFlash.flashSpecularBoost, 0.4)
    }

    func testMetalShaderLibraryCompilesAllFourComputeKernels() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal GPU device available in test environment.")
        }

        for kernel in MetalShaderLibrary.KernelFunction.allCases {
            let pipeline = try MetalShaderLibrary.shared.pipeline(for: kernel, device: device)
            XCTAssertGreaterThan(pipeline.maxTotalThreadsPerThreadgroup, 0)
        }
    }

    func testAllFiveLaunchCamerasProduceVisiblyDistinctRenderedOutputs() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal GPU device available in test environment.")
        }

        let engine = CameraSimulationEngine(metalDevice: device)
        let input = try makeCalibrationCIImage(width: 240, height: 180)
        let profiles = BuiltInCameraProfiles.initialCollection

        var signatures: [(name: String, rgb: (r: Double, g: Double, b: Double))] = []

        for profile in profiles {
            let flashFired = profile.flash.defaultMode == .on
            let rendered = engine.renderImage(
                input,
                profile: profile,
                flashFired: flashFired,
                mode: .fullResolution,
                seed: 42.0
            )
            let mean = try meanRGB(of: rendered, using: engine.ciContext)
            signatures.append((profile.displayName, mean))
        }

        // Verify every launch camera pair differs measurably in color/tonal output.
        for i in 0..<signatures.count {
            for j in (i + 1)..<signatures.count {
                let a = signatures[i].rgb
                let b = signatures[j].rgb
                let distance = sqrt(pow(a.r - b.r, 2) + pow(a.g - b.g, 2) + pow(a.b - b.b, 2))
                XCTAssertGreaterThan(
                    distance,
                    0.008,
                    "Expected \(signatures[i].name) and \(signatures[j].name) to produce visually distinct renders (distance=\(distance))."
                )
            }
        }
    }

    func testResolutionInvarianceBetweenPreviewAndHighResolutionRenders() throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal GPU device available in test environment.")
        }

        let engine = CameraSimulationEngine(metalDevice: device)
        let previewInput = try makeCalibrationCIImage(width: 240, height: 180)
        let highResInput = try makeCalibrationCIImage(width: 960, height: 720)

        let previewOut = engine.renderImage(
            previewInput,
            profile: BuiltInCameraProfiles.goldenSummer,
            mode: .livePreview,
            seed: 19.0
        )
        let highResOut = engine.renderImage(
            highResInput,
            profile: BuiltInCameraProfiles.goldenSummer,
            mode: .fullResolution,
            seed: 19.0
        )

        let previewMean = try meanRGB(of: previewOut, using: engine.ciContext)
        let highResMean = try meanRGB(of: highResOut, using: engine.ciContext)

        XCTAssertEqual(previewMean.r, highResMean.r, accuracy: 0.03)
        XCTAssertEqual(previewMean.g, highResMean.g, accuracy: 0.03)
        XCTAssertEqual(previewMean.b, highResMean.b, accuracy: 0.03)
    }

    func testRenderFinalPhotoCropsToAspectRatioAndPreservesEXIFMetadata() async throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal GPU device available in test environment.")
        }

        let engine = CameraSimulationEngine(metalDevice: device)
        let jpegData = try makeCalibrationJPEGData(width: 1200, height: 900)
        let original = CapturedPhotoPayload(
            data: jpegData,
            fileExtension: "jpg",
            pixelWidth: 1200,
            pixelHeight: 900,
            exif: PhotoEXIFSummary(
                focalLengthMM: 35.0,
                apertureFNumber: 1.8,
                iso: 200,
                shutterSpeedDescription: "1/250",
                flashFired: true
            )
        )

        let rendered = try await engine.renderFinalPhoto(
            from: original,
            profile: BuiltInCameraProfiles.goldenSummer,
            recipe: nil,
            aspectRatio: .threeByTwo
        )

        // Landscape 1200x900 cropped to 3:2 yields 1200x800
        XCTAssertEqual(rendered.pixelWidth, 1200)
        XCTAssertEqual(rendered.pixelHeight, 800)
        XCTAssertFalse(rendered.data.isEmpty)

        // Confirm EXIF metadata survived encoding into final rendered bytes
        let extracted = EXIFMetadataExtractor.extract(from: rendered.data)
        XCTAssertEqual(extracted.pixelWidth, 1200)
        XCTAssertEqual(extracted.pixelHeight, 800)
        XCTAssertEqual(extracted.exif.iso, 200)
        XCTAssertEqual(extracted.exif.apertureFNumber, 1.8)
        XCTAssertEqual(extracted.exif.shutterSpeedDescription, "1/250")
    }

    func testFramingCropProducesZeroOriginAndAccurateTargetRatios() throws {
        let portraitInput = try makeCalibrationCIImage(width: 600, height: 800)

        let square = FramingAndDateStampStage.crop(portraitInput, to: .oneByOne)
        XCTAssertEqual(square.extent.origin, .zero)
        XCTAssertEqual(square.extent.width, 600, accuracy: 1.0)
        XCTAssertEqual(square.extent.height, 600, accuracy: 1.0)

        let threeByTwo = FramingAndDateStampStage.crop(portraitInput, to: .threeByTwo)
        XCTAssertEqual(threeByTwo.extent.origin, .zero)
        XCTAssertEqual(threeByTwo.extent.width / threeByTwo.extent.height, 2.0 / 3.0, accuracy: 0.01)

        let xpan = FramingAndDateStampStage.crop(portraitInput, to: .panoramicXPan)
        XCTAssertEqual(xpan.extent.origin, .zero)
        XCTAssertEqual(xpan.extent.width / xpan.extent.height, 65.0 / 24.0, accuracy: 0.02)
    }
}
