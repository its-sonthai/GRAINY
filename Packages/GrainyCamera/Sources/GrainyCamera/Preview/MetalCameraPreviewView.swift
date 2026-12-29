import CoreGraphics
import CoreImage
import CoreVideo
import Foundation
import GrainyCore
import Metal
import MetalKit
import OSLog
import SwiftUI
import os

#if canImport(UIKit)
import QuartzCore
import UIKit

/// GPU-backed Metal viewfinder streaming CVPixelBuffers through an Extended Linear Display P3 CIContext.
/// Configured with zero intermediate caching and asynchronous command submission for smooth 60fps preview.
public struct MetalCameraPreviewView: UIViewRepresentable {
    private let frameStore: LiveFrameStore

    public init(frameStore: LiveFrameStore) {
        self.frameStore = frameStore
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(frameStore: frameStore)
    }

    public func makeUIView(context: Context) -> MTKView {
        let view = MTKView()
        view.device = context.coordinator.device
        view.delegate = context.coordinator
        view.framebufferOnly = false
        view.colorPixelFormat = .bgra8Unorm
        view.contentScaleFactor = 2.0
        view.presentsWithTransaction = false
        view.enableSetNeedsDisplay = false
        view.isPaused = false
        view.preferredFramesPerSecond = 60
        view.clearColor = MTLClearColor(red: 0.078, green: 0.075, blue: 0.071, alpha: 1.0)
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        (view.layer as? CAMetalLayer)?.colorspace = context.coordinator.displayP3ColorSpace
        return view
    }

    public func updateUIView(_ uiView: MTKView, context: Context) {
        // Live frames arrive via frameStore; no view reconstruction needed on HUD state changes.
    }

    @MainActor
    public final class Coordinator: NSObject, MTKViewDelegate {
        let device: (any MTLDevice)?
        let displayP3ColorSpace: CGColorSpace
        private let sRGBColorSpace: CGColorSpace
        private let commandQueue: (any MTLCommandQueue)?
        private let ciContext: CIContext?
        private let frameStore: LiveFrameStore
        private let inFlightLock = OSAllocatedUnfairLock<Int>(initialState: 0)
        private let maxInFlightFrames = 2
        private let signposter = OSSignposter(logger: AppLogger.imaging)
        private var lastRenderedGeneration: UInt64 = 0
        private var frameCounterForThermalCheck: UInt64 = 0

        init(frameStore: LiveFrameStore) {
            self.frameStore = frameStore
            let metalDevice = MTLCreateSystemDefaultDevice()
            self.device = metalDevice
            let queue = metalDevice?.makeCommandQueue()
            self.commandQueue = queue
            self.displayP3ColorSpace = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
            self.sRGBColorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

            if let queue {
                let linearP3 = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
                    ?? CGColorSpaceCreateDeviceRGB()
                self.ciContext = CIContext(
                    mtlCommandQueue: queue,
                    options: [
                        .workingColorSpace: linearP3,
                        .workingFormat: CIFormat.RGBAh,
                        .cacheIntermediates: false
                    ]
                )
            } else {
                self.ciContext = nil
            }
            super.init()
        }

        public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            lastRenderedGeneration = 0
        }

        public func draw(in view: MTKView) {
            let snap = frameStore.snapshot()
            guard let frame = snap.frame,
                  snap.generation != lastRenderedGeneration,
                  let commandQueue,
                  let ciContext,
                  view.drawableSize.width > 0,
                  view.drawableSize.height > 0 else {
                return
            }

            // Non-blocking frame pacing: skip duplicate draws if GPU already has 2 frames in flight
            // so view.currentDrawable never stalls the main UI thread.
            let acquiredSlot = inFlightLock.withLock { count -> Bool in
                guard count < maxInFlightFrames else { return false }
                count += 1
                return true
            }
            guard acquiredSlot else { return }

            let releaseSlot: @Sendable () -> Void = { [inFlightLock] in
                inFlightLock.withLock { count in
                    count = max(0, count - 1)
                }
            }

            guard let drawable = view.currentDrawable,
                  let commandBuffer = commandQueue.makeCommandBuffer() else {
                releaseSlot()
                return
            }

            // Periodically adapt live viewfinder FPS under thermal pressure (60 -> 45 -> 30 fps)
            // without interrupting capture or full-resolution export fidelity.
            frameCounterForThermalCheck &+= 1
            if frameCounterForThermalCheck % 60 == 1 {
                let targetFPS: Int = switch ProcessInfo.processInfo.thermalState {
                case .nominal, .fair: 60
                case .serious: 45
                case .critical: 30
                @unknown default: 60
                }
                if view.preferredFramesPerSecond != targetFPS {
                    view.preferredFramesPerSecond = targetFPS
                }
            }

            let signpostID = signposter.makeSignpostID()
            let drawInterval = signposter.beginInterval("LivePreviewDraw", id: signpostID)
            defer { signposter.endInterval("LivePreviewDraw", drawInterval) }

            // Technical Color Management (Stage A):
            // Read the CVPixelBuffer's true CoreVideo color space attachments whenever present so Core Image
            // performs exact single-pass gamma decoding into Extended Linear Display P3 without mis-tagging
            // or double-gamma conversion. Only fall back to the device capture color space if untagged.
            let attachedColorSpace = Self.resolvePixelBufferColorSpace(
                frame.buffer,
                fallbackWideColorP3: frame.isWideColorP3,
                displayP3: displayP3ColorSpace,
                sRGB: sRGBColorSpace
            )
            var ciImage = CIImage(
                cvPixelBuffer: frame.buffer,
                options: [.colorSpace: attachedColorSpace]
            )
            if frame.rotationCorrectionDegrees == 90 {
                ciImage = ciImage.oriented(.right)
            }

            let drawableSize = view.drawableSize
            let extent = ciImage.extent
            guard extent.width > 0, extent.height > 0 else {
                releaseSlot()
                return
            }

            // Pre-scale & aspect-fill crop to viewfinder drawableSize BEFORE running the 5-stage GPU
            // film simulation (cuts per-frame pixel throughput by 5x-15x for smooth 60fps preview).
            let scale = max(drawableSize.width / extent.width, drawableSize.height / extent.height)
            let scaledWidth = extent.width * scale
            let scaledHeight = extent.height * scale
            let dx = (drawableSize.width - scaledWidth) * 0.5 - extent.origin.x * scale
            let dy = (drawableSize.height - scaledHeight) * 0.5 - extent.origin.y * scale

            let transform = CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale)
            let bounds = CGRect(origin: .zero, size: drawableSize)
            var renderedImage = ciImage
                .transformed(by: transform)
                .cropped(to: bounds)

            if snap.isNormalMode {
                // Normal Mode: execute Stage A technical color management only (bit-exact on SDR [0, 1],
                // smooth shoulder protection only for extended >1.0 linear spikes). Zero creative filters.
                renderedImage = snap.filter
                    .renderNormalLiveFrame(renderedImage)
                    .cropped(to: bounds)
            } else if let profile = snap.activeProfile {
                renderedImage = snap.filter
                    .renderLiveFrame(
                        renderedImage,
                        profile: profile,
                        filmStock: snap.activeFilmStock,
                        recipe: snap.activeRecipe,
                        lensAttachment: snap.activeLensAttachment,
                        customLUTURL: snap.customLUTURL,
                        customLUTStrength: snap.customLUTStrength
                    )
                    .cropped(to: bounds)
            }

            let destination = CIRenderDestination(
                mtlTexture: drawable.texture,
                commandBuffer: commandBuffer
            )
            destination.colorSpace = displayP3ColorSpace
            destination.isClamped = true

            commandBuffer.addCompletedHandler { _ in
                releaseSlot()
            }

            do {
                _ = try ciContext.startTask(
                    toRender: renderedImage,
                    from: bounds,
                    to: destination,
                    at: .zero
                )
                commandBuffer.present(drawable)
                commandBuffer.commit()
                lastRenderedGeneration = snap.generation
            } catch {
                releaseSlot()
                AppLogger.imaging.error("Metal preview render failed: \(error.localizedDescription)")
            }
        }

        private static func resolvePixelBufferColorSpace(
            _ pixelBuffer: CVPixelBuffer,
            fallbackWideColorP3: Bool,
            displayP3: CGColorSpace,
            sRGB: CGColorSpace
        ) -> CGColorSpace {
            if let attachments = CVBufferCopyAttachments(pixelBuffer, .shouldPropagate),
               let unmanaged = CVImageBufferCreateColorSpaceFromAttachments(attachments) {
                let cs = unmanaged.takeRetainedValue()
                // Guard against non-RGB or ITU-R 2100 HLG/PQ HDR transfer functions leaking onto 8-bit 32BGRA buffers
                guard cs.model == .rgb, !CGColorSpaceUsesITUR_2100TF(cs) else {
                    return fallbackWideColorP3 ? displayP3 : sRGB
                }
                return cs
            }
            return fallbackWideColorP3 ? displayP3 : sRGB
        }
    }
}
#endif
