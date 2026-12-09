import Foundation
import GrainyCore
import OSLog

/// Authoritative entitlement & subscription coordinator backed by RevenueCat.
/// Strictly derives `SubscriptionState` from verified, non-expired backend entitlements —
/// never hardcoding Pro access.
public actor RevenueCatEntitlementService: EntitlementServicing {
    private let backend: any MonetizationBackend
    private let clock: @Sendable () -> Date
    private var cachedState: SubscriptionState = .free

    public init(
        backend: any MonetizationBackend = RevenueCatSDKBackend(),
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.backend = backend
        self.clock = clock
    }

    public nonisolated var isMonetizationConfigured: Bool {
        backend.isConfigured
    }

    public func currentState() async -> SubscriptionState {
        // Re-validate cached expiration against current clock so expired subscriptions revoke immediately.
        if cachedState.isProActive,
           let expiration = cachedState.expirationDate,
           expiration <= clock() {
            cachedState = SubscriptionState(
                plan: .free,
                isProActive: false,
                unlockedPackIDs: cachedState.unlockedPackIDs,
                expirationDate: nil,
                lastSyncedAt: clock()
            )
        }
        return cachedState
    }

    public func refreshEntitlements() async throws -> SubscriptionState {
        guard backend.isConfigured else {
            cachedState = .free
            throw GrainyError.entitlementVerificationUnavailable
        }
        await backend.configureIfNeeded()
        let payload = try await backend.fetchCustomerInfo()
        let derived = Self.deriveState(from: payload, now: clock())
        cachedState = derived
        AppLogger.monetization.info("Refreshed entitlements: pro=\(derived.isProActive), packs=\(derived.unlockedPackIDs.count)")
        return derived
    }

    public func restorePurchases() async throws -> SubscriptionState {
        guard backend.isConfigured else {
            throw GrainyError.entitlementVerificationUnavailable
        }
        await backend.configureIfNeeded()
        let payload = try await backend.restorePurchases()
        let derived = Self.deriveState(from: payload, now: clock())
        cachedState = derived
        AppLogger.monetization.info("Restored purchases: pro=\(derived.isProActive), packs=\(derived.unlockedPackIDs.count)")
        return derived
    }

    public func fetchOfferings() async -> MonetizationOfferingsSnapshot {
        guard backend.isConfigured else {
            return RevenueCatConfiguration.editorialCatalogOfferings
        }
        await backend.configureIfNeeded()
        do {
            return try await backend.fetchOfferings()
        } catch {
            AppLogger.monetization.error("Offerings fetch failed, falling back to editorial preview catalog: \(error.localizedDescription)")
            return MonetizationOfferingsSnapshot(
                subscriptions: RevenueCatConfiguration.editorialCatalogOfferings.subscriptions,
                cameraPacks: RevenueCatConfiguration.editorialCatalogOfferings.cameraPacks,
                isStoreConfigured: true,
                isLiveStorePricing: false
            )
        }
    }

    public func purchase(productID: String) async throws -> PurchaseOutcome {
        guard backend.isConfigured else {
            throw GrainyError.entitlementVerificationUnavailable
        }
        await backend.configureIfNeeded()
        let result = try await backend.purchase(productID: productID)
        switch result {
        case .purchased(let payload):
            let derived = Self.deriveState(from: payload, now: clock())
            cachedState = derived
            AppLogger.monetization.info("Purchase verified for \(productID, privacy: .public): pro=\(derived.isProActive), packs=\(derived.unlockedPackIDs.count)")
            return .purchased(derived)
        case .cancelled:
            return .cancelled
        case .pendingApproval:
            return .pendingApproval
        }
    }

    public func syncAccountIdentity(userID: String?) async -> SubscriptionState {
        guard backend.isConfigured else {
            return await currentState()
        }
        await backend.configureIfNeeded()
        do {
            let payload: VerifiedCustomerPayload
            if let userID, !userID.isEmpty, userID != UserAccountSummary.guest.userID {
                payload = try await backend.logIn(appUserID: userID)
            } else {
                payload = try await backend.logOut()
            }
            let derived = Self.deriveState(from: payload, now: clock())
            cachedState = derived
            return derived
        } catch {
            AppLogger.monetization.error("Monetization identity sync failed: \(error.localizedDescription)")
            return await currentState()
        }
    }

    // MARK: - Pure Entitlement State Derivation (Testable & Deterministic)

    public static func deriveState(from payload: VerifiedCustomerPayload, now: Date) -> SubscriptionState {
        var isPro = false
        var activePlan: SubscriptionPlan = .free
        var proExpiration: Date? = nil
        var unlockedPacks: Set<String> = []

        for record in payload.entitlements {
            guard record.isActive else { continue }
            if let expiry = record.expirationDate, expiry <= now {
                continue
            }

            if record.entitlementID == RevenueCatConfiguration.EntitlementID.pro {
                isPro = true
                if record.productID == RevenueCatConfiguration.ProductID.proAnnual || record.productID.contains("annual") {
                    activePlan = .annual
                } else {
                    activePlan = .monthly
                }
                proExpiration = record.expirationDate
            } else if record.entitlementID.hasPrefix("pack.") {
                unlockedPacks.insert(record.entitlementID)
            }
        }

        return SubscriptionState(
            plan: isPro ? activePlan : .free,
            isProActive: isPro,
            unlockedPackIDs: unlockedPacks,
            expirationDate: isPro ? proExpiration : nil,
            lastSyncedAt: payload.syncedAt
        )
    }
}
