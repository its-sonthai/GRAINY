import Foundation
import GrainyCore
import GrainyImaging

/// Manages disk storage and validation for user-imported `.cube` 3D LUT files inside Application Support.
public enum CubeLUTManager {
    public static var lutsDirectoryURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = appSupport.appendingPathComponent("GrainyVault/luts", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    public static func fileURL(for lut: ImportedCubeLUT) -> URL {
        lutsDirectoryURL.appendingPathComponent(lut.fileName)
    }

    /// Validates a `.cube` file via `CubeLUTLoader`, copies it locally into `GrainyVault/luts/`, and returns its metadata.
    public static func importCubeFile(from sourceURL: URL) throws -> ImportedCubeLUT {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let parsed = try CubeLUTLoader.load(from: sourceURL)
        let id = UUID()
        let fileName = "\(id.uuidString.lowercased()).cube"
        let destURL = lutsDirectoryURL.appendingPathComponent(fileName)
        let rawData = try Data(contentsOf: sourceURL)
        try rawData.write(to: destURL, options: .atomic)

        return ImportedCubeLUT(
            id: id,
            name: parsed.title,
            fileName: fileName,
            gridSize: parsed.gridSize,
            createdAt: Date()
        )
    }

    public static func deleteLUT(_ lut: ImportedCubeLUT) {
        let url = fileURL(for: lut)
        try? FileManager.default.removeItem(at: url)
        CubeLUTTextureCache.shared.clear()
    }
}
