import Foundation
@testable import GRAINY
import GrainyCamera
import GrainyCameraCatalog
import GrainyCore
import GrainyStorage
import XCTest

final class AppNavigationAndViewModelTests: XCTestCase {

    @MainActor
    func testAppStartsCameraFirstAndDeepLinksFromExplore() {
        let suiteName = "com.grainycamera.app.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let container = AppContainer(
            cameraService: MockCameraCaptureService(),
            settingsStore: AppSettingsStore(userDefaults: defaults)
        )

        XCTAssertEqual(container.router.selectedTab, .camera)
        XCTAssertEqual(container.cameraViewModel.activeCamera.id, LaunchCameraID.milkAndCream)

        container.router.openCameras()
        XCTAssertEqual(container.router.selectedTab, .cameras)

        container.router.openFilm()
        XCTAssertEqual(container.router.selectedTab, .film)

        container.router.openExplore()
        XCTAssertEqual(container.router.selectedTab, .film)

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
}
