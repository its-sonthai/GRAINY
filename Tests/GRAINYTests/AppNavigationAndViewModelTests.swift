import Foundation
@testable import GRAINY
import GrainyCamera
import GrainyCameraCatalog
import GrainyCore
import GrainyStorage
import GrainyUI
import XCTest

final class AppNavigationAndViewModelTests: XCTestCase {

    @MainActor
    func testAppStartsCameraFirstAndDeepLinksThroughFourMinimalTabs() {
        let suiteName = "com.grainycamera.app.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let container = AppContainer(
            cameraService: MockCameraCaptureService(),
            settingsStore: AppSettingsStore(userDefaults: defaults)
        )

        XCTAssertEqual(RootTab.allCases.count, 4)
        XCTAssertEqual(container.router.selectedTab, .camera)
        XCTAssertEqual(container.cameraViewModel.activeCamera.id, LaunchCameraID.milkAndCream)

        container.router.openCameras()
        XCTAssertEqual(container.router.selectedTab, .collection)
        XCTAssertEqual(container.router.selectedCollectionSection, .cameras)

        container.router.openFilm()
        XCTAssertEqual(container.router.selectedTab, .collection)
        XCTAssertEqual(container.router.selectedCollectionSection, .film)

        container.router.openExplore()
        XCTAssertEqual(container.router.selectedTab, .collection)
        XCTAssertEqual(container.router.selectedCollectionSection, .recipes)

        container.router.openGallery()
        XCTAssertEqual(container.router.selectedTab, .gallery)

        container.router.openProfile()
        XCTAssertEqual(container.router.selectedTab, .profile)

        container.activateCameraInViewfinder(BuiltInCameraProfiles.ccdFlash)
        XCTAssertEqual(container.router.selectedTab, .camera)
        XCTAssertEqual(container.cameraViewModel.activeCamera.id, LaunchCameraID.ccdFlash)
        XCTAssertEqual(container.cameraViewModel.flashMode, .on)
        XCTAssertEqual(container.cameraViewModel.aspectRatio, .fourByThree)
    }

    @MainActor
    func testCameraViewModelCyclesControlsWithinProfileBounds() {
        let vm = CameraViewModel(
            catalogService: CameraCatalogRepository(),
            cameraService: MockCameraCaptureService(),
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        vm.selectCamera(BuiltInCameraProfiles.nightSnapshot)
        XCTAssertEqual(vm.flashMode, .on)
        XCTAssertEqual(vm.aspectRatio, .threeByTwo)

        vm.cycleFlashMode()
        XCTAssertEqual(vm.flashMode, .off)

        vm.cycleAspectRatio()
        XCTAssertTrue(BuiltInCameraProfiles.nightSnapshot.framing.allowedAspectRatios.contains(vm.aspectRatio))

        vm.cycleTimer()
        XCTAssertEqual(vm.timerDuration, .threeSeconds)
        vm.cycleTimer()
        XCTAssertEqual(vm.timerDuration, .tenSeconds)
        vm.cycleTimer()
        XCTAssertEqual(vm.timerDuration, .off)
    }

    @MainActor
    func testLockedPremiumCameraIsBlockedWhenEntitlementIsFree() {
        let lockedProfile = CameraProfile(
            id: "grainy.test.locked",
            displayName: "LOCKED TEST",
            subtitle: "Pro Stock",
            storyBlurb: "Test locked camera",
            category: .experimental,
            accessTier: .subscriptionOnly,
            sortOrder: 99,
            colorScience: BuiltInCameraProfiles.milkAndCream.colorScience,
            toneResponse: BuiltInCameraProfiles.milkAndCream.toneResponse,
            texture: BuiltInCameraProfiles.milkAndCream.texture,
            optics: BuiltInCameraProfiles.milkAndCream.optics,
            flash: BuiltInCameraProfiles.milkAndCream.flash,
            framing: BuiltInCameraProfiles.milkAndCream.framing,
            experience: BuiltInCameraProfiles.milkAndCream.experience
        )

        let catalog = CameraCatalogRepository(profiles: BuiltInCameraProfiles.initialCollection + [lockedProfile])
        let vm = CameraViewModel(
            catalogService: catalog,
            cameraService: MockCameraCaptureService(),
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        XCTAssertTrue(vm.isCameraLocked(lockedProfile))
        vm.selectCamera(lockedProfile)
        XCTAssertNotEqual(vm.activeCamera.id, lockedProfile.id)
        XCTAssertNotNil(vm.statusNotice)
    }

    func testMechanicalDialSliderFormatsCameraNativeUnits() {
        XCTAssertEqual(
            MechanicalDialSlider.formatDisplayValue(5600, range: 2500...10000, step: 100, unitSuffix: "K"),
            "5600K"
        )
        XCTAssertEqual(
            MechanicalDialSlider.formatDisplayValue(2.8, range: 1.4...11.0, step: 0.2, unitSuffix: "f"),
            "f/2.8"
        )
        XCTAssertEqual(
            MechanicalDialSlider.formatDisplayValue(1.15, range: 0.5...1.6, step: 0.05, unitSuffix: "×"),
            "1.15×"
        )
        XCTAssertEqual(
            MechanicalDialSlider.formatDisplayValue(0.32, range: 0.0...1.0, step: 0.02, unitSuffix: ""),
            "32%"
        )
        XCTAssertEqual(
            MechanicalDialSlider.formatDisplayValue(1.5, range: -2.0...4.0, step: 0.5, unitSuffix: ""),
            "+1.5"
        )
        XCTAssertEqual(
            MechanicalDialSlider.formatDisplayValue(0.0, range: -2.0...2.0, step: 0.1, unitSuffix: "EV"),
            "0 EV"
        )
    }

    func testFilmBrandFilterMatchesAllExpectedBrands() {
        let stocks = BuiltInFilmStocks.allStocks
        XCTAssertEqual(stocks.filter { FilmBrandFilter.all.matches($0) }.count, 19)
        XCTAssertGreaterThanOrEqual(stocks.filter { FilmBrandFilter.kodak.matches($0) }.count, 5)
        XCTAssertGreaterThanOrEqual(stocks.filter { FilmBrandFilter.fujifilm.matches($0) }.count, 5)
        XCTAssertEqual(stocks.filter { FilmBrandFilter.cinestill.matches($0) }.count, 1)
        XCTAssertEqual(stocks.filter { FilmBrandFilter.ilford.matches($0) }.count, 2)
        XCTAssertEqual(stocks.filter { FilmBrandFilter.experimental.matches($0) }.count, 6)
    }

    func testRecipeEditorLocalizationCoversAllScenesAndGroupsInEnglishAndVietnamese() {
        for scene in CalibrationSceneKind.allCases {
            XCTAssertFalse(L10n.calibrationSceneLabel(scene, language: .english).isEmpty)
            XCTAssertFalse(L10n.calibrationSceneLabel(scene, language: .vietnamese).isEmpty)
        }
        for group in LabParameterGroup.allCases {
            XCTAssertFalse(L10n.labGroupTitle(group, language: .english).isEmpty)
            XCTAssertFalse(L10n.labGroupTitle(group, language: .vietnamese).isEmpty)
        }
        XCTAssertEqual(L10n.calibrationSceneLabel(.goldenHour, language: .english), "Golden")
        XCTAssertEqual(L10n.calibrationSceneLabel(.goldenHour, language: .vietnamese), "Hoàng hôn")
    }
}
