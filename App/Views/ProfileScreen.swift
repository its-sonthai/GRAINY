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

    private var lang: AppLanguage {
        viewModel.settingsStore.settings.language
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.xl) {
                    EditorialSectionHeader(
                        kicker: L10n.t("PHOTOGRAPHER PROFILE", vi: "HỒ SƠ NHIẾP ẢNH", language: lang),
                        title: viewModel.account.displayName ?? L10n.t("Darkroom Studio", vi: "Buồng tối cá nhân", language: lang),
                        trailingLabel: viewModel.subscriptionState.plan.displayName,
                        isDark: true
                    )

                    accountCard
                    membershipCard
                    cameraShelfSection
                    customRecipesSection
                    settingsSection
                }
                .padding(GrainySpacing.lg)
            }
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .preferredColorScheme(.dark)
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
                    .foregroundStyle(GrainyColors.meterAmber)
                Spacer()
                Text(viewModel.isBackendConfigured ? "SUPABASE READY" : "OFFLINE MODE")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(viewModel.isBackendConfigured ? GrainyColors.sageOlive : GrainyColors.etchedSilver)
            }

            if viewModel.account.isAnonymous {
                Text("Sign in with Apple to back up your custom recipes and profile across devices. Your photographs stay private on-device.")
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.etchedSilver)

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
                .signInWithAppleButtonStyle(.white)
                .frame(height: 46)
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            } else {
                if let email = viewModel.account.email {
                    Text(email)
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                }

                if let sync = viewModel.lastSyncSummary {
                    Text("Last synced \(sync.syncedAt.formatted(date: .abbreviated, time: .shortened)) · ↑\(sync.uploadedCount) ↓\(sync.downloadedCount)")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.sageOlive)
                }

                HStack(spacing: 10) {
                    Button {
                        Task { await viewModel.syncRecipesWithCloud() }
                    } label: {
                        Text(viewModel.isSyncingCloud ? "SYNCING..." : "SYNC RECIPES")
                            .font(GrainyTypography.instrumentSmall)
                            .tracking(0.9)
                            .foregroundStyle(GrainyColors.charcoalPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(GrainyColors.ivoryPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isSyncingCloud)

                    Button("SIGN OUT") {
                        Task { await viewModel.signOut() }
                    }
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.etchedSilver)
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
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    private var membershipCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(L10n.t("MEMBERSHIP", vi: "THÀNH VIÊN", language: lang))
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.2)
                    .foregroundStyle(GrainyColors.meterAmber)
                Spacer()
                Text(viewModel.subscriptionState.isProActive
                    ? L10n.t("ACTIVE", vi: "ĐANG HOẠT ĐỘNG", language: lang)
                    : L10n.t("FREE TIER", vi: "MIỄN PHÍ", language: lang))
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.ivoryPrimary)
            }

            Text(L10n.t("Collect Every Film Stock & Camera Body", vi: "Sở hữu trọn bộ máy phim & ống kính", language: lang))
                .font(GrainyTypography.editorialHeadline)
                .foregroundStyle(GrainyColors.ivoryPrimary)

            Text(L10n.t(
                "GRAINY Free includes all 5 launch cameras, standard export, and up to \(SubscriptionState.freeTierCustomRecipeLimit) custom recipes. GRAINY Pro expands your bag with exclusive stocks, unlimited Camera Lab recipes, high-resolution export, and advanced Film Rolls.",
                vi: "Gói Miễn phí gồm đủ 5 máy ảnh khởi đầu, xuất ảnh chuẩn và tối đa \(SubscriptionState.freeTierCustomRecipeLimit) công thức tùy chỉnh. GRAINY Pro mở khóa toàn bộ máy ảnh, công thức không giới hạn, xuất ảnh độ phân giải gốc và cuộn phim 24/36 tấm.",
                language: lang
            ))
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.etchedSilver)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                    onOpenPaywall(.generalMembership)
                } label: {
                    Text(viewModel.subscriptionState.isProActive
                        ? L10n.t("VIEW PRO MEMBERSHIP", vi: "XEM GÓI PRO", language: lang)
                        : L10n.t("UPGRADE TO GRAINY PRO", vi: "NÂNG CẤP GRAINY PRO", language: lang))
                        .font(GrainyTypography.instrumentSmall)
                        .tracking(0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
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
                    Text(L10n.t("RESTORE", vi: "KHÔI PHỤC", language: lang))
                        .font(GrainyTypography.instrumentSmall)
                        .tracking(0.8)
                        .lineLimit(1)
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
        .background(GrainyColors.anodizedMetal)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(GrainyColors.meterAmber.opacity(0.4), lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    private var cameraShelfSection: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.sm) {
            Text(L10n.t("MY CAMERA COLLECTION (\(viewModel.ownedCameras.count))", vi: "BỘ SƯU TẬP MÁY ẢNH (\(viewModel.ownedCameras.count))", language: lang))
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GrainySpacing.sm) {
                    ForEach(viewModel.ownedCameras) { profile in
                        CameraBodyCard(
                            profile: profile,
                            isSelected: false,
                            isLocked: !viewModel.subscriptionState.canAccess(profile.accessTier),
                            isDark: true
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
                Text(L10n.t("FAVORITE & CUSTOM RECIPES (\(viewModel.savedRecipes.count))", vi: "CÔNG THỨC YÊU THÍCH & TÙY CHỈNH (\(viewModel.savedRecipes.count))", language: lang))
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.0)
                    .foregroundStyle(GrainyColors.etchedSilver)

                Spacer()

                Button {
                    activeLabRecipe = nil
                    isLabPresented = true
                } label: {
                    Text(L10n.t("RECIPE STUDIO +", vi: "PHÒNG LAB +", language: lang))
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.meterAmber)
                }
                .buttonStyle(.plain)
            }

            if viewModel.savedRecipes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Craft Your Own Film Recipe")
                        .font(GrainyTypography.editorialHeadline)
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                    Text("Tune Film Simulation, Dynamic Range, Highlight/Shadow Tone, Color Chrome, Grain, Clarity, and 2D WB Shift in Recipe Studio. Free tier includes \(SubscriptionState.freeTierCustomRecipeLimit) custom recipe slots.")
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.etchedSilver)
                }
                .padding(GrainySpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GrainyColors.charcoalElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                        .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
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
                                            .foregroundStyle(GrainyColors.meterAmber)
                                    }
                                    Text(recipe.name)
                                        .font(GrainyTypography.uiTitle)
                                        .foregroundStyle(GrainyColors.ivoryPrimary)
                                }
                                if let fuji = recipe.fujifilmSettings {
                                    Text("\(fuji.filmSimulation.displayName) · \(fuji.dynamicRange.displayLabel) · \(fuji.formattedWBShift)")
                                        .font(GrainyTypography.instrumentSmall)
                                        .foregroundStyle(GrainyColors.meterAmber)
                                } else {
                                    Text("\(Int(recipe.temperature))K · Grain \(Int(recipe.grain * 100))% · Halation \(Int(recipe.halation * 100))%")
                                        .font(GrainyTypography.instrumentSmall)
                                        .foregroundStyle(GrainyColors.etchedSilver)
                                }
                            }
                            Spacer()
                            Button("EDIT") {
                                activeLabRecipe = recipe
                                isLabPresented = true
                            }
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.etchedSilver)
                            .buttonStyle(.plain)

                            Button("SHOOT") {
                                onSelectRecipeForShooting(recipe)
                            }
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.charcoalPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(GrainyColors.ivoryPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                            .buttonStyle(.plain)
                        }
                        .padding(12)
                        .background(GrainyColors.charcoalElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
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
            Text(L10n.t("APP & PRIVACY SETTINGS", vi: "CÀI ĐẶT ỨNG DỤNG & QUYỀN RIÊNG TƯ", language: lang))
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("Language", vi: "Ngôn ngữ", language: lang))
                            .font(GrainyTypography.uiTitle)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                        Text(L10n.t("Switch interface between English and Vietnamese.", vi: "Chuyển ngôn ngữ giao diện giữa Tiếng Việt và Tiếng Anh.", language: lang))
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.etchedSilver)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    Picker(L10n.t("Language", vi: "Ngôn ngữ", language: lang), selection: $store.settings.language) {
                        ForEach(AppLanguage.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 172)
                }
                .padding(GrainySpacing.md)

                divider

                settingToggle(
                    title: L10n.t("Composition Grid (3×3)", vi: "Lưới ô vuông bố cục (3×3)", language: lang),
                    subtitle: L10n.t("Show a 3×3 rule-of-thirds square grid overlay in the live camera viewfinder.", vi: "Hiển thị lưới ô vuông 3×3 trong khung ngắm giúp căn bố cục khi chụp.", language: lang),
                    isOn: $store.settings.showCompositionGrid
                )

                divider

                settingToggle(
                    title: L10n.t("Viewfinder Framelines", vi: "Khung ngắm quang học", language: lang),
                    subtitle: L10n.t("Display camera-specific optical guides and rangefinder corners.", vi: "Hiển thị khung ngắm đặc trưng từng máy ảnh và góc rangefinder.", language: lang),
                    isOn: $store.settings.showFramelines
                )

                divider

                settingToggle(
                    title: L10n.t("Preserve Untouched Originals", vi: "Giữ ảnh gốc nguyên bản", language: lang),
                    subtitle: L10n.t("Keep full-resolution original captures for before/after comparison and Recipe Studio re-edits.", vi: "Lưu bản gốc độ phân giải đầy đủ để so sánh Trước/Sau và chỉnh lại trong Recipe Studio.", language: lang),
                    isOn: $store.settings.saveOriginalPhotos
                )

                divider

                settingToggle(
                    title: L10n.t("Mechanical Shutter Haptics", vi: "Rung phản hồi màn trập", language: lang),
                    subtitle: L10n.t("Tactile feedback on shutter release, exposure dial ticks, and camera swaps.", vi: "Cảm giác rung cơ học khi bấm chụp, xoay vòng EV và đổi máy ảnh.", language: lang),
                    isOn: $store.settings.shutterHapticsEnabled
                )

                divider

                settingToggle(
                    title: L10n.t("Embed Location Metadata", vi: "Lưu vị trí GPS trong ảnh", language: lang),
                    subtitle: L10n.t("Include GPS coordinates in exported photo EXIF.", vi: "Gắn tọa độ GPS vào thông số EXIF khi xuất ảnh.", language: lang),
                    isOn: $store.settings.includeLocationMetadata
                )

                divider

                settingToggle(
                    title: L10n.t("Anonymous Product Analytics", vi: "Phân tích hiệu năng ẩn danh", language: lang),
                    subtitle: L10n.t("Helps improve camera performance and stability. Opt out anytime.", vi: "Giúp cải thiện độ mượt và ổn định của ứng dụng. Có thể tắt bất cứ lúc nào.", language: lang),
                    isOn: Binding(
                        get: { store.settings.analyticsEnabled },
                        set: { viewModel.updateAnalyticsCollection($0) }
                    )
                )

                divider

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("Export Format", vi: "Định dạng xuất ảnh", language: lang))
                            .font(GrainyTypography.uiBody)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                        Text("HEIF preserves wide-gamut Display P3 efficiently.")
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.etchedSilver)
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
                                .foregroundStyle(GrainyColors.ivoryPrimary)
                            Text("Originals: \(ByteCountFormatter.string(fromByteCount: storage.originalBytes, countStyle: .file)) · Simulated: \(ByteCountFormatter.string(fromByteCount: storage.processedBytes, countStyle: .file))")
                                .font(GrainyTypography.uiCaption)
                                .foregroundStyle(GrainyColors.etchedSilver)
                        }
                        Spacer()
                        Text(ByteCountFormatter.string(fromByteCount: storage.totalBytes, countStyle: .file))
                            .font(GrainyTypography.instrumentReadout)
                            .foregroundStyle(GrainyColors.meterAmber)
                    }
                    .padding(GrainySpacing.md)
                }
            }
            .background(GrainyColors.charcoalElevated)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
        }
    }

    private func settingToggle(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(GrainyTypography.uiBody)
                    .foregroundStyle(GrainyColors.ivoryPrimary)
                Text(subtitle)
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.etchedSilver)
            }
        }
        .tint(GrainyColors.meterAmber)
        .padding(GrainySpacing.md)
    }

    private var divider: some View {
        Rectangle()
            .fill(GrainyColors.hairlineDark)
            .frame(height: 0.5)
    }
}
