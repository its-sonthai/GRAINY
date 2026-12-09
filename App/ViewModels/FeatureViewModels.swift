import Foundation
import GrainyCore
import GrainyStorage
import Observation

@Observable
@MainActor
public final class ExploreViewModel {
    private let catalogService: any CameraCatalogServicing
    private let exploreFeedService: any ExploreFeedServicing
    private let recipeStore: (any RecipeRecordStoring)?
    private let entitlementService: any EntitlementServicing

    public private(set) var stories: [EditorialStory]
    public private(set) var curatedRecipes: [CuratedRecipeSpotlight] = []
    public private(set) var cameraReleases: [CameraReleaseHighlight] = []
    public private(set) var launchCameras: [CameraProfile]
    public private(set) var isUsingRemoteFeed: Bool = false
    public private(set) var isRefreshing: Bool = false

    public var selectedStyleFilter: String? = nil
    public var selectedStory: EditorialStory?
    public var statusMessage: String?

    public init(
        catalogService: any CameraCatalogServicing,
        exploreFeedService: any ExploreFeedServicing,
        recipeStore: (any RecipeRecordStoring)? = nil,
        entitlementService: any EntitlementServicing
    ) {
        self.catalogService = catalogService
        self.exploreFeedService = exploreFeedService
        self.recipeStore = recipeStore
        self.entitlementService = entitlementService
        self.stories = catalogService.featuredStories()
        self.launchCameras = catalogService.allProfiles()
    }

    public var availableStyleTags: [String] {
        var seen: Set<String> = []
        var ordered: [String] = []
        for tag in stories.map(\.seasonTag) + curatedRecipes.map(\.seasonTag) {
            if seen.insert(tag).inserted {
                ordered.append(tag)
            }
        }
        return ordered
    }

    public var filteredStories: [EditorialStory] {
        guard let filter = selectedStyleFilter else { return stories }
        return stories.filter { $0.seasonTag == filter }
    }

    public var filteredCuratedRecipes: [CuratedRecipeSpotlight] {
        guard let filter = selectedStyleFilter else { return curatedRecipes }
        return curatedRecipes.filter { $0.seasonTag == filter }
    }

    public func loadFeed() async {
        let initial = await exploreFeedService.loadCachedOrBuiltInFeed()
        applyFeed(initial)
        await refreshFromRemote()
    }

    public func refreshFromRemote() async {
        isRefreshing = true
        defer { isRefreshing = false }
        let refreshed = await exploreFeedService.refreshRemoteFeed()
        applyFeed(refreshed)
    }

    public func camera(for story: EditorialStory) -> CameraProfile? {
        catalogService.profile(for: story.featuredCameraID)
    }

    public func camera(for release: CameraReleaseHighlight) -> CameraProfile? {
        catalogService.profile(for: release.cameraID)
    }

    public func saveCuratedRecipe(_ spotlight: CuratedRecipeSpotlight) async {
        let subscription = await entitlementService.currentState()
        let existingCount = (try? recipeStore?.recipeCount()) ?? 0
        guard subscription.canCreateCustomRecipe(existingCount: existingCount) else {
            statusMessage = "Free tier includes up to \(SubscriptionState.freeTierCustomRecipeLimit) saved custom recipes. Upgrade to GRAINY Pro or remove an older recipe."
            return
        }

        let copy = spotlight.recipe.duplicated(newName: spotlight.title)
        do {
            try recipeStore?.upsert(copy)
            statusMessage = "Saved \"\(spotlight.title)\" to your Camera Lab recipes."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func applyFeed(_ payload: ExploreFeedPayload) {
        stories = payload.stories
        curatedRecipes = payload.curatedRecipes
        cameraReleases = payload.cameraReleases
        isUsingRemoteFeed = payload.isFromRemote
    }
}

@Observable
@MainActor
public final class ProfileViewModel {
    private let catalogService: any CameraCatalogServicing
    private let entitlementService: any EntitlementServicing
    private let authService: any AuthServicing
    private let cloudRecipeSync: (any CloudRecipeSyncing)?
    private let analyticsService: any AnalyticsServicing
    private let photoVault: any PhotoVaultServicing
    private let recipeStore: (any RecipeRecordStoring)?

    public let settingsStore: AppSettingsStore
    public private(set) var account: UserAccountSummary = .guest
    public private(set) var subscriptionState: SubscriptionState = .free
    public private(set) var ownedCameras: [CameraProfile]
    public private(set) var savedRecipes: [CameraRecipe] = []
    public private(set) var favoriteRecipes: [CameraRecipe] = []
    public private(set) var storageSummary: PhotoVaultStorageSummary?
    public private(set) var isSyncingCloud: Bool = false
    public private(set) var lastSyncSummary: RecipeSyncSummary?
    public var isDeleteAccountConfirmPresented: Bool = false
    public var statusMessage: String?

    private var pendingAppleRawNonce: String? = nil

    public init(
        catalogService: any CameraCatalogServicing,
        entitlementService: any EntitlementServicing,
        authService: any AuthServicing,
        cloudRecipeSync: (any CloudRecipeSyncing)? = nil,
        analyticsService: any AnalyticsServicing,
        photoVault: any PhotoVaultServicing = PhotoFileVault.makeDefault(),
        recipeStore: (any RecipeRecordStoring)? = nil,
        settingsStore: AppSettingsStore
    ) {
        self.catalogService = catalogService
        self.entitlementService = entitlementService
        self.authService = authService
        self.cloudRecipeSync = cloudRecipeSync
        self.analyticsService = analyticsService
        self.photoVault = photoVault
        self.recipeStore = recipeStore
        self.settingsStore = settingsStore
        self.ownedCameras = catalogService.allProfiles()
    }

    public var isBackendConfigured: Bool {
        authService.isBackendConfigured
    }

    public func loadAccountAndEntitlements() async {
        account = await authService.currentAccount()
        subscriptionState = await entitlementService.currentState()
        storageSummary = await photoVault.storageSummary()
        refreshRecipes()
    }

    public func refreshRecipes() {
        savedRecipes = (try? recipeStore?.allRecipes()) ?? []
        favoriteRecipes = (try? recipeStore?.favoriteRecipes()) ?? []
    }

    // MARK: - Sign in with Apple & Supabase Account Lifecycle

    /// Generates a cryptographic nonce, retains the raw nonce internally, and returns the SHA256 hash
    /// for ASAuthorizationAppleIDRequest.nonce.
    public func prepareAppleSignInHashedNonce() -> String {
        let pair = authService.generateAppleSignInNonce()
        pendingAppleRawNonce = pair.rawNonce
        return pair.sha256HashedNonce
    }

    public func completeAppleSignIn(
        identityTokenData: Data?,
        fullName: String?,
        email: String?
    ) async {
        guard let tokenData = identityTokenData,
              let tokenString = String(data: tokenData, encoding: .utf8),
              let rawNonce = pendingAppleRawNonce else {
            statusMessage = GrainyError.authenticationFailed(reason: "Missing Sign in with Apple identity token or nonce.").localizedDescription
            return
        }
        pendingAppleRawNonce = nil

        let payload = AppleSignInCredentialPayload(
            identityToken: tokenString,
            rawNonce: rawNonce,
            fullName: fullName,
            email: email
        )

        do {
            account = try await authService.signInWithApple(payload)
            subscriptionState = await entitlementService.syncAccountIdentity(userID: account.userID)
            statusMessage = "Signed in with Apple."
            await syncRecipesWithCloud()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func handleAppleSignInFailure(_ error: any Error) {
        pendingAppleRawNonce = nil
        statusMessage = error.localizedDescription
    }

    public func syncRecipesWithCloud() async {
        guard !account.isAnonymous else {
            statusMessage = "Sign in with Apple first to sync custom recipes."
            return
        }
        guard let cloudRecipeSync else {
            statusMessage = GrainyError.authenticationNotConfigured.localizedDescription
            return
        }

        isSyncingCloud = true
        defer { isSyncingCloud = false }

        let local = (try? recipeStore?.allRecipes()) ?? []
        do {
            let (merged, summary) = try await cloudRecipeSync.syncRecipes(localRecipes: local)
            for recipe in merged {
                try recipeStore?.upsert(recipe)
            }
            refreshRecipes()
            lastSyncSummary = summary
            statusMessage = "Synced recipes (↑\(summary.uploadedCount) uploaded, ↓\(summary.downloadedCount) downloaded)."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func signOut() async {
        do {
            try await authService.signOut()
            account = .guest
            subscriptionState = await entitlementService.syncAccountIdentity(userID: nil)
            lastSyncSummary = nil
            statusMessage = "Signed out. Your local photos and recipes remain on-device."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func deleteCloudAccountData() async {
        do {
            try await authService.deleteAccountData()
            account = .guest
            lastSyncSummary = nil
            statusMessage = "Cloud profile and synced recipes deleted. Local photos on this iPhone remain untouched."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    // MARK: - Membership & Settings

    public func restorePurchases() async {
        do {
            subscriptionState = try await entitlementService.restorePurchases()
            statusMessage = "Purchases restored."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func updateAnalyticsCollection(_ enabled: Bool) {
        settingsStore.settings.analyticsEnabled = enabled
        let analytics = analyticsService
        Task {
            await analytics.setCollectionEnabled(enabled)
        }
    }
}
