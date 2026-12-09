import CoreGraphics
import CoreImage
import Foundation
@testable import GRAINY
import GrainyCamera
import GrainyCameraCatalog
import GrainyCore
import GrainyImaging
import ImageIO
import Metal
import UniformTypeIdentifiers
import XCTest

final class Phase4CameraCalibrationTests: XCTestCase {

    private func requireEngine() throws -> CameraSimulationEngine {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal GPU device available in test environment.")
        }
        return CameraSimulationEngine(metalDevice: device)
    }

    func testAllFourCalibrationScenesGenerateAndRenderThroughPreviewRenderer() async throws {
        let engine = try requireEngine()
        let renderer = CameraPreviewRenderer(engine: engine)

        for preset in CalibrationScenePreset.allCases {
            let source = CalibrationSceneGenerator.makeCIImage(preset: preset, width: 240, height: 180)
            XCTAssertNotNil(source, "Expected valid calibration image for \(preset.rawValue)")
            XCTAssertEqual(source?.extent.width, 240)
            XCTAssertEqual(source?.extent.height, 180)

            let originalData = await renderer.renderOriginalSceneData(preset: preset, width: 240, height: 180)
            XCTAssertNotNil(originalData)

            let simulatedData = await renderer.renderCameraPreviewData(
                profile: BuiltInCameraProfiles.goldenSummer,
                preset: preset,
                width: 240,
                height: 180
            )
            XCTAssertNotNil(simulatedData)
            XCTAssertNotEqual(originalData, simulatedData)
        }
    }

    func testGoldenSummerIsDistinctlyWarmerThanCCDFlash() throws {
        let engine = try requireEngine()
        guard let scene = CalibrationSceneGenerator.makeCIImage(preset: .goldenHour, width: 240, height: 180) else {
            XCTFail("Could not create goldenHour calibration scene")
            return
        }

        let golden = engine.renderImage(scene, profile: BuiltInCameraProfiles.goldenSummer, mode: .fullResolution, seed: 11)
        let ccd = engine.renderImage(scene, profile: BuiltInCameraProfiles.ccdFlash, mode: .fullResolution, seed: 11)

        let goldenMetrics = CameraPreviewRenderer.analyzeMetrics(of: golden, using: engine.ciContext)
        let ccdMetrics = CameraPreviewRenderer.analyzeMetrics(of: ccd, using: engine.ciContext)

        XCTAssertGreaterThan(
            goldenMetrics.warmthIndex,
            ccdMetrics.warmthIndex + 0.03,
            "Golden Summer should render visibly warmer than CCD Flash."
        )
    }

    func testSoftPortraitHasGentlerContrastAndMoreOpenShadowsThanNightSnapshot() throws {
        let engine = try requireEngine()
        guard let scene = CalibrationSceneGenerator.makeCIImage(preset: .daylightPortrait, width: 240, height: 180) else {
            XCTFail("Could not create daylightPortrait calibration scene")
            return
        }

        let soft = engine.renderImage(scene, profile: BuiltInCameraProfiles.softPortrait, mode: .fullResolution, seed: 12)
        let night = engine.renderImage(scene, profile: BuiltInCameraProfiles.nightSnapshot, mode: .fullResolution, seed: 12)

        let softMetrics = CameraPreviewRenderer.analyzeMetrics(of: soft, using: engine.ciContext)
        let nightMetrics = CameraPreviewRenderer.analyzeMetrics(of: night, using: engine.ciContext)

        XCTAssertLessThan(
            softMetrics.tonalContrastSpread,
            nightMetrics.tonalContrastSpread,
            "Soft Portrait should preserve lower global contrast than Night Snapshot."
        )
        XCTAssertGreaterThan(
            softMetrics.shadowP05Luminance,
            nightMetrics.shadowP05Luminance,
            "Soft Portrait should maintain more lifted shadow detail than Night Snapshot."
        )
    }

    func testCCDFlashResolvesHigherMicroContrastAcuityThanSoftPortrait() throws {
        let engine = try requireEngine()
        guard let scene = CalibrationSceneGenerator.makeCIImage(preset: .directFlashIndoor, width: 320, height: 240) else {
            XCTFail("Could not create directFlashIndoor calibration scene")
            return
        }

        let ccd = engine.renderImage(scene, profile: BuiltInCameraProfiles.ccdFlash, flashFired: true, mode: .fullResolution, seed: 13)
        let soft = engine.renderImage(scene, profile: BuiltInCameraProfiles.softPortrait, flashFired: false, mode: .fullResolution, seed: 13)

        let ccdMetrics = CameraPreviewRenderer.analyzeMetrics(of: ccd, using: engine.ciContext)
        let softMetrics = CameraPreviewRenderer.analyzeMetrics(of: soft, using: engine.ciContext)

        XCTAssertGreaterThan(
            ccdMetrics.edgeSharpnessEnergy,
            softMetrics.edgeSharpnessEnergy,
            "CCD Flash must produce crisper digital edge acuity than Soft Portrait."
        )
    }

    func testNightSnapshotProducesStrongerVignetteAndGrainThanMilkAndCream() throws {
        let engine = try requireEngine()
        guard let scene = CalibrationSceneGenerator.makeCIImage(preset: .daylightPortrait, width: 240, height: 180) else {
            XCTFail("Could not create calibration scene")
            return
        }

        let night = engine.renderImage(scene, profile: BuiltInCameraProfiles.nightSnapshot, flashFired: true, mode: .fullResolution, seed: 14)
        let milk = engine.renderImage(scene, profile: BuiltInCameraProfiles.milkAndCream, flashFired: false, mode: .fullResolution, seed: 14)

        let nightMetrics = CameraPreviewRenderer.analyzeMetrics(of: night, using: engine.ciContext)
        let milkMetrics = CameraPreviewRenderer.analyzeMetrics(of: milk, using: engine.ciContext)

        XCTAssertLessThan(
            nightMetrics.cornerToCenterRatio,
            milkMetrics.cornerToCenterRatio,
            "Night Snapshot direct flash + disposable vignette should darken corners significantly more than Milk & Cream."
        )
        XCTAssertGreaterThan(
            nightMetrics.midtoneNoiseStdDev,
            milkMetrics.midtoneNoiseStdDev,
            "Night Snapshot ISO 800 emulsion must exhibit higher midtone grain texture than Milk & Cream."
        )
    }

    func testPreviewToExportFidelityHoldsAcrossAllFiveLaunchCameras() throws {
        let engine = try requireEngine()
        guard let previewScene = CalibrationSceneGenerator.makeCIImage(preset: .goldenHour, width: 240, height: 180),
              let fullResScene = CalibrationSceneGenerator.makeCIImage(preset: .goldenHour, width: 720, height: 540) else {
            XCTFail("Could not create resolution invariance calibration scenes")
            return
        }

        for profile in BuiltInCameraProfiles.initialCollection {
            let previewOut = engine.renderImage(previewScene, profile: profile, mode: .livePreview, seed: 25)
            let fullResOut = engine.renderImage(fullResScene, profile: profile, mode: .fullResolution, seed: 25)

            let pMetrics = CameraPreviewRenderer.analyzeMetrics(of: previewOut, using: engine.ciContext)
            let fMetrics = CameraPreviewRenderer.analyzeMetrics(of: fullResOut, using: engine.ciContext)

            XCTAssertEqual(pMetrics.meanR, fMetrics.meanR, accuracy: 0.035, "\(profile.displayName) R mismatch")
            XCTAssertEqual(pMetrics.meanG, fMetrics.meanG, accuracy: 0.035, "\(profile.displayName) G mismatch")
            XCTAssertEqual(pMetrics.meanB, fMetrics.meanB, accuracy: 0.035, "\(profile.displayName) B mismatch")
        }
    }

    func testDateStampOverrideVisiblyModifiesFinalRenderOnlyWhenEnabled() async throws {
        let engine = try requireEngine()
        let renderer = CameraPreviewRenderer(engine: engine)
        guard let jpegData = await renderer.renderOriginalSceneData(preset: .directFlashIndoor, width: 640, height: 480) else {
            XCTFail("Could not encode calibration JPEG")
            return
        }

        let payload = CapturedPhotoPayload(
            data: jpegData,
            fileExtension: "jpg",
            pixelWidth: 640,
            pixelHeight: 480,
            exif: PhotoEXIFSummary(flashFired: true),
            capturedAt: Date(timeIntervalSince1970: 1_765_000_000)
        )

        let unstamped = try await engine.renderFinalPhoto(
            from: payload,
            profile: BuiltInCameraProfiles.ccdFlash,
            recipe: nil,
            aspectRatio: .fourByThree,
            dateStampOverride: DateStampStyle.none
        )

        let stamped = try await engine.renderFinalPhoto(
            from: payload,
            profile: BuiltInCameraProfiles.ccdFlash,
            recipe: nil,
            aspectRatio: .fourByThree,
            dateStampOverride: .quartzAmber
        )

        XCTAssertNotEqual(unstamped.data, stamped.data, "Enabling quartz date stamp should visibly burn the date into the processed image.")
    }

    @MainActor
    func testCameraViewModelSyncsDateStampDefaultsAndCyclesCleanly() {
        let vm = CameraViewModel(
            catalogService: CameraCatalogRepository(),
            cameraService: MockCameraCaptureService(),
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        XCTAssertEqual(vm.dateStampStyle, .none)

        vm.selectCamera(BuiltInCameraProfiles.ccdFlash)
        XCTAssertEqual(vm.dateStampStyle, .quartzAmber)

        vm.selectCamera(BuiltInCameraProfiles.nightSnapshot)
        XCTAssertEqual(vm.dateStampStyle, .ccdRed)

        vm.cycleDateStampStyle()
        XCTAssertEqual(vm.dateStampStyle, .classicWhite)
        vm.cycleDateStampStyle()
        XCTAssertEqual(vm.dateStampStyle, .none)
    }
}
