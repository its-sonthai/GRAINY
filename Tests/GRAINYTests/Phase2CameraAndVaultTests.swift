import CoreGraphics
import Foundation
@testable import GRAINY
import GrainyCamera
import GrainyCameraCatalog
import GrainyCore
import GrainyStorage
import ImageIO
import UniformTypeIdentifiers
import XCTest

actor MockCameraCaptureService: CameraCaptureServicing {
    var authStatus: CameraAuthorizationStatus
    var grantPermissionResult: Bool
    var simulateNoHardware: Bool
    var capabilities: CameraCapabilities
    var samplePayload: CapturedPhotoPayload?

    private(set) var startCallCount = 0
    private(set) var stopCallCount = 0
    private(set) var lastFocusedPoint: NormalizedPoint?
    private(set) var lastExposureBias: Float?
    private(set) var lastZoomFactor: Double?
    private(set) var lastActiveProfileID: String?
    private(set) var lastActiveRecipeID: UUID?
    private(set) var lastNormalMode: Bool?
    private(set) var lastLensAttachment: OpticalLensAttachment?
    private(set) var lastHardwareWBMode: HardwareWhiteBalanceMode?
    private(set) var lastFrontMirrored: Bool?
    private(set) var captureCallCount = 0
    private(set) var videoStartCallCount = 0
    private(set) var videoStopCallCount = 0

    init(
        authStatus: CameraAuthorizationStatus = .authorized,
        grantPermissionResult: Bool = true,
        simulateNoHardware: Bool = false,
        capabilities: CameraCapabilities = CameraCapabilities(
            availableRearLenses: [.ultraWide, .wide, .telephoto],
            hasFrontCamera: true,
            isFlashSupported: true,
            minZoomFactor: 0.5,
            maxZoomFactor: 8.0,
            minExposureBias: -2.0,
            maxExposureBias: 2.0
        ),
        samplePayload: CapturedPhotoPayload? = nil
    ) {
        self.authStatus = authStatus
        self.grantPermissionResult = grantPermissionResult
        self.simulateNoHardware = simulateNoHardware
        self.capabilities = capabilities
        self.samplePayload = samplePayload
    }

    func authorizationStatus() async -> CameraAuthorizationStatus {
        authStatus
    }

    func requestAuthorization() async -> Bool {
        authStatus = grantPermissionResult ? .authorized : .denied
        return grantPermissionResult
    }

    func startSession() async throws -> CameraCapabilities {
        startCallCount += 1
        if simulateNoHardware {
            throw GrainyError.cameraHardwareUnavailable
        }
        return capabilities
    }

    func stopSession() async {
        stopCallCount += 1
    }

    func selectLens(_ lens: CameraLensChoice) async throws -> CameraCapabilities {
        lastZoomFactor = lens.zoomFactor
        return capabilities
    }

    func setZoomFactor(_ displayFactor: Double) async throws -> Double {
        let clamped = min(max(displayFactor, capabilities.minZoomFactor), capabilities.maxZoomFactor)
        lastZoomFactor = clamped
        return clamped
    }

    func setExposureBias(_ ev: Float) async throws {
        lastExposureBias = ev
    }

    func focusAndExpose(at normalizedPoint: NormalizedPoint) async throws {
        lastFocusedPoint = normalizedPoint
    }

    func updateActiveProfile(_ profile: CameraProfile) async {
        lastActiveProfileID = profile.id
    }

    func updateActiveRecipe(_ recipe: CameraRecipe?) async {
        lastActiveRecipeID = recipe?.id
    }

    func updateNormalMode(_ isNormalMode: Bool) async {
        lastNormalMode = isNormalMode
    }

    func updateActiveLensAttachment(_ lens: OpticalLensAttachment) async {
        lastLensAttachment = lens
    }

    func setHardwareWhiteBalance(_ mode: HardwareWhiteBalanceMode, customKelvin: Float) async throws {
        lastHardwareWBMode = mode
    }

    func setFrontCameraMirrored(_ mirrored: Bool) async {
        lastFrontMirrored = mirrored
    }

    func capturePhoto(_ request: PhotoCaptureRequest) async throws -> CapturedPhotoPayload {
        captureCallCount += 1
        if let samplePayload {
            return samplePayload
        }
        throw GrainyError.photoCaptureFailed(reason: "No sample payload configured in mock.")
    }

    func startVideoRecording() async throws {
        videoStartCallCount += 1
    }

    func stopVideoRecording() async throws -> URL {
        videoStopCallCount += 1
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mock_retro_\(UUID().uuidString).mov")
        try Data("MOCKMOV".utf8).write(to: tempURL)
        return tempURL
    }
}

final class Phase2CameraAndVaultTests: XCTestCase {

    private func makeTestJPEGData(width: Int = 800, height: Int = 600, orientation: Int = 1) throws -> Data {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw GrainyError.storageOperationFailed(reason: "Could not allocate CGContext")
        }
        ctx.setFillColor(red: 0.76, green: 0.48, blue: 0.20, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        guard let cgImage = ctx.makeImage() else {
            throw GrainyError.storageOperationFailed(reason: "Could not create CGImage")
        }

        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw GrainyError.storageOperationFailed(reason: "Could not create CGImageDestination")
        }

        let props: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation,
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifFocalLenIn35mmFilm: 35,
                kCGImagePropertyExifFNumber: 1.8,
                kCGImagePropertyExifISOSpeedRatings: [200],
                kCGImagePropertyExifExposureTime: 0.004,
                kCGImagePropertyExifFlash: 1
            ]
        ]
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return data as Data
    }

    func testEXIFMetadataExtractorParsesDimensionsOrientationAndExposure() throws {
        let rotatedJPEG = try makeTestJPEGData(width: 1200, height: 800, orientation: 6)
        let extracted = EXIFMetadataExtractor.extract(from: rotatedJPEG)

        // Orientation 6 represents 90° CW rotation, so logical width/height swap to 800x1200.
        XCTAssertEqual(extracted.pixelWidth, 800)
        XCTAssertEqual(extracted.pixelHeight, 1200)
        XCTAssertEqual(extracted.exif.focalLengthMM, 35.0)
        XCTAssertEqual(extracted.exif.apertureFNumber, 1.8)
        XCTAssertEqual(extracted.exif.iso, 200)
        XCTAssertEqual(extracted.exif.shutterSpeedDescription, "1/250")
        XCTAssertTrue(extracted.exif.flashFired)
        XCTAssertEqual(EXIFMetadataExtractor.formatShutterSpeed(2.0), "2.0s")
    }

    func testPhotoFileVaultPreservesUntouchedOriginalAndGeneratesSubsampledThumbnail() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyVaultTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let vault = PhotoFileVault(baseDirectory: tempDir)
        let originalBytes = try makeTestJPEGData(width: 1200, height: 900)
        let payload = CapturedPhotoPayload(
            data: originalBytes,
            fileExtension: "jpg",
            pixelWidth: 1200,
            pixelHeight: 900,
            exif: PhotoEXIFSummary(focalLengthMM: 35, iso: 200)
        )

        let saved = try await vault.persistCapture(
            originalPayload: payload,
            processedPayload: payload,
            camera: BuiltInCameraProfiles.milkAndCream,
            recipe: nil,
            aspectRatio: .fourByThree,
            saveOriginal: true
        )

        guard let originalPath = saved.originalRelativePath else {
            XCTFail("Expected originalRelativePath when saveOriginal is true")
            return
        }

        let loadedOriginal = await vault.loadData(for: originalPath)
        let loadedThumb = await vault.loadData(for: saved.thumbnailRelativePath)

        XCTAssertEqual(loadedOriginal, originalBytes, "Original photo bytes must be stored without recompression.")
        XCTAssertNotNil(loadedThumb)

        if let thumbData = loadedThumb {
            let thumbMeta = EXIFMetadataExtractor.extract(from: thumbData)
            XCTAssertLessThanOrEqual(max(thumbMeta.pixelWidth, thumbMeta.pixelHeight), 480)
        }

        await vault.deleteFiles(for: saved)
        let deletedData = await vault.loadData(for: saved.processedRelativePath)
        XCTAssertNil(deletedData)
    }

    func testLiveFrameStoreIncrementsGenerationOnProfileUpdate() {
        let store = LiveFrameStore()
        XCTAssertEqual(store.snapshot().generation, 0)

        store.updateActiveProfile(BuiltInCameraProfiles.goldenSummer)
        let snap = store.snapshot()
        XCTAssertEqual(snap.generation, 1)
        XCTAssertEqual(snap.activeProfile?.id, LaunchCameraID.goldenSummer)
    }

    @MainActor
    func testCameraViewModelPermissionStartFocusZoomAndCapturePersistence() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyCaptureFlow-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let jpegBytes = try makeTestJPEGData(width: 900, height: 600)
        let payload = CapturedPhotoPayload(
            data: jpegBytes,
            fileExtension: "jpg",
            pixelWidth: 900,
            pixelHeight: 600,
            exif: PhotoEXIFSummary(focalLengthMM: 35, iso: 400, shutterSpeedDescription: "1/250")
        )

        let mockCamera = MockCameraCaptureService(
            authStatus: .notDetermined,
            grantPermissionResult: true,
            samplePayload: payload
        )
        let modelContainer = try ModelContainerFactory.makeContainer(inMemory: true)
        let photoStore = SwiftDataPhotoStore(modelContainer: modelContainer)
        let vault = PhotoFileVault(baseDirectory: tempDir)

        let suiteName = "com.grainycamera.phase2.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let vm = CameraViewModel(
            catalogService: CameraCatalogRepository(),
            cameraService: mockCamera,
            photoVault: vault,
            photoStore: photoStore,
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false),
            settingsStore: AppSettingsStore(userDefaults: defaults)
        )

        await vm.onCameraAppear()
        XCTAssertEqual(vm.authorizationStatus, .notDetermined)
        XCTAssertEqual(vm.sessionState, .idle)

        await vm.requestCameraPermission()
        XCTAssertEqual(vm.authorizationStatus, .authorized)
        XCTAssertEqual(vm.sessionState, .running)

        vm.focusAndExpose(at: NormalizedPoint(x: 0.4, y: 0.6))
        vm.applyExposureBias(0.7)
        vm.updatePinchZoom(2.0)

        await vm.performPhotoCapture()
        XCTAssertEqual(vm.shutterAnimationID, 1)
        XCTAssertNotNil(vm.lastCapturedPhoto)
        XCTAssertNotNil(vm.lastCapturedThumbnailData)
        XCTAssertEqual(try photoStore.latestPhoto()?.id, vm.lastCapturedPhoto?.id)

        let captureCalls = await mockCamera.captureCallCount
        XCTAssertEqual(captureCalls, 1)
    }

    @MainActor
    func testCameraViewModelHandlesHardwareUnavailableGracefully() async {
        let mockCamera = MockCameraCaptureService(
            authStatus: .authorized,
            simulateNoHardware: true
        )
        let vm = CameraViewModel(
            catalogService: CameraCatalogRepository(),
            cameraService: mockCamera,
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        await vm.onCameraAppear()
        XCTAssertEqual(vm.sessionState, .hardwareUnavailable)

        vm.handleShutterTap()
        XCTAssertNotNil(vm.statusNotice)
        let captures = await mockCamera.captureCallCount
        XCTAssertEqual(captures, 0)
    }
}
