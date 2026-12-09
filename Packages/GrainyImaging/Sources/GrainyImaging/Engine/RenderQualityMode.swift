import CoreGraphics
import Foundation

/// Distinguishes 60fps real-time viewfinder rendering from full-resolution final capture/export rendering.
public enum RenderQualityMode: Sendable, Equatable {
    /// Live viewfinder preview (~1080p proxy) with thermal-aware blur pyramid scaling.
    case livePreview
    /// Full-resolution still capture or Camera Lab high-res export (always full optical precision).
    case fullResolution

    /// Downsample factor for Gaussian blur pyramids (Bloom & Halation).
    public var blurPyramidScale: CGFloat {
        switch self {
        case .livePreview: 0.20
        case .fullResolution: 0.35
        }
    }

    /// Thermal blur scale multiplier: preserves battery/60fps in live preview while never degrading final exports.
    public var thermalBlurMultiplier: Float {
        thermalBlurMultiplier(for: ProcessInfo.processInfo.thermalState)
    }

    /// Deterministic thermal scaling helper supporting unit tests and Instruments profiling.
    public func thermalBlurMultiplier(for thermalState: ProcessInfo.ThermalState) -> Float {
        switch self {
        case .fullResolution:
            return 1.0
        case .livePreview:
            switch thermalState {
            case .nominal, .fair:
                return 1.0
            case .serious:
                return 0.65
            case .critical:
                return 0.35
            @unknown default:
                return 1.0
            }
        }
    }

    /// Adaptive live viewfinder frame rate target based on device thermal pressure.
    public static func recommendedLiveFrameRate(for thermalState: ProcessInfo.ThermalState) -> Int {
        switch thermalState {
        case .nominal, .fair: 60
        case .serious: 45
        case .critical: 30
        @unknown default: 60
        }
    }
}
