import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Brand-first visual film stock filter categories matching classic film makers & experimental lab stocks.
public enum FilmBrandFilter: String, CaseIterable, Identifiable, Hashable, Sendable {
    case all = "All"
    case kodak = "Kodak"
    case fujifilm = "Fujifilm"
    case cinestill = "CineStill"
    case ilford = "Ilford"
    case experimental = "Experimental"

    public var id: String { rawValue }

    public func matches(_ stock: FilmStock) -> Bool {
        switch self {
        case .all:
            return true
        case .kodak:
            return stock.name.localizedCaseInsensitiveContains("Kodak")
        case .fujifilm:
            return stock.name.localizedCaseInsensitiveContains("Fujifilm")
        case .cinestill:
            return stock.name.localizedCaseInsensitiveContains("CineStill")
        case .ilford:
            return stock.name.localizedCaseInsensitiveContains("Ilford")
        case .experimental:
            return stock.category == .experimental
        }
    }
}

/// Visual, contextual bottom sheet for selecting and previewing film stocks directly from the shooting screen.
/// Displays 35mm film canisters, live GPU sample photographs, ISO markings, brand tabs, and 1-tap loading.
struct FilmSelectorSheet: View {
    let filmStocks: [FilmStock]
    let activeFilmStockID: String?
    let activeCamera: CameraProfile
    let activeFilmRoll: FilmRoll?
    let subscriptionState: SubscriptionState
    let calibrationViewModel: CalibrationViewModel
    let hapticsEnabled: Bool
    let onSelectNative: () -> Void
    let onSelectFreestyle: (FilmStock) -> Void
    let onLoadAsRoll: (FilmStock) -> Void
    let onOpenRollManager: () -> Void
    let onOpenPaywall: (PaywallContext) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedBrand: FilmBrandFilter = .all
    @State private var previewedStock: FilmStock? = nil

    private var filteredStocks: [FilmStock] {
        filmStocks.filter { selectedBrand.matches($0) }
    }

    private var highlightedStock: FilmStock? {
        previewedStock
            ?? filmStocks.first(where: { $0.id == activeFilmStockID })
            ?? filteredStocks.first
    }

    private let gridColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let stock = highlightedStock {
                    liveFilmPreviewHeader(stock)
                }

                brandCategoryStrip
                    .padding(.top, 12)
                    .padding(.bottom, 10)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        if let roll = activeFilmRoll {
                            activeRollBanner(roll)
                        }

                        // Camera Native quick option
                        Button {
                            GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                            onSelectNative()
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "camera.aperture")
                                    .font(.system(size: 16, weight: .light))
                                    .foregroundStyle(GrainyColors.meterAmber)
                                    .frame(width: 38, height: 38)
                                    .background(GrainyColors.darkGraphite)
                                    .clipShape(Circle())

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Camera Native Emulsion")
                                        .font(GrainyTypography.uiTitle)
                                        .foregroundStyle(GrainyColors.warmWhite)
                                    Text("Shoot \(activeCamera.displayName) with its calibrated factory look")
                                        .font(GrainyTypography.uiCaption)
                                        .foregroundStyle(GrainyColors.etchedSilver)
                                }

                                Spacer()

                                if activeFilmStockID == nil {
                                    Text("ACTIVE")
                                        .font(GrainyTypography.instrumentSmall)
                                        .foregroundStyle(GrainyColors.meterAmber)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)

                        Rectangle()
                            .fill(GrainyColors.hairlineSubtle)
                            .frame(height: 0.5)

                        LazyVGrid(columns: gridColumns, spacing: 12) {
                            ForEach(filteredStocks) { stock in
                                filmVisualGridTile(stock)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .navigationTitle("Film Stocks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(GrainyColors.warmBlack, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Rolls") {
                        onOpenRollManager()
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(GrainyColors.etchedSilver)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }
            .task {
                await calibrationViewModel.loadFilmStockPreviewsIfNeeded()
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Live Selected Film Preview Header

    private func liveFilmPreviewHeader(_ stock: FilmStock) -> some View {
        let isLocked = !subscriptionState.canAccessFilmStock(stock)

        return VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                GrainyColors.darkGraphite

                #if canImport(UIKit)
                if let data = calibrationViewModel.filmStockImagesByID[stock.id],
                   let img = UIImage(data: data) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(
                        colors: [GrainyColors.fromHex(stock.canisterHex).opacity(0.45), GrainyColors.warmBlack],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
                #endif

                LinearGradient(
                    colors: [Color.clear, GrainyColors.warmBlack.opacity(0.88)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                HStack(alignment: .bottom, spacing: 14) {
                    FilmCanisterIllustrationView(stock: stock, compact: true)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(stock.name)
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(GrainyColors.warmWhite)
                            if isLocked {
                                DazzPremiumIndicator(compact: false)
                            }
                        }

                        Text("\(stock.isoLabel) · \(stock.category.displayName) · \(stock.grainNote)")
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.cream.opacity(0.85))
                            .lineLimit(1)

                        Text(stock.shortDescription)
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.etchedSilver)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .frame(height: 164)
            .clipped()

            HStack(spacing: 10) {
                if isLocked {
                    Button {
                        onOpenPaywall(.lockedFilmStock(stockName: stock.name))
                    } label: {
                        Text("UNLOCK \(stock.name.uppercased())")
                            .font(GrainyTypography.cameraPlate)
                            .tracking(0.8)
                            .foregroundStyle(GrainyColors.warmBlack)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(GrainyColors.meterAmber)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                        onSelectFreestyle(stock)
                        dismiss()
                    } label: {
                        Text("USE FILM")
                            .font(GrainyTypography.cameraPlate)
                            .tracking(0.8)
                            .foregroundStyle(GrainyColors.warmBlack)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(GrainyColors.warmWhite)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        GrainyHaptics.shutterRelease(style: .slrMechanical, enabled: hapticsEnabled)
                        onLoadAsRoll(stock)
                        dismiss()
                    } label: {
                        Text("LOAD \(stock.defaultExposures.displayLabel) ROLL")
                            .font(GrainyTypography.instrumentSmall)
                            .tracking(0.6)
                            .foregroundStyle(GrainyColors.warmWhite)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 11)
                            .background(GrainyColors.darkGraphite)
                            .overlay(Capsule().strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(GrainyColors.charcoalPrimary)
        }
    }

    // MARK: - Brand Category Tabs

    private var brandCategoryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(FilmBrandFilter.allCases) { brand in
                    let selected = selectedBrand == brand
                    Button {
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        withAnimation(.easeInOut(duration: 0.16)) {
                            selectedBrand = brand
                        }
                    } label: {
                        Text(brand.rawValue)
                            .font(.system(size: 12, weight: selected ? .semibold : .regular))
                            .foregroundStyle(selected ? GrainyColors.warmBlack : GrainyColors.etchedSilver)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 6.5)
                            .background(selected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func activeRollBanner(_ roll: FilmRoll) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "film")
                .foregroundStyle(GrainyColors.meterAmber)
            VStack(alignment: .leading, spacing: 2) {
                Text("LOADED ROLL · \(roll.filmStockName ?? roll.title)")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.warmWhite)
                Text("\(roll.remainingExposures) of \(roll.capacity.rawValue) frames left")
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.etchedSilver)
            }
            Spacer()
            Button("MANAGE") {
                onOpenRollManager()
            }
            .font(GrainyTypography.instrumentSmall)
            .foregroundStyle(GrainyColors.meterAmber)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(GrainyColors.darkGraphite)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Visual Film Stock Grid Tile

    private func filmVisualGridTile(_ stock: FilmStock) -> some View {
        let isPreviewed = highlightedStock?.id == stock.id
        let isActiveInCamera = activeFilmStockID == stock.id
        let isLocked = !subscriptionState.canAccessFilmStock(stock)

        return Button {
            GrainyHaptics.dialTick(enabled: hapticsEnabled)
            withAnimation(.easeInOut(duration: 0.18)) {
                previewedStock = stock
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .bottomLeading) {
                    GrainyColors.darkGraphite

                    #if canImport(UIKit)
                    if let data = calibrationViewModel.filmStockImagesByID[stock.id],
                       let img = UIImage(data: data) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Rectangle()
                            .fill(GrainyColors.fromHex(stock.canisterHex).opacity(0.32))
                    }
                    #endif

                    LinearGradient(
                        colors: [Color.clear, Color.black.opacity(0.75)],
                        startPoint: .center,
                        endPoint: .bottom
                    )

                    HStack(alignment: .bottom) {
                        FilmCanisterIllustrationView(stock: stock, compact: true)
                            .scaleEffect(0.76, anchor: .bottomLeading)

                        Spacer()

                        VStack(alignment: .trailing, spacing: 4) {
                            if isLocked {
                                DazzPremiumIndicator(compact: false)
                            } else if isActiveInCamera {
                                Text("IN CAM")
                                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                                    .foregroundStyle(GrainyColors.warmBlack)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(GrainyColors.warmWhite)
                                    .clipShape(Capsule())
                            }

                            Text(stock.isoLabel)
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(GrainyColors.warmWhite)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(Color.black.opacity(0.65))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(8)
                }
                .frame(height: 112)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(
                            isPreviewed ? GrainyColors.warmWhite : Color.white.opacity(0.08),
                            lineWidth: isPreviewed ? 1.5 : 0.6
                        )
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(stock.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(GrainyColors.warmWhite)
                        .lineLimit(1)
                    Text(stock.category.displayName)
                        .font(.system(size: 10.5))
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
