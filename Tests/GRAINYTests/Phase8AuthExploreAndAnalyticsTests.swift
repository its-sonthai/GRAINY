import Foundation
@testable import GRAINY
import GrainyAnalytics
import GrainyAuth
import GrainyCameraCatalog
import GrainyCore
import GrainyStorage
import os
import XCTest

private final class InMemorySessionStore: SessionStoring {
    private let lock = OSAllocatedUnfairLock<SupabaseSession?>(initialState: nil)

    func loadSession() -> SupabaseSession? {
        lock.withLock { $0 }
    }

    func saveSession(_ session: SupabaseSession) throws {
        lock.withLock { $0 = session }
    }

    func clearSession() {
        lock.withLock { $0 = nil }
    }
}

private actor StubHTTPTransport: HTTPTransporting {
    typealias Handler = @Sendable (URLRequest) throws -> (Data, Int)
    private let handler: Handler
    private(set) var recordedRequests: [URLRequest] = []

    init(handler: @escaping Handler) {
        self.handler = handler
    }

    func execute(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        recordedRequests.append(request)
        let (data, status) = try handler(request)
        let url = request.url ?? URL(string: "https://example.supabase.co")!
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (data, response)
    }
}

final class Phase8AuthExploreAndAnalyticsTests: XCTestCase {

    private let testConfig = SupabaseConfiguration(
        projectURL: URL(string: "https://test-project.supabase.co")!,
        anonKey: "test-anon-key-123"
    )

    func testAppleSignInNonceProducesUniqueValuesAnd64CharSHA256Hash() {
        let a = AppleSignInNonceGenerator.generate()
        let b = AppleSignInNonceGenerator.generate()

        XCTAssertEqual(a.rawNonce.count, 32)
        XCTAssertEqual(a.sha256HashedNonce.count, 64)
        XCTAssertNotEqual(a.rawNonce, b.rawNonce)
        XCTAssertNotEqual(a.sha256HashedNonce, b.sha256HashedNonce)
    }

    func testSupabaseSignInWithAppleExchangesTokenPersistsSessionAndSignsOut() async throws {
        let sessionStore = InMemorySessionStore()
        let transport = StubHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path.contains("/auth/v1/token") {
                let json = """
                {
                  "access_token": "jwt-access-1",
                  "refresh_token": "jwt-refresh-1",
                  "expires_in": 3600,
                  "user": { "id": "user-uuid-123", "email": "film@grainy.app" }
                }
                """
                return (Data(json.utf8), 200)
            }
            return (Data(), 204)
        }

        let service = SupabaseAuthService(
            configuration: testConfig,
            transport: transport,
            sessionStore: sessionStore
        )
        XCTAssertTrue(service.isBackendConfigured)

        let nonce = service.generateAppleSignInNonce()
        let account = try await service.signInWithApple(
            AppleSignInCredentialPayload(
                identityToken: "apple-id-jwt",
                rawNonce: nonce.rawNonce,
                fullName: "Minh Tran",
                email: "film@grainy.app"
            )
        )

        XCTAssertFalse(account.isAnonymous)
        XCTAssertEqual(account.userID, "user-uuid-123")
        XCTAssertEqual(account.displayName, "Minh Tran")
        XCTAssertEqual(sessionStore.loadSession()?.accessToken, "jwt-access-1")

        try await service.signOut()
        XCTAssertNil(sessionStore.loadSession())
        let afterSignOut = await service.currentAccount()
        XCTAssertTrue(afterSignOut.isAnonymous)
    }

    func testSupabaseRecipeSyncMergesLocalAndRemoteUsingLastWriteWins() async throws {
        let sessionStore = InMemorySessionStore()
        try sessionStore.saveSession(
            SupabaseSession(
                userID: "user-uuid-123",
                email: "film@grainy.app",
                displayName: "Minh",
                accessToken: "valid-jwt",
                refreshToken: "refresh-jwt",
                expiresAt: Date().addingTimeInterval(3600)
            )
        )

        let remoteOnlyID = UUID()
        let localOnlyRecipe = CameraRecipe.baseline(from: BuiltInCameraProfiles.goldenSummer, name: "Local Sunset")
        let remoteJSON = """
        [
          {
            "id": "\(remoteOnlyID.uuidString)",
            "user_id": "user-uuid-123",
            "name": "Cloud Portra",
            "base_camera_id": "\(LaunchCameraID.milkAndCream)",
            "is_favorite": true,
            "exposure": 0.2,
            "contrast": 0.95,
            "saturation": 0.9,
            "temperature": 5900,
            "tint": 2,
            "fade": 0.06,
            "grain": 0.25,
            "bloom": 0.3,
            "halation": 0.1,
            "vignette": 0.15,
            "sharpness": -0.05,
            "created_at": "2026-12-01T10:00:00Z",
            "updated_at": "2026-12-05T10:00:00Z"
          }
        ]
        """

        let transport = StubHTTPTransport { request in
            if request.httpMethod == "GET" {
                return (Data(remoteJSON.utf8), 200)
            }
            return (Data(), 201)
        }

        let service = SupabaseAuthService(
            configuration: testConfig,
            transport: transport,
            sessionStore: sessionStore
        )

        let (merged, summary) = try await service.syncRecipes(localRecipes: [localOnlyRecipe])
        XCTAssertEqual(merged.count, 2)
        XCTAssertEqual(summary.uploadedCount, 1)
        XCTAssertEqual(summary.downloadedCount, 1)
        XCTAssertTrue(merged.contains { $0.id == remoteOnlyID && $0.name == "Cloud Portra" })
        XCTAssertTrue(merged.contains { $0.id == localOnlyRecipe.id && $0.name == "Local Sunset" })
    }

    func testExploreFeedServiceDecodesRemoteCachesOfflineAndFallsBackGracefully() async throws {
        let cacheURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("GrainyExploreCache-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: cacheURL) }

        let storyJSON = """
        [
          {
            "id": "remote.story.winter",
            "kicker": "ISSUE 02 · REMOTE",
            "title": "Winter Tungsten & Rain",
            "subtitle": "Shooting 800 ISO under wet neon.",
            "body_summary": "A remote editorial story served directly from Supabase.",
            "featured_camera_id": "\(LaunchCameraID.nightSnapshot)",
            "season_tag": "Night Flash",
            "read_minutes": 4,
            "accent_hex": "#A63A2E"
          }
        ]
        """

        let onlineTransport = StubHTTPTransport { request in
            let path = request.url?.path ?? ""
            if path.contains("editorial_stories") {
                return (Data(storyJSON.utf8), 200)
            }
            return (Data("[]".utf8), 200)
        }

        let onlineService = SupabaseExploreFeedService(
            configuration: testConfig,
            transport: onlineTransport,
            cacheFileURL: cacheURL
        )

        let refreshed = await onlineService.refreshRemoteFeed()
        XCTAssertTrue(refreshed.isFromRemote)
        XCTAssertEqual(refreshed.stories.first?.id, "remote.story.winter")

        // Offline service reading same disk cache recovers cached remote edition cleanly
        let offlineTransport = StubHTTPTransport { _ in
            throw URLError(.notConnectedToInternet)
        }
        let offlineService = SupabaseExploreFeedService(
            configuration: testConfig,
            transport: offlineTransport,
            cacheFileURL: cacheURL
        )
        let cached = await offlineService.loadCachedOrBuiltInFeed()
        XCTAssertEqual(cached.stories.first?.id, "remote.story.winter")
    }

    func testGrainyAnalyticsRespectsPrivacyOptOutStrictly() async {
        let analytics = GrainyAnalyticsService(isEnabled: true)
        await analytics.track(event: "Photo Captured!", parameters: ["Camera ID": LaunchCameraID.milkAndCream])

        var events = await analytics.recentEvents()
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.name, "photo_captured")
        XCTAssertEqual(events.first?.parameters["camera_id"], LaunchCameraID.milkAndCream)

        // Opting out immediately clears buffer and blocks all future events
        await analytics.setCollectionEnabled(false)
        await analytics.track(event: "camera_selected", parameters: ["camera_id": LaunchCameraID.ccdFlash])

        events = await analytics.recentEvents()
        XCTAssertTrue(events.isEmpty)
        let enabled = await analytics.isCollectionEnabled()
        XCTAssertFalse(enabled)
    }
}
