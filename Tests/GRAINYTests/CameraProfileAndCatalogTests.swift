import Foundation
import GrainyCameraCatalog
import GrainyCore
import XCTest

final class CameraProfileAndCatalogTests: XCTestCase {

    func testInitialCollectionContainsExactlyFiveLaunchCameras() {
        let profiles = BuiltInCameraProfiles.initialCollection

        XCTAssertEqual(profiles.count, 5)
        XCTAssertEqual(
            profiles.map(\.displayName),
            ["MILK & CREAM", "GOLDEN SUMMER", "CCD FLASH", "SOFT PORTRAIT", "NIGHT SNAPSHOT"]
        )

        let repository = CameraCatalogRepository()
        XCTAssertEqual(repository.allProfiles().count, BuiltInCameraProfiles.fullCollection.count)
        XCTAssertEqual(repository.allProfiles().count, 21)
        XCTAssertEqual(repository.allFilmStocks().count, 19)
        XCTAssertEqual(repository.builtInRecipePresets().count, 10)
    }

    func testAllLaunchProfilesPassMathematicalValidation() throws {
        let repository = CameraCatalogRepository()
        for profile in repository.allProfiles() {
            XCTAssertNoThrow(try profile.validate(), "Profile \(profile.id) failed validation")
            XCTAssertEqual(profile.colorScience.colorMatrix.values.count, 9)
            XCTAssertEqual(profile.toneResponse.toneCurvePoints.count, 5)
        }
    }

    func testLaunchProfilesProduceDistinctParameterSignatures() {
        let profiles = BuiltInCameraProfiles.initialCollection

        let uniqueMatrices = Set(profiles.map(\.colorScience.colorMatrix))
        let uniqueToneCurves = Set(profiles.map(\.toneResponse.toneCurvePoints))
        let uniqueKelvins = Set(profiles.map(\.colorScience.whiteBalanceKelvin))

        XCTAssertEqual(uniqueMatrices.count, 5, "Each launch camera must have a distinct color crosstalk matrix.")
        XCTAssertEqual(uniqueToneCurves.count, 5, "Each launch camera must have a distinct tone curve.")
        XCTAssertEqual(uniqueKelvins.count, 5, "Each launch camera must have a distinct white balance baseline.")

        // Verify CCD Flash uses electronic CCD noise model while film cameras use silver-halide grain
        XCTAssertEqual(BuiltInCameraProfiles.ccdFlash.texture.grainModel, .ccdDigitalNoise)
        XCTAssertEqual(BuiltInCameraProfiles.milkAndCream.texture.grainModel, .silverHalideColor)
        XCTAssertEqual(BuiltInCameraProfiles.nightSnapshot.flash.defaultMode, .on)
        XCTAssertEqual(BuiltInCameraProfiles.ccdFlash.flash.defaultMode, .on)
    }

    func testCameraProfileCodableRoundTrip() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        for profile in BuiltInCameraProfiles.initialCollection {
            let encoded = try encoder.encode(profile)
            let decoded = try decoder.decode(CameraProfile.self, from: encoded)
            XCTAssertEqual(decoded, profile)
        }
    }

    func testCameraRecipeBaselineAndDuplication() {
        let baseline = CameraRecipe.baseline(from: BuiltInCameraProfiles.goldenSummer)
        XCTAssertEqual(baseline.baseCameraID, LaunchCameraID.goldenSummer)
        XCTAssertEqual(baseline.temperature, BuiltInCameraProfiles.goldenSummer.colorScience.whiteBalanceKelvin)
        XCTAssertEqual(baseline.halation, BuiltInCameraProfiles.goldenSummer.optics.halationIntensity)

        let copy = baseline.duplicated(newName: "Golden Sunset")
        XCTAssertNotEqual(copy.id, baseline.id)
        XCTAssertEqual(copy.name, "Golden Sunset")
        XCTAssertEqual(copy.baseCameraID, baseline.baseCameraID)
    }

    func testSubscriptionStateNeverHardcodesProAndEnforcesFreeTierLimits() {
        let freeState = SubscriptionState.free
        XCTAssertFalse(freeState.isProActive)
        XCTAssertTrue(freeState.canAccess(.free))
        XCTAssertFalse(freeState.canAccess(.subscriptionOnly))
        XCTAssertFalse(freeState.canAccess(.cameraPack(packID: "pack.experimental")))
        XCTAssertTrue(freeState.canCreateCustomRecipe(existingCount: 2))
        XCTAssertFalse(freeState.canCreateCustomRecipe(existingCount: 3))

        let packState = SubscriptionState(
            plan: .free,
            isProActive: false,
            unlockedPackIDs: ["pack.experimental"]
        )
        XCTAssertTrue(packState.canAccess(.cameraPack(packID: "pack.experimental")))
        XCTAssertFalse(packState.canAccess(.subscriptionOnly))
    }

    func testFilmRollBlindModeLocksPreviewUntilDeveloped() {
        var blindRoll = FilmRoll(
            title: "Kyoto Weekend",
            cameraID: LaunchCameraID.milkAndCream,
            cameraDisplayName: "MILK & CREAM",
            capacity: .twentyFour,
            capturedCount: 10,
            isBlindMode: true,
            state: .active
        )
        XCTAssertEqual(blindRoll.remainingExposures, 14)
        XCTAssertFalse(blindRoll.canPreviewPhotos)

        blindRoll.capturedCount = 24
        blindRoll.state = .developed
        XCTAssertTrue(blindRoll.isComplete)
        XCTAssertTrue(blindRoll.canPreviewPhotos)
    }

    func testFeaturedStoriesReferenceValidLaunchCameras() {
        let repository = CameraCatalogRepository()
        for story in repository.featuredStories() {
            XCTAssertNotNil(
                repository.profile(for: story.featuredCameraID),
                "Story \(story.id) references missing camera \(story.featuredCameraID)"
            )
        }
    }
}
