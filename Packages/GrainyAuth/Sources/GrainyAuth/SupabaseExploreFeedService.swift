import Foundation
import GrainyCameraCatalog
import GrainyCore
import OSLog

/// Fetches Explore editorial stories, seasonal curated film recipes, and camera releases from Supabase,
/// caching responses cleanly to disk with instant built-in fallback when offline or unconfigured.
public actor SupabaseExploreFeedService: ExploreFeedServicing {
    private let config: SupabaseConfiguration?
    private let transport: any HTTPTransporting
    private let cacheFileURL: URL

    public init(
        configuration: SupabaseConfiguration? = SupabaseConfiguration.fromBundle(),
        transport: any HTTPTransporting = URLSessionHTTPTransport(),
        cacheFileURL: URL? = nil
    ) {
        self.config = configuration
        self.transport = transport
        if let cacheFileURL {
            self.cacheFileURL = cacheFileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.cacheFileURL = appSupport
                .appendingPathComponent("GrainyCache", isDirectory: true)
                .appendingPathComponent("explore_feed_v1.json")
        }
    }

    public func loadCachedOrBuiltInFeed() async -> ExploreFeedPayload {
        if let cached = readDiskCache() {
            return cached
        }
        return builtInFallbackFeed()
    }

    public func refreshRemoteFeed() async -> ExploreFeedPayload {
        guard let config else {
            return await loadCachedOrBuiltInFeed()
        }

        async let storiesResult = fetchTable(
            table: "editorial_stories",
            as: [RemoteEditorialStoryRow].self,
            config: config
        )
        async let recipesResult = fetchTable(
            table: "curated_recipes",
            as: [RemoteCuratedRecipeRow].self,
            config: config
        )
        async let releasesResult = fetchTable(
            table: "camera_releases",
            as: [RemoteCameraReleaseRow].self,
            config: config
        )

        let remoteStories = await storiesResult?.map { $0.toDomain() }
        let remoteRecipes = await recipesResult?.map { $0.toDomain() }
        let remoteReleases = await releasesResult?.map { $0.toDomain() }

        let fallback = builtInFallbackFeed()
        let gotAnyRemote = (remoteStories?.isEmpty == false)
            || (remoteRecipes?.isEmpty == false)
            || (remoteReleases?.isEmpty == false)

        guard gotAnyRemote else {
            return await loadCachedOrBuiltInFeed()
        }

        let payload = ExploreFeedPayload(
            stories: (remoteStories?.isEmpty == false) ? (remoteStories ?? fallback.stories) : fallback.stories,
            curatedRecipes: (remoteRecipes?.isEmpty == false) ? (remoteRecipes ?? fallback.curatedRecipes) : fallback.curatedRecipes,
            cameraReleases: (remoteReleases?.isEmpty == false) ? (remoteReleases ?? fallback.cameraReleases) : fallback.cameraReleases,
            fetchedAt: Date(),
            isFromRemote: true
        )
        writeDiskCache(payload)
        return payload
    }

    // MARK: - Private

    private func builtInFallbackFeed() -> ExploreFeedPayload {
        ExploreFeedPayload(
            stories: BuiltInEditorialStories.launchStories,
            curatedRecipes: BuiltInEditorialStories.curatedRecipes,
            cameraReleases: BuiltInEditorialStories.cameraReleases,
            fetchedAt: Date(),
            isFromRemote: false
        )
    }

    private func fetchTable<T: Decodable & Sendable>(
        table: String,
        as type: T.Type,
        config: SupabaseConfiguration
    ) async -> T? {
        let url = config.projectURL
            .appendingPathComponent("rest/v1/\(table)")
            .appending(queryItems: [
                URLQueryItem(name: "is_published", value: "eq.true"),
                URLQueryItem(name: "order", value: "sort_order.asc")
            ])
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(config.anonKey)", forHTTPHeaderField: "Authorization")

        do {
            let (data, response) = try await transport.execute(request)
            guard (200...299).contains(response.statusCode) else { return nil }
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            AppLogger.app.debug("Explore remote fetch skipped for \(table, privacy: .public): \(error.localizedDescription)")
            return nil
        }
    }

    private func readDiskCache() -> ExploreFeedPayload? {
        guard let data = try? Data(contentsOf: cacheFileURL),
              let decoded = try? JSONDecoder().decode(ExploreFeedPayload.self, from: data) else {
            return nil
        }
        return decoded
    }

    private func writeDiskCache(_ payload: ExploreFeedPayload) {
        let fm = FileManager()
        let dir = cacheFileURL.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        if let encoded = try? JSONEncoder().encode(payload) {
            try? encoded.write(to: cacheFileURL, options: .atomic)
        }
    }
}

private struct RemoteEditorialStoryRow: Decodable, Sendable {
    let id: String
    let kicker: String
    let title: String
    let subtitle: String
    let body_summary: String
    let featured_camera_id: String
    let season_tag: String
    let read_minutes: Int
    let accent_hex: String

    func toDomain() -> EditorialStory {
        EditorialStory(
            id: id,
            kicker: kicker,
            title: title,
            subtitle: subtitle,
            bodySummary: body_summary,
            featuredCameraID: featured_camera_id,
            seasonTag: season_tag,
            readMinutes: read_minutes,
            accentHex: accent_hex
        )
    }
}

private struct RemoteCuratedRecipeRow: Decodable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let season_tag: String
    let base_camera_id: String
    let exposure: Float
    let contrast: Float
    let saturation: Float
    let temperature: Float
    let tint: Float
    let fade: Float
    let grain: Float
    let bloom: Float
    let halation: Float
    let vignette: Float
    let sharpness: Float

    func toDomain() -> CuratedRecipeSpotlight {
        CuratedRecipeSpotlight(
            id: id,
            title: title,
            subtitle: subtitle,
            seasonTag: season_tag,
            recipe: CameraRecipe(
                name: title,
                baseCameraID: base_camera_id,
                exposure: exposure,
                contrast: contrast,
                saturation: saturation,
                temperature: temperature,
                tint: tint,
                fade: fade,
                grain: grain,
                bloom: bloom,
                halation: halation,
                vignette: vignette,
                sharpness: sharpness
            )
        )
    }
}

private struct RemoteCameraReleaseRow: Decodable, Sendable {
    let id: String
    let camera_id: String
    let title: String
    let subtitle: String
    let category: String
    let badge_label: String
    let release_notes: String

    func toDomain() -> CameraReleaseHighlight {
        CameraReleaseHighlight(
            id: id,
            cameraID: camera_id,
            title: title,
            subtitle: subtitle,
            category: CameraCategory(rawValue: category) ?? .film,
            badgeLabel: badge_label,
            releaseNotes: release_notes
        )
    }
}
