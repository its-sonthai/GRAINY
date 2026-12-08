import Foundation
import GrainyCore
import OSLog

/// Actor coordinating Sign in with Apple JWT exchange, automatic Supabase token refresh,
/// Keychain storage, account deletion, and last-write-wins custom recipe cloud sync.
public actor SupabaseAuthService: AuthServicing, CloudRecipeSyncing {
    private let config: SupabaseConfiguration?
    private let transport: any HTTPTransporting
    private let sessionStore: any SessionStoring
    private var cachedSession: SupabaseSession?

    public nonisolated let isBackendConfigured: Bool

    public init(
        configuration: SupabaseConfiguration? = SupabaseConfiguration.fromBundle(),
        transport: any HTTPTransporting = URLSessionHTTPTransport(),
        sessionStore: any SessionStoring = KeychainSessionStore()
    ) {
        self.config = configuration
        self.isBackendConfigured = (configuration != nil)
        self.transport = transport
        self.sessionStore = sessionStore
        self.cachedSession = sessionStore.loadSession()
    }

    // MARK: - AuthServicing

    public func currentAccount() async -> UserAccountSummary {
        guard let session = cachedSession ?? sessionStore.loadSession() else {
            return .guest
        }
        cachedSession = session
        return UserAccountSummary(
            userID: session.userID,
            displayName: session.displayName,
            email: session.email,
            isAnonymous: false
        )
    }

    public nonisolated func generateAppleSignInNonce() -> (rawNonce: String, sha256HashedNonce: String) {
        AppleSignInNonceGenerator.generate()
    }

    public func signInWithApple(_ credential: AppleSignInCredentialPayload) async throws -> UserAccountSummary {
        guard let config else {
            throw GrainyError.authenticationNotConfigured
        }

        let endpoint = config.projectURL
            .appendingPathComponent("auth/v1/token")
            .appending(queryItems: [URLQueryItem(name: "grant_type", value: "id_token")])

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body = AppleTokenExchangeBody(
            provider: "apple",
            id_token: credential.identityToken,
            nonce: credential.rawNonce
        )
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await transport.execute(request)
        guard (200...299).contains(response.statusCode) else {
            let serverMsg = String(data: data, encoding: .utf8) ?? "HTTP \(response.statusCode)"
            throw GrainyError.authenticationFailed(reason: serverMsg)
        }

        let decoded = try JSONDecoder().decode(SupabaseTokenResponse.self, from: data)
        let resolvedName = credential.fullName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let session = SupabaseSession(
            userID: decoded.user.id,
            email: decoded.user.email ?? credential.email,
            displayName: (resolvedName?.isEmpty == false) ? resolvedName : nil,
            accessToken: decoded.access_token,
            refreshToken: decoded.refresh_token,
            expiresAt: Date().addingTimeInterval(TimeInterval(decoded.expires_in))
        )

        try sessionStore.saveSession(session)
        cachedSession = session

        // Best-effort profile record upsert under user's own RLS policy
        try? await upsertProfileRecord(session: session, config: config)

        AppLogger.app.info("Signed in with Apple via Supabase for user \(session.userID, privacy: .private)")
        return UserAccountSummary(
            userID: session.userID,
            displayName: session.displayName,
            email: session.email,
            isAnonymous: false
        )
    }

    public func signOut() async throws {
        if let config, let session = cachedSession ?? sessionStore.loadSession() {
            let endpoint = config.projectURL.appendingPathComponent("auth/v1/logout")
            var request = URLRequest(url: endpoint)
            request.httpMethod = "POST"
            request.setValue(config.anonKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
            _ = try? await transport.execute(request)
        }
        sessionStore.clearSession()
        cachedSession = nil
    }

    public func deleteAccountData() async throws {
        guard let config else {
            sessionStore.clearSession()
            cachedSession = nil
            throw GrainyError.authenticationNotConfigured
        }
        let session = try await validSession(config: config)

        // Delete user-owned custom recipes and profile row under RLS
        let recipesURL = config.projectURL
            .appendingPathComponent("rest/v1/custom_recipes")
            .appending(queryItems: [URLQueryItem(name: "user_id", value: "eq.\(session.userID)")])
        var delRecipes = authorizedRequest(url: recipesURL, method: "DELETE", config: config, accessToken: session.accessToken)
        delRecipes.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        _ = try await transport.execute(delRecipes)

        let profileURL = config.projectURL
            .appendingPathComponent("rest/v1/profiles")
            .appending(queryItems: [URLQueryItem(name: "id", value: "eq.\(session.userID)")])
        var delProfile = authorizedRequest(url: profileURL, method: "DELETE", config: config, accessToken: session.accessToken)
        delProfile.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        _ = try await transport.execute(delProfile)

        try await signOut()
    }

    // MARK: - CloudRecipeSyncing (Last-Write-Wins Merge)

    public func syncRecipes(localRecipes: [CameraRecipe]) async throws -> (merged: [CameraRecipe], summary: RecipeSyncSummary) {
        guard let config else {
            throw GrainyError.authenticationNotConfigured
        }
        let session = try await validSession(config: config)

        let fetchURL = config.projectURL
            .appendingPathComponent("rest/v1/custom_recipes")
            .appending(queryItems: [
                URLQueryItem(name: "user_id", value: "eq.\(session.userID)"),
                URLQueryItem(name: "select", value: "*")
            ])
        let fetchReq = authorizedRequest(url: fetchURL, method: "GET", config: config, accessToken: session.accessToken)
        let (remoteData, fetchResp) = try await transport.execute(fetchReq)
        guard (200...299).contains(fetchResp.statusCode) else {
            throw GrainyError.cloudSyncFailed(reason: "Failed to fetch cloud recipes (HTTP \(fetchResp.statusCode)).")
        }

        let decoder = Self.iso8601Decoder()
        let remoteRows = try decoder.decode([RemoteRecipeRow].self, from: remoteData)
        let remoteMap = Dictionary(uniqueKeysWithValues: remoteRows.map { ($0.id, $0.toDomain()) })
        let localMap = Dictionary(uniqueKeysWithValues: localRecipes.map { ($0.id, $0) })

        let allIDs = Set(remoteMap.keys).union(localMap.keys)
        var merged: [CameraRecipe] = []
        var toUpload: [RemoteRecipeRow] = []
        var downloadedCount = 0

        for id in allIDs {
            switch (localMap[id], remoteMap[id]) {
            case (let local?, let remote?):
                if local.updatedAt > remote.updatedAt.addingTimeInterval(1) {
                    merged.append(local)
                    toUpload.append(RemoteRecipeRow(from: local, userID: session.userID))
                } else if remote.updatedAt > local.updatedAt.addingTimeInterval(1) {
                    merged.append(remote)
                    downloadedCount += 1
                } else {
                    merged.append(local)
                }
            case (let local?, nil):
                merged.append(local)
                toUpload.append(RemoteRecipeRow(from: local, userID: session.userID))
            case (nil, let remote?):
                merged.append(remote)
                downloadedCount += 1
            case (nil, nil):
                break
            }
        }

        if !toUpload.isEmpty {
            let upsertURL = config.projectURL.appendingPathComponent("rest/v1/custom_recipes")
            var upsertReq = authorizedRequest(url: upsertURL, method: "POST", config: config, accessToken: session.accessToken)
            upsertReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
            upsertReq.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
            upsertReq.httpBody = try Self.iso8601Encoder().encode(toUpload)

            let (_, upsertResp) = try await transport.execute(upsertReq)
            guard (200...299).contains(upsertResp.statusCode) else {
                throw GrainyError.cloudSyncFailed(reason: "Failed to upload recipes (HTTP \(upsertResp.statusCode)).")
            }
        }

        let sortedMerged = merged.sorted { $0.updatedAt > $1.updatedAt }
        let summary = RecipeSyncSummary(uploadedCount: toUpload.count, downloadedCount: downloadedCount)
        return (sortedMerged, summary)
    }

    public func deleteRemoteRecipe(id: UUID) async throws {
        guard let config else { return }
        guard let session = try? await validSession(config: config) else { return }

        let url = config.projectURL
            .appendingPathComponent("rest/v1/custom_recipes")
            .appending(queryItems: [
                URLQueryItem(name: "id", value: "eq.\(id.uuidString.lowercased())"),
                URLQueryItem(name: "user_id", value: "eq.\(session.userID)")
            ])
        var req = authorizedRequest(url: url, method: "DELETE", config: config, accessToken: session.accessToken)
        req.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        _ = try await transport.execute(req)
    }

    // MARK: - Private Session Refresh & Helpers

    private func validSession(config: SupabaseConfiguration) async throws -> SupabaseSession {
        guard let session = cachedSession ?? sessionStore.loadSession() else {
            throw GrainyError.authenticationFailed(reason: "Please sign in with Apple to sync your account.")
        }
        if !session.isExpiringSoon {
            cachedSession = session
            return session
        }

        let refreshURL = config.projectURL
            .appendingPathComponent("auth/v1/token")
            .appending(queryItems: [URLQueryItem(name: "grant_type", value: "refresh_token")])
        var request = URLRequest(url: refreshURL)
        request.httpMethod = "POST"
        request.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["refresh_token": session.refreshToken])

        let (data, response) = try await transport.execute(request)
        guard (200...299).contains(response.statusCode) else {
            sessionStore.clearSession()
            cachedSession = nil
            throw GrainyError.authenticationFailed(reason: "Session expired. Please sign in with Apple again.")
        }

        let decoded = try JSONDecoder().decode(SupabaseTokenResponse.self, from: data)
        let refreshed = SupabaseSession(
            userID: decoded.user.id,
            email: decoded.user.email ?? session.email,
            displayName: session.displayName,
            accessToken: decoded.access_token,
            refreshToken: decoded.refresh_token,
            expiresAt: Date().addingTimeInterval(TimeInterval(decoded.expires_in))
        )
        try sessionStore.saveSession(refreshed)
        cachedSession = refreshed
        return refreshed
    }

    private func upsertProfileRecord(session: SupabaseSession, config: SupabaseConfiguration) async throws {
        let url = config.projectURL.appendingPathComponent("rest/v1/profiles")
        var req = authorizedRequest(url: url, method: "POST", config: config, accessToken: session.accessToken)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        let row = ProfileUpsertRow(
            id: session.userID,
            display_name: session.displayName,
            email: session.email
        )
        req.httpBody = try JSONEncoder().encode(row)
        _ = try await transport.execute(req)
    }

    private func authorizedRequest(
        url: URL,
        method: String,
        config: SupabaseConfiguration,
        accessToken: String
    ) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        return req
    }

    private static func iso8601Encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static func iso8601Decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

// MARK: - Private Wire DTOs

private struct AppleTokenExchangeBody: Encodable {
    let provider: String
    let id_token: String
    let nonce: String
}

private struct SupabaseTokenResponse: Decodable {
    struct UserDTO: Decodable {
        let id: String
        let email: String?
    }
    let access_token: String
    let refresh_token: String
    let expires_in: Int
    let user: UserDTO
}

private struct ProfileUpsertRow: Encodable {
    let id: String
    let display_name: String?
    let email: String?
}

private struct RemoteRecipeRow: Codable {
    let id: UUID
    let user_id: String
    let name: String
    let base_camera_id: String
    let is_favorite: Bool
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
    let created_at: Date
    let updated_at: Date

    init(from recipe: CameraRecipe, userID: String) {
        self.id = recipe.id
        self.user_id = userID
        self.name = recipe.name
        self.base_camera_id = recipe.baseCameraID
        self.is_favorite = recipe.isFavorite
        self.exposure = recipe.exposure
        self.contrast = recipe.contrast
        self.saturation = recipe.saturation
        self.temperature = recipe.temperature
        self.tint = recipe.tint
        self.fade = recipe.fade
        self.grain = recipe.grain
        self.bloom = recipe.bloom
        self.halation = recipe.halation
        self.vignette = recipe.vignette
        self.sharpness = recipe.sharpness
        self.created_at = recipe.createdAt
        self.updated_at = recipe.updatedAt
    }

    func toDomain() -> CameraRecipe {
        CameraRecipe(
            id: id,
            name: name,
            baseCameraID: base_camera_id,
            createdAt: created_at,
            updatedAt: updated_at,
            isFavorite: is_favorite,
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
    }
}
