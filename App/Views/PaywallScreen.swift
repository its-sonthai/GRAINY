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
struct PaywallScreen: View {
    @Bindable var viewModel: PaywallViewModel
    let calibrationViewModel: CalibrationViewModel
    let hapticsEnabled: Bool
    var language: AppLanguage = .english
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var featuredProCameras: [CameraProfile] {
        BuiltInCameraProfiles.fullCollection.filter { !$0.accessTier.isFree }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                GrainyColors.warmBlack
                    .ignoresSafeArea()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 26) {
                        editorialHeader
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
                    .padding(.top, 8)
                    .padding(.bottom, 136)
                }

                stickyPurchaseFooter
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("GRAINY PRO")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(1.6)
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
                .font(GrainyTypography.sectionKicker)
                .tracking(1.3)
                .foregroundStyle(GrainyColors.meterAmber)

            Text(L10n.paywallHeadline(viewModel.context, language: language))
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(GrainyColors.warmWhite)
                .fixedSize(horizontal: false, vertical: true)

            Text(L10n.paywallSubheadline(viewModel.context, language: language))
                .font(GrainyTypography.uiBody)
                .foregroundStyle(GrainyColors.etchedSilver)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Exclusive Camera Shelf Showcase

    private var exclusiveCamerasShowcase: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("EXCLUSIVE CAMERAS INCLUDED (\(featuredProCameras.count))")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(featuredProCameras.prefix(7)) { profile in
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
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(GrainyColors.cream.opacity(0.9))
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
        HStack(spacing: 6) {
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
            ("Cameras", "10 Free", "All 21 Bodies"),
            ("Film Stocks", "10 Free", "All 19 Stocks"),
            ("Simulations", "6 Core", "All 11 Sims"),
            ("Custom Recipes", "Up to 3", "Unlimited + JSON"),
            ("Film Rolls", "12 EXP", "12 / 24 / 36 + Blind"),
            ("Photo Export", "2400px P3", "Native 48MP P3")
        ]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("FREE VS. PRO")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.2)
                    .foregroundStyle(GrainyColors.etchedSilver)
                Spacer()
                Text("FREE")
                    .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(GrainyColors.mutedSilver)
                    .frame(width: 82, alignment: .trailing)
                Text("PRO")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(GrainyColors.meterAmber)
                    .frame(width: 104, alignment: .trailing)
            }

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
                    HStack {
                        Text(row.0)
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.warmWhite)
                        Spacer()
                        Text(row.1)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(GrainyColors.mutedSilver)
                            .frame(width: 82, alignment: .trailing)
                        Text(row.2)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(GrainyColors.meterAmber)
                            .frame(width: 104, alignment: .trailing)
                    }
                    .padding(.vertical, 10)

                    if idx < rows.count - 1 {
                        Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
                    }
                }
            }
        }
    }

    // MARK: - Subscription Plans

    private var subscriptionPlansSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("MEMBERSHIP", vi: "GÓI THÀNH VIÊN", language: language))
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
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
                        .font(GrainyTypography.sectionKicker)
                        .tracking(1.2)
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
                            .font(GrainyTypography.uiTitle)
                            .foregroundStyle(GrainyColors.warmWhite)

                        if isOwned {
                            Text("OWNED")
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(GrainyColors.warmBlack)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(GrainyColors.sageOlive)
                                .clipShape(Capsule())
                        } else if let badge = item.badgeText {
                            Text(badge)
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(GrainyColors.warmBlack)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(GrainyColors.meterAmber)
                                .clipShape(Capsule())
                        }
                    }

                    Text(item.subtitle)
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(item.displayPrice)
                        .font(.system(size: 17, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? GrainyColors.meterAmber : GrainyColors.warmWhite)
                    Text(item.billingPeriodLabel)
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.mutedSilver)
                }
            }
            .padding(14)
            .background(isSelected ? GrainyColors.anodizedMetal : GrainyColors.darkGraphite)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isSelected ? GrainyColors.meterAmber : Color.white.opacity(0.08), lineWidth: isSelected ? 1.25 : 0.6)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Sticky Purchase Footer

    private var stickyPurchaseFooter: some View {
        VStack(spacing: 8) {
            Button {
                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                Task { await viewModel.purchaseSelected() }
            } label: {
                HStack(spacing: 8) {
                    if viewModel.isPurchasing {
                        ProgressView().tint(GrainyColors.warmBlack)
                    }
                    Text(primaryCTALabel)
                        .font(.system(size: 13, weight: .semibold))
                        .tracking(0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)
                        .foregroundStyle(GrainyColors.warmBlack)
                }
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(GrainyColors.warmWhite)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isPurchasing || viewModel.selectedProductID.isEmpty)

            if let selected = viewModel.selectedOffering {
                Text("\(selected.title) · \(selected.displayPrice) \(selected.billingPeriodLabel)")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.mutedSilver)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(
            GrainyColors.warmBlack
                .overlay(alignment: .top) {
                    Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
                }
        )
    }

    private var primaryCTALabel: String {
        guard let selected = viewModel.selectedOffering else {
            return L10n.t("CONTINUE", vi: "TIẾP TỤC", language: language)
        }
        switch selected.kind {
        case .annualSubscription, .monthlySubscription:
            return viewModel.subscriptionState.isProActive
                ? L10n.t("GRAINY PRO ACTIVE", vi: "GRAINY PRO ĐANG HOẠT ĐỘNG", language: language)
                : L10n.t("UNLOCK COLLECTION · \(selected.displayPrice)", vi: "MỞ KHÓA BỘ SƯU TẬP · \(selected.displayPrice)", language: language)
        case .cameraPack(let packID):
            return viewModel.isPackOwned(packID)
                ? L10n.t("PACK OWNED", vi: "ĐÃ SỞ HỮU", language: language)
                : L10n.t("UNLOCK \(selected.title.uppercased())", vi: "MỞ KHÓA \(selected.title.uppercased())", language: language)
        }
    }

    private func statusBanner(_ message: String) -> some View {
        Text(message)
            .font(GrainyTypography.uiCaption)
            .foregroundStyle(GrainyColors.warmWhite)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GrainyColors.darkGraphite)
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var legalAndRestoreFooter: some View {
        VStack(spacing: 10) {
            HStack(spacing: 20) {
                Button {
                    Task { await viewModel.restorePurchases() }
                } label: {
                    Text(viewModel.isRestoring ? "Restoring..." : "Restore Purchases")
                        .font(.system(size: 12))
                        .foregroundStyle(GrainyColors.warmWhite)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isRestoring)

                Button {
                    if let url = URL(string: "https://apps.apple.com/account/subscriptions") {
                        openURL(url)
                    }
                } label: {
                    Text("Manage Subscription")
                        .font(.system(size: 12))
                        .foregroundStyle(GrainyColors.etchedSilver)
                }
                .buttonStyle(.plain)
            }

            Text("Subscriptions renew automatically unless canceled at least 24 hours before the end of the current period in Apple Account Settings.")
                .font(.system(size: 10.5))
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
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(GrainyColors.warmWhite)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color.black.opacity(0.65))
                .clipShape(Capsule())
                .padding(7)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 118)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .task(id: imageData) {
            #if canImport(UIKit)
            decodedImage = imageData.flatMap { UIImage(data: $0) }
            #endif
        }
    }
}
