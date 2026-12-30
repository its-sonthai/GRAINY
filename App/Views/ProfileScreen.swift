import AuthenticationServices
import Foundation
import GrainyCore
import GrainyStorage
import GrainyUI
import SwiftUI
import UniformTypeIdentifiers

/// Minimalist darkroom Profile & Settings:
/// - Clean restrained typography and hairline dividers (zero cluttered settings cards)
/// - Quiet Pro membership invitation and owned miniature camera bag
/// - Saved custom recipes & practical camera preferences including Mechanical Shutter Sound.
struct ProfileScreen: View {
    @Bindable var viewModel: ProfileViewModel
    let hapticsEnabled: Bool
    let onSelectCameraForShooting: (CameraProfile) -> Void
    let onSelectRecipeForShooting: (CameraRecipe) -> Void
    let makeLabViewModel: (CameraRecipe?) -> CameraLabViewModel
    var onOpenPaywall: (PaywallContext) -> Void = { _ in }
    var onMirrorFrontCameraChanged: (Bool) -> Void = { _ in }
    var onImportCubeLUT: (URL) -> Void = { _ in }
    var onSelectActiveLUT: (ImportedCubeLUT?) -> Void = { _ in }
    var onLUTStrengthChanged: (Float) -> Void = { _ in }
    var onDeleteImportedLUT: (ImportedCubeLUT) -> Void = { _ in }
    var onTestProModeChanged: (Bool) -> Void = { _ in }

    @State private var activeLabRecipe: CameraRecipe? = nil
    @State private var isLabPresented: Bool = false
    @State private var isLUTImporterPresented: Bool = false

    private var lang: AppLanguage {
        viewModel.settingsStore.settings.language
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 28) {
                    minimalHeader
                    membershipStrip
                    cameraBagRow
                    savedRecipesSection
                    customLUTSection
                    accountSection
                    preferencesSection
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .preferredColorScheme(.dark)
            .toolbar(.hidden, for: .navigationBar)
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
                    language: lang,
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
            .fileImporter(
                isPresented: $isLUTImporterPresented,
                allowedContentTypes: [.data, .plainText],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let first = urls.first {
                    onImportCubeLUT(first)
                }
            }
        }
    }

    private var minimalHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.account.displayName ?? L10n.t("Profile", vi: "Hồ sơ", language: lang))
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(GrainyColors.warmWhite)

                Text(viewModel.subscriptionState.plan.displayName.uppercased())
                    .font(GrainyTypography.instrumentSmall)
                    .tracking(1.1)
                    .foregroundStyle(viewModel.subscriptionState.isProActive ? GrainyColors.meterAmber : GrainyColors.mutedSilver)
            }
            Spacer()
        }
    }

    // MARK: - Quiet Curated Membership Strip

    private var membershipStrip: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(viewModel.subscriptionState.isProActive
                    ? L10n.t("GRAINY PRO COLLECTION", vi: "BỘ SƯU TẬP GRAINY PRO", language: lang)
                    : L10n.t("COLLECTOR'S EDITION", vi: "PHIÊN BẢN SƯU TẦM", language: lang))
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.2)
                    .foregroundStyle(GrainyColors.meterAmber)
                Spacer()
                if !viewModel.subscriptionState.isProActive {
                    Button {
                        Task { await viewModel.restorePurchases() }
                    } label: {
                        Text(L10n.t("Restore", vi: "Khôi phục", language: lang))
                            .font(.system(size: 12))
                            .foregroundStyle(GrainyColors.etchedSilver)
                    }
                    .buttonStyle(.plain)
                }
            }

            Text(L10n.t(
                "Unlock all 21 camera bodies, 19 film stocks, 11 Fujifilm-inspired simulations, unlimited recipes, and full native Display P3 exports.",
                vi: "Mở khóa đủ 21 máy ảnh, 19 cuộn phim, 11 giả lập Fujifilm, công thức không giới hạn và xuất ảnh độ phân giải gốc Display P3.",
                language: lang
            ))
            .font(GrainyTypography.uiCaption)
            .foregroundStyle(GrainyColors.cream.opacity(0.8))
            .fixedSize(horizontal: false, vertical: true)

            Button {
                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                onOpenPaywall(.generalMembership)
            } label: {
                Text(viewModel.subscriptionState.isProActive
                    ? L10n.t("VIEW MEMBERSHIP", vi: "XEM GÓI PRO", language: lang)
                    : L10n.t("EXPLORE GRAINY PRO", vi: "KHÁM PHÁ GRAINY PRO", language: lang))
                    .font(.system(size: 12, weight: .semibold))
                    .tracking(0.9)
                    .foregroundStyle(GrainyColors.warmBlack)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(GrainyColors.warmWhite)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(GrainyColors.darkGraphite)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Miniature Camera Bag Row

    private var cameraBagRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("MY CAMERAS (\(viewModel.ownedCameras.count))", vi: "MÁY ẢNH CỦA TÔI (\(viewModel.ownedCameras.count))", language: lang))
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(viewModel.ownedCameras) { profile in
                        DazzCameraTile(
                            profile: profile,
                            isSelected: false,
                            isLocked: !viewModel.subscriptionState.canAccess(profile.accessTier),
                            bodyWidth: 68,
                            bodyHeight: 50
                        ) {
                            onSelectCameraForShooting(profile)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Saved Custom Recipes

    private var savedRecipesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.t("SAVED RECIPES (\(viewModel.savedRecipes.count))", vi: "CÔNG THỨC ĐÃ LƯU (\(viewModel.savedRecipes.count))", language: lang))
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.2)
                    .foregroundStyle(GrainyColors.etchedSilver)
                Spacer()
                Button {
                    activeLabRecipe = nil
                    isLabPresented = true
                } label: {
                    Text("+ NEW")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.meterAmber)
                }
                .buttonStyle(.plain)
            }

            if viewModel.savedRecipes.isEmpty {
                Text("Custom Fujifilm-inspired recipes you create appear here for instant camera loading.")
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.mutedSilver)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(viewModel.savedRecipes.enumerated()), id: \.element.id) { idx, recipe in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(recipe.name)
                                    .font(GrainyTypography.uiTitle)
                                    .foregroundStyle(GrainyColors.warmWhite)
                                if let fuji = recipe.fujifilmSettings {
                                    Text("\(fuji.filmSimulation.displayName) · \(fuji.dynamicRange.displayLabel)")
                                        .font(GrainyTypography.instrumentSmall)
                                        .foregroundStyle(GrainyColors.etchedSilver)
                                }
                            }
                            Spacer()
                            Button("Edit") {
                                activeLabRecipe = recipe
                                isLabPresented = true
                            }
                            .font(.system(size: 12))
                            .foregroundStyle(GrainyColors.etchedSilver)
                            .padding(.trailing, 8)
                            .buttonStyle(.plain)

                            Button("Shoot") {
                                onSelectRecipeForShooting(recipe)
                            }
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(GrainyColors.warmBlack)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(GrainyColors.warmWhite)
                            .clipShape(Capsule())
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 11)

                        if idx < viewModel.savedRecipes.count - 1 {
                            Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 3D .cube LUT Library

    private var customLUTSection: some View {
        @Bindable var store = viewModel.settingsStore
        let luts = store.settings.importedLUTs

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.t("3D .CUBE LUT LIBRARY (\(luts.count))", vi: "THƯ VIỆN 3D LUT .CUBE (\(luts.count))", language: lang))
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.2)
                    .foregroundStyle(GrainyColors.etchedSilver)
                Spacer()
                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    isLUTImporterPresented = true
                } label: {
                    Text(L10n.t("+ IMPORT .CUBE", vi: "+ NHẬP .CUBE", language: lang))
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.meterAmber)
                }
                .buttonStyle(.plain)
            }

            if luts.isEmpty {
                Text(L10n.t(
                    "Import standard 3D .cube LUT files (17³ / 33³ / 64³) to apply real-time Metal color grading on top of any camera.",
                    vi: "Nhập tệp 3D LUT .cube tiêu chuẩn (17³ / 33³ / 64³) để áp màu thời gian thực bằng Metal GPU trên mọi máy ảnh.",
                    language: lang
                ))
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.mutedSilver)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(luts.enumerated()), id: \.element.id) { idx, lut in
                        let isActive = store.settings.activeLUTID == lut.id
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(lut.name)
                                    .font(GrainyTypography.uiTitle)
                                    .foregroundStyle(GrainyColors.warmWhite)
                                Text("\(lut.gridSize)³ 3D LUT")
                                    .font(GrainyTypography.instrumentSmall)
                                    .foregroundStyle(GrainyColors.etchedSilver)
                            }
                            Spacer()
                            Button(isActive ? L10n.t("Active", vi: "Đang bật", language: lang) : L10n.t("Use", vi: "Dùng", language: lang)) {
                                GrainyHaptics.dialTick(enabled: hapticsEnabled)
                                onSelectActiveLUT(isActive ? nil : lut)
                            }
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(isActive ? GrainyColors.warmBlack : GrainyColors.warmWhite)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(isActive ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                            .clipShape(Capsule())
                            .buttonStyle(.plain)

                            Button {
                                onDeleteImportedLUT(lut)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 13))
                                    .foregroundStyle(GrainyColors.mutedSilver)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 10)

                        if idx < luts.count - 1 {
                            hairline
                        }
                    }

                    if store.settings.activeLUTID != nil {
                        hairline
                        HStack(spacing: 12) {
                            Text(L10n.t("LUT Intensity", vi: "Cường độ LUT", language: lang))
                                .font(GrainyTypography.uiCaption)
                                .foregroundStyle(GrainyColors.etchedSilver)
                            Slider(
                                value: Binding(
                                    get: { Double(store.settings.activeLUTStrength) },
                                    set: { onLUTStrengthChanged(Float($0)) }
                                ),
                                in: 0.0...1.0
                            )
                            .tint(GrainyColors.meterAmber)
                            Text("\(Int((store.settings.activeLUTStrength * 100).rounded()))%")
                                .font(GrainyTypography.instrumentSmall)
                                .monospacedDigit()
                                .foregroundStyle(GrainyColors.warmWhite)
                                .frame(width: 38, alignment: .trailing)
                        }
                        .padding(.top, 10)
                    }
                }
            }
        }
    }

    // MARK: - Cloud Recipe Sync / Apple Sign-In

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CLOUD BACKUP")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            if viewModel.account.isAnonymous {
                Text("Sign in with Apple to sync custom recipes across devices. Photographs remain private on this iPhone.")
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.mutedSilver)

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
                .frame(height: 44)
                .clipShape(Capsule())
            } else {
                if let email = viewModel.account.email {
                    Text(email)
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.warmWhite)
                }

                HStack(spacing: 12) {
                    Button {
                        Task { await viewModel.syncRecipesWithCloud() }
                    } label: {
                        Text(viewModel.isSyncingCloud ? "SYNCING..." : "SYNC RECIPES")
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.warmBlack)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(GrainyColors.warmWhite)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.isSyncingCloud)

                    Button("Sign Out") {
                        Task { await viewModel.signOut() }
                    }
                    .font(.system(size: 12.5))
                    .foregroundStyle(GrainyColors.etchedSilver)
                    .buttonStyle(.plain)

                    Spacer()

                    Button("Delete Cloud Data") {
                        viewModel.isDeleteAccountConfirmPresented = true
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(GrainyColors.safelightCrimson)
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Minimalist Preferences List (Hairline-Separated Rows)

    private var preferencesSection: some View {
        @Bindable var store = viewModel.settingsStore

        return VStack(alignment: .leading, spacing: 8) {
            Text(L10n.t("CAMERA & APP PREFERENCES", vi: "TÙY CHỈNH MÁY ẢNH & ỨNG DỤNG", language: lang))
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            VStack(spacing: 0) {
                HStack {
                    Text(L10n.t("Language", vi: "Ngôn ngữ", language: lang))
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.warmWhite)
                    Spacer()
                    Picker("Language", selection: $store.settings.language) {
                        ForEach(AppLanguage.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 168)
                }
                .padding(.vertical, 12)

                hairline

                preferenceToggle(
                    title: L10n.t("Premium Test Mode (Unlock All Pro)", vi: "Chế độ Test Pro (Mở khóa toàn bộ)", language: lang),
                    isOn: Binding(
                        get: { store.settings.testProUnlocked },
                        set: { onTestProModeChanged($0) }
                    )
                )

                hairline

                preferenceToggle(
                    title: L10n.t("Mechanical Shutter Sound", vi: "Âm thanh màn trập", language: lang),
                    isOn: $store.settings.shutterSoundEnabled
                )

                hairline

                preferenceToggle(
                    title: L10n.t("Shutter & Dial Haptics", vi: "Rung phản hồi cơ học", language: lang),
                    isOn: $store.settings.shutterHapticsEnabled
                )

                hairline

                preferenceToggle(
                    title: L10n.t("Viewfinder Framelines", vi: "Khung ngắm quang học", language: lang),
                    isOn: $store.settings.showFramelines
                )

                hairline

                preferenceToggle(
                    title: L10n.t("Composition Grid (3×3)", vi: "Lưới bố cục (3×3)", language: lang),
                    isOn: $store.settings.showCompositionGrid
                )

                hairline

                preferenceToggle(
                    title: L10n.t("Mirror Front Camera", vi: "Lật gương camera trước", language: lang),
                    isOn: Binding(
                        get: { store.settings.mirrorFrontCamera },
                        set: { onMirrorFrontCameraChanged($0) }
                    )
                )

                hairline

                preferenceToggle(
                    title: L10n.t("Live Photo Capture", vi: "Chụp ảnh động (Live Photo)", language: lang),
                    isOn: $store.settings.livePhotoEnabled
                )

                hairline

                HStack {
                    Text(L10n.t("Date Stamp Format", vi: "Định dạng dấu ngày", language: lang))
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.warmWhite)
                    Spacer()
                    Picker("Date Format", selection: $store.settings.dateStampFormat) {
                        ForEach(DateStampFormat.allCases) { format in
                            Text(format.displayLabel).tag(format)
                        }
                    }
                    .tint(GrainyColors.meterAmber)
                }
                .padding(.vertical, 10)

                hairline

                HStack {
                    Text(L10n.t("Date Stamp Corner", vi: "Vị trí dấu ngày", language: lang))
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.warmWhite)
                    Spacer()
                    Picker("Date Position", selection: $store.settings.dateStampPosition) {
                        ForEach(DateStampPosition.allCases) { pos in
                            Text(pos.displayLabel).tag(pos)
                        }
                    }
                    .tint(GrainyColors.meterAmber)
                }
                .padding(.vertical, 10)

                hairline

                Text(L10n.t("RETAIN SETTINGS PER CAMERA", vi: "GIỮ CÀI ĐẶT THEO TỪNG MÁY", language: lang))
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.meterAmber)
                    .padding(.top, 14)
                    .padding(.bottom, 4)

                preferenceToggle(
                    title: L10n.t("Retain Exposure (EV)", vi: "Giữ bù sáng EV", language: lang),
                    isOn: $store.settings.retainExposure
                )

                hairline

                preferenceToggle(
                    title: L10n.t("Retain Lens Attachment", vi: "Giữ ống kính gắn ngoài", language: lang),
                    isOn: $store.settings.retainLensAttachment
                )

                hairline

                preferenceToggle(
                    title: L10n.t("Retain Instant Frame", vi: "Giữ khung Polaroid", language: lang),
                    isOn: $store.settings.retainInstantFrame
                )

                hairline

                preferenceToggle(
                    title: L10n.t("Retain Hardware White Balance", vi: "Giữ khóa cân bằng trắng", language: lang),
                    isOn: $store.settings.retainWhiteBalance
                )

                hairline

                preferenceToggle(
                    title: L10n.t("Preserve Untouched Originals", vi: "Giữ ảnh gốc nguyên bản", language: lang),
                    isOn: $store.settings.saveOriginalPhotos
                )

                hairline

                preferenceToggle(
                    title: L10n.t("Embed Location Metadata", vi: "Lưu tọa độ GPS", language: lang),
                    isOn: $store.settings.includeLocationMetadata
                )

                hairline

                preferenceToggle(
                    title: L10n.t("Anonymous Analytics", vi: "Phân tích ẩn danh", language: lang),
                    isOn: Binding(
                        get: { store.settings.analyticsEnabled },
                        set: { viewModel.updateAnalyticsCollection($0) }
                    )
                )

                hairline

                HStack {
                    Text(L10n.t("Export Format", vi: "Định dạng ảnh", language: lang))
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.warmWhite)
                    Spacer()
                    Picker("Export Format", selection: $store.settings.exportFormat) {
                        ForEach(ExportFormat.allCases) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 120)
                }
                .padding(.vertical, 12)

                if let storage = viewModel.storageSummary {
                    hairline
                    HStack {
                        Text("Local Photo Vault")
                            .font(GrainyTypography.uiBody)
                            .foregroundStyle(GrainyColors.warmWhite)
                        Spacer()
                        Text(ByteCountFormatter.string(fromByteCount: storage.totalBytes, countStyle: .file))
                            .font(GrainyTypography.instrumentReadout)
                            .foregroundStyle(GrainyColors.etchedSilver)
                    }
                    .padding(.vertical, 12)
                }
            }
        }
    }

    private func preferenceToggle(title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .font(GrainyTypography.uiBody)
            .foregroundStyle(GrainyColors.warmWhite)
            .tint(GrainyColors.meterAmber)
            .padding(.vertical, 11)
    }

    private var hairline: some View {
        Rectangle()
            .fill(GrainyColors.hairlineSubtle)
            .frame(height: 0.5)
    }
}
