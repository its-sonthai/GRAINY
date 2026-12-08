import Foundation
import Security

/// Authenticated Supabase JWT session stored strictly in iOS Keychain (never UserDefaults).
public struct SupabaseSession: Codable, Equatable, Sendable {
    public let userID: String
    public let email: String?
    public let displayName: String?
    public let accessToken: String
    public let refreshToken: String
    public let expiresAt: Date

    public init(
        userID: String,
        email: String?,
        displayName: String?,
        accessToken: String,
        refreshToken: String,
        expiresAt: Date
    ) {
        self.userID = userID
        self.email = email
        self.displayName = displayName
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
    }

    public var isExpiringSoon: Bool {
        Date().addingTimeInterval(60) >= expiresAt
    }
}

public protocol SessionStoring: Sendable {
    func loadSession() -> SupabaseSession?
    func saveSession(_ session: SupabaseSession) throws
    func clearSession()
}

/// Production iOS Keychain persistence storing JWT refresh and access tokens securely on-device.
public final class KeychainSessionStore: SessionStoring {
    private let service: String
    private let account: String

    public init(
        service: String = "com.grainycamera.auth",
        account: String = "supabase.session.v1"
    ) {
        self.service = service
        self.account = account
    }

    public func loadSession() -> SupabaseSession? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return try? JSONDecoder().decode(SupabaseSession.self, from: data)
    }

    public func saveSession(_ session: SupabaseSession) throws {
        let encoded = try JSONEncoder().encode(session)
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]
        let attributes: [CFString: Any] = [
            kSecValueData: encoded,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecItemNotFound {
            var addQuery = query
            addQuery[kSecValueData] = encoded
            addQuery[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw NSError(domain: NSOSStatusErrorDomain, code: Int(addStatus))
            }
        } else if updateStatus != errSecSuccess {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(updateStatus))
        }
    }

    public func clearSession() {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
