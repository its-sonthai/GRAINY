import Foundation
import GrainyCameraCatalog
import GrainyCore
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Curated Collector's Collection upgrade screen designed to feel like unlocking
/// an exclusive shelf of vintage & Fujifilm-inspired cameras rather than a generic SaaS paywall.
/// Uses strictly SF Pro (`design: .default`) with `.monospacedDigit()` for clean Vietnamese & English rendering
/// and `.safeAreaInset(edge: .bottom)` so scrolling down to every section is completely effortless.
struct PaywallScreen: View {
    @Bindable var viewModel: PaywallViewModel
    let calibrationViewModel: CalibrationViewModel
    let hapticsEnabled: Bool
    var language: AppLanguage = .english
    var onUnlockTestPro: (() async -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var featuredProCameras: [CameraProfile] {
        BuiltInCameraProfiles.fullCollection.filter { !$0.accessTier.isFree }
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    editorialHeader
                    if viewModel.subscriptionState.isProActive {
                        activeProBanner
                    }
                    exclusiveCamerasShowcase
                    photographicTriptych
                    freeVsProComparison
                    subscriptionPlansSection
                    cameraPacksSection

                    if let status = viewModel.statusMessage {
                        statusBanner(status)
                    }

                    legalAndRestoreFooter
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                stickyPurchaseFooter
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("GRAINY PRO")
                        .font(.system(size: 12, weight: .semibold, design: .default))
                        .tracking(0.8)
                        .foregroundStyle(GrainyColors.meterAmber)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(GrainyColors.etchedSilver)
                            .frame(width: 30, height: 30)
                            .background(GrainyColors.darkGraphite)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }
            }
            .toolbarBackground(GrainyColors.warmBlack, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .preferredColorScheme(.dark)
            .task {
                await viewModel.onAppear()
                if calibrationViewModel.simulatedImagesByCameraID.isEmpty {
                    await calibrationViewModel.loadCurrentScene()
                }
            }
            .onChange(of: viewModel.didCompletePurchase) { _, completed in
                if completed {
                    GrainyHaptics.shutterRelease(style: .slrMechanical, enabled: hapticsEnabled)
                }
            }
        }
    }

    // MARK: - Editorial Header

    private var editorialHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.paywallKicker(viewModel.context, language: language))
                .font(.system(size: 11.5, weight: .semibold, design: .default))
                .tracking(language == .vietnamese ? 0.3 : 1.0)
                .foregroundStyle(GrainyColors.meterAmber)

            Text(L10n.paywallHeadline(viewModel.context, language: language))
                .font(.system(size: 24, weight: .semibold, design: .default))
                .foregroundStyle(GrainyColors.warmWhite)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            Text(L10n.paywallSubheadline(viewModel.context, language: language))
                .font(.system(size: 14, weight: .regular, design: .default))
                .foregroundStyle(GrainyColors.etchedSilver)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var activeProBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 20))
                .foregroundStyle(GrainyColors.meterAmber)

            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t("GRAINY Pro Unlocked", vi: "GRAINY Pro đã được mở khóa", language: language))
                    .font(.system(size: 14, weight: .semibold, design: .default))
                    .foregroundStyle(GrainyColors.warmWhite)
                Text(L10n.t(
                    "All 21 cameras, 19 film stocks, 11 simulations, unlimited recipes & native exports are active.",
                    vi: "Đầy đủ 21 máy ảnh, 19 cuộn phim, 11 giả lập, công thức không giới hạn và xuất ảnh gốc đang hoạt động.",
                    language: language
                ))
                .font(.system(size: 12, weight: .regular, design: .default))
                .foregroundStyle(GrainyColors.etchedSilver)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GrainyColors.darkGraphite)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(GrainyColors.meterAmber.opacity(0.45), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Exclusive Camera Shelf Showcase

    private var exclusiveCamerasShowcase: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t(
                "EXCLUSIVE CAMERAS INCLUDED (\(featuredProCameras.count))",
                vi: "BỘ MÁY ẢNH ĐỘC QUYỀN (\(featuredProCameras.count))",
                language: language
            ))
            .font(.system(size: 11, weight: .semibold, design: .default))
            .tracking(language == .vietnamese ? 0.2 : 0.9)
            .foregroundStyle(GrainyColors.etchedSilver)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(featuredProCameras.prefix(8)) { profile in
                        VStack(spacing: 7) {
                            CameraBodyIllustrationView(
                                style: profile.experience.bodyStyle,
                                accentHex: profile.experience.accentHex,
                                focalLengthMM: profile.experience.focalLengthHintMM,
                                badgeCode: profile.experience.filmStockCode,
                                compact: true
                            )
                            .frame(width: 78, height: 56)

                            Text(profile.displayName)
                                .font(.system(size: 11, weight: .medium, design: .default))
                                .foregroundStyle(GrainyColors.cream.opacity(0.92))
                                .lineLimit(1)
                        }
                        .frame(width: 92)
                    }
                }
                .padding(.vertical, 6)
            }
        }
    }

    // MARK: - Live GPU Sample Triptych

    private var photographicTriptych: some View {
        HStack(spacing: 8) {
            PaywallPreviewTile(
                imageData: calibrationViewModel.simulatedImagesByCameraID[ExtendedCameraID.xProRange] ?? calibrationViewModel.simulatedImagesByCameraID[LaunchCameraID.milkAndCream],
                stockLabel: "X-PRO",
                accentHex: "#C9853B"
            )
            PaywallPreviewTile(
                imageData: calibrationViewModel.simulatedImagesByCameraID[ExtendedCameraID.mediumFormat6x6] ?? calibrationViewModel.simulatedImagesByCameraID[LaunchCameraID.goldenSummer],
                stockLabel: "6×6 TLR",
                accentHex: "#B87A3E"
            )
            PaywallPreviewTile(
                imageData: calibrationViewModel.simulatedImagesByCameraID[ExtendedCameraID.cinema16mm] ?? calibrationViewModel.simulatedImagesByCameraID[LaunchCameraID.nightSnapshot],
                stockLabel: "16MM",
                accentHex: "#A63A2E"
            )
        }
    }

    // MARK: - Truthful Free vs Pro Summary

    private var freeVsProComparison: some View {
        let rows: [(String, String, String)] = [
            (
                L10n.t("Cameras", vi: "Máy ảnh", language: language),
                L10n.t("10 Free", vi: "10 miễn phí", language: language),
                L10n.t("All 21 Bodies", vi: "Đủ 21 máy", language: language)
            ),
            (
                L10n.t("Film Stocks", vi: "Cuộn phim", language: language),
                L10n.t("10 Free", vi: "10 miễn phí", language: language),
                L10n.t("All 19 Stocks", vi: "Đủ 19 cuộn", language: language)
            ),
            (
                L10n.t("Simulations", vi: "Giả lập màu", language: language),
                L10n.t("6 Core", vi: "6 cơ bản", language: language),
                L10n.t("All 11 Sims", vi: "Đủ 11 màu", language: language)
            ),
            (
                L10n.t("Custom Recipes", vi: "Công thức riêng", language: language),
                L10n.t("Up to 3", vi: "Tối đa 3", language: language),
                L10n.t("Unlimited + JSON", vi: "Không giới hạn", language: language)
            ),
            (
                L10n.t("Film Rolls", vi: "Cuộn chụp", language: language),
                "12 EXP",
                L10n.t("12 / 24 / 36 + Blind", vi: "12 / 24 / 36 + Blind", language: language)
            ),
            (
                L10n.t("Photo Export", vi: "Xuất ảnh", language: language),
                "2400px P3",
                L10n.t("Native 48MP P3", vi: "Gốc 48MP P3", language: language)
            )
        ]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(L10n.t("FREE VS. PRO", vi: "SO SÁNH MIỄN PHÍ & PRO", language: language))
                    .font(.system(size: 11, weight: .semibold, design: .default))
                    .tracking(language == .vietnamese ? 0.2 : 0.9)
                    .foregroundStyle(GrainyColors.etchedSilver)
                Spacer()
                Text(L10n.t("FREE", vi: "MIỄN PHÍ", language: language))
                    .font(.system(size: 10, weight: .medium, design: .default))
                    .foregroundStyle(GrainyColors.mutedSilver)
                    .frame(width: 78, alignment: .trailing)
                Text("PRO")
                    .font(.system(size: 10, weight: .semibold, design: .default))
                    .foregroundStyle(GrainyColors.meterAmber)
                    .frame(width: 106, alignment: .trailing)
            }

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
                    HStack {
                        Text(row.0)
                            .font(.system(size: 13, weight: .regular, design: .default))
                            .foregroundStyle(GrainyColors.warmWhite)
                        Spacer()
                        Text(row.1)
                            .font(.system(size: 11.5, weight: .regular, design: .default).monospacedDigit())
                            .foregroundStyle(GrainyColors.mutedSilver)
                            .frame(width: 78, alignment: .trailing)
                        Text(row.2)
                            .font(.system(size: 11.5, weight: .semibold, design: .default).monospacedDigit())
                            .foregroundStyle(GrainyColors.meterAmber)
                            .frame(width: 106, alignment: .trailing)
                    }
                    .padding(.vertical, 11)

                    if idx < rows.count - 1 {
                        Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
                    }
                }
            }
            .padding(.horizontal, 14)
            .background(GrainyColors.darkGraphite)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: - Subscription Plans

    private var subscriptionPlansSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("MEMBERSHIP", vi: "GÓI THÀNH VIÊN", language: language))
                .font(.system(size: 11, weight: .semibold, design: .default))
                .tracking(language == .vietnamese ? 0.2 : 0.9)
                .foregroundStyle(GrainyColors.etchedSilver)

            if let subscriptions = viewModel.offerings?.subscriptions {
                ForEach(subscriptions) { item in
                    planCard(item: item, isOwned: viewModel.subscriptionState.isProActive)
                }
            } else {
                ProgressView()
                    .tint(GrainyColors.meterAmber)
                    .frame(maxWidth: .infinity, minHeight: 70)
            }
        }
    }

    private var cameraPacksSection: some View {
        Group {
            if let packs = viewModel.offerings?.cameraPacks, !packs.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L10n.t("INDIVIDUAL PACKS", vi: "GÓI MÁY ẢNH LẺ", language: language))
                        .font(.system(size: 11, weight: .semibold, design: .default))
                        .tracking(language == .vietnamese ? 0.2 : 0.9)
                        .foregroundStyle(GrainyColors.etchedSilver)

                    ForEach(packs) { item in
                        let owned: Bool = {
                            if case .cameraPack(let packID) = item.kind {
                                return viewModel.isPackOwned(packID)
                            }
                            return false
                        }()
                        planCard(item: item, isOwned: owned)
                    }
                }
            }
        }
    }

    private func planCard(item: MonetizationOfferingItem, isOwned: Bool) -> some View {
        let isSelected = viewModel.selectedProductID == item.id

        return Button {
            GrainyHaptics.dialTick(enabled: hapticsEnabled)
            viewModel.selectProduct(item.id)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(.system(size: 15, weight: .semibold, design: .default))
                            .foregroundStyle(GrainyColors.warmWhite)

                        if isOwned {
                            Text(L10n.t("ACTIVE", vi: "ĐANG BẬT", language: language))
                                .font(.system(size: 9.5, weight: .bold, design: .default))
                                .foregroundStyle(GrainyColors.warmBlack)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(GrainyColors.sageOlive)
                                .clipShape(Capsule())
                        } else if let badge = item.badgeText {
                            Text(badge)
                                .font(.system(size: 9.5, weight: .bold, design: .default))
                                .foregroundStyle(GrainyColors.warmBlack)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(GrainyColors.meterAmber)
                                .clipShape(Capsule())
                        }
                    }

                    Text(item.subtitle)
                        .font(.system(size: 12.5, weight: .regular, design: .default))
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(item.displayPrice)
                        .font(.system(size: 17, weight: .semibold, design: .default).monospacedDigit())
                        .foregroundStyle(isSelected ? GrainyColors.meterAmber : GrainyColors.warmWhite)
                    Text(item.billingPeriodLabel)
                        .font(.system(size: 11, weight: .regular, design: .default))
                        .foregroundStyle(GrainyColors.mutedSilver)
                }
            }
            .padding(14)
            .background(isSelected ? GrainyColors.anodizedMetal : GrainyColors.darkGraphite)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(isSelected ? GrainyColors.meterAmber : Color.white.opacity(0.08), lineWidth: isSelected ? 1.25 : 0.6)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Sticky Purchase Footer

    private var stickyPurchaseFooter: some View {
        VStack(spacing: 8) {
            if !viewModel.subscriptionState.isProActive, let onUnlockTestPro {
                Button {
                    GrainyHaptics.shutterRelease(style: .slrMechanical, enabled: hapticsEnabled)
                    Task {
                        await onUnlockTestPro()
                        await viewModel.onAppear()
                        dismiss()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.open.fill")
                            .font(.system(size: 13, weight: .semibold))
                        Text(L10n.t("UNLOCK ALL PRO FREE (TEST MODE)", vi: "MỞ KHÓA TOÀN BỘ PRO (CHẾ ĐỘ TEST)", language: language))
                            .font(.system(size: 13.5, weight: .semibold, design: .default))
                            .lineLimit(1)
                            .minimumScaleFactor(0.84)
                    }
                    .foregroundStyle(GrainyColors.warmBlack)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(GrainyColors.meterAmber)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            Button {
                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                if viewModel.subscriptionState.isProActive {
                    dismiss()
                } else {
                    Task { await viewModel.purchaseSelected() }
                }
            } label: {
                HStack(spacing: 8) {
                    if viewModel.isPurchasing {
                        ProgressView().tint(GrainyColors.warmBlack)
                    }
                    Text(primaryCTALabel)
                        .font(.system(size: 13.5, weight: .semibold, design: .default))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .foregroundStyle(GrainyColors.warmBlack)
                }
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(GrainyColors.warmWhite)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isPurchasing || (!viewModel.subscriptionState.isProActive && viewModel.selectedProductID.isEmpty))

            if let selected = viewModel.selectedOffering {
                Text("\(selected.title) · \(selected.displayPrice) \(selected.billingPeriodLabel)")
                    .font(.system(size: 11, weight: .regular, design: .default).monospacedDigit())
                    .foregroundStyle(GrainyColors.mutedSilver)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(
            GrainyColors.warmBlack
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) {
                    Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
                }
        )
    }

    private var primaryCTALabel: String {
        if viewModel.subscriptionState.isProActive {
            return L10n.t("CONTINUE SHOOTING WITH PRO", vi: "TIẾP TỤC CHỤP VỚI GRAINY PRO", language: language)
        }
        guard let selected = viewModel.selectedOffering else {
            return L10n.t("CONTINUE", vi: "TIẾP TỤC", language: language)
        }
        switch selected.kind {
        case .annualSubscription, .monthlySubscription:
            return L10n.t("UNLOCK COLLECTION · \(selected.displayPrice)", vi: "MỞ KHÓA BỘ SƯU TẬP · \(selected.displayPrice)", language: language)
        case .cameraPack(let packID):
            return viewModel.isPackOwned(packID)
                ? L10n.t("PACK OWNED", vi: "ĐÃ SỞ HỮU", language: language)
                : L10n.t("UNLOCK \(selected.title.uppercased())", vi: "MỞ KHÓA \(selected.title)", language: language)
        }
    }

    private func statusBanner(_ message: String) -> some View {
        Text(message)
            .font(.system(size: 12.5, weight: .regular, design: .default))
            .foregroundStyle(GrainyColors.warmWhite)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GrainyColors.darkGraphite)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var legalAndRestoreFooter: some View {
        VStack(spacing: 10) {
            HStack(spacing: 20) {
                Button {
                    Task { await viewModel.restorePurchases() }
                } label: {
                    Text(viewModel.isRestoring
                        ? L10n.t("Restoring...", vi: "Đang khôi phục...", language: language)
                        : L10n.t("Restore Purchases", vi: "Khôi phục giao dịch", language: language))
                        .font(.system(size: 12.5, weight: .medium, design: .default))
                        .foregroundStyle(GrainyColors.warmWhite)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isRestoring)

                Button {
                    if let url = URL(string: "https://apps.apple.com/account/subscriptions") {
                        openURL(url)
                    }
                } label: {
                    Text(L10n.t("Manage Subscription", vi: "Quản lý gói đăng ký", language: language))
                        .font(.system(size: 12.5, weight: .regular, design: .default))
                        .foregroundStyle(GrainyColors.etchedSilver)
                }
                .buttonStyle(.plain)
            }

            Text(L10n.t(
                "Subscriptions renew automatically unless canceled at least 24 hours before the end of the current period in Apple Account Settings.",
                vi: "Gói đăng ký tự động gia hạn trừ khi bạn hủy ít nhất 24 giờ trước khi kết thúc chu kỳ hiện tại trong Cài đặt tài khoản Apple.",
                language: language
            ))
            .font(.system(size: 11, weight: .regular, design: .default))
            .foregroundStyle(GrainyColors.mutedSilver)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct PaywallPreviewTile: View {
    let imageData: Data?
    let stockLabel: String
    let accentHex: String

    #if canImport(UIKit)
    @State private var decodedImage: UIImage? = nil
    #endif

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            GrainyColors.darkGraphite

            #if canImport(UIKit)
            if let decodedImage {
                Image(uiImage: decodedImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle().fill(GrainyColors.fromHex(accentHex).opacity(0.28))
            }
            #else
            Rectangle().fill(GrainyColors.fromHex(accentHex).opacity(0.28))
            #endif

            Text(stockLabel)
                .font(.system(size: 10, weight: .semibold, design: .default))
                .foregroundStyle(GrainyColors.warmWhite)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.65))
                .clipShape(Capsule())
                .padding(7)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 118)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .task(id: imageData) {
            #if canImport(UIKit)
            decodedImage = imageData.flatMap { UIImage(data: $0) }
            #endif
        }
    }
}
