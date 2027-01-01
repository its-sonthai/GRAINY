import Foundation
import GrainyCore
import ImageIO
import OSLog
import Photos
import UniformTypeIdentifiers

/// Exports full-resolution processed or original photographs to Apple Photos and prepares
/// shareable Display P3 files without ever falling back to low-resolution preview thumbnails.
public final class PhotoLibraryExporter: PhotoLibraryExporting {
    /// Standard-tier high-quality export cap (crisp 2400px long edge — never a preview thumbnail).
    /// Full native sensor resolution (12MP–48MP untouched) is exported for `.processedFullResolution` & `.untouchedOriginal`.
    public static let standardExportMaxPixelSize = 2400

    public init() {}

    public func authorizationStatus() -> PhotoLibraryAuthorizationStatus {
        mapStatus(PHPhotoLibrary.authorizationStatus(for: .addOnly))
    }

    public func requestAddOnlyAuthorization() async -> PhotoLibraryAuthorizationStatus {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        return mapStatus(status)
    }

    public func exportPhotoToLibrary(
        fileURL: URL,
        variant: PhotoExportVariant
    ) async throws {
        var status = authorizationStatus()
        if status == .notDetermined {
            status = await requestAddOnlyAuthorization()
        }
        guard status == .authorized || status == .limited else {
            throw GrainyError.photoLibraryPermissionDenied
        }

        let prepared = try await prepareExportResource(
            sourceFileURL: fileURL,
            variant: variant,
            suggestedFileName: nil
        )
        defer {
            if prepared.isTemporary {
                try? FileManager.default.removeItem(at: prepared.url)
            }
        }

        let exportURL = prepared.url
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.shouldMoveFile = false
                request.addResource(with: .photo, fileURL: exportURL, options: options)
            }
            AppLogger.storage.info("Exported photo to Apple Photos (\(variant.rawValue, privacy: .public))")
        } catch {
            throw GrainyError.photoExportFailed(reason: error.localizedDescription)
        }
    }

    public func exportLivePhotoToLibrary(
        photoFileURL: URL,
        pairedMovieURL: URL
    ) async throws {
        var status = authorizationStatus()
        if status == .notDetermined {
            status = await requestAddOnlyAuthorization()
        }
        guard status == .authorized || status == .limited else {
            throw GrainyError.photoLibraryPermissionDenied
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let photoOptions = PHAssetResourceCreationOptions()
                photoOptions.shouldMoveFile = false
                request.addResource(with: .photo, fileURL: photoFileURL, options: photoOptions)

                let movieOptions = PHAssetResourceCreationOptions()
                movieOptions.shouldMoveFile = false
                request.addResource(with: .pairedVideo, fileURL: pairedMovieURL, options: movieOptions)
            }
            AppLogger.storage.info("Exported Live Photo pair to Apple Photos")
        } catch {
            throw GrainyError.photoExportFailed(reason: error.localizedDescription)
        }
    }

    public func exportVideoToLibrary(videoURL: URL) async throws {
        var status = authorizationStatus()
        if status == .notDetermined {
            status = await requestAddOnlyAuthorization()
        }
        guard status == .authorized || status == .limited else {
            throw GrainyError.photoLibraryPermissionDenied
        }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.shouldMoveFile = false
                request.addResource(with: .video, fileURL: videoURL, options: options)
            }
            AppLogger.storage.info("Exported live-graded retro video to Apple Photos")
        } catch {
            throw GrainyError.photoExportFailed(reason: error.localizedDescription)
        }
    }

    public func exportImageDataToLibrary(
        _ data: Data,
        fileExtension: String = "jpg"
    ) async throws {
        var status = authorizationStatus()
        if status == .notDetermined {
            status = await requestAddOnlyAuthorization()
        }
        guard status == .authorized || status == .limited else {
            throw GrainyError.photoLibraryPermissionDenied
        }

        let tempURL = try await prepareShareDataURL(
            data,
            suggestedFileName: "GRAINY_SHEET_\(UUID().uuidString.prefix(6))",
            fileExtension: fileExtension
        )
        defer { try? FileManager.default.removeItem(at: tempURL) }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.shouldMoveFile = false
                request.addResource(with: .photo, fileURL: tempURL, options: options)
            }
            AppLogger.storage.info("Exported rendered image data to Apple Photos")
        } catch {
            throw GrainyError.photoExportFailed(reason: error.localizedDescription)
        }
    }

    public func prepareShareFileURL(
        sourceFileURL: URL,
        variant: PhotoExportVariant,
        suggestedFileName: String
    ) async throws -> URL {
        let prepared = try await prepareExportResource(
            sourceFileURL: sourceFileURL,
            variant: variant,
            suggestedFileName: suggestedFileName
        )
        return prepared.url
    }

    public func prepareShareDataURL(
        _ data: Data,
        suggestedFileName: String,
        fileExtension: String = "jpg"
    ) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            let fm = FileManager()
            let shareDir = fm.temporaryDirectory.appendingPathComponent("GrainyExports", isDirectory: true)
            if !fm.fileExists(atPath: shareDir.path) {
                try fm.createDirectory(at: shareDir, withIntermediateDirectories: true)
            }
            let cleanName = Self.sanitizedFileName(suggestedFileName)
            let destURL = shareDir.appendingPathComponent("\(cleanName).\(fileExtension)")
            if fm.fileExists(atPath: destURL.path) {
                try fm.removeItem(at: destURL)
            }
            try data.write(to: destURL, options: .atomic)
            return destURL
        }.value
    }

    // MARK: - High-Quality Export Resource Builder

    private struct PreparedResource: Sendable {
        let url: URL
        let isTemporary: Bool
    }

    private func prepareExportResource(
        sourceFileURL: URL,
        variant: PhotoExportVariant,
        suggestedFileName: String?
    ) async throws -> PreparedResource {
        try await Task.detached(priority: .userInitiated) {
            let fm = FileManager()
            guard fm.fileExists(atPath: sourceFileURL.path) else {
                throw GrainyError.photoExportFailed(reason: "Source image file is missing from vault.")
            }

            let shareDir = fm.temporaryDirectory.appendingPathComponent("GrainyExports", isDirectory: true)
            if !fm.fileExists(atPath: shareDir.path) {
                try fm.createDirectory(at: shareDir, withIntermediateDirectories: true)
            }

            let ext = sourceFileURL.pathExtension.isEmpty ? "jpg" : sourceFileURL.pathExtension
            let cleanName = Self.sanitizedFileName(suggestedFileName ?? UUID().uuidString)

            // Full native resolution & untouched original copy exact bytes directly (zero re-compression!)
            if variant == .processedFullResolution || variant == .untouchedOriginal {
                if suggestedFileName == nil {
                    return PreparedResource(url: sourceFileURL, isTemporary: false)
                }
                let destURL = shareDir.appendingPathComponent("\(cleanName).\(ext)")
                if fm.fileExists(atPath: destURL.path) {
                    try fm.removeItem(at: destURL)
                }
                try fm.copyItem(at: sourceFileURL, to: destURL)
                return PreparedResource(url: destURL, isTemporary: true)
            }

            // Standard export: if image is already <= 2400px long edge, preserve exact file without recompression.
            guard let source = CGImageSourceCreateWithURL(sourceFileURL as CFURL, nil) else {
                throw GrainyError.photoExportFailed(reason: "Unable to decode source image for export.")
            }
            let properties = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]) ?? [:]
            let width = (properties[kCGImagePropertyPixelWidth as String] as? NSNumber)?.intValue ?? 0
            let height = (properties[kCGImagePropertyPixelHeight as String] as? NSNumber)?.intValue ?? 0

            if max(width, height) <= Self.standardExportMaxPixelSize {
                if suggestedFileName == nil {
                    return PreparedResource(url: sourceFileURL, isTemporary: false)
                }
                let destURL = shareDir.appendingPathComponent("\(cleanName).\(ext)")
                if fm.fileExists(atPath: destURL.path) {
                    try fm.removeItem(at: destURL)
                }
                try fm.copyItem(at: sourceFileURL, to: destURL)
                return PreparedResource(url: destURL, isTemporary: true)
            }

            // Downscale cleanly to 2400px max long-edge via ImageIO while preserving EXIF, TIFF, and Display P3 ICC profile.
            return try autoreleasepool {
                let thumbOptions: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceShouldCacheImmediately: true,
                    kCGImageSourceThumbnailMaxPixelSize: Self.standardExportMaxPixelSize
                ]
                guard let scaledImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
                    throw GrainyError.photoExportFailed(reason: "Failed to scale standard export image.")
                }

                let supportedTypes = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
                let useHEIC = ext.lowercased() == "heic" && supportedTypes.contains(UTType.heic.identifier)
                let uti = useHEIC ? UTType.heic.identifier : UTType.jpeg.identifier
                let targetExt = useHEIC ? "heic" : "jpg"
                let destURL = shareDir.appendingPathComponent("\(cleanName).\(targetExt)")
                if fm.fileExists(atPath: destURL.path) {
                    try fm.removeItem(at: destURL)
                }

                guard let dest = CGImageDestinationCreateWithURL(destURL as CFURL, uti as CFString, 1, nil) else {
                    throw GrainyError.photoExportFailed(reason: "Unable to create export file destination.")
                }

                var outProps = properties
                outProps[kCGImagePropertyOrientation as String] = 1
                outProps.removeValue(forKey: kCGImagePropertyPixelWidth as String)
                outProps.removeValue(forKey: kCGImagePropertyPixelHeight as String)
                outProps[kCGImageDestinationLossyCompressionQuality as String] = 0.90

                CGImageDestinationAddImage(dest, scaledImage, outProps as CFDictionary)
                guard CGImageDestinationFinalize(dest) else {
                    throw GrainyError.photoExportFailed(reason: "Unable to finalize export image.")
                }
                return PreparedResource(url: destURL, isTemporary: true)
            }
        }.value
    }

    private func mapStatus(_ status: PHAuthorizationStatus) -> PhotoLibraryAuthorizationStatus {
        switch status {
        case .notDetermined: .notDetermined
        case .authorized: .authorized
        case .limited: .limited
        case .denied: .denied
        case .restricted: .restricted
        @unknown default: .denied
        }
    }

    private static func sanitizedFileName(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_-"))
        let cleaned = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let result = String(cleaned).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        return result.isEmpty ? "GRAINY_PHOTO" : result
    }
}
