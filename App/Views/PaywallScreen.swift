import Foundation
import GrainyCameraCatalog
import GrainyCore
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Editorial, photography-first GRAINY Pro & Camera Pack paywall communicating
/// analog craft, print-grade resolution, and darkroom workflows rather than generic SaaS checklists.
struct PaywallScreen: View {
    @Bindable var viewModel: PaywallViewModel
    let calibrationViewModel: CalibrationViewModel
    let hapticsEnabled: Bool
    var language: AppLanguage = .english
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                GrainyColors.charcoalPrimary
                    .ignoresSafeArea()

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                        editorialHeader
                        photographicTriptych
                        freeVsProComparisonTable
                        craftHighlights
                        subscriptionPlansSection
                        cameraPacksSection

                        if let status = viewModel.statusMessage {
                            statusBanner(status)
                        }

                        if !viewModel.isStoreConfigured {
                            sandboxNoticeCard
                        }

                        legalAndRestoreFooter
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, GrainySpacing.md)
                    .padding(.top, GrainySpacing.sm)
                    .padding(.bottom, 136)
                }
                .scrollBounceBehavior(.basedOnSize)

                stickyPurchaseFooter
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("GRAINY PRO")
                        .font(GrainyTypography.cameraPlate)
                        .tracking(1.4)
                        .foregroundStyle(GrainyColors.meterAmber)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("CLOSE", vi: "ĐÓNG", language: language)) {
                        dismiss()
                    }
                    .font(GrainyTypography.instrumentSmall)
                    .tracking(0.8)
                    .foregroundStyle(GrainyColors.ivoryPrimary)
                }
            }
            .toolbarBackground(GrainyColors.charcoalPrimary, for: .navigationBar)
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

    // MARK: - Masthead & Real GPU Lookbook Triptych

    private var editorialHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.paywallKicker(viewModel.context, language: language))
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.meterAmber)
                .fixedSize(horizontal: false, vertical: true)

            Text(L10n.paywallHeadline(viewModel.context, language: language))
                .font(GrainyTypography.editorialTitle)
                .foregroundStyle(GrainyColors.ivoryPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            Text(L10n.paywallSubheadline(viewModel.context, language: language))
                .font(GrainyTypography.uiBody)
                .foregroundStyle(GrainyColors.etchedSilver)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var photographicTriptych: some View {
        HStack(spacing: 8) {
            triptychTile(cameraID: LaunchCameraID.milkAndCream, label: "MC-200", accent: "#D8CFC0")
            triptychTile(cameraID: LaunchCameraID.goldenSummer, label: "GS-400", accent: "#C27A33")
            triptychTile(cameraID: LaunchCameraID.nightSnapshot, label: "NS-800", accent: "#A63A2E")
        }
    }

    private func triptychTile(cameraID: String, label: String, accent: String) -> some View {
        PaywallPreviewTile(
            imageData: calibrationViewModel.simulatedImagesByCameraID[cameraID],
            stockLabel: label,
            accentHex: accent
        )
    }

    private var freeVsProComparisonTable: some View {
        let rows: [(String, String, String)] = [
            ("Cameras", "9 Free Bodies", "All 21 Bodies"),
            ("Film Stocks", "9 Free Stocks", "All 19 Stocks"),
            ("Simulations", "6 Core Sims", "All 11 Sims"),
            ("Custom Recipes", "Up to 3", "Unlimited + JSON"),
            ("Film Rolls", "12 EXP", "12 / 24 / 36 + Blind"),
            ("Photo Export", "2400px · No Mark", "Native 48MP P3")
        ]

        return VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("FREE VS. GRAINY PRO", vi: "SO SÁNH MIỄN PHÍ & GRAINY PRO", language: language))
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            VStack(spacing: 0) {
                HStack {
                    Text("FEATURE")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("FREE")
                        .frame(width: 92, alignment: .center)
                    Text("PRO")
                        .foregroundStyle(GrainyColors.meterAmber)
                        .frame(width: 98, alignment: .trailing)
                }
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(GrainyColors.etchedSilver)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(GrainyColors.anodizedMetal)

                ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
                    HStack {
                        Text(row.0)
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(row.1)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(GrainyColors.etchedSilver)
                            .multilineTextAlignment(.center)
                            .frame(width: 92, alignment: .center)
                        Text(row.2)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(GrainyColors.meterAmber)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 98, alignment: .trailing)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)

                    if idx < rows.count - 1 {
                        Rectangle().fill(GrainyColors.hairlineDark).frame(height: 0.5)
                    }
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

    private var craftHighlights: some View {
        VStack(alignment: .leading, spacing: 12) {
            craftRow(
                icon: "camera.aperture",
                title: L10n.t("Expanding Camera Vault", vi: "Kho máy ảnh liên tục mở rộng", language: language),
                detail: L10n.t(
                    "Collect every upcoming 35mm emulsion, early-2000s CCD compact, experimental optic, and Super 8 / 16mm cinema body.",
                    vi: "Sở hữu toàn bộ máy phim 35mm, máy CCD thập niên 2000, ống kính thử nghiệm và máy quay Super 8 / 16mm.",
                    language: language
                )
            )
            craftRow(
                icon: "film.stack",
                title: L10n.t("24 & 36-Exposure Darkroom Rolls", vi: "Cuộn phim 24 & 36 tấm Khóa Buồng Tối", language: language),
                detail: L10n.t(
                    "Seal rolls in Blind Mode until the last exposure and develop full archival 35mm contact sheets.",
                    vi: "Niêm phong ảnh trong cuộn phim tới tấm cuối rồi tráng thành tờ ảnh contact sheet 35mm.",
                    language: language
                )
            )
            craftRow(
                icon: "slider.horizontal.3",
                title: L10n.t("Unlimited Camera Lab Recipes", vi: "Công thức Camera Lab không giới hạn", language: language),
                detail: L10n.t(
                    "Craft, duplicate, and sync unlimited personal film stocks across devices with Sign in with Apple.",
                    vi: "Tùy chỉnh, nhân bản và đồng bộ không giới hạn công thức phim cá nhân qua Apple ID.",
                    language: language
                )
            )
            craftRow(
                icon: "arrow.up.right.square",
                title: L10n.t("Native 12MP–48MP Display P3 Prints", vi: "Xuất ảnh gốc 12MP–48MP Display P3", language: language),
                detail: L10n.t(
                    "Export full native sensor resolution with zero downscaling and intact EXIF camera provenance.",
                    vi: "Xuất nguyên độ phân giải cảm biến gốc không nén nhỏ, giữ nguyên thông số EXIF máy ảnh.",
                    language: language
                )
            )
        }
        .padding(GrainySpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    private func craftRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(GrainyColors.meterAmber)
                .frame(width: 24, height: 24)
                .background(GrainyColors.charcoalPrimary)
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(GrainyTypography.uiTitle)
                    .foregroundStyle(GrainyColors.ivoryPrimary)
                Text(detail)
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.etchedSilver)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Subscription Plans (Annual & Monthly)

    private var subscriptionPlansSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("ALL-ACCESS MEMBERSHIP", vi: "GÓI THÀNH VIÊN TOÀN QUYỀN", language: language))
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
                    .frame(maxWidth: .infinity, minHeight: 80)
            }
        }
    }

    // MARK: - Individual Camera Packs

    private var cameraPacksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.t("OR COLLECT INDIVIDUAL CAMERA PACKS", vi: "HOẶC MUA LẺ TỪNG GÓI MÁY ẢNH", language: language))
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            if let packs = viewModel.offerings?.cameraPacks {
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

    private func planCard(item: MonetizationOfferingItem, isOwned: Bool) -> some View {
        let isSelected = viewModel.selectedProductID == item.id

        return Button {
            GrainyHaptics.dialTick(enabled: hapticsEnabled)
            viewModel.selectProduct(item.id)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                // Dedicated top badge row prevents horizontal overflow on narrow iPhone screens.
                if isOwned {
                    Text(L10n.t("OWNED", vi: "ĐÃ SỞ HỮU", language: language))
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.charcoalPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(GrainyColors.sageOlive)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                } else if let badge = item.badgeText {
                    Text(badge)
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.charcoalPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(GrainyColors.meterAmber)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                }

                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(GrainyTypography.uiTitle)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(item.subtitle)
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.etchedSilver)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(item.displayPrice)
                            .font(GrainyTypography.editorialHeadline)
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? GrainyColors.meterAmber : GrainyColors.ivoryPrimary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        Text(item.billingPeriodLabel)
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.etchedSilver)
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(minWidth: 74, alignment: .trailing)
                }
            }
            .padding(GrainySpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isSelected ? GrainyColors.anodizedMetal : GrainyColors.charcoalElevated)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                    .strokeBorder(
                        isSelected ? GrainyColors.meterAmber : GrainyColors.hairlineDark,
                        lineWidth: isSelected ? 1.5 : 0.75
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.title), \(item.displayPrice) \(item.billingPeriodLabel)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Sticky Purchase CTA & Legal Footer

    private var stickyPurchaseFooter: some View {
        VStack(spacing: 8) {
            Button {
                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                Task { await viewModel.purchaseSelected() }
            } label: {
                HStack(spacing: 8) {
                    if viewModel.isPurchasing {
                        ProgressView()
                            .tint(GrainyColors.charcoalPrimary)
                    }
                    Text(primaryCTALabel)
                        .font(GrainyTypography.cameraPlate)
                        .tracking(0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(GrainyColors.charcoalPrimary)
                }
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(GrainyColors.ivoryPrimary)
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            }
            .buttonStyle(.plain)
            .disabled(viewModel.isPurchasing || viewModel.selectedProductID.isEmpty)

            if let selected = viewModel.selectedOffering {
                Text("\(selected.title) · \(selected.displayPrice) \(selected.billingPeriodLabel)")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.etchedSilver)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, GrainySpacing.md)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(
            GrainyColors.charcoalPrimary
                .overlay(alignment: .top) {
                    Rectangle().fill(GrainyColors.hairlineDark).frame(height: 0.75)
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
                : L10n.t("START \(selected.title.uppercased())", vi: "ĐĂNG KÝ \(selected.title.uppercased())", language: language)
        case .cameraPack(let packID):
            return viewModel.isPackOwned(packID)
                ? L10n.t("PACK OWNED", vi: "ĐÃ SỞ HỮU GÓI NÀY", language: language)
                : L10n.t("UNLOCK \(selected.title.uppercased())", vi: "MỞ KHÓA \(selected.title.uppercased())", language: language)
        }
    }

    private var sandboxNoticeCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("REVENUECAT STOREKIT CONFIGURATION")
                .font(GrainyTypography.instrumentSmall)
                .tracking(0.9)
                .foregroundStyle(GrainyColors.meterAmber)
            Text("Showing editorial preview pricing. Add GRAINY_REVENUECAT_PUBLIC_KEY in Config/Secrets.xcconfig and link the RevenueCat iOS SDK in Xcode to enable live App Store Sandbox purchases and receipt validation.")
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.etchedSilver)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(GrainySpacing.md)
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(GrainyColors.meterAmber.opacity(0.35), lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    private func statusBanner(_ message: String) -> some View {
        Text(message)
            .font(GrainyTypography.uiCaption)
            .foregroundStyle(GrainyColors.ivoryPrimary)
            .padding(GrainySpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GrainyColors.anodizedMetal)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                    .strokeBorder(GrainyColors.meterAmber.opacity(0.6), lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    private var legalAndRestoreFooter: some View {
        VStack(spacing: 10) {
            HStack(spacing: 18) {
                Button {
                    Task { await viewModel.restorePurchases() }
                } label: {
                    Text(viewModel.isRestoring
                        ? L10n.t("RESTORING…", vi: "ĐANG KHÔI PHỤC…", language: language)
                        : L10n.t("RESTORE PURCHASES", vi: "KHÔI PHỤC GIAO DỊCH", language: language))
                        .font(GrainyTypography.instrumentSmall)
                        .tracking(0.8)
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isRestoring)

                Button {
                    if let url = URL(string: "https://apps.apple.com/account/subscriptions") {
                        openURL(url)
                    }
                } label: {
                    Text(L10n.t("MANAGE SUBSCRIPTION", vi: "QUẢN LÝ GÓI ĐĂNG KÝ", language: language))
                        .font(GrainyTypography.instrumentSmall)
                        .tracking(0.8)
                        .foregroundStyle(GrainyColors.etchedSilver)
                }
                .buttonStyle(.plain)
            }

            Text("Subscriptions renew automatically unless canceled at least 24 hours before the end of the current billing period in Apple Account Settings. Individual camera packs are one-time non-consumable unlocks.")
                .font(.system(size: 11))
                .foregroundStyle(GrainyColors.etchedSilver.opacity(0.75))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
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
            GrainyColors.charcoalElevated

            #if canImport(UIKit)
            if let decodedImage {
                Image(uiImage: decodedImage)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(GrainyColors.fromHex(accentHex).opacity(0.28))
            }
            #else
            Rectangle()
                .fill(GrainyColors.fromHex(accentHex).opacity(0.28))
            #endif

            Text(stockLabel)
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(GrainyColors.ivoryPrimary)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(GrainyColors.charcoalPrimary.opacity(0.72))
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .padding(6)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 112)
        .clipped()
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
        .task(id: imageData) {
            #if canImport(UIKit)
            decodedImage = imageData.flatMap { UIImage(data: $0) }
            #endif
        }
    }
}
