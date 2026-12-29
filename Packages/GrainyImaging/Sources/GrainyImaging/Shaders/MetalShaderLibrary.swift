import Foundation
import GrainyCore
import Metal
import OSLog
import os

/// Compiles GrainyShaders.metal once per MTLDevice and caches MTLComputePipelineStates thread-safely.
public final class MetalShaderLibrary: @unchecked Sendable {
    public enum KernelFunction: String, CaseIterable, Sendable {
        case technicalSDRGuard = "grainy_technical_sdr_guard_kernel"
        case colorTone = "grainy_color_tone_kernel"
        case lut3D = "grainy_lut3d_kernel"
        case highlightExtract = "grainy_highlight_extract_kernel"
        case glowComposite = "grainy_glow_composite_kernel"
        case lensOptics = "grainy_lens_optics_kernel"
        case grainNoise = "grainy_grain_noise_kernel"
    }

    public static let shared = MetalShaderLibrary()

    private struct CacheState: @unchecked Sendable {
        var librariesByDevice: [ObjectIdentifier: any MTLLibrary] = [:]
        var pipelinesByKey: [String: any MTLComputePipelineState] = [:]
    }

    private let lock = OSAllocatedUnfairLock(initialState: CacheState())

    private init() {}

    /// Pre-compiles the Metal shader library and all 4 compute pipelines off the main thread
    /// to prevent any first-frame stutter when opening the live viewfinder.
    public func prewarm(device: any MTLDevice) {
        for fn in KernelFunction.allCases {
            _ = try? pipeline(for: fn, device: device)
        }
    }

    public func prewarmDefaultDeviceInBackground() {
        Task.detached(priority: .utility) {
            guard let device = MTLCreateSystemDefaultDevice() else { return }
            MetalShaderLibrary.shared.prewarm(device: device)
        }
    }

    public func pipeline(
        for function: KernelFunction,
        device: any MTLDevice
    ) throws -> any MTLComputePipelineState {
        let deviceID = ObjectIdentifier(device)
        let cacheKey = "\(deviceID)-\(function.rawValue)"

        if let cached = lock.withLockUnchecked({ $0.pipelinesByKey[cacheKey] }) {
            return cached
        }

        let library = try compiledLibrary(for: device)
        guard let metalFunction = library.makeFunction(name: function.rawValue) else {
            throw GrainyError.cameraConfigurationFailed(reason: "Missing Metal kernel function \(function.rawValue)")
        }

        let pipeline = try device.makeComputePipelineState(function: metalFunction)
        lock.withLockUnchecked { state in
            state.pipelinesByKey[cacheKey] = pipeline
        }
        return pipeline
    }

    private func compiledLibrary(for device: any MTLDevice) throws -> any MTLLibrary {
        let deviceID = ObjectIdentifier(device)
        if let existing = lock.withLockUnchecked({ $0.librariesByDevice[deviceID] }) {
            return existing
        }

        let options = MTLCompileOptions()
        if #available(iOS 18.0, *) {
            options.mathMode = .fast
        }

        let library = try device.makeLibrary(source: GrainyShaderSource.source, options: options)
        lock.withLockUnchecked { state in
            state.librariesByDevice[deviceID] = library
        }
        AppLogger.imaging.info("Compiled GrainyShaders.metal for GPU \(device.name, privacy: .public)")
        return library
    }
}
