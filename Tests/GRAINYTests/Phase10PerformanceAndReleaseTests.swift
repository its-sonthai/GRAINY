import CoreGraphics
import CoreImage
import Foundation
import GrainyAuth
import GrainyCamera
import GrainyCameraCatalog
import GrainyCore
import GrainyImaging
import GrainyMonetization
import GrainyStorage
import ImageIO
import Metal
import UniformTypeIdentifiers
import XCTest

final class Phase10PerformanceAndReleaseTests: XCTestCase {

    // MARK: - Helpers

    private func makeHighResJPEG(width: Int, height: Int) throws -> Data {
        try autoreleasepool {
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
                throw GrainyError.storageOperationFailed(reason: "Unable to allocate high-res test CGContext.")
            }

            // Three horizontal bands (warm highlight top, neutral midtone center, rich shadow bottom)
            // to verify multi-tile Metal Y-coordinate continuity across 12MP renders.
            let third = CGFloat(height) / 3.0
            ctx.setFillColor(CGColor(srgbRed: 0.20, green: 0.24, blue: 0.28, alpha: 1.0))
            ctx.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: third))

            ctx.setFillColor(CGColor(srgbRed: 0.62, green: 0.50, blue: 0.40, alpha: 1.0))
            ctx.fill(CGRect(x: 0, y: third, width: CGFloat(width), height: third))

            ctx.setFillColor(CGColor(srgbRed: 0.88, green: 0.84, blue: 0.76, alpha: 1.0))
            ctx.fill(CGRect(x: 0, y: third * 2.0, width: CGFloat(width), height: CGFloat(height) - third * 2.0))

            guard let cgImage = ctx.makeImage() else {
                throw GrainyError.storageOperationFailed(reason: "Unable to build high-res CGImage.")
            }

            let mutable = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(mutable as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
                throw GrainyError.storageOperationFailed(reason: "Unable to create high-res JPEG destination.")
            }

            let props: [CFString: Any] = [
                kCGImagePropertyExifDictionary: [
                    kCGImagePropertyExifFocalLenIn35mmFilm: 28,
                    kCGImagePropertyExifFNumber: 1.6,
                    kCGImagePropertyExifISOSpeedRatings: [100],
                    kCGImagePropertyExifExposureTime: 0.002
                ]
            ]
            CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
            XCTAssertTrue(CGImageDestinationFinalize(dest))
            return mutable as Data
        }
    }

    // MARK: - Stress, Thermal & Concurrency Tests

    func testHighResolution12MPMultiTileRenderPreservesGeometryEXIFAndZeroBlackBands() async throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal GPU device available in test environment.")
        }

        let engine = CameraSimulationEngine(metalDevice: device)
        let jpeg12MP = try makeHighResJPEG(width: 4032, height: 3024)
        let original = CapturedPhotoPayload(
            data: jpeg12MP,
            fileExtension: "jpg",
            pixelWidth: 4032,
            pixelHeight: 3024,
            exif: PhotoEXIFSummary(
                focalLengthMM: 28,
                apertureFNumber: 1.6,
                iso: 100,
                shutterSpeedDescription: "1/500",
                flashFired: true
            ),
            capturedAt: Date(timeIntervalSince1970: 1_765_100_000)
        )

        // Night Snapshot activates all 5 GPU stages including multi-tile LensOptics ROI margin, Halation, Bloom, Sharpness, Grain & DateStamp.
        let rendered = try await engine.renderFinalPhoto(
            from: original,
            profile: BuiltInCameraProfiles.nightSnapshot,
            recipe: nil,
            aspectRatio: .threeByTwo,
            dateStampOverride: .ccdRed
        )

        // 4032x3024 cropped to 3:2 landscape -> 4032x2688
        XCTAssertEqual(rendered.pixelWidth, 4032)
        XCTAssertEqual(rendered.pixelHeight, 2688)
        XCTAssertGreaterThan(rendered.data.count, 50_000)

        // Verify EXIF survived high-resolution pipeline
        let meta = EXIFMetadataExtractor.extract(from: rendered.data)
        XCTAssertEqual(meta.pixelWidth, 4032)
        XCTAssertEqual(meta.pixelHeight, 2688)
        XCTAssertEqual(meta.exif.focalLengthMM, 28.0)
        XCTAssertEqual(meta.exif.iso, 100)

        // Verify no tile corruption / NaN / solid black output via downsampled metrics
        guard let decoded = CIImage(data: rendered.data) else {
            XCTFail("Failed to decode rendered 12MP JPEG.")
            return
        }
        let sampled = decoded.transformed(by: CGAffineTransform(scaleX: 0.08, y: 0.08))
        let metrics = CameraPreviewRenderer.analyzeMetrics(of: sampled, using: engine.ciContext)
        XCTAssertGreaterThan(metrics.centerLuminance, 0.12)
        XCTAssertGreaterThan(metrics.highlightP95Luminance, 0.45)
        XCTAssertLessThan(metrics.highlightP95Luminance, 1.001)
    }

    func testThermalScalingDowngradesLivePreviewOnlyAndPreservesFullResolution() {
        XCTAssertEqual(RenderQualityMode.livePreview.thermalBlurMultiplier(for: .nominal), 1.0, accuracy: 0.001)
        XCTAssertEqual(RenderQualityMode.livePreview.thermalBlurMultiplier(for: .fair), 1.0, accuracy: 0.001)
        XCTAssertEqual(RenderQualityMode.livePreview.thermalBlurMultiplier(for: .serious), 0.65, accuracy: 0.001)
        XCTAssertEqual(RenderQualityMode.livePreview.thermalBlurMultiplier(for: .critical), 0.35, accuracy: 0.001)

        // Full-resolution final exports must NEVER degrade under thermal load.
        XCTAssertEqual(RenderQualityMode.fullResolution.thermalBlurMultiplier(for: .serious), 1.0, accuracy: 0.001)
        XCTAssertEqual(RenderQualityMode.fullResolution.thermalBlurMultiplier(for: .critical), 1.0, accuracy: 0.001)

        XCTAssertEqual(RenderQualityMode.recommendedLiveFrameRate(for: .nominal), 60)
        XCTAssertEqual(RenderQualityMode.recommendedLiveFrameRate(for: .serious), 45)
        XCTAssertEqual(RenderQualityMode.recommendedLiveFrameRate(for: .critical), 30)
    }

    func testConcurrentFinalPhotoRendersSerializeSafelyUnderStrictConcurrency() async throws {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal GPU device available in test environment.")
        }

        let engine = CameraSimulationEngine(metalDevice: device)
        let sourceData = try makeHighResJPEG(width: 900, height: 600)
        let payload = CapturedPhotoPayload(
            data: sourceData,
            fileExtension: "jpg",
            pixelWidth: 900,
            pixelHeight: 600,
            exif: PhotoEXIFSummary(iso: 200)
        )

        let profiles = [
            BuiltInCameraProfiles.milkAndCream,
            BuiltInCameraProfiles.goldenSummer,
            BuiltInCameraProfiles.ccdFlash
        ]

        let results = try await withThrowingTaskGroup(of: CapturedPhotoPayload.self) { group in
            for profile in profiles {
                group.addTask {
                    try await engine.renderFinalPhoto(
                        from: payload,
                        profile: profile,
                        recipe: nil,
                        aspectRatio: .threeByTwo,
                        dateStampOverride: DateStampStyle.none
                    )
                }
            }
            var collected: [CapturedPhotoPayload] = []
            for try await item in group {
                collected.append(item)
            }
            return collected
        }

        XCTAssertEqual(results.count, 3)
        for item in results {
            XCTAssertEqual(item.pixelWidth, 900)
            XCTAssertEqual(item.pixelHeight, 600)
            XCTAssertFalse(item.data.isEmpty)
        }
    }

    // MARK: - 5-Category Catalog Expansion Readiness

    func testCatalogAndEngineScaleCleanlyAcrossAllFiveProductCategories() throws {
        let experimentalProfile = CameraProfile(
            id: "grainy.experimental.panoramic_xpan",
            displayName: "XPAN 65",
            subtitle: "65:24 Panoramic Film",
            storyBlurb: "Ultra-wide dual-frame panoramic rangefinder look with gentle optical vignette.",
            category: .experimental,
            accessTier: .cameraPack(packID: RevenueCatConfiguration.EntitlementID.packExperimentalOptics),
            sortOrder: 20,
            colorScience: BuiltInCameraProfiles.goldenSummer.colorScience,
            toneResponse: BuiltInCameraProfiles.goldenSummer.toneResponse,
            texture: BuiltInCameraProfiles.goldenSummer.texture,
            optics: BuiltInCameraProfiles.goldenSummer.optics,
            flash: BuiltInCameraProfiles.goldenSummer.flash,
            framing: FramingProfile(
                defaultAspectRatio: .panoramicXPan,
                allowedAspectRatios: [.panoramicXPan, .sixteenByNine],
                defaultDateStamp: .none,
                viewfinderOverlay: .rangefinderFramelines
            ),
            experience: BuiltInCameraProfiles.goldenSummer.experience
        )

        let cinemaProfile = CameraProfile(
            id: "grainy.cinema.super8",
            displayName: "SUPER 8",
            subtitle: "1970s 8mm Reversal Cinema",
            storyBlurb: "Warm vintage reversal color, organic gate grain, and red-orange sprocket halation.",
            category: .videoCinema,
            accessTier: .cameraPack(packID: RevenueCatConfiguration.EntitlementID.packVintageCinema),
            sortOrder: 30,
            colorScience: BuiltInCameraProfiles.nightSnapshot.colorScience,
            toneResponse: BuiltInCameraProfiles.nightSnapshot.toneResponse,
            texture: BuiltInCameraProfiles.nightSnapshot.texture,
            optics: BuiltInCameraProfiles.nightSnapshot.optics,
            flash: BuiltInCameraProfiles.nightSnapshot.flash,
            framing: FramingProfile(
                defaultAspectRatio: .fourByThree,
                allowedAspectRatios: [.fourByThree, .sixteenByNine],
                defaultDateStamp: .none,
                viewfinderOverlay: .super8Gate
            ),
            experience: BuiltInCameraProfiles.nightSnapshot.experience
        )

        let expandedCollection = BuiltInCameraProfiles.fullCollection + [experimentalProfile, cinemaProfile]
        for profile in expandedCollection {
            try profile.validate()
        }

        // Verify JSON round-trip for data-driven remote/bundled camera expansion
        let encoded = try JSONEncoder().encode(expandedCollection)
        let decoded = try JSONDecoder().decode([CameraProfile].self, from: encoded)
        XCTAssertEqual(decoded.count, BuiltInCameraProfiles.fullCollection.count + 2)

        let catalog = CameraCatalogRepository(profiles: decoded)
        for category in CameraCategory.allCases {
            XCTAssertFalse(
                catalog.profiles(in: category).isEmpty,
                "Expanded catalog should cleanly index category \(category.rawValue)."
            )
        }
    }

    // MARK: - Edge-Case & Malformed Input Hardening

    func testEdgeCaseHardeningForCorruptedImagesAndMissingVaultFiles() async {
        // Corrupted/empty bytes must never crash EXIFMetadataExtractor
        let emptyResult = EXIFMetadataExtractor.extract(from: Data())
        XCTAssertEqual(emptyResult.pixelWidth, 0)
        XCTAssertEqual(emptyResult.pixelHeight, 0)
        XCTAssertNil(emptyResult.exif.iso)

        let garbageResult = EXIFMetadataExtractor.extract(from: Data([0x00, 0xFF, 0x42, 0x13]), fallbackFlashFired: true)
        XCTAssertEqual(garbageResult.pixelWidth, 0)
        XCTAssertTrue(garbageResult.exif.flashFired)

        // Missing vault paths must return nil / 0 safely
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyEdgeCase-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let vault = PhotoFileVault(baseDirectory: tempDir)
        let missingData = await vault.loadData(for: "processed/does_not_exist.heic")
        XCTAssertNil(missingData)
        let missingBytes = await vault.fileSizeBytes(for: "processed/does_not_exist.heic")
        XCTAssertEqual(missingBytes, 0)

        // Test bundle without app secrets must never activate live backends (remains safe even when Secrets.xcconfig is configured for the app)
        let testBundle = Bundle(for: Self.self)
        XCTAssertNil(RevenueCatConfiguration.loadFromBundle(testBundle))
        XCTAssertNil(SupabaseConfiguration.fromBundle(testBundle))
    }
}
