import AuthenticationServices
import Foundation
import GrainyCore
import GrainyStorage
import GrainyUI
import SwiftUI

/// User profile, owned camera collection, verified membership state, and local app & privacy settings.
struct ProfileScreen: View {
    @Bindable var viewModel: ProfileViewModel
    let hapticsEnabled: Bool
    let onSelectCameraForShooting: (CameraProfile) -> Void
    let onSelectRecipeForShooting: (CameraRecipe) -> Void
    let makeLabViewModel: (CameraRecipe?) -> CameraLabViewModel
    var onOpenPaywall: (PaywallContext) -> Void = { _ in }

    @State private var activeLabRecipe: CameraRecipe? = nil
    @State private var isLabPresented: Bool = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.xl) {
                    EditorialSectionHeader(
                        kicker: "PHOTOGRAPHER PROFILE",
                        title: viewModel.account.displayName ?? "Local Studio",
                        trailingLabel: viewModel.subscriptionState.plan.displayName,
                        isDark: false
                    )

                    accountCard
                    membershipCard
                    cameraShelfSection
                    customRecipesSection
                    settingsSection
                }
                .padding(GrainySpacing.lg)
            }
            .background(GrainyColors.paperPrimary.ignoresSafeArea())
            .task {
                await viewModel.loadAccountAndEntitlements()
            }
            .alert("Notice", isPresented: Binding(
                get: { viewModel.statusMessage != nil },
                set: { if !$0 { viewModel.statusMessage = nil } }
            )) {
                Button("OK", role: .cancel) {
                    viewModel.statusMessage = nil
                }
            } message: {
                Text(viewModel.statusMessage ?? "")
            }
            .fullScreenCover(isPresented: $isLabPresented, onDismiss: {
                viewModel.refreshRecipes()
            }) {
                CameraLabScreen(
                    viewModel: makeLabViewModel(activeLabRecipe),
                    hapticsEnabled: hapticsEnabled,
                    onUseRecipeInCamera: onSelectRecipeForShooting,
                    onPhotoReRendered: nil,
                    onOpenPaywall: { context in
                        isLabPresented = false
                        onOpenPaywall(context)
                    }
                )
            }
            .confirmationDialog(
                "Delete Cloud Account Data?",
                isPresented: $viewModel.isDeleteAccountConfirmPresented,
                titleVisibility: .visible
            ) {
                Button("Delete Cloud Profile & Synced Recipes", role: .destructive) {
                    Task { await viewModel.deleteCloudAccountData() }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Removes your Supabase profile and cloud recipe backup. Photographs stored locally on this iPhone remain untouched.")
            }
        }
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(viewModel.account.isAnonymous ? "GUEST SESSION" : "SIGNED IN WITH APPLE")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.softBrown)
                Spacer()
                Text(viewModel.isBackendConfigured ? "SUPABASE READY" : "OFFLINE MODE")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(viewModel.isBackendConfigured ? GrainyColors.desaturatedOlive : GrainyColors.inkSecondary)
            }

            if viewModel.account.isAnonymous {
                Text("Sign in with Apple to back up your Camera Lab custom recipes and profile across devices. Your photographs stay private on-device.")
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.inkSecondary)

                SignInWithAppleButton(.signIn) { request in
                    request.requestedScopes = [.fullName, .email]
                    request.nonce = viewModel.prepareAppleSignInHashedNonce()
                } onCompletion: { result in
                    switch result {
                    case .success(let auth):
                        guard let appleID = auth.credential as? ASAuthorizationAppleIDCredential else { return }
                        let formatter = PersonNameComponentsFormatter()
                        let formattedName = appleID.fullName.map { formatter.string(from: $0) }
                        let identityTokenData = appleID.identityToken
                        let email = appleID.email
                        Task { @MainActor in
                            await viewModel.completeAppleSignIn(
                                identityTokenData: identityTokenData,
                                fullName: formattedName,
                                email: email
                            )
                        }
                    case .failure(let error):
                        viewModel.handleAppleSignInFailure(error)
                    }
                }
                .signInWithAppleButtonStyle(.black)
                .frame(height: 46)
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            } else {
                if let email = viewModel.account.email {
                    Text(email)
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.inkPrimary)
                }

                if let sync = viewModel.lastSyncSummary {
                    Text("Last synced \(sync.syncedAt.formatted(date: .abbreviated, time: .shortened)) · ↑\(sync.uploadedCount) ↓\(sync.downloadedCount)")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.desaturatedOlive)
                }

                HStack(spacing: 10) {
                    Button {
                        Task { await viewModel.syncRecipesWithCloud() }
                    } label: {
                        Text(viewModel.isSyncingCloud ? "SYNCING..." : "SYNC RECIPES")
                            .font(GrainyTypography.instrumentSmall)
                            .tracking(0.9)
                            .foregroundStyle(GrainyColors.paperPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(GrainyColors.inkPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isSyncingCloud)

                    Button("SIGN OUT") {
                        Task { await viewModel.signOut() }
                    }
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.inkSecondary)
                    .buttonStyle(.plain)

                    Spacer()

                    Button("DELETE CLOUD DATA") {
                        viewModel.isDeleteAccountConfirmPresented = true
                    }
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.safelightCrimson)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(GrainySpacing.md)
        .background(GrainyColors.paperSecondary)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(GrainyColors.hairlineLight, lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    private var membershipCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("MEMBERSHIP")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.2)
                    .foregroundStyle(GrainyColors.meterAmber)
                Spacer()
                Text(viewModel.subscriptionState.isProActive ? "ACTIVE" : "FREE TIER")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.ivoryPrimary)
            }

            Text("Collect Every Film Stock & Camera Body")
                .font(GrainyTypography.editorialHeadline)
                .foregroundStyle(GrainyColors.ivoryPrimary)

            Text("GRAINY Free includes all 5 launch cameras, standard export, and up to \(SubscriptionState.freeTierCustomRecipeLimit) custom recipes. GRAINY Pro expands your bag with exclusive stocks, unlimited Camera Lab recipes, high-resolution export, and advanced Film Rolls.")
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.etchedSilver)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                    onOpenPaywall(.generalMembership)
                } label: {
                    Text(viewModel.subscriptionState.isProActive ? "VIEW PRO MEMBERSHIP" : "UPGRADE TO GRAINY PRO")
                        .font(GrainyTypography.instrumentSmall)
                        .tracking(0.9)
                        .foregroundStyle(GrainyColors.charcoalPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(GrainyColors.ivoryPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                }
                .buttonStyle(.plain)

                Button {
                    Task { await viewModel.restorePurchases() }
                } label: {
                    Text("RESTORE")
                        .font(GrainyTypography.instrumentSmall)
                        .tracking(0.9)
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(GrainySpacing.lg)
        .background(GrainyColors.charcoalPrimary)
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    private var cameraShelfSection: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.sm) {
            Text("MY CAMERA COLLECTION (\(viewModel.ownedCameras.count))")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.inkSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GrainySpacing.sm) {
                    ForEach(viewModel.ownedCameras) { profile in
                        CameraBodyCard(
                            profile: profile,
                            isSelected: false,
                            isLocked: !viewModel.subscriptionState.canAccess(profile.accessTier),
                            isDark: false
                        ) {
                            onSelectCameraForShooting(profile)
                        }
                    }
                }
            }
        }
    }

    private var customRecipesSection: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.sm) {
            HStack {
                Text("FAVORITE & CUSTOM RECIPES (\(viewModel.savedRecipes.count))")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.2)
                    .foregroundStyle(GrainyColors.inkSecondary)

                Spacer()

                Button {
                    activeLabRecipe = nil
                    isLabPresented = true
                } label: {
                    Text("OPEN LAB +")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.softBrown)
                }
                .buttonStyle(.plain)
            }

            if viewModel.savedRecipes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Craft Your Own Film Stock")
                        .font(GrainyTypography.editorialHeadline)
                        .foregroundStyle(GrainyColors.inkPrimary)
                    Text("Tune grain, exposure, contrast, temperature, tint, fade, bloom, halation, vignette, and sharpness in Camera Lab. Free tier includes \(SubscriptionState.freeTierCustomRecipeLimit) custom recipe slots.")
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.inkSecondary)
                }
                .padding(GrainySpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GrainyColors.paperSecondary)
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                        .strokeBorder(GrainyColors.hairlineLight, lineWidth: 0.75)
                )
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            } else {
                VStack(spacing: 8) {
                    ForEach(viewModel.savedRecipes) { recipe in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    if recipe.isFavorite {
                                        Image(systemName: "star.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(GrainyColors.tungstenAmber)
                                    }
                                    Text(recipe.name)
                                        .font(GrainyTypography.uiTitle)
                                        .foregroundStyle(GrainyColors.inkPrimary)
                                }
                                Text("\(Int(recipe.temperature))K · Grain \(Int(recipe.grain * 100))% · Halation \(Int(recipe.halation * 100))%")
                                    .font(GrainyTypography.instrumentSmall)
                                    .foregroundStyle(GrainyColors.inkSecondary)
                            }
                            Spacer()
                            Button("EDIT") {
                                activeLabRecipe = recipe
                                isLabPresented = true
                            }
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.softBrown)
                            .buttonStyle(.plain)

                            Button("SHOOT") {
                                onSelectRecipeForShooting(recipe)
                            }
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.paperPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(GrainyColors.inkPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                            .buttonStyle(.plain)
                        }
                        .padding(12)
                        .background(GrainyColors.paperSecondary)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                .strokeBorder(GrainyColors.hairlineLight, lineWidth: 0.75)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    }
                }
            }
        }
    }

    private var settingsSection: some View {
        @Bindable var store = viewModel.settingsStore

        return VStack(alignment: .leading, spacing: GrainySpacing.sm) {
            Text("APP & PRIVACY SETTINGS")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.inkSecondary)

            VStack(spacing: 0) {
                settingToggle(
                    title: "Preserve Untouched Originals",
                    subtitle: "Keep full-resolution original captures for before/after comparison and Camera Lab re-edits.",
                    isOn: $store.settings.saveOriginalPhotos
                )

                divider

                settingToggle(
                    title: "Mechanical Shutter Haptics",
                    subtitle: "Tactile feedback on shutter release, exposure dial ticks, and camera swaps.",
                    isOn: $store.settings.shutterHapticsEnabled
                )

                divider

                settingToggle(
                    title: "Viewfinder Framelines",
                    subtitle: "Display camera-specific optical guides and rangefinder corners.",
                    isOn: $store.settings.showFramelines
                )

                divider

                settingToggle(
                    title: "Embed Location Metadata",
                    subtitle: "Include GPS coordinates in exported photo EXIF.",
                    isOn: $store.settings.includeLocationMetadata
                )

                divider

                settingToggle(
                    title: "Anonymous Product Analytics",
                    subtitle: "Helps improve camera performance and stability. Opt out anytime.",
                    isOn: Binding(
                        get: { store.settings.analyticsEnabled },
                        set: { viewModel.updateAnalyticsCollection($0) }
                    )
                )

                divider

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Export Format")
                            .font(GrainyTypography.uiBody)
                            .foregroundStyle(GrainyColors.inkPrimary)
                        Text("HEIF preserves wide-gamut Display P3 efficiently.")
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.inkSecondary)
                    }
                    Spacer()
                    Picker("Export Format", selection: $store.settings.exportFormat) {
                        ForEach(ExportFormat.allCases) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 120)
                }
                .padding(GrainySpacing.md)

                if let storage = viewModel.storageSummary {
                    divider

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Local Photo Vault")
                                .font(GrainyTypography.uiBody)
                                .foregroundStyle(GrainyColors.inkPrimary)
                            Text("Originals: \(ByteCountFormatter.string(fromByteCount: storage.originalBytes, countStyle: .file)) · Simulated: \(ByteCountFormatter.string(fromByteCount: storage.processedBytes, countStyle: .file))")
                                .font(GrainyTypography.uiCaption)
                                .foregroundStyle(GrainyColors.inkSecondary)
                        }
                        Spacer()
                        Text(ByteCountFormatter.string(fromByteCount: storage.totalBytes, countStyle: .file))
                            .font(GrainyTypography.instrumentReadout)
                            .foregroundStyle(GrainyColors.softBrown)
                    }
                    .padding(GrainySpacing.md)
                }
            }
            .background(GrainyColors.paperSecondary)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                    .strokeBorder(GrainyColors.hairlineLight, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
        }
    }

    private func settingToggle(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(GrainyTypography.uiBody)
                    .foregroundStyle(GrainyColors.inkPrimary)
                Text(subtitle)
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.inkSecondary)
            }
        }
        .tint(GrainyColors.desaturatedOlive)
        .padding(GrainySpacing.md)
    }

    private var divider: some View {
        Rectangle()
            .fill(GrainyColors.hairlineLight)
            .frame(height: 0.5)
    }
}
