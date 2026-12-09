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
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                GrainyColors.charcoalPrimary
                    .ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                        editorialHeader
                        photographicTriptych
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
                    .padding(.horizontal, GrainySpacing.lg)
                    .padding(.top, GrainySpacing.sm)
                    .padding(.bottom, 130)
                }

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
                    Button("CLOSE") {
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
            Text(viewModel.context.editorialKicker)
                .font(GrainyTypography.sectionKicker)
                .tracking(1.4)
                .foregroundStyle(GrainyColors.meterAmber)

            Text(viewModel.context.editorialHeadline)
                .font(GrainyTypography.editorialTitle)
                .foregroundStyle(GrainyColors.ivoryPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(viewModel.context.editorialSubheadline)
                .font(GrainyTypography.uiBody)
                .foregroundStyle(GrainyColors.etchedSilver)
                .fixedSize(horizontal: false, vertical: true)
        }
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

    private var craftHighlights: some View {
        VStack(alignment: .leading, spacing: 12) {
            craftRow(
                icon: "camera.aperture",
                title: "Expanding Camera Vault",
                detail: "Collect every upcoming 35mm emulsion, early-2000s CCD compact, experimental optic, and Super 8 / 16mm cinema body."
            )
            craftRow(
                icon: "film.stack",
                title: "24 & 36-Exposure Darkroom Rolls",
                detail: "Seal rolls in Blind Mode until the last exposure and develop full archival 35mm contact sheets."
            )
            craftRow(
                icon: "slider.horizontal.3",
                title: "Unlimited Camera Lab Recipes",
                detail: "Craft, duplicate, and sync unlimited personal film stocks across devices with Sign in with Apple."
            )
            craftRow(
                icon: "arrow.up.right.square",
                title: "Native 12MP–48MP Display P3 Prints",
                detail: "Export full native sensor resolution with zero downscaling and intact EXIF camera provenance."
            )
        }
        .padding(GrainySpacing.md)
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
            Text("ALL-ACCESS MEMBERSHIP")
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
            Text("OR COLLECT INDIVIDUAL CAMERA PACKS")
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
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text(item.title)
                                .font(GrainyTypography.uiTitle)
                                .foregroundStyle(GrainyColors.ivoryPrimary)

                            if isOwned {
                                Text("OWNED")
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
                        }

                        Text(item.subtitle)
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.etchedSilver)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 8)

                    VStack(alignment: .trailing, spacing: 2) {
                        Text(item.displayPrice)
                            .font(GrainyTypography.editorialHeadline)
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? GrainyColors.meterAmber : GrainyColors.ivoryPrimary)
                        Text(item.billingPeriodLabel)
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.etchedSilver)
                            .multilineTextAlignment(.trailing)
                    }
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
                        .tracking(1.0)
                        .foregroundStyle(GrainyColors.charcoalPrimary)
                }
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
            }
        }
        .padding(.horizontal, GrainySpacing.lg)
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
            return "CONTINUE"
        }
        switch selected.kind {
        case .annualSubscription, .monthlySubscription:
            return viewModel.subscriptionState.isProActive
                ? "GRAINY PRO ACTIVE"
                : "START \(selected.title.uppercased())"
        case .cameraPack(let packID):
            return viewModel.isPackOwned(packID)
                ? "PACK OWNED"
                : "UNLOCK \(selected.title.uppercased())"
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
                    Text(viewModel.isRestoring ? "RESTORING…" : "RESTORE PURCHASES")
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
                    Text("MANAGE SUBSCRIPTION")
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
