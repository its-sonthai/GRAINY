import AVFoundation
import CoreMedia
import Foundation
import GrainyCore
import os

/// Bridges a single AVCapturePhotoOutput capture request (still or paired Live Photo) cleanly into Swift async/await.
final class PhotoCaptureProcessor: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private struct State: Sendable {
        var continuation: CheckedContinuation<CapturedPhotoPayload, any Error>?
        var capturedPayload: CapturedPhotoPayload?
        var livePhotoMovieURL: URL?
        var captureError: String?
    }

    private let fileExtension: String
    private let requestedFlashOn: Bool
    private let expectLivePhotoMovie: Bool
    private let onComplete: @Sendable (Int64) -> Void
    private let lock: OSAllocatedUnfairLock<State>

    init(
        fileExtension: String,
        requestedFlashOn: Bool,
        expectLivePhotoMovie: Bool = false,
        continuation: CheckedContinuation<CapturedPhotoPayload, any Error>,
        onComplete: @escaping @Sendable (Int64) -> Void
    ) {
        self.fileExtension = fileExtension
        self.requestedFlashOn = requestedFlashOn
        self.expectLivePhotoMovie = expectLivePhotoMovie
        self.onComplete = onComplete
        self.lock = OSAllocatedUnfairLock(initialState: State(continuation: continuation))
    }

    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: (any Error)?
    ) {
        if let error {
            if expectLivePhotoMovie {
                lock.withLock { $0.captureError = error.localizedDescription }
            } else {
                resume(with: .failure(GrainyError.photoCaptureFailed(reason: error.localizedDescription)))
            }
            return
        }

        guard let data = photo.fileDataRepresentation(), !data.isEmpty else {
            let reason = "Empty image data returned by sensor."
            if expectLivePhotoMovie {
                lock.withLock { $0.captureError = reason }
            } else {
                resume(with: .failure(GrainyError.photoCaptureFailed(reason: reason)))
            }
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
            capturedAt: Date(),
            livePhotoMovieURL: nil
        )

        if expectLivePhotoMovie {
            lock.withLock { $0.capturedPayload = payload }
        } else {
            resume(with: .success(payload))
        }
    }

    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingLivePhotoToMovieFileAt outputFileURL: URL,
        duration: CMTime,
        photoDisplayTime: CMTime,
        resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: (any Error)?
    ) {
        guard error == nil else { return }
        lock.withLock { $0.livePhotoMovieURL = outputFileURL }
    }

    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: (any Error)?
    ) {
        if expectLivePhotoMovie {
            let snapshot = lock.withLock { state -> (CapturedPhotoPayload?, URL?, String?) in
                (state.capturedPayload, state.livePhotoMovieURL, state.captureError)
            }
            if let error {
                resume(with: .failure(GrainyError.photoCaptureFailed(reason: error.localizedDescription)))
            } else if let base = snapshot.0 {
                let merged = CapturedPhotoPayload(
                    data: base.data,
                    fileExtension: base.fileExtension,
                    pixelWidth: base.pixelWidth,
                    pixelHeight: base.pixelHeight,
                    exif: base.exif,
                    capturedAt: base.capturedAt,
                    livePhotoMovieURL: snapshot.1
                )
                resume(with: .success(merged))
            } else {
                let reason = snapshot.2 ?? "Live Photo capture completed without image data."
                resume(with: .failure(GrainyError.photoCaptureFailed(reason: reason)))
            }
        } else {
            if let error {
                resume(with: .failure(GrainyError.photoCaptureFailed(reason: error.localizedDescription)))
            } else {
                resume(with: .failure(GrainyError.photoCaptureFailed(reason: "Capture completed without image callback.")))
            }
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
