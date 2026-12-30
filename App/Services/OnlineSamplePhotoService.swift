import Foundation
import GrainyCore
import OSLog

/// Downloads and disk-caches curated real-world sample photographs for each lighting scene
/// (Daylight Portrait, Golden Hour, Direct Flash, Night Neon) so film stock cards, camera lookbooks,
/// and Recipe Studio previews render authentic photography through GRAINY's Metal GPU pipeline.
/// Automatically skips network requests during unit tests and falls back gracefully offline.
public actor OnlineSamplePhotoService {
    public static let shared = OnlineSamplePhotoService()

    private static let sampleURLs: [CalibrationSceneKind: URL] = [
        .daylightPortrait: URL(string: "https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=960&q=85")!,
        .goldenHour: URL(string: "https://images.unsplash.com/photo-1507525428034-b723cf961d3e?auto=format&fit=crop&w=960&q=85")!,
        .directFlashIndoor: URL(string: "https://images.unsplash.com/photo-1517841905240-472988babdf9?auto=format&fit=crop&w=960&q=85")!,
        .nightNeon: URL(string: "https://images.unsplash.com/photo-1519501025264-65ba15a82390?auto=format&fit=crop&w=960&q=85")!
    ]

    private var memoryCache: [CalibrationSceneKind: Data] = [:]

    private var cacheDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("GrainySamplePhotos", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    public func photoData(for scene: CalibrationSceneKind) async -> Data? {
        // Keep unit tests strictly offline and deterministic.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return nil
        }

        if let cached = memoryCache[scene] {
            return cached
        }

        let fileURL = cacheDirectory.appendingPathComponent("\(scene.rawValue).jpg")
        if let diskData = try? Data(contentsOf: fileURL), diskData.count > 2048 {
            memoryCache[scene] = diskData
            return diskData
        }

        guard let remoteURL = Self.sampleURLs[scene] else { return nil }
        var request = URLRequest(url: remoteURL)
        request.timeoutInterval = 12
        request.cachePolicy = .returnCacheDataElseLoad

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  data.count > 4096 else {
                return nil
            }
            memoryCache[scene] = data
            try? data.write(to: fileURL, options: .atomic)
            return data
        } catch {
            AppLogger.imaging.debug("Online sample photo fetch skipped (\(scene.rawValue)): \(error.localizedDescription)")
            return nil
        }
    }

    public func fetchAllScenes() async -> [CalibrationSceneKind: Data] {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else {
            return [:]
        }
        var result: [CalibrationSceneKind: Data] = [:]
        await withTaskGroup(of: (CalibrationSceneKind, Data?).self) { group in
            for scene in CalibrationSceneKind.allCases {
                group.addTask {
                    let data = await self.photoData(for: scene)
                    return (scene, data)
                }
            }
            for await (scene, data) in group {
                if let data {
                    result[scene] = data
                }
            }
        }
        return result
    }
}
