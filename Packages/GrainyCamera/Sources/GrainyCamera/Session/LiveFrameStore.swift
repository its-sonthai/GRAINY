import CoreImage
import CoreVideo
import Foundation
import GrainyCore
import os

/// Wraps a CVPixelBuffer handed off from AVCaptureVideoDataOutput to the Metal live renderer.
public struct SendablePixelBuffer: @unchecked Sendable {
    public let buffer: CVPixelBuffer
    public let isMirrored: Bool
    public let timestamp: CFTimeInterval
    public let rotationCorrectionDegrees: Int
    public let isWideColorP3: Bool

    public init(
        buffer: CVPixelBuffer,
        isMirrored: Bool,
        timestamp: CFTimeInterval,
        rotationCorrectionDegrees: Int = 0,
        isWideColorP3: Bool = false
    ) {
        self.buffer = buffer
        self.isMirrored = isMirrored
        self.timestamp = timestamp
        self.rotationCorrectionDegrees = rotationCorrectionDegrees
        self.isWideColorP3 = isWideColorP3
    }
}

/// Phase 3+ GPU live frame filter extension point supporting composable (profile, filmStock, recipe, lens, LUT)
/// as well as Stage A technical color-managed Normal Mode rendering.
public protocol LiveFrameFiltering: Sendable {
    func renderNormalLiveFrame(_ input: CIImage) -> CIImage
    func renderLiveFrame(_ input: CIImage, profile: CameraProfile, recipe: CameraRecipe?) -> CIImage
    func renderLiveFrame(_ input: CIImage, profile: CameraProfile, filmStock: FilmStock?, recipe: CameraRecipe?) -> CIImage
    func renderLiveFrame(
        _ input: CIImage,
        profile: CameraProfile,
        filmStock: FilmStock?,
        recipe: CameraRecipe?,
        lensAttachment: OpticalLensAttachment,
        customLUTURL: URL?,
        customLUTStrength: Float
    ) -> CIImage
}

public extension LiveFrameFiltering {
    func renderNormalLiveFrame(_ input: CIImage) -> CIImage {
        input
    }

    func renderLiveFrame(_ input: CIImage, profile: CameraProfile, filmStock: FilmStock?, recipe: CameraRecipe?) -> CIImage {
        renderLiveFrame(input, profile: profile, recipe: recipe)
    }

    func renderLiveFrame(
        _ input: CIImage,
        profile: CameraProfile,
        filmStock: FilmStock?,
        recipe: CameraRecipe?,
        lensAttachment: OpticalLensAttachment,
        customLUTURL: URL?,
        customLUTStrength: Float
    ) -> CIImage {
        renderLiveFrame(input, profile: profile, filmStock: filmStock, recipe: recipe)
    }
}

/// Identity filter used when simulation engine is detached.
public struct PassThroughLiveFrameFilter: LiveFrameFiltering {
    public init() {}

    public func renderLiveFrame(_ input: CIImage, profile: CameraProfile, recipe: CameraRecipe?) -> CIImage {
        input
    }
}

/// Thread-safe, lock-protected frame box bridging AVCaptureVideoDataOutput and MetalCameraPreviewView.
public final class LiveFrameStore: Sendable {
    public struct Snapshot: Sendable {
        public let frame: SendablePixelBuffer?
        public let generation: UInt64
        public let activeProfile: CameraProfile?
        public let activeFilmStock: FilmStock?
        public let activeRecipe: CameraRecipe?
        public let activeLensAttachment: OpticalLensAttachment
        public let customLUTURL: URL?
        public let customLUTStrength: Float
        public let isNormalMode: Bool
        public let filter: any LiveFrameFiltering
    }

    private struct State: Sendable {
        var latestFrame: SendablePixelBuffer?
        var generation: UInt64 = 0
        var activeProfile: CameraProfile?
        var activeFilmStock: FilmStock?
        var activeRecipe: CameraRecipe?
        var activeLensAttachment: OpticalLensAttachment = .standard
        var customLUTURL: URL? = nil
        var customLUTStrength: Float = 0.0
        var isNormalMode: Bool = false
        var filter: any LiveFrameFiltering
    }

    private let lock: OSAllocatedUnfairLock<State>

    public init(filter: any LiveFrameFiltering = PassThroughLiveFrameFilter()) {
        self.lock = OSAllocatedUnfairLock(
            initialState: State(
                latestFrame: nil,
                generation: 0,
                activeProfile: nil,
                activeFilmStock: nil,
                activeRecipe: nil,
                filter: filter
            )
        )
    }

    public func updateFrame(_ frame: SendablePixelBuffer) {
        lock.withLock { state in
            state.latestFrame = frame
            state.generation &+= 1
        }
    }

    public func updateActiveProfile(_ profile: CameraProfile) {
        lock.withLock { state in
            state.activeProfile = profile
            state.generation &+= 1
        }
    }

    public func updateActiveFilmStock(_ filmStock: FilmStock?) {
        lock.withLock { state in
            state.activeFilmStock = filmStock
            state.generation &+= 1
        }
    }

    public func updateActiveRecipe(_ recipe: CameraRecipe?) {
        lock.withLock { state in
            state.activeRecipe = recipe
            state.generation &+= 1
        }
    }

    public func updateNormalMode(_ isNormalMode: Bool) {
        lock.withLock { state in
            state.isNormalMode = isNormalMode
            state.generation &+= 1
        }
    }

    public func updateActiveLensAttachment(_ lens: OpticalLensAttachment) {
        lock.withLock { state in
            state.activeLensAttachment = lens
            state.generation &+= 1
        }
    }

    public func updateCustomLUT(fileURL: URL?, strength: Float) {
        lock.withLock { state in
            state.customLUTURL = fileURL
            state.customLUTStrength = strength
            state.generation &+= 1
        }
    }

    public func updateFilter(_ filter: any LiveFrameFiltering) {
        lock.withLock { state in
            state.filter = filter
            state.generation &+= 1
        }
    }

    public func clearFrame() {
        lock.withLock { state in
            state.latestFrame = nil
            state.generation &+= 1
        }
    }

    public func snapshot() -> Snapshot {
        lock.withLock { state in
            Snapshot(
                frame: state.latestFrame,
                generation: state.generation,
                activeProfile: state.activeProfile,
                activeFilmStock: state.activeFilmStock,
                activeRecipe: state.activeRecipe,
                activeLensAttachment: state.activeLensAttachment,
                customLUTURL: state.customLUTURL,
                customLUTStrength: state.customLUTStrength,
                isNormalMode: state.isNormalMode,
                filter: state.filter
            )
        }
    }
}
