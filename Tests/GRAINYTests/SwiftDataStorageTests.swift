import Foundation
import GrainyCameraCatalog
import GrainyCore
import GrainyStorage
import SwiftData
import XCTest

final class SwiftDataStorageTests: XCTestCase {

    @MainActor
    func testInMemoryContainerPersistsPhotoRecipeRollAndAlbumRoundTrips() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext

        let photo = CapturedPhoto(
            cameraID: LaunchCameraID.milkAndCream,
            cameraDisplayName: "MILK & CREAM",
            aspectRatio: .threeByTwo,
            pixelWidth: 4032,
            pixelHeight: 2688,
            originalRelativePath: "originals/test_01.heic",
            processedRelativePath: "processed/test_01.heic",
            thumbnailRelativePath: "thumbs/test_01.jpg",
            isFavorite: true,
            exif: PhotoEXIFSummary(focalLengthMM: 26, apertureFNumber: 1.6, iso: 200, shutterSpeedDescription: "1/250", flashFired: false)
        )

        let recipe = CameraRecipe.baseline(from: BuiltInCameraProfiles.softPortrait, name: "Studio Soft")
        let roll = FilmRoll(
            title: "Morning Walk",
            cameraID: LaunchCameraID.goldenSummer,
            cameraDisplayName: "GOLDEN SUMMER",
            capacity: .twelve,
            capturedCount: 3,
            isBlindMode: true
        )
        let album = AlbumEntity(title: "Summer 2026", photoIDs: [photo.id])

        context.insert(CapturedPhotoEntity(from: photo))
        context.insert(CustomRecipeEntity(from: recipe))
        context.insert(FilmRollEntity(from: roll))
        context.insert(album)
        try context.save()

        let fetchedPhotos = try context.fetch(FetchDescriptor<CapturedPhotoEntity>())
        let fetchedRecipes = try context.fetch(FetchDescriptor<CustomRecipeEntity>())
        let fetchedRolls = try context.fetch(FetchDescriptor<FilmRollEntity>())
        let fetchedAlbums = try context.fetch(FetchDescriptor<AlbumEntity>())

        XCTAssertEqual(fetchedPhotos.count, 1)
        XCTAssertEqual(fetchedPhotos.first?.toDomain().id, photo.id)
        XCTAssertEqual(fetchedPhotos.first?.toDomain().exif.iso, 200)

        XCTAssertEqual(fetchedRecipes.count, 1)
        XCTAssertEqual(fetchedRecipes.first?.toDomain().name, "Studio Soft")

        XCTAssertEqual(fetchedRolls.count, 1)
        XCTAssertEqual(fetchedRolls.first?.toDomain().remainingExposures, 9)

        XCTAssertEqual(fetchedAlbums.count, 1)
        XCTAssertEqual(fetchedAlbums.first?.toDomain().photoCount, 1)
    }

    @MainActor
    func testAppSettingsStorePersistsAndResetsSettings() {
        let suiteName = "com.grainycamera.tests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Failed to allocate isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = AppSettingsStore(userDefaults: defaults)
        store.settings.saveOriginalPhotos = false
        store.settings.exportFormat = .jpeg
        store.settings.analyticsEnabled = false
        store.settings.showCompositionGrid = true
        store.settings.language = .vietnamese

        let reloaded = AppSettingsStore(userDefaults: defaults)
        XCTAssertFalse(reloaded.settings.saveOriginalPhotos)
        XCTAssertEqual(reloaded.settings.exportFormat, .jpeg)
        XCTAssertFalse(reloaded.settings.analyticsEnabled)
        XCTAssertTrue(reloaded.settings.showCompositionGrid)
        XCTAssertEqual(reloaded.settings.language, .vietnamese)

        reloaded.resetToDefaults()
        XCTAssertTrue(reloaded.settings.saveOriginalPhotos)
        XCTAssertEqual(reloaded.settings.exportFormat, .heif)
        XCTAssertFalse(reloaded.settings.showCompositionGrid)
        XCTAssertEqual(reloaded.settings.language, .english)

        // Verify backward-compatible decoding of legacy settings JSON missing language & showCompositionGrid
        let legacyJSON = Data("""
        {"saveOriginalPhotos":true,"exportFormat":"HEIF","exportQuality":"Standard","includeLocationMetadata":false,"shutterHapticsEnabled":true,"shutterSoundEnabled":true,"analyticsEnabled":true,"showFramelines":true}
        """.utf8)
        let decodedLegacy = try? JSONDecoder().decode(AppSettings.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy?.language, .english)
        XCTAssertEqual(decodedLegacy?.showCompositionGrid, false)
    }
}
