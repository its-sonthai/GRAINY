import Foundation
import GrainyCore

/// Canonical App Store Connect product identifiers, RevenueCat entitlement identifiers,
/// and bundle configuration loader for GRAINY monetization.
public struct RevenueCatConfiguration: Equatable, Sendable {
    public enum ProductID {
        public static let proMonthly = "com.grainycamera.pro.monthly"
        public static let proAnnual = "com.grainycamera.pro.annual"
        public static let packVintageCinema = "com.grainycamera.pack.vintage_cinema"
        public static let packExperimentalOptics = "com.grainycamera.pack.experimental_optics"
        public static let packCCDArchive = "com.grainycamera.pack.ccd_archive"
    }

    public enum EntitlementID {
        public static let pro = "pro"
        public static let packVintageCinema = "pack.vintage_cinema"
        public static let packExperimentalOptics = "pack.experimental_optics"
        public static let packCCDArchive = "pack.ccd_archive"

        public static let allPackIDs: [String] = [
            packVintageCinema,
            packExperimentalOptics,
            packCCDArchive
        ]
    }

    public let publicAPIKey: String

    public init(publicAPIKey: String) {
        self.publicAPIKey = publicAPIKey
    }

    /// Reads `GRAINY_REVENUECAT_PUBLIC_KEY` from Info.plist (injected via Config/Secrets.xcconfig).
    /// Returns `nil` when unconfigured or still holding a placeholder token.
    public static func loadFromBundle(_ bundle: Bundle = .main) -> RevenueCatConfiguration? {
        guard let rawKey = bundle.object(forInfoDictionaryKey: "GRAINY_REVENUECAT_PUBLIC_KEY") as? String else {
            return nil
        }
        let trimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.hasPrefix("$("),
              !trimmed.contains("YOUR_"),
              !trimmed.contains("appl_replace") else {
            return nil
        }
        return RevenueCatConfiguration(publicAPIKey: trimmed)
    }

    /// Editorial catalog metadata displayed when store offerings are previewed offline
    /// or while awaiting RevenueCat sandbox configuration. Never unlocks Pro entitlements.
    public static let editorialCatalogOfferings = MonetizationOfferingsSnapshot(
        subscriptions: [
            MonetizationOfferingItem(
                id: ProductID.proAnnual,
                packageIdentifier: "$rc_annual",
                title: "GRAINY Pro Annual",
                subtitle: "Full camera vault, unlimited recipes, 36-exp Blind Rolls & 48MP Display P3 exports.",
                displayPrice: "$29.99",
                billingPeriodLabel: "per year · $2.50 / mo",
                badgeText: "BEST VALUE · SAVE 48%",
                kind: .annualSubscription,
                highlights: [
                    "Every current & future film, CCD, experimental & cinema camera",
                    "Unlimited custom Camera Lab recipes with iCloud / Supabase sync",
                    "Full 24 & 36-exposure rolls with Darkroom Lock (Blind Mode)",
                    "Native 12MP–48MP Display P3 export with intact EXIF metadata"
                ],
                isStorePurchasable: false
            ),
            MonetizationOfferingItem(
                id: ProductID.proMonthly,
                packageIdentifier: "$rc_monthly",
                title: "GRAINY Pro Monthly",
                subtitle: "Flexible monthly access to the entire GRAINY camera collection & darkroom lab.",
                displayPrice: "$4.99",
                billingPeriodLabel: "per month · cancel anytime",
                badgeText: nil,
                kind: .monthlySubscription,
                highlights: [
                    "All premium camera models & seasonal film stocks",
                    "Unlimited custom recipes & advanced Film Roll mode",
                    "Full native resolution export"
                ],
                isStorePurchasable: false
            )
        ],
        cameraPacks: [
            MonetizationOfferingItem(
                id: ProductID.packVintageCinema,
                packageIdentifier: "pack_vintage_cinema",
                title: "Vintage Cinema Pack",
                subtitle: "Super 8, 16mm Film, VHS Camcorder & Vintage Cinema motion aesthetics.",
                displayPrice: "$7.99",
                billingPeriodLabel: "one-time unlock",
                badgeText: "4 CAMERAS",
                kind: .cameraPack(packID: EntitlementID.packVintageCinema),
                highlights: [
                    "Authentic gate weave, red-orange halation & analog scanlines",
                    "Permanent ownership tied to your Apple ID"
                ],
                isStorePurchasable: false
            ),
            MonetizationOfferingItem(
                id: ProductID.packExperimentalOptics,
                packageIdentifier: "pack_experimental_optics",
                title: "Experimental Optics Pack",
                subtitle: "Half Frame diptychs, Double Exposure, Light Leak, XPan & Fisheye lenses.",
                displayPrice: "$6.99",
                billingPeriodLabel: "one-time unlock",
                badgeText: "5 CAMERAS",
                kind: .cameraPack(packID: EntitlementID.packExperimentalOptics),
                highlights: [
                    "Creative analog framing & optical imperfections",
                    "Permanent ownership tied to your Apple ID"
                ],
                isStorePurchasable: false
            ),
            MonetizationOfferingItem(
                id: ProductID.packCCDArchive,
                packageIdentifier: "pack_ccd_archive",
                title: "Y2K CCD Archive Pack",
                subtitle: "2000s Digicam, Y2K Digital, Vintage Compact & Early Digital Sensor series.",
                displayPrice: "$5.99",
                billingPeriodLabel: "one-time unlock",
                badgeText: "4 CAMERAS",
                kind: .cameraPack(packID: EntitlementID.packCCDArchive),
                highlights: [
                    "Authentic early-2000s Bayer chroma grain & direct flash color",
                    "Permanent ownership tied to your Apple ID"
                ],
                isStorePurchasable: false
            )
        ],
        isStoreConfigured: false,
        isLiveStorePricing: false
    )
}
