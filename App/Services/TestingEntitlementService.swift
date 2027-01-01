import Foundation
import GrainyCore
import GrainyMonetization
import GrainyStorage

/// Wraps the production RevenueCat entitlement service with a clean, toggleable
/// **Test Pro Mode** so all 21 cameras, 19 film stocks, 11 Fujifilm simulations,
/// unlimited recipes, Blind Rolls, and native 48MP exports can be tested directly on device
/// without requiring live StoreKit / RevenueCat credentials.
public actor TestingEntitlementService: EntitlementServicing {
    private let base: any EntitlementServicing
    private let isTestProEnabled: @Sendable () async -> Bool
    private let setTestProEnabled: @Sendable (Bool) async -> Void

    public init(
        base: any EntitlementServicing = RevenueCatEntitlementService(),
        settingsStore: AppSettingsStore
    ) {
        self.base = base
        self.isTestProEnabled = {
            await MainActor.run { settingsStore.settings.testProUnlocked }
        }
        self.setTestProEnabled = { enabled in
            await MainActor.run { settingsStore.settings.testProUnlocked = enabled }
        }
    }

    public nonisolated var isMonetizationConfigured: Bool {
        base.isMonetizationConfigured
    }

    public static var fullTestProState: SubscriptionState {
        SubscriptionState(
            plan: .annual,
            isProActive: true,
            unlockedPackIDs: [
                RevenueCatConfiguration.EntitlementID.packVintageCinema,
                RevenueCatConfiguration.EntitlementID.packExperimentalOptics,
                RevenueCatConfiguration.EntitlementID.packCCDArchive
            ],
            expirationDate: nil,
            lastSyncedAt: Date()
        )
    }

    public func currentState() async -> SubscriptionState {
        if await isTestProEnabled() {
            return Self.fullTestProState
        }
        return await base.currentState()
    }

    public func refreshEntitlements() async throws -> SubscriptionState {
        if await isTestProEnabled() {
            return Self.fullTestProState
        }
        return try await base.refreshEntitlements()
    }

    public func restorePurchases() async throws -> SubscriptionState {
        if await isTestProEnabled() {
            return Self.fullTestProState
        }
        if base.isMonetizationConfigured {
            return try await base.restorePurchases()
        }
        return await currentState()
    }

    public func fetchOfferings() async -> MonetizationOfferingsSnapshot {
        await base.fetchOfferings()
    }

    public func purchase(productID: String) async throws -> PurchaseOutcome {
        if base.isMonetizationConfigured {
            return try await base.purchase(productID: productID)
        }
        // Test Mode: unlock full Pro immediately so users can test every locked camera, film stock, and recipe.
        await setTestProEnabled(true)
        return .purchased(Self.fullTestProState)
    }

    public func syncAccountIdentity(userID: String?) async -> SubscriptionState {
        if await isTestProEnabled() {
            return Self.fullTestProState
        }
        return await base.syncAccountIdentity(userID: userID)
    }
}
