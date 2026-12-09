import Foundation
import OSLog

public enum GrainyError: LocalizedError, Sendable {
    case invalidCameraProfile(reason: String)
    case cameraPermissionDenied
    case cameraHardwareUnavailable
    case cameraSessionNotRunning
    case cameraConfigurationFailed(reason: String)
    case photoCaptureFailed(reason: String)
    case cameraPipelineUnavailable(phase: String)
    case storageOperationFailed(reason: String)
    case photoLibraryPermissionDenied
    case photoExportFailed(reason: String)
    case entitlementVerificationUnavailable
    case authenticationNotConfigured
    case authenticationFailed(reason: String)
    case cloudSyncFailed(reason: String)

    public var errorDescription: String? {
        switch self {
        case .invalidCameraProfile(let reason):
            "Invalid camera profile configuration: \(reason)"
        case .cameraPermissionDenied:
            "Camera access is required to shoot with GRAINY."
        case .cameraHardwareUnavailable:
            "No physical camera sensor is available on this device (expected on iOS Simulator)."
        case .cameraSessionNotRunning:
            "Camera session is not running."
        case .cameraConfigurationFailed(let reason):
            "Unable to configure camera hardware: \(reason)"
        case .photoCaptureFailed(let reason):
            "Photo capture failed: \(reason)"
        case .cameraPipelineUnavailable(let phase):
            "Camera pipeline is scheduled for \(phase)."
        case .storageOperationFailed(let reason):
            "Storage operation failed: \(reason)"
        case .photoLibraryPermissionDenied:
            "Photos access is required to export photographs to your Apple Photos library."
        case .photoExportFailed(let reason):
            "Unable to export photograph: \(reason)"
        case .entitlementVerificationUnavailable:
            "In-app purchases require GRAINY_REVENUECAT_PUBLIC_KEY in Config/Secrets.xcconfig and the RevenueCat SDK linked in Xcode."
        case .authenticationNotConfigured:
            "Supabase credentials are not configured in Config/Secrets.xcconfig. Copy Secrets.xcconfig.template to enable Sign in with Apple and cloud sync."
        case .authenticationFailed(let reason):
            "Authentication failed: \(reason)"
        case .cloudSyncFailed(let reason):
            "Cloud sync failed: \(reason)"
        }
    }
}

public enum AppLogger {
    private static let subsystem = "com.grainycamera.app"

    public static let app = Logger(subsystem: subsystem, category: "app")
    public static let camera = Logger(subsystem: subsystem, category: "camera")
    public static let imaging = Logger(subsystem: subsystem, category: "imaging")
    public static let storage = Logger(subsystem: subsystem, category: "storage")
    public static let monetization = Logger(subsystem: subsystem, category: "monetization")
}
