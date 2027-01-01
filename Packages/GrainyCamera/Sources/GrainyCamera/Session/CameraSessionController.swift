import AVFoundation
import CoreGraphics
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import GrainyCore
import OSLog
import os

/// Hardware AVFoundation capture controller executing all session configuration on a dedicated serial queue.
/// Decouples virtual CameraProfile swaps (<16ms atomic store swap) from physical AVCaptureSession reconfiguration.
public final class CameraSessionController: NSObject, CameraCaptureServicing, @unchecked Sendable {
    public let frameStore: LiveFrameStore

    private let sessionQueue = DispatchQueue(label: "com.grainycamera.session", qos: .userInteractive)
    private let videoOutputQueue = DispatchQueue(label: "com.grainycamera.videoOutput", qos: .userInteractive)

    // Exclusively accessed on sessionQueue
    private let captureSession = AVCaptureSession()
    private var activeInput: AVCaptureDeviceInput?
    private var activeDevice: AVCaptureDevice?
    private let videoDataOutput = AVCaptureVideoDataOutput()
    private let photoOutput = AVCapturePhotoOutput()
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var isConfigured = false
    private var currentLens: CameraLensChoice = .wide
    private var mirrorFrontCamera = true
    private var wideBaselineZoomFactor: Double = 1.0
    private var inFlightProcessors: [Int64: PhotoCaptureProcessor] = [:]
    private var notificationObservers: [any NSObjectProtocol] = []

    private let stateHandlerLock = OSAllocatedUnfairLock<(@Sendable (CameraSessionState) -> Void)?>(initialState: nil)
    private let wideColorP3Lock = OSAllocatedUnfairLock<Bool>(initialState: false)
    private let histogramCounterLock = OSAllocatedUnfairLock<UInt64>(initialState: 0)
    private let videoRecorder = RetroVideoRecorder()

    public init(frameStore: LiveFrameStore = LiveFrameStore()) {
        self.frameStore = frameStore
        super.init()
    }

    deinit {
        for observer in notificationObservers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    public func setSessionStateHandler(_ handler: (@Sendable (CameraSessionState) -> Void)?) {
        stateHandlerLock.withLock { $0 = handler }
    }

    public func authorizationStatus() async -> CameraAuthorizationStatus {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined: .notDetermined
        case .authorized: .authorized
        case .denied: .denied
        case .restricted: .restricted
        @unknown default: .denied
        }
    }

    public func requestAuthorization() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .video)
    }

    public func startSession() async throws -> CameraCapabilities {
        let status = await authorizationStatus()
        guard status == .authorized else {
            throw GrainyError.cameraPermissionDenied
        }

        emitState(.configuring)

        return try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: GrainyError.cameraSessionNotRunning)
                    return
                }
                do {
                    if !self.isConfigured {
                        try self.configureSessionOnQueue(initialPosition: .back)
                    }
                    if !self.captureSession.isRunning {
                        self.captureSession.startRunning()
                    }
                    if let device = self.activeDevice {
                        self.syncSettledColorSpaceOnQueue(device)
                    }
                    let capabilities = self.computeCapabilitiesOnQueue()
                    self.emitState(.running)
                    continuation.resume(returning: capabilities)
                } catch let error as GrainyError {
                    if case .cameraHardwareUnavailable = error {
                        self.emitState(.hardwareUnavailable)
                    } else {
                        self.emitState(.failed)
                    }
                    continuation.resume(throwing: error)
                } catch {
                    self.emitState(.failed)
                    continuation.resume(throwing: GrainyError.cameraConfigurationFailed(reason: error.localizedDescription))
                }
            }
        }
    }

    public func stopSession() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume()
                    return
                }
                if self.captureSession.isRunning {
                    self.captureSession.stopRunning()
                }
                self.emitState(.idle)
                continuation.resume()
            }
        }
    }

    public func selectLens(_ lens: CameraLensChoice) async throws -> CameraCapabilities {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: GrainyError.cameraSessionNotRunning)
                    return
                }
                do {
                    let targetPosition: AVCaptureDevice.Position = (lens == .front) ? .front : .back
                    let currentPosition = self.activeDevice?.position

                    if currentPosition != targetPosition {
                        try self.switchPhysicalCameraOnQueue(to: targetPosition)
                        if let device = self.activeDevice {
                            self.syncSettledColorSpaceOnQueue(device)
                        }
                    }

                    self.currentLens = lens

                    if targetPosition == .back {
                        _ = try self.applyZoomOnQueue(displayFactor: lens.zoomFactor)
                    }

                    let capabilities = self.computeCapabilitiesOnQueue()
                    continuation.resume(returning: capabilities)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    public func setZoomFactor(_ displayFactor: Double) async throws -> Double {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: GrainyError.cameraSessionNotRunning)
                    return
                }
                do {
                    let applied = try self.applyZoomOnQueue(displayFactor: displayFactor)
                    continuation.resume(returning: applied)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    public func setExposureBias(_ ev: Float) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            sessionQueue.async { [weak self] in
                guard let self, let device = self.activeDevice else {
                    continuation.resume(throwing: GrainyError.cameraSessionNotRunning)
                    return
                }
                do {
                    try device.lockForConfiguration()
                    defer { device.unlockForConfiguration() }
                    let clamped = min(max(ev, device.minExposureTargetBias), device.maxExposureTargetBias)
                    device.setExposureTargetBias(clamped, completionHandler: nil)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: GrainyError.cameraConfigurationFailed(reason: error.localizedDescription))
                }
            }
        }
    }

    public func setHardwareWhiteBalance(_ mode: HardwareWhiteBalanceMode, customKelvin: Float) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            sessionQueue.async { [weak self] in
                guard let self, let device = self.activeDevice else {
                    continuation.resume(throwing: GrainyError.cameraSessionNotRunning)
                    return
                }
                do {
                    try device.lockForConfiguration()
                    defer { device.unlockForConfiguration() }

                    switch mode {
                    case .auto:
                        if device.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                            device.whiteBalanceMode = .continuousAutoWhiteBalance
                        }
                    case .daylight, .cloudy, .fluorescent, .incandescent, .manualKelvin:
                        if device.isWhiteBalanceModeSupported(.locked) {
                            let targetK = mode.targetKelvin(customKelvin: customKelvin)
                            let rawGains = device.deviceWhiteBalanceGains(
                                for: AVCaptureDevice.WhiteBalanceTemperatureAndTintValues(
                                    temperature: targetK,
                                    tint: 0
                                )
                            )
                            let maxGain = device.maxWhiteBalanceGain
                            let clamped = AVCaptureDevice.WhiteBalanceGains(
                                redGain: min(max(rawGains.redGain, 1.0), maxGain),
                                greenGain: min(max(rawGains.greenGain, 1.0), maxGain),
                                blueGain: min(max(rawGains.blueGain, 1.0), maxGain)
                            )
                            device.setWhiteBalanceModeLocked(with: clamped, completionHandler: nil)
                        }
                    }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: GrainyError.cameraConfigurationFailed(reason: error.localizedDescription))
                }
            }
        }
    }

    public func setFrontCameraMirrored(_ mirrored: Bool) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            sessionQueue.async { [weak self] in
                guard let self else {
                    continuation.resume()
                    return
                }
                self.mirrorFrontCamera = mirrored
                let shouldMirror = (self.activeDevice?.position == .front) && mirrored
                if let videoConnection = self.videoDataOutput.connection(with: .video),
                   videoConnection.isVideoMirroringSupported {
                    videoConnection.automaticallyAdjustsVideoMirroring = false
                    videoConnection.isVideoMirrored = shouldMirror
                }
                if let photoConnection = self.photoOutput.connection(with: .video),
                   photoConnection.isVideoMirroringSupported {
                    photoConnection.automaticallyAdjustsVideoMirroring = false
                    photoConnection.isVideoMirrored = shouldMirror
                }
                continuation.resume()
            }
        }
    }

    public func focusAndExpose(at normalizedPoint: NormalizedPoint) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            sessionQueue.async { [weak self] in
                guard let self, let device = self.activeDevice else {
                    continuation.resume(throwing: GrainyError.cameraSessionNotRunning)
                    return
                }
                do {
                    try device.lockForConfiguration()
                    defer { device.unlockForConfiguration() }

                    // Portrait viewfinder normalized coordinates map to landscape sensor coordinates.
                    // Front camera preview is mirrored horizontally, so X maps directly to sensor Y.
                    let devicePoint = device.position == .front
                        ? CGPoint(x: normalizedPoint.y, y: normalizedPoint.x)
                        : CGPoint(x: normalizedPoint.y, y: 1.0 - normalizedPoint.x)

                    if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.autoFocus) {
                        device.focusPointOfInterest = devicePoint
                        device.focusMode = .autoFocus
                    }
                    if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.autoExpose) {
                        device.exposurePointOfInterest = devicePoint
                        device.exposureMode = .autoExpose
                    }
                    device.isSubjectAreaChangeMonitoringEnabled = true
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: GrainyError.cameraConfigurationFailed(reason: error.localizedDescription))
                }
            }
        }
    }

    public func updateActiveProfile(_ profile: CameraProfile) async {
        // Atomic lock swap on live frame store: zero AVCaptureSession interruption.
        frameStore.updateActiveProfile(profile)
    }

    public func updateActiveFilmStock(_ filmStock: FilmStock?) async {
        frameStore.updateActiveFilmStock(filmStock)
    }

    public func updateActiveRecipe(_ recipe: CameraRecipe?) async {
        frameStore.updateActiveRecipe(recipe)
    }

    public func updateNormalMode(_ isNormalMode: Bool) async {
        frameStore.updateNormalMode(isNormalMode)
    }

    public func updateActiveLensAttachment(_ lens: OpticalLensAttachment) async {
        frameStore.updateActiveLensAttachment(lens)
    }

    public func updateCustomLUT(fileURL: URL?, strength: Float) async {
        frameStore.updateCustomLUT(fileURL: fileURL, strength: strength)
    }

    public func capturePhoto(_ request: PhotoCaptureRequest) async throws -> CapturedPhotoPayload {
        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self, self.captureSession.isRunning else {
                    continuation.resume(throwing: GrainyError.cameraSessionNotRunning)
                    return
                }

                if let photoConnection = self.photoOutput.connection(with: .video) {
                    let angle = self.rotationCoordinator?.videoRotationAngleForHorizonLevelCapture ?? 90
                    if photoConnection.isVideoRotationAngleSupported(angle) {
                        photoConnection.videoRotationAngle = angle
                    }
                    if photoConnection.isVideoMirroringSupported {
                        photoConnection.automaticallyAdjustsVideoMirroring = false
                        photoConnection.isVideoMirrored = (self.activeDevice?.position == .front) && self.mirrorFrontCamera
                    }
                }

                let useHEIF = request.preferredFormat == .heif
                    && self.photoOutput.availablePhotoCodecTypes.contains(.hevc)

                let settings: AVCapturePhotoSettings = if useHEIF {
                    AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                } else {
                    AVCapturePhotoSettings()
                }

                settings.maxPhotoDimensions = self.photoOutput.maxPhotoDimensions
                settings.photoQualityPrioritization = self.photoOutput.maxPhotoQualityPrioritization

                let captureLive = request.captureLivePhoto && self.photoOutput.isLivePhotoCaptureEnabled
                if captureLive {
                    let movieURL = FileManager.default.temporaryDirectory
                        .appendingPathComponent("grainy_raw_live_\(UUID().uuidString).mov")
                    settings.livePhotoMovieFileURL = movieURL
                }

                let desiredFlash: AVCaptureDevice.FlashMode = switch request.flashMode {
                case .off: .off
                case .auto: .auto
                case .on: .on
                }
                if self.photoOutput.supportedFlashModes.contains(desiredFlash) {
                    settings.flashMode = desiredFlash
                } else {
                    settings.flashMode = .off
                }

                let uniqueID = settings.uniqueID
                let processor = PhotoCaptureProcessor(
                    fileExtension: useHEIF ? "heic" : "jpg",
                    requestedFlashOn: settings.flashMode == .on,
                    expectLivePhotoMovie: captureLive,
                    continuation: continuation
                ) { [weak self] finishedID in
                    guard let strongSelf = self else { return }
                    strongSelf.sessionQueue.async {
                        strongSelf.inFlightProcessors.removeValue(forKey: finishedID)
                    }
                }

                self.inFlightProcessors[uniqueID] = processor
                self.photoOutput.capturePhoto(with: settings, delegate: processor)
            }
        }
    }

    public func startVideoRecording() async throws {
        guard captureSession.isRunning else {
            throw GrainyError.cameraSessionNotRunning
        }
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("grainy_retro_\(UUID().uuidString).mov")
        try await videoRecorder.startRecording(outputURL: outputURL, width: 1080, height: 1440)
    }

    public func stopVideoRecording() async throws -> URL {
        try await videoRecorder.finishRecording()
    }

    // MARK: - Private Session Queue Configuration

    private func configureSessionOnQueue(initialPosition: AVCaptureDevice.Position) throws {
        guard let device = discoverCameraDevice(position: initialPosition) else {
            throw GrainyError.cameraHardwareUnavailable
        }

        captureSession.beginConfiguration()
        defer { captureSession.commitConfiguration() }

        captureSession.sessionPreset = .photo
        // Disable automatic wide-color reconfiguration BEFORE setting device.activeColorSpace manually
        // (AVFoundation throws NSInvalidArgumentException if activeColorSpace is written while this is true).
        captureSession.automaticallyConfiguresCaptureDeviceForWideColor = false

        let input = try AVCaptureDeviceInput(device: device)
        guard captureSession.canAddInput(input) else {
            throw GrainyError.cameraConfigurationFailed(reason: "Unable to attach camera input.")
        }
        captureSession.addInput(input)
        activeInput = input
        activeDevice = device

        videoDataOutput.alwaysDiscardsLateVideoFrames = true
        videoDataOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
        ]
        videoDataOutput.setSampleBufferDelegate(self, queue: videoOutputQueue)

        guard captureSession.canAddOutput(videoDataOutput) else {
            throw GrainyError.cameraConfigurationFailed(reason: "Unable to attach video preview output.")
        }
        captureSession.addOutput(videoDataOutput)

        guard captureSession.canAddOutput(photoOutput) else {
            throw GrainyError.cameraConfigurationFailed(reason: "Unable to attach still photo output.")
        }
        captureSession.addOutput(photoOutput)
        photoOutput.maxPhotoQualityPrioritization = .quality
        if photoOutput.isLivePhotoCaptureSupported {
            photoOutput.isLivePhotoCaptureEnabled = true
        }

        configureActiveDeviceOpticsOnQueue(device)
        installSessionObserversOnQueue()
        isConfigured = true
        AppLogger.camera.info("AVCaptureSession configured with \(device.localizedName, privacy: .public)")
    }

    /// Re-reads the settled device color space after `commitConfiguration()` / `startRunning()` so wide-color P3
    /// tagging is never based on pre-commit state.
    private func syncSettledColorSpaceOnQueue(_ device: AVCaptureDevice) {
        let isP3 = (device.activeColorSpace == .P3_D65)
        wideColorP3Lock.withLock { $0 = isP3 }
        AppLogger.camera.info(
            "Settled camera colorSpace=\(device.activeColorSpace.rawValue) isVideoHDR=\(device.isVideoHDREnabled) ISO=\(Int(device.iso)) bias=\(device.exposureTargetBias, format: .fixed(precision: 2))EV"
        )
    }

    private func switchPhysicalCameraOnQueue(to position: AVCaptureDevice.Position) throws {
        guard let newDevice = discoverCameraDevice(position: position) else {
            throw GrainyError.cameraHardwareUnavailable
        }

        captureSession.beginConfiguration()
        defer { captureSession.commitConfiguration() }

        if let currentInput = activeInput {
            captureSession.removeInput(currentInput)
        }

        let newInput = try AVCaptureDeviceInput(device: newDevice)
        guard captureSession.canAddInput(newInput) else {
            if let oldInput = activeInput, captureSession.canAddInput(oldInput) {
                captureSession.addInput(oldInput)
            }
            throw GrainyError.cameraConfigurationFailed(reason: "Could not switch camera input.")
        }

        captureSession.addInput(newInput)
        activeInput = newInput
        activeDevice = newDevice
        configureActiveDeviceOpticsOnQueue(newDevice)
    }

    private func configureActiveDeviceOpticsOnQueue(_ device: AVCaptureDevice) {
        rotationCoordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)

        // GRAINY's viewfinder UI is locked to Portrait and renders via Metal (MTKView) rather than
        // AVCaptureVideoPreviewLayer. With previewLayer == nil, RotationCoordinator.videoRotationAngleForHorizonLevelPreview
        // defaults to 0° (native landscape sensor), so we explicitly lock the live video connection to 90° (Portrait).
        if let videoConnection = videoDataOutput.connection(with: .video) {
            let portraitPreviewAngle: CGFloat = 90
            if videoConnection.isVideoRotationAngleSupported(portraitPreviewAngle) {
                videoConnection.videoRotationAngle = portraitPreviewAngle
            }
            if videoConnection.isVideoMirroringSupported {
                videoConnection.automaticallyAdjustsVideoMirroring = false
                videoConnection.isVideoMirrored = (device.position == .front) && mirrorFrontCamera
            }
        }

        // Configure full-resolution photo output matching sensor's maximum supported dimensions.
        if let maxDims = device.activeFormat.supportedMaxPhotoDimensions.max(by: {
            Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height)
        }) {
            photoOutput.maxPhotoDimensions = maxDims
        }

        // Calibrate baseline 1.0x wide zoom factor for virtual multi-cam devices (e.g., Triple/Dual-Wide iPhones).
        if device.position == .back,
           device.constituentDevices.first?.deviceType == .builtInUltraWideCamera,
           let wideSwitchFactor = device.virtualDeviceSwitchOverVideoZoomFactors.first?.doubleValue {
            wideBaselineZoomFactor = wideSwitchFactor
        } else {
            wideBaselineZoomFactor = 1.0
        }

        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }

            // Strictly disable Video HDR for 8-bit 32BGRA live preview buffers:
            // Leaving `automaticallyAdjustsVideoHDREnabled = true` allows iOS to engage dual-exposure
            // Video HDR tone lifting into SDR BGRA buffers, causing overly bright/washed-out live frames
            // and exposure drift relative to standard SDR captures.
            if device.activeFormat.isVideoHDRSupported {
                device.automaticallyAdjustsVideoHDREnabled = false
                if device.isVideoHDREnabled {
                    device.isVideoHDREnabled = false
                }
            }

            // Prefer SDR Wide Color Display P3 (P3_D65) or sRGB; never allow HLG_BT2020 on an 8-bit BGRA SDR stream.
            let supportedSpaces = device.activeFormat.supportedColorSpaces
            if supportedSpaces.contains(.P3_D65) {
                device.activeColorSpace = .P3_D65
            } else if supportedSpaces.contains(.sRGB) {
                device.activeColorSpace = .sRGB
            }

            let targetWideZoom = CGFloat(wideBaselineZoomFactor)
            if targetWideZoom >= device.minAvailableVideoZoomFactor,
               targetWideZoom <= device.maxAvailableVideoZoomFactor {
                device.videoZoomFactor = targetWideZoom
            }
            if device.isFocusModeSupported(.continuousAutoFocus) {
                device.focusMode = .continuousAutoFocus
            }
            if device.isExposureModeSupported(.continuousAutoExposure) {
                device.exposureMode = .continuousAutoExposure
            }
            device.setExposureTargetBias(0.0, completionHandler: nil)
        } catch {
            AppLogger.camera.error("Device optics init warning: \(error.localizedDescription)")
        }

        let isP3 = (device.activeColorSpace == .P3_D65)
        wideColorP3Lock.withLock { $0 = isP3 }
    }

    private func applyZoomOnQueue(displayFactor: Double) throws -> Double {
        guard let device = activeDevice else {
            throw GrainyError.cameraSessionNotRunning
        }
        let rawTarget = displayFactor * wideBaselineZoomFactor
        let maxCapped = min(Double(device.maxAvailableVideoZoomFactor), wideBaselineZoomFactor * 8.0)
        let clampedRaw = min(max(rawTarget, Double(device.minAvailableVideoZoomFactor)), maxCapped)

        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        device.videoZoomFactor = CGFloat(clampedRaw)
        return clampedRaw / wideBaselineZoomFactor
    }

    private func computeCapabilitiesOnQueue() -> CameraCapabilities {
        guard let device = activeDevice else { return .unavailable }

        let minDisplay = Double(device.minAvailableVideoZoomFactor) / wideBaselineZoomFactor
        let maxDisplay = min(Double(device.maxAvailableVideoZoomFactor) / wideBaselineZoomFactor, 8.0)

        var rearLenses: [CameraLensChoice] = []
        if device.position == .back {
            if minDisplay <= 0.55 { rearLenses.append(.ultraWide) }
            rearLenses.append(.wide)
            if maxDisplay >= 2.0 { rearLenses.append(.telephoto) }
        } else {
            rearLenses = [.wide]
        }

        let hasFront = discoverCameraDevice(position: .front) != nil
        let flashSupported = device.hasFlash && photoOutput.supportedFlashModes.contains(.on)

        return CameraCapabilities(
            availableRearLenses: rearLenses,
            hasFrontCamera: hasFront,
            isFlashSupported: flashSupported,
            isLivePhotoSupported: photoOutput.isLivePhotoCaptureSupported,
            minZoomFactor: minDisplay,
            maxZoomFactor: maxDisplay,
            minExposureBias: max(device.minExposureTargetBias, -2.0),
            maxExposureBias: min(device.maxExposureTargetBias, 2.0)
        )
    }

    private func discoverCameraDevice(position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        let deviceTypes: [AVCaptureDevice.DeviceType] = switch position {
        case .back:
            [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
        case .front:
            [.builtInTrueDepthCamera, .builtInWideAngleCamera]
        default:
            [.builtInWideAngleCamera]
        }
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: deviceTypes,
            mediaType: .video,
            position: position
        )
        return discovery.devices.first
    }

    private func installSessionObserversOnQueue() {
        guard notificationObservers.isEmpty else { return }

        let interrupted = NotificationCenter.default.addObserver(
            forName: AVCaptureSession.wasInterruptedNotification,
            object: captureSession,
            queue: nil
        ) { [weak self] _ in
            self?.emitState(.interrupted)
        }

        let resumed = NotificationCenter.default.addObserver(
            forName: AVCaptureSession.interruptionEndedNotification,
            object: captureSession,
            queue: nil
        ) { [weak self] _ in
            self?.emitState(.running)
        }

        let subjectChanged = NotificationCenter.default.addObserver(
            forName: AVCaptureDevice.subjectAreaDidChangeNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            guard let strongSelf = self else { return }
            strongSelf.sessionQueue.async {
                guard let device = strongSelf.activeDevice else { return }
                do {
                    try device.lockForConfiguration()
                    defer { device.unlockForConfiguration() }
                    if device.isFocusModeSupported(.continuousAutoFocus) {
                        device.focusMode = .continuousAutoFocus
                    }
                    if device.isExposureModeSupported(.continuousAutoExposure) {
                        device.exposureMode = .continuousAutoExposure
                    }
                    device.isSubjectAreaChangeMonitoringEnabled = false
                } catch {
                    AppLogger.camera.debug("Could not restore continuous AF: \(error.localizedDescription)")
                }
            }
        }

        notificationObservers = [interrupted, resumed, subjectChanged]
    }

    private func emitState(_ state: CameraSessionState) {
        let handler = stateHandlerLock.withLock { $0 }
        handler?(state)
    }
}

extension CameraSessionController: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated public func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let timestamp = pts.seconds
        let fallbackRotation = abs(connection.videoRotationAngle - 90) > 1 ? 90 : 0
        let isWideColor = wideColorP3Lock.withLock { $0 }
        let frame = SendablePixelBuffer(
            buffer: pixelBuffer,
            isMirrored: connection.isVideoMirrored,
            timestamp: timestamp,
            rotationCorrectionDegrees: fallbackRotation,
            isWideColorP3: isWideColor
        )
        frameStore.updateFrame(frame)

        // Update live luminance histogram every 6th frame (~10Hz, <0.04ms) for Leica/Fuji HUD
        let tick = histogramCounterLock.withLock { count -> UInt64 in
            count &+= 1
            return count
        }
        if tick % 6 == 0 {
            let bins = LiveFrameStore.computeFastHistogram(from: pixelBuffer)
            frameStore.updateHistogram(bins)
        }

        // When Retro Video recording is active, grade frame through active Metal pipeline and write to .mov
        if videoRecorder.isRecording {
            let snap = frameStore.snapshot()
            let cs = isWideColor
                ? (CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB())
                : (CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB())
            var ci = CIImage(cvPixelBuffer: pixelBuffer, options: [.colorSpace: cs])
            if fallbackRotation == 90 {
                ci = ci.oriented(.right)
            }
            let graded: CIImage
            if snap.isNormalMode {
                graded = snap.filter.renderNormalLiveFrame(ci)
            } else if let profile = snap.activeProfile {
                graded = snap.filter.renderLiveFrame(
                    ci,
                    profile: profile,
                    filmStock: snap.activeFilmStock,
                    recipe: snap.activeRecipe,
                    lensAttachment: snap.activeLensAttachment,
                    customLUTURL: snap.customLUTURL,
                    customLUTStrength: snap.customLUTStrength
                )
            } else {
                graded = ci
            }
            videoRecorder.appendGradedImage(graded, presentationTime: pts)
        }
    }
}
