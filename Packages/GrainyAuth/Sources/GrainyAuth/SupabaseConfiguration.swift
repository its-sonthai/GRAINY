import CryptoKit
import Foundation
import Security

/// Runtime Supabase connection details loaded from Info.plist / Secrets.xcconfig (never hardcoded in source).
public struct SupabaseConfiguration: Equatable, Sendable {
    public let projectURL: URL
    public let anonKey: String

    public init(projectURL: URL, anonKey: String) {
        self.projectURL = projectURL
        self.anonKey = anonKey
    }

    public static func fromBundle(_ bundle: Bundle = .main) -> SupabaseConfiguration? {
        guard let rawURL = bundle.object(forInfoDictionaryKey: "GRAINY_SUPABASE_URL") as? String,
              let rawKey = bundle.object(forInfoDictionaryKey: "GRAINY_SUPABASE_ANON_KEY") as? String else {
            return nil
        }
        let urlTrimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyTrimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !urlTrimmed.isEmpty,
              !keyTrimmed.isEmpty,
              !urlTrimmed.contains("your-project.supabase.co"),
              !keyTrimmed.contains("YOUR_SUPABASE_ANON_KEY"),
              let url = URL(string: urlTrimmed),
              url.scheme == "https" else {
            return nil
        }
        return SupabaseConfiguration(projectURL: url, anonKey: keyTrimmed)
    }
}

/// Injectable HTTP transport boundary enabling 100% deterministic offline unit tests.
public protocol HTTPTransporting: Sendable {
    func execute(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public final class URLSessionHTTPTransport: HTTPTransporting {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func execute(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        return (data, http)
    }
}

/// Cryptographically secure nonce generator & SHA256 hasher for Sign in with Apple OIDC exchange.
public enum AppleSignInNonceGenerator {
    private static let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")

    public static func generate(length: Int = 32) -> (rawNonce: String, sha256HashedNonce: String) {
        var bytes = [UInt8](repeating: 0, count: max(16, length))
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status != errSecSuccess {
            for i in bytes.indices {
                bytes[i] = UInt8.random(in: 0...255)
            }
        }
        let raw = String(bytes.map { charset[Int($0) % charset.count] })
        let digest = SHA256.hash(data: Data(raw.utf8))
        let hexHash = digest.map { String(format: "%02x", $0) }.joined()
        return (raw, hexHash)
    }
}
