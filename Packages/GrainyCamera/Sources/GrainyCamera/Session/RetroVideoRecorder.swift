import AVFoundation
import CoreGraphics
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import GrainyCore
import Metal
import OSLog
import os

/// Real-time Metal-graded retro cinema video recorder (`AVAssetWriter` + `AVAssetWriterInputPixelBufferAdaptor`).
/// Encodes live frames ALREADY graded through GRAINY's active camera, film stock, recipe, lens attachment,
/// and 3D `.cube` LUT into crisp Display P3 `.mov` clips ready for Apple Photos.
public final class RetroVideoRecorder: @unchecked Sendable {
    private struct SendableCIImageBox: @unchecked Sendable {
        let image: CIImage
    }

    private struct RecordingState {
        var writer: AVAssetWriter?
        var input: AVAssetWriterInput?
        var adaptor: AVAssetWriterInputPixelBufferAdaptor?
        var outputURL: URL?
        var startedSession: Bool = false
        var width: Int = 1080
        var height: Int = 1440
        var isRecording: Bool = false
    }

    private let writerQueue = DispatchQueue(label: "com.grainycamera.videoWriter", qos: .userInitiated)
    private let stateLock = OSAllocatedUnfairLock<Bool>(initialState: false)
    private var state = RecordingState()
    private let ciContext: CIContext
    private let displayP3: CGColorSpace

    public var isRecording: Bool {
        stateLock.withLock { $0 }
    }

    public init() {
        let linearP3 = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3) ?? CGColorSpaceCreateDeviceRGB()
        self.displayP3 = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        let opts: [CIContextOption: Any] = [
            .workingColorSpace: linearP3,
            .workingFormat: CIFormat.RGBAh,
            .cacheIntermediates: false
        ]
        if let device = MTLCreateSystemDefaultDevice() {
            self.ciContext = CIContext(mtlDevice: device, options: opts)
        } else {
            self.ciContext = CIContext(options: opts)
        }
    }

    /// Arms a new `.mov` recording session cleanly on `writerQueue`. Dimensions snap lazily to first incoming frame if not specified.
    public func startRecording(outputURL: URL, width: Int = 1080, height: Int = 1440) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            writerQueue.async { [self] in
                do {
                    if FileManager.default.fileExists(atPath: outputURL.path) {
                        try? FileManager.default.removeItem(at: outputURL)
                    }
                    let evenW = max(320, (width / 2) * 2)
                    let evenH = max(320, (height / 2) * 2)
                    let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)

                    let compressionProps: [String: Any] = [
                        AVVideoAverageBitRateKey: 12_000_000,
                        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
                    ]
                    let videoSettings: [String: Any] = [
                        AVVideoCodecKey: AVVideoCodecType.h264,
                        AVVideoWidthKey: evenW,
                        AVVideoHeightKey: evenH,
                        AVVideoCompressionPropertiesKey: compressionProps
                    ]
                    let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
                    input.expectsMediaDataInRealTime = true

                    let bufferAttrs: [String: Any] = [
                        kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
                        kCVPixelBufferWidthKey as String: evenW,
                        kCVPixelBufferHeightKey as String: evenH,
                        kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()
                    ]
                    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
                        assetWriterInput: input,
                        sourcePixelBufferAttributes: bufferAttrs
                    )

                    guard writer.canAdd(input) else {
                        throw GrainyError.photoCaptureFailed(reason: "Unable to attach video writer input.")
                    }
                    writer.add(input)
                    guard writer.startWriting() else {
                        throw GrainyError.photoCaptureFailed(
                            reason: writer.error?.localizedDescription ?? "AVAssetWriter failed to start."
                        )
                    }

                    state = RecordingState(
                        writer: writer,
                        input: input,
                        adaptor: adaptor,
                        outputURL: outputURL,
                        startedSession: false,
                        width: evenW,
                        height: evenH,
                        isRecording: true
                    )
                    stateLock.withLock { $0 = true }
                    AppLogger.camera.info("Started live-graded retro video recording (\(evenW)x\(evenH))")
                    continuation.resume()
                } catch {
                    stateLock.withLock { $0 = false }
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Renders a live Metal-graded `CIImage` into the video buffer pool without blocking the camera preview thread.
    public func appendGradedImage(_ image: CIImage, presentationTime: CMTime) {
        guard stateLock.withLock({ $0 }) else { return }
        let boxed = SendableCIImageBox(image: image)
        writerQueue.async { [self] in
            let image = boxed.image
            guard state.isRecording,
                  let writer = state.writer,
                  let input = state.input,
                  let adaptor = state.adaptor,
                  writer.status == .writing,
                  input.isReadyForMoreMediaData,
                  let pool = adaptor.pixelBufferPool else {
                return
            }

            if !state.startedSession {
                writer.startSession(atSourceTime: presentationTime)
                state.startedSession = true
            }

            var targetBuffer: CVPixelBuffer?
            let status = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &targetBuffer)
            guard status == kCVReturnSuccess, let pixelBuffer = targetBuffer else { return }

            let targetBounds = CGRect(x: 0, y: 0, width: state.width, height: state.height)
            let ext = image.extent
            guard ext.width > 1, ext.height > 1 else { return }

            // Aspect-fill crop incoming frame cleanly onto target recording canvas
            let scale = max(targetBounds.width / ext.width, targetBounds.height / ext.height)
            let scaledW = ext.width * scale
            let scaledH = ext.height * scale
            let dx = (targetBounds.width - scaledW) * 0.5 - ext.origin.x * scale
            let dy = (targetBounds.height - scaledH) * 0.5 - ext.origin.y * scale
            let fitted = image
                .transformed(by: CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale))
                .cropped(to: targetBounds)

            ciContext.render(
                fitted,
                to: pixelBuffer,
                bounds: targetBounds,
                colorSpace: displayP3
            )
            _ = adaptor.append(pixelBuffer, withPresentationTime: presentationTime)
        }
    }

    /// Finalizes the `.mov` file cleanly and returns its URL.
    public func finishRecording() async throws -> URL {
        stateLock.withLock { $0 = false }
        return try await withCheckedThrowingContinuation { continuation in
            writerQueue.async { [self] in
                guard let writer = state.writer,
                      let input = state.input,
                      state.outputURL != nil else {
                    state = RecordingState()
                    continuation.resume(throwing: GrainyError.photoCaptureFailed(reason: "No active video recording."))
                    return
                }

                let hadFrames = state.startedSession
                state.isRecording = false
                input.markAsFinished()

                if !hadFrames {
                    writer.cancelWriting()
                    state = RecordingState()
                    continuation.resume(throwing: GrainyError.photoCaptureFailed(reason: "Recording was too short to capture frames."))
                    return
                }

                writer.finishWriting { [self] in
                    self.writerQueue.async {
                        let status = self.state.writer?.status ?? .failed
                        let errorDesc = self.state.writer?.error?.localizedDescription
                        let finalURL = self.state.outputURL
                        self.state = RecordingState()
                        if status == .completed, let finalURL {
                            AppLogger.camera.info("Finished live-graded retro video recording")
                            continuation.resume(returning: finalURL)
                        } else {
                            continuation.resume(
                                throwing: GrainyError.photoCaptureFailed(reason: errorDesc ?? "Failed to finalize video recording.")
                            )
                        }
                    }
                }
            }
        }
    }
}
