import Foundation
import GrainyCore
import Observation

/// Local persistence store for user-facing application and privacy settings.
@Observable
@MainActor
public final class AppSettingsStore {
    private static let storageKey = "com.grainycamera.settings.v1"

    private let userDefaults: UserDefaults

    public var settings: AppSettings {
        didSet {
            persist()
        }
    }

    public init(userDefaults: UserDefaults? = nil) {
        let resolvedDefaults = userDefaults ?? .standard
        self.userDefaults = resolvedDefaults
        if let data = resolvedDefaults.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            self.settings = decoded
        } else {
            self.settings = AppSettings()
        }
    }

    public func resetToDefaults() {
        settings = AppSettings()
    }

    private func persist() {
        guard let encoded = try? JSONEncoder().encode(settings) else { return }
        userDefaults.set(encoded, forKey: Self.storageKey)
    }
}
