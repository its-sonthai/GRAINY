import Foundation
import GrainyCore
import OSLog

/// Phase 2 pass-through simulation hook preserving full-resolution sensor output untouched
/// until Phase 3 installs the Core Image + Metal CameraSimulationEngine.
public final class PassThroughSimulationService: ImageSimulationServicing {
    public let isEngineReady: Bool = false

    public init() {}

    public func renderFinalPhoto(
        from original: CapturedPhotoPayload,
        profile: CameraProfile,
        recipe: CameraRecipe?,
        aspectRatio: AspectRatioPreset,
        dateStampOverride: DateStampStyle?
    ) async throws -> CapturedPhotoPayload {
        original
    }
}

/// Entitlement boundary: never hardcodes Pro access.
/// Replaced with RevenueCat Purchases SDK in Phase 9.
public final class Phase1EntitlementService: EntitlementServicing {
    public init() {}

    public func currentState() async -> SubscriptionState {
        .free
    }

    public func refreshEntitlements() async throws -> SubscriptionState {
        throw GrainyError.entitlementVerificationUnavailable
    }

    public func restorePurchases() async throws -> SubscriptionState {
        throw GrainyError.entitlementVerificationUnavailable
    }
}

/// Guest-only auth fallback used in isolated unit tests without network configuration.
public final class Phase1AuthService: AuthServicing {
    public let isBackendConfigured: Bool = false

    public init() {}

    public func currentAccount() async -> UserAccountSummary {
        .guest
    }

    public func generateAppleSignInNonce() -> (rawNonce: String, sha256HashedNonce: String) {
        ("test-nonce", "test-hash")
    }

    public func signInWithApple(_ credential: AppleSignInCredentialPayload) async throws -> UserAccountSummary {
        throw GrainyError.authenticationNotConfigured
    }

    public func signOut() async throws {
        throw GrainyError.authenticationNotConfigured
    }

    public func deleteAccountData() async throws {
        throw GrainyError.authenticationNotConfigured
    }
}

/// Privacy-respecting local analytics actor replaced by Firebase Analytics adapter in Phase 8.
public actor LocalAnalyticsService: AnalyticsServicing {
    private var isEnabled: Bool

    public init(isEnabled: Bool = true) {
        self.isEnabled = isEnabled
    }

    public func track(event: String, parameters: [String: String]) async {
        guard isEnabled else { return }
        AppLogger.app.debug("Analytics event=\(event, privacy: .public) params=\(parameters.description, privacy: .public)")
    }

    public func setCollectionEnabled(_ enabled: Bool) async {
        self.isEnabled = enabled
        AppLogger.app.info("Analytics collection set to \(enabled)")
    }
}
