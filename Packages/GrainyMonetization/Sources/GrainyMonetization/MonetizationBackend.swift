import Foundation
import GrainyCore
import OSLog

#if canImport(RevenueCat)
import RevenueCat
#endif

/// Normalized verified entitlement record returned by RevenueCat SDK (or an injected test backend).
public struct VerifiedEntitlementRecord: Equatable, Sendable {
    public let entitlementID: String
    public let productID: String
    public let isActive: Bool
    public let expirationDate: Date?

    public init(
        entitlementID: String,
        productID: String,
        isActive: Bool,
        expirationDate: Date? = nil
    ) {
        self.entitlementID = entitlementID
        self.productID = productID
        self.isActive = isActive
        self.expirationDate = expirationDate
    }
}

/// Verified customer entitlement payload returned by the monetization backend.
public struct VerifiedCustomerPayload: Equatable, Sendable {
    public let appUserID: String
    public let entitlements: [VerifiedEntitlementRecord]
    public let syncedAt: Date

    public init(
        appUserID: String,
        entitlements: [VerifiedEntitlementRecord],
        syncedAt: Date = Date()
    ) {
        self.appUserID = appUserID
        self.entitlements = entitlements
        self.syncedAt = syncedAt
    }

    public static let empty = VerifiedCustomerPayload(appUserID: "anonymous", entitlements: [])
}

public enum BackendPurchaseResult: Equatable, Sendable {
    case purchased(VerifiedCustomerPayload)
    case cancelled
    case pendingApproval
}

/// Abstraction over RevenueCat Purchases SDK so Phase 9 monetization logic, expiration validation,
/// purchase flows, and restoration can be exhaustively verified in unit tests without live StoreKit.
public protocol MonetizationBackend: Sendable {
    var isConfigured: Bool { get }
    func configureIfNeeded() async
    func fetchCustomerInfo() async throws -> VerifiedCustomerPayload
    func fetchOfferings() async throws -> MonetizationOfferingsSnapshot
    func purchase(productID: String) async throws -> BackendPurchaseResult
    func restorePurchases() async throws -> VerifiedCustomerPayload
    func logIn(appUserID: String) async throws -> VerifiedCustomerPayload
    func logOut() async throws -> VerifiedCustomerPayload
}

/// Production RevenueCat Purchases SDK backend.
/// Activates live RevenueCat StoreKit 2 transactions when both the RevenueCat SPM package
/// is linked in Xcode and `GRAINY_REVENUECAT_PUBLIC_KEY` is provided in `Config/Secrets.xcconfig`.
public actor RevenueCatSDKBackend: MonetizationBackend {
    private let configuration: RevenueCatConfiguration?
    private var didConfigureSDK: Bool = false

    public init(configuration: RevenueCatConfiguration? = RevenueCatConfiguration.loadFromBundle()) {
        self.configuration = configuration
    }

    public nonisolated var isConfigured: Bool {
        #if canImport(RevenueCat)
        return configuration != nil
        #else
        return false
        #endif
    }

    public func configureIfNeeded() async {
        guard !didConfigureSDK else { return }
        #if canImport(RevenueCat)
        guard let configuration else { return }
        Purchases.logLevel = .warn
        Purchases.configure(
            with: Configuration.Builder(withAPIKey: configuration.publicAPIKey)
                .with(storeKitVersion: .storeKit2)
                .build()
        )
        didConfigureSDK = true
        AppLogger.monetization.info("RevenueCat SDK configured with StoreKit 2.")
        #else
        if configuration != nil {
            AppLogger.monetization.warning("GRAINY_REVENUECAT_PUBLIC_KEY is set, but RevenueCat SPM package is not linked yet.")
        }
        #endif
    }

    public func fetchCustomerInfo() async throws -> VerifiedCustomerPayload {
        #if canImport(RevenueCat)
        guard configuration != nil else {
            throw GrainyError.entitlementVerificationUnavailable
        }
        await configureIfNeeded()
        let info = try await Purchases.shared.customerInfo()
        return Self.mapCustomerInfo(info)
        #else
        throw GrainyError.entitlementVerificationUnavailable
        #endif
    }

    public func fetchOfferings() async throws -> MonetizationOfferingsSnapshot {
        #if canImport(RevenueCat)
        guard configuration != nil else {
            throw GrainyError.entitlementVerificationUnavailable
        }
        await configureIfNeeded()
        let offerings = try await Purchases.shared.offerings()
        guard let current = offerings.current else {
            return RevenueCatConfiguration.editorialCatalogOfferings
        }

        var subscriptions: [MonetizationOfferingItem] = []
        var packs: [MonetizationOfferingItem] = []

        for pkg in current.availablePackages {
            let product = pkg.storeProduct
            let productID = product.productIdentifier
            let kind = Self.classifyProduct(productID: productID, packageType: pkg.packageType)
            let item = MonetizationOfferingItem(
                id: productID,
                packageIdentifier: pkg.identifier,
                title: product.localizedTitle.isEmpty ? Self.fallbackTitle(for: productID) : product.localizedTitle,
                subtitle: product.localizedDescription.isEmpty ? Self.fallbackSubtitle(for: productID) : product.localizedDescription,
                displayPrice: product.localizedPriceString,
                billingPeriodLabel: Self.billingLabel(for: kind),
                badgeText: Self.badgeText(for: kind),
                kind: kind,
                highlights: Self.highlights(for: kind),
                isStorePurchasable: true
            )
            switch kind {
            case .annualSubscription, .monthlySubscription:
                subscriptions.append(item)
            case .cameraPack:
                packs.append(item)
            }
        }

        subscriptions.sort { lhs, rhs in
            let lhsAnnual = (lhs.kind == .annualSubscription)
            let rhsAnnual = (rhs.kind == .annualSubscription)
            if lhsAnnual != rhsAnnual { return lhsAnnual }
            return lhs.id < rhs.id
        }

        return MonetizationOfferingsSnapshot(
            subscriptions: subscriptions.isEmpty ? RevenueCatConfiguration.editorialCatalogOfferings.subscriptions : subscriptions,
            cameraPacks: packs.isEmpty ? RevenueCatConfiguration.editorialCatalogOfferings.cameraPacks : packs,
            isStoreConfigured: true,
            isLiveStorePricing: !subscriptions.isEmpty || !packs.isEmpty
        )
        #else
        throw GrainyError.entitlementVerificationUnavailable
        #endif
    }

    public func purchase(productID: String) async throws -> BackendPurchaseResult {
        #if canImport(RevenueCat)
        guard configuration != nil else {
            throw GrainyError.entitlementVerificationUnavailable
        }
        await configureIfNeeded()
        let offerings = try await Purchases.shared.offerings()
        let allPackages = offerings.all.values.flatMap(\.availablePackages)
        guard let targetPackage = allPackages.first(where: { $0.storeProduct.productIdentifier == productID }) else {
            throw GrainyError.storageOperationFailed(reason: "Product \(productID) is not configured in the active RevenueCat offering.")
        }
        let result = try await Purchases.shared.purchase(package: targetPackage)
        if result.userCancelled {
            return .cancelled
        }
        return .purchased(Self.mapCustomerInfo(result.customerInfo))
        #else
        throw GrainyError.entitlementVerificationUnavailable
        #endif
    }

    public func restorePurchases() async throws -> VerifiedCustomerPayload {
        #if canImport(RevenueCat)
        guard configuration != nil else {
            throw GrainyError.entitlementVerificationUnavailable
        }
        await configureIfNeeded()
        let info = try await Purchases.shared.restorePurchases()
        return Self.mapCustomerInfo(info)
        #else
        throw GrainyError.entitlementVerificationUnavailable
        #endif
    }

    public func logIn(appUserID: String) async throws -> VerifiedCustomerPayload {
        #if canImport(RevenueCat)
        guard configuration != nil else {
            throw GrainyError.entitlementVerificationUnavailable
        }
        await configureIfNeeded()
        let (info, _) = try await Purchases.shared.logIn(appUserID)
        return Self.mapCustomerInfo(info)
        #else
        throw GrainyError.entitlementVerificationUnavailable
        #endif
    }

    public func logOut() async throws -> VerifiedCustomerPayload {
        #if canImport(RevenueCat)
        guard configuration != nil else {
            throw GrainyError.entitlementVerificationUnavailable
        }
        await configureIfNeeded()
        let info = try await Purchases.shared.logOut()
        return Self.mapCustomerInfo(info)
        #else
        throw GrainyError.entitlementVerificationUnavailable
        #endif
    }

    #if canImport(RevenueCat)
    private static func mapCustomerInfo(_ info: CustomerInfo) -> VerifiedCustomerPayload {
        let records = info.entitlements.all.values.map { entitlement in
            VerifiedEntitlementRecord(
                entitlementID: entitlement.identifier,
                productID: entitlement.productIdentifier,
                isActive: entitlement.isActive,
                expirationDate: entitlement.expirationDate
            )
        }
        return VerifiedCustomerPayload(
            appUserID: info.originalAppUserId,
            entitlements: records,
            syncedAt: Date()
        )
    }

    private static func classifyProduct(productID: String, packageType: PackageType) -> MonetizationProductKind {
        if productID == RevenueCatConfiguration.ProductID.packVintageCinema {
            return .cameraPack(packID: RevenueCatConfiguration.EntitlementID.packVintageCinema)
        }
        if productID == RevenueCatConfiguration.ProductID.packExperimentalOptics {
            return .cameraPack(packID: RevenueCatConfiguration.EntitlementID.packExperimentalOptics)
        }
        if productID == RevenueCatConfiguration.ProductID.packCCDArchive {
            return .cameraPack(packID: RevenueCatConfiguration.EntitlementID.packCCDArchive)
        }
        if packageType == .annual || productID.contains("annual") {
            return .annualSubscription
        }
        return .monthlySubscription
    }

    private static func billingLabel(for kind: MonetizationProductKind) -> String {
        switch kind {
        case .annualSubscription: "per year"
        case .monthlySubscription: "per month"
        case .cameraPack: "one-time unlock"
        }
    }

    private static func badgeText(for kind: MonetizationProductKind) -> String? {
        switch kind {
        case .annualSubscription: "BEST VALUE"
        case .monthlySubscription: nil
        case .cameraPack: "CAMERA PACK"
        }
    }

    private static func fallbackTitle(for productID: String) -> String {
        let all = RevenueCatConfiguration.editorialCatalogOfferings.subscriptions
            + RevenueCatConfiguration.editorialCatalogOfferings.cameraPacks
        return all.first(where: { $0.id == productID })?.title ?? productID
    }

    private static func fallbackSubtitle(for productID: String) -> String {
        let all = RevenueCatConfiguration.editorialCatalogOfferings.subscriptions
            + RevenueCatConfiguration.editorialCatalogOfferings.cameraPacks
        return all.first(where: { $0.id == productID })?.subtitle ?? ""
    }

    private static func highlights(for kind: MonetizationProductKind) -> [String] {
        let all = RevenueCatConfiguration.editorialCatalogOfferings.subscriptions
            + RevenueCatConfiguration.editorialCatalogOfferings.cameraPacks
        return all.first(where: { $0.kind == kind })?.highlights ?? []
    }
    #endif
}
