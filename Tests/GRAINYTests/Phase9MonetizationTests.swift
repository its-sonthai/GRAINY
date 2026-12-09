import Foundation
@testable import GRAINY
import GrainyAnalytics
import GrainyCore
import GrainyMonetization
import XCTest

private actor MockMonetizationBackend: MonetizationBackend {
    nonisolated let isConfigured: Bool
    var customerPayload: VerifiedCustomerPayload
    var nextPurchaseOutcome: BackendPurchaseResult?
    var offeringsSnapshot: MonetizationOfferingsSnapshot
    var loggedInUserIDs: [String] = []
    var logOutCallCount: Int = 0
    var restoreCallCount: Int = 0

    init(
        isConfigured: Bool = true,
        customerPayload: VerifiedCustomerPayload = .empty,
        offeringsSnapshot: MonetizationOfferingsSnapshot = MonetizationOfferingsSnapshot(
            subscriptions: RevenueCatConfiguration.editorialCatalogOfferings.subscriptions,
            cameraPacks: RevenueCatConfiguration.editorialCatalogOfferings.cameraPacks,
            isStoreConfigured: true,
            isLiveStorePricing: true
        )
    ) {
        self.isConfigured = isConfigured
        self.customerPayload = customerPayload
        self.offeringsSnapshot = offeringsSnapshot
    }

    func setNextPurchaseOutcome(_ outcome: BackendPurchaseResult) {
        nextPurchaseOutcome = outcome
    }

    func setCustomerPayload(_ payload: VerifiedCustomerPayload) {
        customerPayload = payload
    }

    func configureIfNeeded() async {}

    func fetchCustomerInfo() async throws -> VerifiedCustomerPayload {
        customerPayload
    }

    func fetchOfferings() async throws -> MonetizationOfferingsSnapshot {
        offeringsSnapshot
    }

    func purchase(productID: String) async throws -> BackendPurchaseResult {
        if let preset = nextPurchaseOutcome {
            nextPurchaseOutcome = nil
            if case .purchased(let payload) = preset {
                customerPayload = payload
            }
            return preset
        }

        let newRecord: VerifiedEntitlementRecord
        if productID == RevenueCatConfiguration.ProductID.packVintageCinema {
            newRecord = VerifiedEntitlementRecord(
                entitlementID: RevenueCatConfiguration.EntitlementID.packVintageCinema,
                productID: productID,
                isActive: true,
                expirationDate: nil
            )
        } else {
            newRecord = VerifiedEntitlementRecord(
                entitlementID: RevenueCatConfiguration.EntitlementID.pro,
                productID: productID,
                isActive: true,
                expirationDate: Date().addingTimeInterval(365 * 24 * 3600)
            )
        }

        let updated = VerifiedCustomerPayload(
            appUserID: customerPayload.appUserID,
            entitlements: customerPayload.entitlements + [newRecord]
        )
        customerPayload = updated
        return .purchased(updated)
    }

    func restorePurchases() async throws -> VerifiedCustomerPayload {
        restoreCallCount += 1
        return customerPayload
    }

    func logIn(appUserID: String) async throws -> VerifiedCustomerPayload {
        loggedInUserIDs.append(appUserID)
        customerPayload = VerifiedCustomerPayload(
            appUserID: appUserID,
            entitlements: customerPayload.entitlements
        )
        return customerPayload
    }

    func logOut() async throws -> VerifiedCustomerPayload {
        logOutCallCount += 1
        customerPayload = .empty
        return customerPayload
    }
}

final class Phase9MonetizationTests: XCTestCase {

    func testUnconfiguredRevenueCatNeverHardcodesProAndReturnsEditorialCatalog() async {
        let backend = RevenueCatSDKBackend(configuration: nil)
        let service = RevenueCatEntitlementService(backend: backend)

        XCTAssertFalse(service.isMonetizationConfigured)
        let state = await service.currentState()
        XCTAssertEqual(state, .free)
        XCTAssertFalse(state.isProActive)
        XCTAssertTrue(state.unlockedPackIDs.isEmpty)

        let offerings = await service.fetchOfferings()
        XCTAssertFalse(offerings.isStoreConfigured)
        XCTAssertEqual(offerings.subscriptions.count, 2)
        XCTAssertEqual(offerings.cameraPacks.count, 3)

        do {
            _ = try await service.purchase(productID: RevenueCatConfiguration.ProductID.proAnnual)
            XCTFail("Expected purchase to throw entitlementVerificationUnavailable when unconfigured.")
        } catch let error as GrainyError {
            if case .entitlementVerificationUnavailable = error {
                // Expected
            } else {
                XCTFail("Unexpected GrainyError: \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }

        do {
            _ = try await service.restorePurchases()
            XCTFail("Expected restorePurchases to throw entitlementVerificationUnavailable when unconfigured.")
        } catch is GrainyError {
            // Expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testVerifiedAnnualMonthlyAndIndividualCameraPackEntitlementDerivation() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let future = now.addingTimeInterval(86_400 * 30)
        let past = now.addingTimeInterval(-3600)

        // 1. Annual active subscription
        let annualPayload = VerifiedCustomerPayload(
            appUserID: "user-1",
            entitlements: [
                VerifiedEntitlementRecord(
                    entitlementID: RevenueCatConfiguration.EntitlementID.pro,
                    productID: RevenueCatConfiguration.ProductID.proAnnual,
                    isActive: true,
                    expirationDate: future
                )
            ]
        )
        let annualState = RevenueCatEntitlementService.deriveState(from: annualPayload, now: now)
        XCTAssertTrue(annualState.isProActive)
        XCTAssertEqual(annualState.plan, .annual)
        XCTAssertTrue(annualState.canExportFullResolution)
        XCTAssertTrue(annualState.canUseBlindFilmRoll)
        XCTAssertTrue(annualState.canAccess(.subscriptionOnly))
        XCTAssertTrue(annualState.canAccess(.cameraPack(packID: RevenueCatConfiguration.EntitlementID.packCCDArchive)))

        // 2. Expired Pro subscription revokes Pro immediately while keeping lifetime Camera Pack unlock
        let expiredProWithPack = VerifiedCustomerPayload(
            appUserID: "user-2",
            entitlements: [
                VerifiedEntitlementRecord(
                    entitlementID: RevenueCatConfiguration.EntitlementID.pro,
                    productID: RevenueCatConfiguration.ProductID.proMonthly,
                    isActive: true,
                    expirationDate: past
                ),
                VerifiedEntitlementRecord(
                    entitlementID: RevenueCatConfiguration.EntitlementID.packVintageCinema,
                    productID: RevenueCatConfiguration.ProductID.packVintageCinema,
                    isActive: true,
                    expirationDate: nil
                )
            ]
        )
        let packOnlyState = RevenueCatEntitlementService.deriveState(from: expiredProWithPack, now: now)
        XCTAssertFalse(packOnlyState.isProActive)
        XCTAssertEqual(packOnlyState.plan, .free)
        XCTAssertFalse(packOnlyState.canAccess(.subscriptionOnly))
        XCTAssertFalse(packOnlyState.canExportFullResolution)
        XCTAssertTrue(packOnlyState.canAccess(.cameraPack(packID: RevenueCatConfiguration.EntitlementID.packVintageCinema)))
        XCTAssertFalse(packOnlyState.canAccess(.cameraPack(packID: RevenueCatConfiguration.EntitlementID.packExperimentalOptics)))
    }

    @MainActor
    func testPaywallViewModelPurchaseCancellationAndRestoreFlow() async {
        @MainActor
        final class CallbackCounter {
            var value = 0
        }

        let backend = MockMonetizationBackend(isConfigured: true)
        let service = RevenueCatEntitlementService(backend: backend)
        let analytics = GrainyAnalyticsService(isEnabled: true)
        let refreshCounter = CallbackCounter()

        let paywallVM = PaywallViewModel(
            context: .lockedCamera(
                cameraName: "SUPER 8",
                packID: RevenueCatConfiguration.EntitlementID.packVintageCinema
            ),
            entitlementService: service,
            analyticsService: analytics,
            onEntitlementsUpdated: {
                refreshCounter.value += 1
            }
        )

        await paywallVM.onAppear()
        XCTAssertTrue(paywallVM.isStoreConfigured)
        // Context-matched individual pack is pre-selected cleanly
        XCTAssertEqual(paywallVM.selectedProductID, RevenueCatConfiguration.ProductID.packVintageCinema)

        // Cancelled purchase keeps state free
        await backend.setNextPurchaseOutcome(.cancelled)
        await paywallVM.purchaseSelected()
        XCTAssertFalse(paywallVM.didCompletePurchase)
        XCTAssertFalse(paywallVM.subscriptionState.isProActive)
        XCTAssertEqual(refreshCounter.value, 0)

        // Purchasing Annual Pro unlocks everything and fires refresh callback
        paywallVM.selectProduct(RevenueCatConfiguration.ProductID.proAnnual)
        await paywallVM.purchaseSelected()
        XCTAssertTrue(paywallVM.didCompletePurchase)
        XCTAssertTrue(paywallVM.subscriptionState.isProActive)
        XCTAssertEqual(paywallVM.subscriptionState.plan, .annual)
        XCTAssertEqual(refreshCounter.value, 1)

        // Restore purchases verifies active entitlements cleanly
        await paywallVM.restorePurchases()
        let restoreCount = await backend.restoreCallCount
        XCTAssertEqual(restoreCount, 1)
        XCTAssertTrue(paywallVM.subscriptionState.isProActive)
        XCTAssertEqual(refreshCounter.value, 2)
    }

    func testAccountIdentitySyncLinksAndUnlinksRevenueCatUserID() async {
        let backend = MockMonetizationBackend(
            isConfigured: true,
            customerPayload: VerifiedCustomerPayload(
                appUserID: "anonymous",
                entitlements: [
                    VerifiedEntitlementRecord(
                        entitlementID: RevenueCatConfiguration.EntitlementID.pro,
                        productID: RevenueCatConfiguration.ProductID.proMonthly,
                        isActive: true,
                        expirationDate: Date().addingTimeInterval(86_400 * 15)
                    )
                ]
            )
        )
        let service = RevenueCatEntitlementService(backend: backend)

        let signedInState = await service.syncAccountIdentity(userID: "supabase-user-42")
        XCTAssertTrue(signedInState.isProActive)
        XCTAssertEqual(signedInState.plan, .monthly)
        let loggedIDs = await backend.loggedInUserIDs
        XCTAssertEqual(loggedIDs, ["supabase-user-42"])

        let signedOutState = await service.syncAccountIdentity(userID: nil)
        XCTAssertFalse(signedOutState.isProActive)
        XCTAssertEqual(signedOutState.plan, .free)
        let logOutCalls = await backend.logOutCallCount
        XCTAssertEqual(logOutCalls, 1)
    }
}
