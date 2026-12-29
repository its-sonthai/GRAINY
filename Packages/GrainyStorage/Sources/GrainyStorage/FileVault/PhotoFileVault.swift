import Foundation
import GrainyCore
import ImageIO
import OSLog
import UniformTypeIdentifiers

/// Disk-backed asset vault storing untouched original captures, full-resolution processed renders,
/// and memory-efficient ImageIO thumbnails without decoding uncompressed full-res bitmaps into RAM.
public final class PhotoFileVault: PhotoVaultServicing {
    private static let originalsFolder = "originals"
    private static let processedFolder = "processed"
    private static let thumbnailsFolder = "thumbs"
    private static let thumbnailMaxPixelSize = 480

    public let baseDirectory: URL

    public init(baseDirectory: URL) {
        self.baseDirectory = baseDirectory
        Self.ensureDirectoriesExist(at: baseDirectory)
    }

    public static func makeDefault() -> PhotoFileVault {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let vaultURL = appSupport.appendingPathComponent("GrainyVault", isDirectory: true)
        return PhotoFileVault(baseDirectory: vaultURL)
    }

    public func persistCapture(
        originalPayload: CapturedPhotoPayload,
        processedPayload: CapturedPhotoPayload,
        camera: CameraProfile,
        recipe: CameraRecipe?,
        aspectRatio: AspectRatioPreset,
        saveOriginal: Bool,
        filmRollID: UUID?,
        frameNumber: Int?,
        filmStock: FilmStock?,
        simulationName: String?
    ) async throws -> CapturedPhoto {
        let photoID = UUID()
        let fileID = photoID.uuidString.lowercased()
        let baseURL = baseDirectory

        return try await Task.detached(priority: .userInitiated) {
            Self.ensureDirectoriesExist(at: baseURL)

            var originalRelativePath: String? = nil
            if saveOriginal {
                let relPath = "\(Self.originalsFolder)/\(fileID).\(originalPayload.fileExtension)"
                let destination = baseURL.appendingPathComponent(relPath)
                try originalPayload.data.write(to: destination, options: .atomic)
                originalRelativePath = relPath
            }

            let processedRelativePath = "\(Self.processedFolder)/\(fileID).\(processedPayload.fileExtension)"
            let processedDestination = baseURL.appendingPathComponent(processedRelativePath)
            try processedPayload.data.write(to: processedDestination, options: .atomic)

            let thumbnailRelativePath = "\(Self.thumbnailsFolder)/\(fileID).jpg"
            let thumbnailDestination = baseURL.appendingPathComponent(thumbnailRelativePath)
            let thumbnailData = Self.makeJPEGThumbnail(
                from: processedPayload.data,
                maxPixelSize: Self.thumbnailMaxPixelSize
            ) ?? processedPayload.data
            try thumbnailData.write(to: thumbnailDestination, options: .atomic)

            AppLogger.storage.info("Persisted capture \(fileID, privacy: .public) (\(processedPayload.pixelWidth)x\(processedPayload.pixelHeight))")

            return CapturedPhoto(
                id: photoID,
                createdAt: processedPayload.capturedAt,
                cameraID: camera.id,
                cameraDisplayName: camera.displayName,
                recipeID: recipe?.id,
                recipeName: recipe?.name,
                aspectRatio: aspectRatio,
                pixelWidth: processedPayload.pixelWidth,
                pixelHeight: processedPayload.pixelHeight,
                originalRelativePath: originalRelativePath,
                processedRelativePath: processedRelativePath,
                thumbnailRelativePath: thumbnailRelativePath,
                isFavorite: false,
                filmRollID: filmRollID,
                frameNumber: frameNumber,
                filmStockID: filmStock?.id,
                filmStockName: filmStock?.name,
                simulationName: simulationName,
                exif: processedPayload.exif
            )
        }.value
    }

    public func fileURL(for relativePath: String) -> URL {
        baseDirectory.appendingPathComponent(relativePath)
    }

    public func loadData(for relativePath: String) async -> Data? {
        let targetURL = fileURL(for: relativePath)
        return await Task.detached(priority: .userInitiated) {
            try? Data(contentsOf: targetURL, options: .mappedIfSafe)
        }.value
    }

    public func fileSizeBytes(for relativePath: String) async -> Int64 {
        let targetURL = fileURL(for: relativePath)
        return await Task.detached(priority: .utility) {
            let fm = FileManager()
            guard let attrs = try? fm.attributesOfItem(atPath: targetURL.path),
                  let size = attrs[.size] as? NSNumber else {
                return 0
            }
            return size.int64Value
        }.value
    }

    public func storageSummary() async -> PhotoVaultStorageSummary {
        let baseURL = baseDirectory
        return await Task.detached(priority: .utility) {
            let originals = Self.directorySize(at: baseURL.appendingPathComponent(Self.originalsFolder, isDirectory: true))
            let processed = Self.directorySize(at: baseURL.appendingPathComponent(Self.processedFolder, isDirectory: true))
            let thumbs = Self.directorySize(at: baseURL.appendingPathComponent(Self.thumbnailsFolder, isDirectory: true))
            return PhotoVaultStorageSummary(
                originalBytes: originals,
                processedBytes: processed,
                thumbnailBytes: thumbs
            )
        }.value
    }

    public func deleteOriginalFile(for photo: CapturedPhoto) async {
        guard let originalPath = photo.originalRelativePath else { return }
        let targetURL = fileURL(for: originalPath)
        await Task.detached(priority: .utility) {
            try? FileManager().removeItem(at: targetURL)
        }.value
    }

    public func deleteFiles(for photo: CapturedPhoto) async {
        let urls = [
            photo.originalRelativePath.map { fileURL(for: $0) },
            fileURL(for: photo.processedRelativePath),
            fileURL(for: photo.thumbnailRelativePath)
        ].compactMap { $0 }

        await Task.detached(priority: .utility) {
            let fm = FileManager()
            for url in urls {
                try? fm.removeItem(at: url)
            }
        }.value
    }

    /// Non-destructively replaces the processed high-res render and regenerated thumbnail
    /// while leaving the untouched original file completely intact.
    public func replaceProcessedRender(
        for photo: CapturedPhoto,
        processedPayload: CapturedPhotoPayload
    ) async throws {
        let processedURL = fileURL(for: photo.processedRelativePath)
        let thumbnailURL = fileURL(for: photo.thumbnailRelativePath)

        try await Task.detached(priority: .userInitiated) {
            try processedPayload.data.write(to: processedURL, options: .atomic)
            let thumbData = Self.makeJPEGThumbnail(
                from: processedPayload.data,
                maxPixelSize: Self.thumbnailMaxPixelSize
            ) ?? processedPayload.data
            try thumbData.write(to: thumbnailURL, options: .atomic)
            AppLogger.storage.info("Updated non-destructive processed render for photo \(photo.id.uuidString, privacy: .public)")
        }.value
    }

    private static func directorySize(at directoryURL: URL) -> Int64 {
        let fm = FileManager()
        guard let enumerator = fm.enumerator(
            at: directoryURL,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            if let values = try? url.resourceValues(forKeys: [.fileSizeKey]),
               let size = values.fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    /// Uses ImageIO subsampling to generate an orientation-corrected thumbnail directly from encoded image bytes.
    public static func makeJPEGThumbnail(from imageData: Data, maxPixelSize: Int) -> Data? {
        autoreleasepool {
            guard let source = CGImageSourceCreateWithData(imageData as CFData, nil) else {
                return nil
            }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
            ]
            guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                return nil
            }

            let mutableData = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(
                mutableData as CFMutableData,
                UTType.jpeg.identifier as CFString,
                1,
                nil
            ) else {
                return nil
            }

            let destinationOptions: [CFString: Any] = [
                kCGImageDestinationLossyCompressionQuality: 0.82
            ]
            CGImageDestinationAddImage(destination, thumbnail, destinationOptions as CFDictionary)
            guard CGImageDestinationFinalize(destination) else {
                return nil
            }
            return mutableData as Data
        }
    }

    private static func ensureDirectoriesExist(at baseURL: URL) {
        let fm = FileManager()
        let subfolders = [originalsFolder, processedFolder, thumbnailsFolder]
        for folder in subfolders {
            let dir = baseURL.appendingPathComponent(folder, isDirectory: true)
            if !fm.fileExists(atPath: dir.path) {
                try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            }
        }
    }
}
