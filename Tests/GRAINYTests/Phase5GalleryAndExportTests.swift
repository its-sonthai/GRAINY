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

actor MockPhotoLibraryExporter: PhotoLibraryExporting {
    var exportedVariants: [PhotoExportVariant] = []
    var exportedURLs: [URL] = []
    var exportedDataBlobsCount: Int = 0

    nonisolated func authorizationStatus() -> PhotoLibraryAuthorizationStatus {
        .authorized
    }

    func requestAddOnlyAuthorization() async -> PhotoLibraryAuthorizationStatus {
        .authorized
    }

    func exportPhotoToLibrary(fileURL: URL, variant: PhotoExportVariant) async throws {
        exportedURLs.append(fileURL)
        exportedVariants.append(variant)
    }

    func exportImageDataToLibrary(_ data: Data, fileExtension: String) async throws {
        exportedDataBlobsCount += 1
    }

    func prepareShareFileURL(
        sourceFileURL: URL,
        variant: PhotoExportVariant,
        suggestedFileName: String
    ) async throws -> URL {
        sourceFileURL
    }

    func prepareShareDataURL(
        _ data: Data,
        suggestedFileName: String,
        fileExtension: String
    ) async throws -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("\(suggestedFileName).\(fileExtension)")
    }
}

final class Phase5GalleryAndExportTests: XCTestCase {

    private func makeLargeTestJPEG(width: Int, height: Int) throws -> Data {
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
            throw GrainyError.storageOperationFailed(reason: "Failed to allocate test CGContext")
        }
        ctx.setFillColor(CGColor(srgbRed: 0.45, green: 0.52, blue: 0.39, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        guard let cgImage = ctx.makeImage() else {
            throw GrainyError.storageOperationFailed(reason: "Failed to make test CGImage")
        }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw GrainyError.storageOperationFailed(reason: "Failed to make test JPEG destination")
        }
        let metadata: [CFString: Any] = [
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifFocalLenIn35mmFilm: 50.0,
                kCGImagePropertyExifISOSpeedRatings: [160],
                kCGImagePropertyExifExposureTime: 0.008
            ]
        ]
        CGImageDestinationAddImage(dest, cgImage, metadata as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return data as Data
    }

    @MainActor
    func testSwiftDataStoreSupportsFavoritesAlbumsAndOrphanCleanupOnDelete() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = SwiftDataPhotoStore(modelContainer: container)

        let photo = CapturedPhoto(
            cameraID: LaunchCameraID.softPortrait,
            cameraDisplayName: "SOFT PORTRAIT",
            aspectRatio: .fourByFive,
            pixelWidth: 2400,
            pixelHeight: 3000,
            originalRelativePath: "originals/p1.heic",
            processedRelativePath: "processed/p1.heic",
            thumbnailRelativePath: "thumbs/p1.jpg"
        )
        try store.insert(photo)

        // Toggle favorite
        try store.setFavorite(true, for: photo.id)
        XCTAssertEqual(try store.photo(id: photo.id)?.isFavorite, true)

        // Create, assign, rename album
        let album = try store.createAlbum(title: "Autumn Portraits")
        try store.addPhoto(photo.id, toAlbum: album.id)
        XCTAssertEqual(try store.photoIDs(inAlbum: album.id), [photo.id])
        XCTAssertTrue(try store.albumIDs(containing: photo.id).contains(album.id))

        try store.renameAlbum(id: album.id, newTitle: "Kyoto Portraits")
        XCTAssertEqual(try store.allAlbums().first?.title, "Kyoto Portraits")

        // Delete photo and confirm album has no dangling reference
        try store.deletePhoto(id: photo.id)
        XCTAssertNil(try store.photo(id: photo.id))
        XCTAssertTrue(try store.photoIDs(inAlbum: album.id).isEmpty)

        // Delete album cleanly
        try store.deleteAlbum(id: album.id)
        XCTAssertTrue(try store.allAlbums().isEmpty)
    }

    @MainActor
    func testPhotoDetailViewModelManagesOriginalCleanupAndFreeTierExportGating() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyPhase5Tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let vault = PhotoFileVault(baseDirectory: tempDir)
        let modelContainer = try ModelContainerFactory.makeContainer(inMemory: true)
        let store = SwiftDataPhotoStore(modelContainer: modelContainer)
        let mockExporter = MockPhotoLibraryExporter()

        let jpegBytes = try makeLargeTestJPEG(width: 800, height: 600)
        let payload = CapturedPhotoPayload(
            data: jpegBytes,
            fileExtension: "jpg",
            pixelWidth: 800,
            pixelHeight: 600,
            exif: PhotoEXIFSummary(focalLengthMM: 50, iso: 160)
        )

        let saved = try await vault.persistCapture(
            originalPayload: payload,
            processedPayload: payload,
            camera: BuiltInCameraProfiles.softPortrait,
            recipe: nil,
            aspectRatio: .fourByThree,
            saveOriginal: true
        )
        try store.insert(saved)

        let detailVM = PhotoDetailViewModel(
            photos: [saved],
            initialPhotoID: saved.id,
            photoVault: vault,
            photoStore: store,
            photoExporter: mockExporter,
            catalogService: CameraCatalogRepository(),
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        await detailVM.loadCurrentPhotoDetails()
        XCTAssertTrue(detailVM.hasOriginalCopy)
        XCTAssertGreaterThan(detailVM.processedByteSize, 0)
        XCTAssertGreaterThan(detailVM.originalByteSize, 0)

        // Free tier blocks Full Native Pro export and allows Standard export
        await detailVM.exportCurrentPhoto(variant: .processedFullResolution)
        let blockedCount = await mockExporter.exportedVariants.count
        XCTAssertEqual(blockedCount, 0)
        XCTAssertNotNil(detailVM.statusMessage)

        await detailVM.exportCurrentPhoto(variant: .processedStandard)
        let exportedVariants = await mockExporter.exportedVariants
        XCTAssertEqual(exportedVariants, [.processedStandard])

        // Removing original copy reclaims original bytes while keeping processed image intact
        await detailVM.removeOriginalCopyOnly()
        XCTAssertFalse(detailVM.hasOriginalCopy)
        XCTAssertNil(try store.photo(id: saved.id)?.originalRelativePath)
        let processedStillExists = await vault.loadData(for: saved.processedRelativePath)
        XCTAssertNotNil(processedStillExists)

        let summary = await vault.storageSummary()
        XCTAssertEqual(summary.originalBytes, 0)
        XCTAssertGreaterThan(summary.processedBytes, 0)
    }

    func testPhotoLibraryExporterScalesStandardShareTo2400pxAndPreservesEXIF() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyExportScale-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Create a 3200x2400 high-resolution test image (> 2400px standard cap)
        let sourceData = try makeLargeTestJPEG(width: 3200, height: 2400)
        let sourceURL = tempDir.appendingPathComponent("highres.jpg")
        try sourceData.write(to: sourceURL)

        let exporter = PhotoLibraryExporter()

        let standardShareURL = try await exporter.prepareShareFileURL(
            sourceFileURL: sourceURL,
            variant: .processedStandard,
            suggestedFileName: "GRAINY_TEST_STD"
        )
        defer { try? FileManager.default.removeItem(at: standardShareURL) }

        let stdBytes = try Data(contentsOf: standardShareURL)
        let stdMeta = EXIFMetadataExtractor.extract(from: stdBytes)
        XCTAssertEqual(stdMeta.pixelWidth, 2400)
        XCTAssertEqual(stdMeta.pixelHeight, 1800)
        XCTAssertEqual(stdMeta.exif.iso, 160)
        XCTAssertEqual(stdMeta.exif.focalLengthMM, 50.0)

        let fullShareURL = try await exporter.prepareShareFileURL(
            sourceFileURL: sourceURL,
            variant: .processedFullResolution,
            suggestedFileName: "GRAINY_TEST_FULL"
        )
        defer { try? FileManager.default.removeItem(at: fullShareURL) }

        let fullBytes = try Data(contentsOf: fullShareURL)
        XCTAssertEqual(fullBytes, sourceData, "Full native export must preserve exact unprocessed bytes.")
    }
}
