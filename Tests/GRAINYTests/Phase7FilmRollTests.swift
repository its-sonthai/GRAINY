import CoreGraphics
import Foundation
@testable import GRAINY
import GrainyCamera
import GrainyCameraCatalog
import GrainyCore
import GrainyImaging
import GrainyStorage
import ImageIO
import UniformTypeIdentifiers
import XCTest

private final class TestProEntitlementService: EntitlementServicing {
    let state: SubscriptionState
    init(isPro: Bool) {
        self.state = SubscriptionState(plan: isPro ? .annual : .free, isProActive: isPro)
    }
    func currentState() async -> SubscriptionState { state }
    func refreshEntitlements() async throws -> SubscriptionState { state }
    func restorePurchases() async throws -> SubscriptionState { state }
}

final class Phase7FilmRollTests: XCTestCase {

    private func makeTestFrameJPEG(color: (CGFloat, CGFloat, CGFloat)) throws -> Data {
        let colorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: 480,
            height: 360,
            bitsPerComponent: 8,
            bytesPerRow: 480 * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw GrainyError.storageOperationFailed(reason: "Failed to allocate test CGContext")
        }
        ctx.setFillColor(CGColor(srgbRed: color.0, green: color.1, blue: color.2, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: 480, height: 360))
        guard let img = ctx.makeImage() else {
            throw GrainyError.storageOperationFailed(reason: "Failed to create test CGImage")
        }
        let mutable = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutable as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw GrainyError.storageOperationFailed(reason: "Failed to create JPEG destination")
        }
        CGImageDestinationAddImage(dest, img, nil)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return mutable as Data
    }

    @MainActor
    func testFreeTierAllows12ExpInstantRollAndGates24Exp36ExpAndBlindMode() async throws {
        let modelContainer = try ModelContainerFactory.makeContainer(inMemory: true)
        let rollStore = SwiftDataFilmRollStore(modelContainer: modelContainer)
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyRollGate-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let vm = FilmRollViewModel(
            rollStore: rollStore,
            catalogService: CameraCatalogRepository(),
            recipeStore: SwiftDataRecipeStore(modelContainer: modelContainer),
            photoVault: PhotoFileVault(baseDirectory: tempDir),
            photoExporter: MockPhotoLibraryExporter(),
            contactSheetRenderer: ContactSheetRenderer(),
            entitlementService: TestProEntitlementService(isPro: false),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        await vm.refresh()
        XCTAssertTrue(vm.canSelectCapacity(.twelve))
        XCTAssertFalse(vm.canSelectCapacity(.twentyFour))
        XCTAssertFalse(vm.canSelectCapacity(.thirtySix))
        XCTAssertFalse(vm.canEnableBlindMode)

        // 24 exp blocked on Free tier
        vm.selectedCapacity = .twentyFour
        XCTAssertNil(vm.createAndLoadRoll())
        XCTAssertNotNil(vm.statusMessage)

        // Blind mode blocked on Free tier
        vm.selectedCapacity = .twelve
        vm.isBlindModeEnabled = true
        XCTAssertNil(vm.createAndLoadRoll())

        // 12 exp instant review succeeds on Free tier
        vm.isBlindModeEnabled = false
        vm.newRollTitle = "Morning Walk"
        let created = vm.createAndLoadRoll()
        XCTAssertEqual(created?.capacity, .twelve)
        XCTAssertEqual(created?.title, "Morning Walk")
    }

    @MainActor
    func testBlindRollSealsGalleryAndFilmstripUntilAll12ExposuresCompleteAndDevelop() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyBlindRoll-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let modelContainer = try ModelContainerFactory.makeContainer(inMemory: true)
        let photoStore = SwiftDataPhotoStore(modelContainer: modelContainer)
        let recipeStore = SwiftDataRecipeStore(modelContainer: modelContainer)
        let rollStore = SwiftDataFilmRollStore(modelContainer: modelContainer)
        let vault = PhotoFileVault(baseDirectory: tempDir)
        let mockExporter = MockPhotoLibraryExporter()
        let proEntitlements = TestProEntitlementService(isPro: true)

        let frameBytes = try makeTestFrameJPEG(color: (0.76, 0.48, 0.20))
        let payload = CapturedPhotoPayload(
            data: frameBytes,
            fileExtension: "jpg",
            pixelWidth: 480,
            pixelHeight: 360,
            exif: PhotoEXIFSummary(focalLengthMM: 35, iso: 400)
        )
        let mockCamera = MockCameraCaptureService(
            authStatus: .authorized,
            samplePayload: payload
        )

        let rollVM = FilmRollViewModel(
            rollStore: rollStore,
            catalogService: CameraCatalogRepository(),
            recipeStore: recipeStore,
            photoVault: vault,
            photoExporter: mockExporter,
            contactSheetRenderer: ContactSheetRenderer(),
            entitlementService: proEntitlements,
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )
        await rollVM.refresh()

        rollVM.newRollTitle = "Sealed Kyoto Roll"
        rollVM.selectedCapacity = .twelve
        rollVM.selectedCamera = BuiltInCameraProfiles.goldenSummer
        rollVM.isBlindModeEnabled = true
        let blindRoll = try XCTUnwrap(rollVM.createAndLoadRoll())

        let cameraVM = CameraViewModel(
            catalogService: CameraCatalogRepository(),
            cameraService: mockCamera,
            simulationService: PassThroughSimulationService(),
            photoVault: vault,
            photoStore: photoStore,
            recipeStore: recipeStore,
            rollStore: rollStore,
            entitlementService: proEntitlements,
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )
        await cameraVM.onCameraAppear()
        cameraVM.loadFilmRoll(blindRoll)
        XCTAssertTrue(cameraVM.isFilmstripSealedByBlindRoll)

        let galleryVM = GalleryViewModel(
            photoVault: vault,
            photoStore: photoStore,
            rollStore: rollStore,
            photoExporter: mockExporter,
            catalogService: CameraCatalogRepository(),
            entitlementService: proEntitlements,
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        // Shoot 11 frames: blind roll must stay sealed in Camera filmstrip AND Gallery AND Roll detail
        for i in 1...11 {
            await cameraVM.performPhotoCapture()
            XCTAssertNil(cameraVM.lastCapturedThumbnailData, "Frame \(i) leaked thumbnail while Blind Roll was sealed!")
            XCTAssertEqual(cameraVM.activeFilmRoll?.capturedCount, i)
        }

        let allStoredBeforeComplete = try rollStore.photos(inRoll: blindRoll.id)
        XCTAssertEqual(allStoredBeforeComplete.count, 11)
        XCTAssertTrue(galleryVM.filteredPhotos(from: allStoredBeforeComplete).isEmpty, "Blind roll frames leaked into Gallery before completion!")
        XCTAssertNil(rollVM.developRoll(try XCTUnwrap(try rollStore.roll(id: blindRoll.id))), "Blind roll must not develop before all 12 frames complete.")

        // Shoot 12th final frame -> transitions automatically to .readyToDevelop!
        await cameraVM.performPhotoCapture()
        XCTAssertNil(cameraVM.activeFilmRoll)
        let readyRoll = try XCTUnwrap(cameraVM.completedRollReadyToDevelop)
        XCTAssertEqual(readyRoll.state, .readyToDevelop)
        XCTAssertEqual(readyRoll.capturedCount, 12)

        // Develop roll -> reveals all 12 frames, renders 35mm contact sheet, and batch exports complete roll!
        let developed = try XCTUnwrap(rollVM.developRoll(readyRoll))
        XCTAssertEqual(developed.state, .developed)
        XCTAssertTrue(developed.canPreviewPhotos)

        let visibleAfterDevelop = galleryVM.filteredPhotos(from: try rollStore.photos(inRoll: developed.id))
        XCTAssertEqual(visibleAfterDevelop.count, 12)

        let contactSheetData = await rollVM.generateContactSheet(for: developed)
        let sheetBytes = try XCTUnwrap(contactSheetData)
        let sheetMeta = EXIFMetadataExtractor.extract(from: sheetBytes)
        XCTAssertEqual(sheetMeta.pixelWidth, 2400)
        XCTAssertGreaterThan(sheetMeta.pixelHeight, 800)

        await rollVM.exportCompleteRollToPhotos(developed, includeContactSheet: true)
        let exportedFrames = await mockExporter.exportedURLs.count
        let exportedSheets = await mockExporter.exportedDataBlobsCount
        XCTAssertEqual(exportedFrames, 12)
        XCTAssertEqual(exportedSheets, 1)
    }

    func testContactSheetRendererHandlesFull36ExposureRollCleanly() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainySheet36-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let sampleURL = tempDir.appendingPathComponent("frame.jpg")
        try makeTestFrameJPEG(color: (0.35, 0.42, 0.31)).write(to: sampleURL)

        let roll = FilmRoll(
            title: "36 Exposure Street Roll",
            cameraID: LaunchCameraID.nightSnapshot,
            cameraDisplayName: "NIGHT SNAPSHOT",
            capacity: .thirtySix,
            capturedCount: 36,
            isBlindMode: false,
            state: .developed,
            developedAt: Date()
        )

        let frames = (1...36).map { ContactSheetFrameInput(frameNumber: $0, fileURL: sampleURL) }
        let renderer = ContactSheetRenderer()
        let sheetData = try await renderer.renderContactSheet(roll: roll, frames: frames, stockCode: "NS-800")

        let meta = EXIFMetadataExtractor.extract(from: sheetData)
        XCTAssertEqual(meta.pixelWidth, 2400)
        XCTAssertGreaterThan(meta.pixelHeight, 1800)
    }
}
