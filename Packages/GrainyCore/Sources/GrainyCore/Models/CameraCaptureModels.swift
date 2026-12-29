import Foundation

/// Lifecycle state of the hardware AVFoundation camera session.
public enum CameraSessionState: String, Hashable, Sendable {
    case idle
    case configuring
    case running
    case interrupted
    case hardwareUnavailable
    case failed
}

/// Normalized 0...1 coordinate inside the viewfinder viewport for tap-to-focus & exposure metering.
public struct NormalizedPoint: Codable, Hashable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = min(max(x, 0.0), 1.0)
        self.y = min(max(y, 0.0), 1.0)
    }
}

/// Hardware capabilities reported by the active physical iPhone camera device.
public struct CameraCapabilities: Equatable, Hashable, Sendable {
    public let availableRearLenses: [CameraLensChoice]
    public let hasFrontCamera: Bool
    public let isFlashSupported: Bool
    public let isLivePhotoSupported: Bool
    public let minZoomFactor: Double
    public let maxZoomFactor: Double
    public let minExposureBias: Float
    public let maxExposureBias: Float

    public init(
        availableRearLenses: [CameraLensChoice] = [.wide],
        hasFrontCamera: Bool = true,
        isFlashSupported: Bool = true,
        isLivePhotoSupported: Bool = false,
        minZoomFactor: Double = 1.0,
        maxZoomFactor: Double = 6.0,
        minExposureBias: Float = -2.0,
        maxExposureBias: Float = 2.0
    ) {
        self.availableRearLenses = availableRearLenses
        self.hasFrontCamera = hasFrontCamera
        self.isFlashSupported = isFlashSupported
        self.isLivePhotoSupported = isLivePhotoSupported
        self.minZoomFactor = minZoomFactor
        self.maxZoomFactor = maxZoomFactor
        self.minExposureBias = minExposureBias
        self.maxExposureBias = maxExposureBias
    }

    public static let unavailable = CameraCapabilities(
        availableRearLenses: [],
        hasFrontCamera: false,
        isFlashSupported: false,
        isLivePhotoSupported: false,
        minZoomFactor: 1.0,
        maxZoomFactor: 1.0,
        minExposureBias: -2.0,
        maxExposureBias: 2.0
    )
}

/// Parameters submitted when capturing a full-resolution still photograph (or paired Live Photo).
public struct PhotoCaptureRequest: Sendable {
    public let cameraProfile: CameraProfile
    public let aspectRatio: AspectRatioPreset
    public let flashMode: FlashMode
    public let dateStampStyle: DateStampStyle
    public let preferredFormat: ExportFormat
    public let includeLocationMetadata: Bool
    public let captureLivePhoto: Bool

    public init(
        cameraProfile: CameraProfile,
        aspectRatio: AspectRatioPreset,
        flashMode: FlashMode,
        dateStampStyle: DateStampStyle? = nil,
        preferredFormat: ExportFormat = .heif,
        includeLocationMetadata: Bool = false,
        captureLivePhoto: Bool = false
    ) {
        self.cameraProfile = cameraProfile
        self.aspectRatio = aspectRatio
        self.flashMode = flashMode
        self.dateStampStyle = dateStampStyle ?? cameraProfile.framing.defaultDateStamp
        self.preferredFormat = preferredFormat
        self.includeLocationMetadata = includeLocationMetadata
        self.captureLivePhoto = captureLivePhoto
    }
}

/// Full-resolution image payload returned by AVFoundation photo capture or Phase 3 GPU rendering.
public struct CapturedPhotoPayload: Sendable {
    public let data: Data
    public let fileExtension: String
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let exif: PhotoEXIFSummary
    public let capturedAt: Date
    public let livePhotoMovieURL: URL?

    public init(
        data: Data,
        fileExtension: String,
        pixelWidth: Int,
        pixelHeight: Int,
        exif: PhotoEXIFSummary,
        capturedAt: Date = Date(),
        livePhotoMovieURL: URL? = nil
    ) {
        self.data = data
        self.fileExtension = fileExtension
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.exif = exif
        self.capturedAt = capturedAt
        self.livePhotoMovieURL = livePhotoMovieURL
    }
}
