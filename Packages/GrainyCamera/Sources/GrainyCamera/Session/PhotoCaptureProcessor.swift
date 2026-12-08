import AVFoundation
import Foundation
import GrainyCore
import os

/// Bridges a single AVCapturePhotoOutput capture request cleanly into Swift async/await.
final class PhotoCaptureProcessor: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private struct State: Sendable {
        var continuation: CheckedContinuation<CapturedPhotoPayload, any Error>?
    }

    private let fileExtension: String
    private let requestedFlashOn: Bool
    private let onComplete: @Sendable (Int64) -> Void
    private let lock: OSAllocatedUnfairLock<State>

    init(
        fileExtension: String,
        requestedFlashOn: Bool,
        continuation: CheckedContinuation<CapturedPhotoPayload, any Error>,
        onComplete: @escaping @Sendable (Int64) -> Void
    ) {
        self.fileExtension = fileExtension
        self.requestedFlashOn = requestedFlashOn
        self.onComplete = onComplete
        self.lock = OSAllocatedUnfairLock(initialState: State(continuation: continuation))
    }

    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: (any Error)?
    ) {
        if let error {
            resume(with: .failure(GrainyError.photoCaptureFailed(reason: error.localizedDescription)))
            return
        }

        guard let data = photo.fileDataRepresentation(), !data.isEmpty else {
            resume(with: .failure(GrainyError.photoCaptureFailed(reason: "Empty image data returned by sensor.")))
            return
        }

        let extracted = EXIFMetadataExtractor.extract(
            from: data,
            fallbackFlashFired: requestedFlashOn
        )
        let payload = CapturedPhotoPayload(
            data: data,
            fileExtension: fileExtension,
            pixelWidth: extracted.pixelWidth,
            pixelHeight: extracted.pixelHeight,
            exif: extracted.exif,
            capturedAt: Date()
        )
        resume(with: .success(payload))
    }

    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: (any Error)?
    ) {
        if let error {
            resume(with: .failure(GrainyError.photoCaptureFailed(reason: error.localizedDescription)))
        } else {
            resume(with: .failure(GrainyError.photoCaptureFailed(reason: "Capture completed without image callback.")))
        }
        onComplete(resolvedSettings.uniqueID)
    }

    private func resume(with result: Result<CapturedPhotoPayload, any Error>) {
        let continuation: CheckedContinuation<CapturedPhotoPayload, any Error>? = lock.withLock { state in
            let current = state.continuation
            state.continuation = nil
            return current
        }
        continuation?.resume(with: result)
    }
}
