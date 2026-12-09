import Foundation
import GrainyCore
import Observation

/// Manages the editorial GRAINY Pro & Camera Pack paywall state, RevenueCat offering selection,
/// purchase execution, and purchase restoration without exposing store SDK types to SwiftUI views.
@Observable
@MainActor
public final class PaywallViewModel {
    private let entitlementService: any EntitlementServicing
    private let analyticsService: any AnalyticsServicing
    private let onEntitlementsUpdated: @MainActor () async -> Void

    public let context: PaywallContext
    public private(set) var offerings: MonetizationOfferingsSnapshot? = nil
    public private(set) var subscriptionState: SubscriptionState = .free
    public var selectedProductID: String = ""

    public private(set) var isLoadingOfferings: Bool = false
    public private(set) var isPurchasing: Bool = false
    public private(set) var isRestoring: Bool = false
    public var statusMessage: String? = nil
    public private(set) var didCompletePurchase: Bool = false

    public init(
        context: PaywallContext = .generalMembership,
        entitlementService: any EntitlementServicing,
        analyticsService: any AnalyticsServicing,
        onEntitlementsUpdated: @escaping @MainActor () async -> Void = {}
    ) {
        self.context = context
        self.entitlementService = entitlementService
        self.analyticsService = analyticsService
        self.onEntitlementsUpdated = onEntitlementsUpdated
    }

    public var isStoreConfigured: Bool {
        offerings?.isStoreConfigured ?? entitlementService.isMonetizationConfigured
    }

    public var selectedOffering: MonetizationOfferingItem? {
        guard let offerings else { return nil }
        return (offerings.subscriptions + offerings.cameraPacks).first { $0.id == selectedProductID }
    }

    public func isPackOwned(_ packID: String) -> Bool {
        subscriptionState.isProActive || subscriptionState.unlockedPackIDs.contains(packID)
    }

    public func onAppear() async {
        isLoadingOfferings = true
        defer { isLoadingOfferings = false }

        subscriptionState = await entitlementService.currentState()
        let loaded = await entitlementService.fetchOfferings()
        offerings = loaded

        if selectedProductID.isEmpty {
            if case .lockedCamera(_, let packID) = context,
               let packID,
               let matchingPack = loaded.cameraPacks.first(where: {
                   if case .cameraPack(let id) = $0.kind { return id == packID }
                   return false
               }) {
                selectedProductID = matchingPack.id
            } else if let annual = loaded.subscriptions.first(where: { $0.kind == .annualSubscription }) {
                selectedProductID = annual.id
            } else if let first = loaded.subscriptions.first ?? loaded.cameraPacks.first {
                selectedProductID = first.id
            }
        }

        let analytics = analyticsService
        let contextID = context.id
        Task {
            await analytics.track(
                event: "paywall_viewed",
                parameters: ["context": contextID]
            )
        }
    }

    public func selectProduct(_ productID: String) {
        selectedProductID = productID
        statusMessage = nil
    }

    public func purchaseSelected() async {
        guard !selectedProductID.isEmpty else { return }
        await purchase(productID: selectedProductID)
    }

    public func purchase(productID: String) async {
        guard !isPurchasing else { return }
        isPurchasing = true
        statusMessage = nil
        defer { isPurchasing = false }

        let analytics = analyticsService
        Task {
            await analytics.track(
                event: "purchase_started",
                parameters: ["product_id": productID]
            )
        }

        do {
            let outcome = try await entitlementService.purchase(productID: productID)
            switch outcome {
            case .purchased(let updatedState):
                subscriptionState = updatedState
                didCompletePurchase = true
                statusMessage = updatedState.isProActive
                    ? "Welcome to GRAINY Pro. Your full camera collection and darkroom tools are now active."
                    : "Camera Pack unlocked and added to your bag."
                await onEntitlementsUpdated()

                Task {
                    await analytics.track(
                        event: "purchase_completed",
                        parameters: ["product_id": productID, "plan": updatedState.plan.rawValue]
                    )
                }
            case .cancelled:
                statusMessage = nil
                Task {
                    await analytics.track(
                        event: "purchase_cancelled",
                        parameters: ["product_id": productID]
                    )
                }
            case .pendingApproval:
                statusMessage = "Purchase is pending approval (Ask to Buy). Entitlements unlock automatically once approved."
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func restorePurchases() async {
        guard !isRestoring else { return }
        isRestoring = true
        statusMessage = nil
        defer { isRestoring = false }

        do {
            let restored = try await entitlementService.restorePurchases()
            subscriptionState = restored
            await onEntitlementsUpdated()

            if restored.isProActive || !restored.unlockedPackIDs.isEmpty {
                didCompletePurchase = true
                statusMessage = restored.isProActive
                    ? "Restored \(restored.plan.displayName) successfully."
                    : "Restored \(restored.unlockedPackIDs.count) camera pack(s)."
            } else {
                statusMessage = "No active GRAINY Pro subscription or camera packs were found for this Apple ID."
            }

            let analytics = analyticsService
            Task {
                await analytics.track(
                    event: "purchases_restored",
                    parameters: ["pro_active": restored.isProActive ? "true" : "false"]
                )
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}
