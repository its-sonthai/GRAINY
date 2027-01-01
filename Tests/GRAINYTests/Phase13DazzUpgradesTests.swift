import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
@testable import GRAINY
import GrainyCamera
import GrainyCameraCatalog
import GrainyCore
import GrainyImaging
import GrainyStorage
import GrainyUI
import ImageIO
import Metal
import UniformTypeIdentifiers
import XCTest

final class Phase13DazzUpgradesTests: XCTestCase {

    private func requireEngine() throws -> CameraSimulationEngine {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw XCTSkip("No Metal GPU device available in test environment.")
        }
        return CameraSimulationEngine(metalDevice: device)
    }

    private func makeSolidDisplayP3Image(r: CGFloat, g: CGFloat, b: CGFloat, width: Int = 160, height: Int = 160) throws -> CIImage {
        let cs = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw GrainyError.storageOperationFailed(reason: "Failed to build CGContext")
        }
        ctx.setFillColor(CGColor(srgbRed: r, green: g, blue: b, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let cg = ctx.makeImage() else {
            throw GrainyError.storageOperationFailed(reason: "Failed to build CGImage")
        }
        return CIImage(cgImage: cg)
    }

    private func encodeJPEG(_ ciImage: CIImage, using context: CIContext) throws -> Data {
        let cs = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let cg = context.createCGImage(ciImage, from: ciImage.extent.integral, format: .RGBA8, colorSpace: cs) else {
            throw GrainyError.storageOperationFailed(reason: "Failed to rasterize JPEG")
        }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw GrainyError.storageOperationFailed(reason: "Failed to create JPEG destination")
        }
        CGImageDestinationAddImage(dest, cg, [kCGImageDestinationLossyCompressionQuality: 0.92] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return data as Data
    }

    // MARK: - Group A: Lens Attachments (Circular Fisheye, Wide Fisheye, ND Filter)

    func testCircularFisheyeMasksCornersAndNDFilterReducesExposureOnGPU() throws {
        let engine = try requireEngine()
        let uniformMidGray = try makeSolidDisplayP3Image(r: 0.65, g: 0.65, b: 0.65, width: 160, height: 160)

        let stdOut = engine.renderImage(
            uniformMidGray,
            profile: BuiltInCameraProfiles.x100Vintage,
            lensAttachment: .standard,
            mode: .fullResolution,
            seed: 5.0
        )
        let fisheyeOut = engine.renderImage(
            uniformMidGray,
            profile: BuiltInCameraProfiles.x100Vintage,
            lensAttachment: .fisheyeCircular,
            mode: .fullResolution,
            seed: 5.0
        )
        let ndOut = engine.renderImage(
            uniformMidGray,
            profile: BuiltInCameraProfiles.x100Vintage,
            lensAttachment: .ndFilter,
            mode: .fullResolution,
            seed: 5.0
        )

        let stdMetrics = CameraPreviewRenderer.analyzeMetrics(of: stdOut, using: engine.ciContext)
        let fishMetrics = CameraPreviewRenderer.analyzeMetrics(of: fisheyeOut, using: engine.ciContext)
        let ndMetrics = CameraPreviewRenderer.analyzeMetrics(of: ndOut, using: engine.ciContext)

        XCTAssertLessThan(fishMetrics.cornerLuminance, 0.08, "Circular fisheye corners must fall into optical black mask.")
        XCTAssertGreaterThan(fishMetrics.centerLuminance, 0.45, "Circular fisheye center must remain clearly exposed.")
        XCTAssertLessThan(ndMetrics.centerLuminance, stdMetrics.centerLuminance - 0.08, "ND filter (-0.60 EV) must noticeably darken midtones.")
    }

    // MARK: - Group A: Procedural Film Dust, Scratches & Instant Paper Texture

    func testInstantAndExperimentalProfilesEnableProceduralArtifactsAndRenderCleanly() throws {
        let engine = try requireEngine()
        let instantParams = ResolvedSimulationParameters.resolve(profile: BuiltInCameraProfiles.instant600)
        XCTAssertGreaterThan(instantParams.paperTextureAmount, 0.20)
        XCTAssertGreaterThan(instantParams.chemicalIrregularity, 0.20)
        XCTAssertGreaterThan(instantParams.dustAmount, 0.10)

        let expiredParams = ResolvedSimulationParameters.resolve(
            profile: BuiltInCameraProfiles.classicSLR,
            filmStock: BuiltInFilmStocks.expiredFilm
        )
        XCTAssertGreaterThanOrEqual(expiredParams.dustAmount, 0.28)
        XCTAssertGreaterThanOrEqual(expiredParams.scratchAmount, 0.20)

        guard let scene = CalibrationSceneGenerator.makeCIImage(preset: .daylightPortrait, width: 200, height: 150) else {
            XCTFail("Could not create calibration scene")
            return
        }
        let rendered = engine.renderImage(scene, parameters: expiredParams, mode: .fullResolution, seed: 12.0)
        let metrics = CameraPreviewRenderer.analyzeMetrics(of: rendered, using: engine.ciContext)
        XCTAssertGreaterThan(metrics.centerLuminance, 0.1)
    }

    // MARK: - Group A: Polaroid Instant Frames & 6 Date Stamp Formats / 4 Positions

    func testPolaroidFrameAddsAsymmetricChinAndSixDateStampFormatsRenderCleanly() throws {
        let engine = try requireEngine()
        let square = try makeSolidDisplayP3Image(r: 0.30, g: 0.45, b: 0.60, width: 300, height: 300)

        let framed = FramingAndDateStampStage.applyInstantFrame(
            to: square,
            style: .classicWhite,
            caption: "INSTANT 600"
        )
        XCTAssertGreaterThan(framed.extent.width, 320)
        XCTAssertGreaterThan(framed.extent.height, framed.extent.width + 20, "Polaroid frame must have an asymmetric bottom chin.")

        let referenceDate = Date(timeIntervalSince1970: 1_767_000_000)
        for format in DateStampFormat.allCases {
            let formatted = format.format(referenceDate)
            XCTAssertFalse(formatted.isEmpty)
            for pos in DateStampPosition.allCases {
                let stamped = FramingAndDateStampStage.applyDateStamp(
                    to: square,
                    style: .ccdIceBlue,
                    date: referenceDate,
                    format: format,
                    position: pos
                )
                XCTAssertEqual(stamped.extent.width, square.extent.width, accuracy: 1.0)
            }
        }
        _ = CameraPreviewRenderer.analyzeMetrics(of: framed, using: engine.ciContext)
    }

    // MARK: - Group A: DSP-Synthesized Custom Per-Camera Shutter Sounds

    @MainActor
    func testSynthesizedShutterSoundsProduceFiveDistinctValidWAVPayloads() {
        var payloads: [ShutterSoundProfile: Data] = [:]
        for profile in ShutterSoundProfile.allCases {
            let wav = GrainySoundPlayer.synthesizeWAVData(for: profile)
            XCTAssertGreaterThan(wav.count, 1000, "\(profile.rawValue) WAV payload too short")
            XCTAssertEqual(String(data: wav.prefix(4), encoding: .ascii), "RIFF")
            XCTAssertEqual(String(data: wav.subdata(in: 8..<12), encoding: .ascii), "WAVE")
            payloads[profile] = wav
        }
        // Confirm all 5 shutter mechanisms are acoustically distinct
        let uniqueSizesOrBytes = Set(payloads.values)
        XCTAssertEqual(uniqueSizesOrBytes.count, ShutterSoundProfile.allCases.count)
    }

    // MARK: - Group C: 3D .cube LUT Parser & Metal Compute Kernel

    func testCubeLUTParserAndMetal3DLUTKernelApplyWarmColorGrading() throws {
        let engine = try requireEngine()

        // Generate a strong warm-red 17^3 .cube LUT
        let cubeText = CubeLUTLoader.makeCubeString(title: "Warm Test LUT", gridSize: 17) { r, g, b in
            (min(1.0, r * 1.25 + 0.08), g * 0.96, b * 0.65)
        }
        let parsed = try CubeLUTLoader.parse(contents: cubeText)
        XCTAssertEqual(parsed.title, "Warm Test LUT")
        XCTAssertEqual(parsed.gridSize, 17)
        XCTAssertEqual(parsed.textureWidth, 289)
        XCTAssertEqual(parsed.textureHeight, 17)

        let tempLUT = FileManager.default.temporaryDirectory
            .appendingPathComponent("grainy_test_\(UUID().uuidString).cube")
        defer { try? FileManager.default.removeItem(at: tempLUT) }
        try cubeText.write(to: tempLUT, atomically: true, encoding: .utf8)

        let gray = try makeSolidDisplayP3Image(r: 0.50, g: 0.50, b: 0.50, width: 120, height: 120)
        let graded = engine.renderImage(
            gray,
            profile: BuiltInCameraProfiles.x100Vintage,
            customLUTURL: tempLUT,
            customLUTStrength: 1.0,
            mode: .fullResolution,
            seed: 2.0
        )
        let metrics = CameraPreviewRenderer.analyzeMetrics(of: graded, using: engine.ciContext)
        XCTAssertGreaterThan(metrics.meanR - metrics.meanB, 0.12, "3D .cube LUT should apply unmistakable warm R>B shift on Metal GPU.")
    }

    // MARK: - Group B: Shelf Manager, Retain Settings, Hardware WB, Front Mirror & Direct Photo Import

    @MainActor
    func testShelfManagerRetainSettingsHardwareWBAndDirectPhotoImport() async throws {
        let engine = try requireEngine()
        let mockCamera = MockCameraCaptureService()
        let tempVaultURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyP13Vault-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempVaultURL) }

        let suiteName = "com.grainy.tests.p13.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settingsStore = AppSettingsStore(userDefaults: defaults)

        let vm = CameraViewModel(
            catalogService: CameraCatalogRepository(),
            cameraService: mockCamera,
            simulationService: engine,
            photoVault: PhotoFileVault(baseDirectory: tempVaultURL),
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false),
            settingsStore: settingsStore
        )

        await vm.onCameraAppear()

        // 1. Shelf Manager: favorite, hide, reorder, reset
        vm.toggleCameraFavorite(ExtendedCameraID.x100Vintage)
        XCTAssertTrue(vm.isCameraFavorite(ExtendedCameraID.x100Vintage))
        XCTAssertEqual(vm.favoriteShelfCameras.map(\.id), [ExtendedCameraID.x100Vintage])

        vm.toggleCameraHidden(LaunchCameraID.ccdFlash)
        XCTAssertTrue(vm.isCameraHidden(LaunchCameraID.ccdFlash))
        XCTAssertFalse(vm.shelfCameras(in: .special).contains(where: { $0.id == LaunchCameraID.ccdFlash }))

        vm.resetCameraShelfOrder()
        XCTAssertTrue(vm.favoriteShelfCameras.isEmpty)
        XCTAssertFalse(vm.isCameraHidden(LaunchCameraID.ccdFlash))

        // 2. Retain Settings per camera + Hardware WB + Front Mirror
        settingsStore.settings.retainExposure = true
        settingsStore.settings.retainLensAttachment = true
        settingsStore.settings.retainInstantFrame = true
        settingsStore.settings.retainWhiteBalance = true

        vm.selectCamera(BuiltInCameraProfiles.x100Vintage)
        vm.applyExposureBias(0.8)
        vm.selectLensAttachment(.fisheyeCircular)
        vm.selectInstantFrame(.iceBlue)
        vm.selectHardwareWhiteBalance(.cloudy)
        vm.setFrontCameraMirrored(false)
        await vm.flushHardwareSync()

        // Verify strict FIFO hardware synchronization (rapid back-to-back calls never clobbered by selectCamera)
        let mirroredState = await mockCamera.lastFrontMirrored
        let wbState = await mockCamera.lastHardwareWBMode
        let lensState = await mockCamera.lastLensAttachment
        let biasState = await mockCamera.lastExposureBias
        let expectedBiasDelta = 0.8 - Double(BuiltInCameraProfiles.x100Vintage.toneResponse.exposureEV)
        XCTAssertEqual(mirroredState, false)
        XCTAssertEqual(wbState, .cloudy)
        XCTAssertEqual(lensState, .fisheyeCircular)
        XCTAssertEqual(Double(biasState ?? -99), expectedBiasDelta, accuracy: 0.02)

        // Switch away to Golden Summer then back to X100 Vintage -> retained settings must restore on both UI and hardware
        vm.selectCamera(BuiltInCameraProfiles.goldenSummer)
        XCTAssertEqual(vm.activeLensAttachment, .standard)
        vm.selectCamera(BuiltInCameraProfiles.x100Vintage)
        await vm.flushHardwareSync()
        XCTAssertEqual(vm.exposureBiasEV, 0.8, accuracy: 0.05)
        XCTAssertEqual(vm.activeLensAttachment, .fisheyeCircular)
        XCTAssertEqual(vm.activeInstantFrame, .iceBlue)
        XCTAssertEqual(vm.hardwareWBMode, .cloudy)
        let restoredWB = await mockCamera.lastHardwareWBMode
        let restoredLens = await mockCamera.lastLensAttachment
        XCTAssertEqual(restoredWB, .cloudy)
        XCTAssertEqual(restoredLens, .fisheyeCircular)

        // 3. Direct Photo Library Import develops & saves into vault
        let sampleImg = try makeSolidDisplayP3Image(r: 0.55, g: 0.48, b: 0.42, width: 320, height: 240)
        let sampleData = try encodeJPEG(sampleImg, using: engine.ciContext)
        await vm.importPhotoFromLibrary(data: sampleData)
        XCTAssertNotNil(vm.lastCapturedPhoto)
        XCTAssertNotNil(vm.lastCapturedThumbnailData)
    }

    // MARK: - Group C: WidgetKit Deep Link Routing

    @MainActor
    func testDeepLinkRoutingSwitchesCameraNormalModeGalleryAndLab() {
        let suiteName = "com.grainy.tests.deeplink.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let container = AppContainer(
            cameraService: MockCameraCaptureService(),
            simulationService: PassThroughSimulationService(),
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false),
            settingsStore: AppSettingsStore(userDefaults: defaults)
        )

        container.router.openGallery()
        XCTAssertEqual(container.router.selectedTab, .gallery)

        container.handleDeepLink(URL(string: "grainy://camera?id=\(ExtendedCameraID.x100Vintage)")!)
        XCTAssertEqual(container.router.selectedTab, .camera)
        XCTAssertEqual(container.cameraViewModel.activeCamera.id, ExtendedCameraID.x100Vintage)
        XCTAssertFalse(container.cameraViewModel.isNormalModeEnabled)

        container.handleDeepLink(URL(string: "grainy://normal")!)
        XCTAssertEqual(container.router.selectedTab, .camera)
        XCTAssertTrue(container.cameraViewModel.isNormalModeEnabled)

        container.handleDeepLink(URL(string: "grainy://gallery")!)
        XCTAssertEqual(container.router.selectedTab, .gallery)

        container.handleDeepLink(URL(string: "grainy://lab")!)
        XCTAssertEqual(container.router.selectedTab, .camera)
        XCTAssertTrue(container.cameraViewModel.isCameraLabPresented)
    }

    // MARK: - Phase 14: Pro Test Mode, Live Camera Recipe Sync & Swipeable Gallery Paging

    @MainActor
    func testTestingEntitlementServiceUnlocksAllProAndTogglesCleanly() async throws {
        let suiteName = "com.grainy.tests.protest.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settingsStore = AppSettingsStore(userDefaults: defaults)

        XCTAssertTrue(settingsStore.settings.testProUnlocked, "Test Pro Mode defaults ON for device testing.")
        let service = TestingEntitlementService(settingsStore: settingsStore)

        let unlocked = await service.currentState()
        XCTAssertTrue(unlocked.isProActive)
        XCTAssertTrue(unlocked.canExportFullResolution)
        XCTAssertTrue(unlocked.canUseBlindFilmRoll)
        for cam in BuiltInCameraProfiles.fullCollection {
            XCTAssertTrue(unlocked.canAccess(cam.accessTier))
        }
        for stock in BuiltInFilmStocks.allStocks {
            XCTAssertTrue(unlocked.canAccessFilmStock(stock))
        }

        // Toggle OFF -> reverts cleanly to free
        settingsStore.settings.testProUnlocked = false
        let freeState = await service.currentState()
        XCTAssertFalse(freeState.isProActive)

        // Calling purchase() in Test Mode re-unlocks Pro immediately
        let outcome = try await service.purchase(productID: "com.grainycamera.pro.annual")
        if case .purchased(let state) = outcome {
            XCTAssertTrue(state.isProActive)
        } else {
            XCTFail("Expected .purchased in Test Mode")
        }
        XCTAssertTrue(settingsStore.settings.testProUnlocked)
    }

    @MainActor
    func testCameraLabLiveFrameStoreSyncsInRealTimeAndRestoresOnCancel() async {
        let frameStore = LiveFrameStore()
        frameStore.updateActiveProfile(BuiltInCameraProfiles.milkAndCream)
        frameStore.updateActiveFilmStock(BuiltInFilmStocks.portra400)
        frameStore.updateNormalMode(false)

        let labVM = CameraLabViewModel(
            baseCamera: BuiltInCameraProfiles.x100Vintage,
            liveFrameStore: frameStore,
            isLiveCameraAvailable: true,
            catalogService: CameraCatalogRepository(),
            previewRenderer: nil,
            simulationService: PassThroughSimulationService(),
            recipeStore: nil,
            photoVault: PhotoFileVault.makeDefault(),
            photoStore: nil,
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        XCTAssertTrue(labVM.isLiveCameraMode)
        await labVM.onAppear()

        // Tweaking a parameter immediately pushes the updated recipe straight into LiveFrameStore
        labVM.updateParameter { $0.contrast = 1.35 }
        let liveSnap = frameStore.snapshot()
        XCTAssertEqual(liveSnap.activeProfile?.id, ExtendedCameraID.x100Vintage)
        XCTAssertEqual(liveSnap.activeRecipe?.contrast ?? 0, 1.35, accuracy: 0.001)

        // Dismissing without committing restores the main camera's previous profile & film stock
        labVM.onDisappear()
        let restored = frameStore.snapshot()
        XCTAssertEqual(restored.activeProfile?.id, LaunchCameraID.milkAndCream)
        XCTAssertEqual(restored.activeFilmStock?.id, BuiltInFilmStocks.portra400.id)
        XCTAssertNil(restored.activeRecipe)
    }

    @MainActor
    func testPhotoDetailViewModelPreloadsAdjacentPagesForSmoothSwipePaging() async throws {
        let engine = try requireEngine()
        let tempVaultURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainySwipeVault-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempVaultURL) }
        let vault = PhotoFileVault(baseDirectory: tempVaultURL)

        var savedPhotos: [CapturedPhoto] = []
        for idx in 0..<3 {
            let img = try makeSolidDisplayP3Image(r: 0.2 + CGFloat(idx) * 0.25, g: 0.4, b: 0.6, width: 120, height: 120)
            let data = try encodeJPEG(img, using: engine.ciContext)
            let payload = CapturedPhotoPayload(data: data, fileExtension: "jpg", pixelWidth: 120, pixelHeight: 120, exif: PhotoEXIFSummary())
            let saved = try await vault.persistCapture(
                originalPayload: payload,
                processedPayload: payload,
                camera: BuiltInCameraProfiles.x100Vintage,
                recipe: nil,
                aspectRatio: .threeByTwo,
                saveOriginal: true
            )
            savedPhotos.append(saved)
        }

        let detailVM = PhotoDetailViewModel(
            photos: savedPhotos,
            initialPhotoID: savedPhotos[1].id,
            photoVault: vault,
            photoStore: nil,
            photoExporter: PhotoLibraryExporter(),
            catalogService: CameraCatalogRepository(),
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false)
        )

        await detailVM.loadCurrentPhotoDetails()
        // Center photo AND both immediate left/right neighbors must be preloaded in cache for instant swiping
        XCTAssertNotNil(detailVM.processedDataCache[savedPhotos[0].id])
        XCTAssertNotNil(detailVM.processedDataCache[savedPhotos[1].id])
        XCTAssertNotNil(detailVM.processedDataCache[savedPhotos[2].id])
    }

    // MARK: - Phase 15: Starlight GPU Flare, Double Exposure, Live Histogram, Video Mode & Polaroid Eject

    func testStarlight4PointCrossFilterCreatesDiagonalSpecularRaysOnMetalGPU() throws {
        let engine = try requireEngine()

        // Create a dark frame with a bright central specular streetlight point
        let size = 160
        let cs = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            XCTFail("Failed to build CGContext")
            return
        }
        ctx.setFillColor(CGColor(srgbRed: 0.04, green: 0.04, blue: 0.05, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
        ctx.setFillColor(CGColor(srgbRed: 1.0, green: 0.99, blue: 0.96, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: 68, y: 68, width: 24, height: 24))
        guard let cg = ctx.makeImage() else {
            XCTFail("Failed to build specular test CGImage")
            return
        }
        let source = CIImage(cgImage: cg)

        let stdOut = engine.renderImage(source, profile: BuiltInCameraProfiles.x100Vintage, lensAttachment: .standard, mode: .fullResolution, seed: 3.0)
        let starOut = engine.renderImage(source, profile: BuiltInCameraProfiles.x100Vintage, lensAttachment: .starlight, mode: .fullResolution, seed: 3.0)

        let stdMetrics = CameraPreviewRenderer.analyzeMetrics(of: stdOut, using: engine.ciContext)
        let starMetrics = CameraPreviewRenderer.analyzeMetrics(of: starOut, using: engine.ciContext)
        XCTAssertGreaterThan(starMetrics.meanR + starMetrics.meanG + starMetrics.meanB, stdMetrics.meanR + stdMetrics.meanG + stdMetrics.meanB, "Starlight filter must add luminous 4-point specular streaks around bright highlights.")
    }

    @MainActor
    func testDoubleExposureTwoFrameCaptureBlendsAndPolaroidInstantPrintEjects() async throws {
        let engine = try requireEngine()
        let img1 = try makeSolidDisplayP3Image(r: 0.70, g: 0.25, b: 0.20, width: 240, height: 180)
        let data1 = try encodeJPEG(img1, using: engine.ciContext)
        let samplePayload = CapturedPhotoPayload(
            data: data1,
            fileExtension: "jpg",
            pixelWidth: 240,
            pixelHeight: 180,
            exif: PhotoEXIFSummary(iso: 200, shutterSpeedDescription: "1/250", flashFired: false)
        )

        let mockCamera = MockCameraCaptureService(samplePayload: samplePayload)
        let tempVaultURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyDblExp-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempVaultURL) }

        let suiteName = "com.grainy.tests.dblexp.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let vm = CameraViewModel(
            catalogService: CameraCatalogRepository(),
            cameraService: mockCamera,
            simulationService: engine,
            photoVault: PhotoFileVault(baseDirectory: tempVaultURL),
            entitlementService: Phase1EntitlementService(),
            analyticsService: LocalAnalyticsService(isEnabled: false),
            settingsStore: AppSettingsStore(userDefaults: defaults)
        )
        await vm.onCameraAppear()

        // Enable Double Exposure + Polaroid Frame
        vm.selectInstantFrame(.classicWhite)
        vm.toggleDoubleExposure()
        XCTAssertTrue(vm.isDoubleExposureEnabled)

        // Frame 1: held as live ghost overlay, no final photo persisted yet
        await vm.performPhotoCapture()
        XCTAssertNotNil(vm.doubleExposureFirstFrame)
        XCTAssertNotNil(vm.doubleExposureGhostData)
        XCTAssertNil(vm.lastCapturedPhoto)

        // Frame 2: composites with Frame 1, renders with Polaroid frame, persists & triggers Polaroid developing card
        await vm.performPhotoCapture()
        XCTAssertNil(vm.doubleExposureFirstFrame)
        XCTAssertNil(vm.doubleExposureGhostData)
        XCTAssertNotNil(vm.lastCapturedPhoto)
        XCTAssertNotNil(vm.developingInstantPrint)
        XCTAssertEqual(vm.developingInstantPrint?.frameStyle, .classicWhite)

        // Retro Video Mode: start & stop cleanly via mock hardware
        vm.selectCaptureMediaMode(.video)
        XCTAssertEqual(vm.captureMediaMode, .video)
        XCTAssertFalse(vm.isDoubleExposureEnabled)
        await vm.toggleVideoRecording()
        XCTAssertTrue(vm.isRecordingVideo)
        await vm.toggleVideoRecording()
        XCTAssertFalse(vm.isRecordingVideo)
        XCTAssertNotNil(vm.lastRecordedVideoURL)
        if let url = vm.lastRecordedVideoURL {
            try? FileManager.default.removeItem(at: url)
        }
    }

    func testFastLiveHistogramPopulatesShadowAndHighlightBinsAccurately() {
        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            64,
            64,
            kCVPixelFormatType_32BGRA,
            nil,
            &pixelBuffer
        )
        XCTAssertEqual(status, kCVReturnSuccess)
        guard let buffer = pixelBuffer else { return }

        CVPixelBufferLockBaseAddress(buffer, [])
        if let base = CVPixelBufferGetBaseAddress(buffer) {
            let bpr = CVPixelBufferGetBytesPerRow(buffer)
            let ptr = base.assumingMemoryBound(to: UInt8.self)
            for y in 0..<64 {
                for x in 0..<64 {
                    let off = y * bpr + x * 4
                    ptr[off] = 240
                    ptr[off + 1] = 240
                    ptr[off + 2] = 240
                    ptr[off + 3] = 255
                }
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])

        let bins = LiveFrameStore.computeFastHistogram(from: buffer)
        XCTAssertEqual(bins.count, 24)
        XCTAssertEqual(bins[22], 1.0, accuracy: 0.01, "Bright 240/255 frame must peak in highlight bin 22.")
        XCTAssertEqual(bins[0], 0.0, accuracy: 0.01, "Bright frame must have zero shadow bin count.")
    }
}
