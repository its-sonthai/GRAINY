import Foundation
import GrainyCamera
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

    public func localizedTitle(language: AppLanguage) -> String {
        switch (self, language) {
        case (.all, .vietnamese): "Tất cả"
        case (.experimental, .vietnamese): "Thử nghiệm"
        default: rawValue
        }
    }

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

/// Redesigned analog film selector combining:
/// 1. Real-time 60fps Metal live camera preview (`LIVE CAM`) + curated real online sample photography (`SAMPLE`)
/// 2. Live inline color tuning sliders (EV, Temp, Contrast, Saturation, Grain, Fade) so every tweak updates the live camera immediately
/// 3. Visual 2-column gallery of real graded sample photographs & authentic 35mm film canister cards.
struct FilmSelectorSheet: View {
    let filmStocks: [FilmStock]
    let activeFilmStockID: String?
    let activeCamera: CameraProfile
    let activeFilmRoll: FilmRoll?
    let subscriptionState: SubscriptionState
    let calibrationViewModel: CalibrationViewModel
    let hapticsEnabled: Bool
    var liveFrameStore: LiveFrameStore? = nil
    var isLiveCameraAvailable: Bool = false
    var language: AppLanguage = .english
    let onSelectNative: () -> Void
    let onSelectFreestyle: (FilmStock) -> Void
    let onLoadAsRoll: (FilmStock) -> Void
    var onApplyTunedFilmStock: ((FilmStock, CameraRecipe) -> Void)? = nil
    let onOpenRollManager: () -> Void
    let onOpenPaywall: (PaywallContext) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedBrand: FilmBrandFilter = .all
    @State private var previewedStock: FilmStock? = nil
    @State private var useLiveCameraPreview: Bool = true
    @State private var isTuningExpanded: Bool = false
    @State private var hasModifiedColor: Bool = false
    @State private var tuneEV: Double = 0.0
    @State private var tuneTemp: Double = 5500.0
    @State private var tuneContrast: Double = 1.0
    @State private var tuneSaturation: Double = 1.0
    @State private var tuneGrain: Double = 0.25
    @State private var tuneFade: Double = 0.03
    @State private var didCommitSelection: Bool = false
    @State private var priorSnapshot: (profile: CameraProfile?, stock: FilmStock?, recipe: CameraRecipe?, isNormalMode: Bool)? = nil

    private var canShowLiveCamera: Bool {
        liveFrameStore != nil && isLiveCameraAvailable
    }

    private var filteredStocks: [FilmStock] {
        filmStocks.filter { selectedBrand.matches($0) }
    }

    private var highlightedStock: FilmStock? {
        previewedStock
            ?? filmStocks.first(where: { $0.id == activeFilmStockID })
            ?? filteredStocks.first
    }

    private let gridColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let stock = highlightedStock {
                    heroPreviewAndActionBar(stock)
                }

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        if isTuningExpanded, let stock = highlightedStock {
                            liveColorTuningDrawer(for: stock)
                                .transition(.opacity)
                        }

                        brandCategoryStrip

                        if let roll = activeFilmRoll {
                            activeRollBanner(roll)
                        }

                        // Camera Native quick option
                        Button {
                            GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                            didCommitSelection = true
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
                                    Text(L10n.t("Camera Native Emulsion", vi: "Màu nguyên bản của thân máy", language: language))
                                        .font(.system(size: 14, weight: .medium, design: .default))
                                        .foregroundStyle(GrainyColors.warmWhite)
                                    Text(L10n.t(
                                        "Shoot \(activeCamera.displayName) with its calibrated factory look",
                                        vi: "Chụp bằng màu hiệu chuẩn mặc định của \(activeCamera.displayName)",
                                        language: language
                                    ))
                                    .font(.system(size: 12, weight: .regular, design: .default))
                                    .foregroundStyle(GrainyColors.etchedSilver)
                                    .lineLimit(1)
                                }

                                Spacer()

                                if activeFilmStockID == nil {
                                    Text(L10n.t("ACTIVE", vi: "ĐANG DÙNG", language: language))
                                        .font(.system(size: 10.5, weight: .semibold, design: .default))
                                        .foregroundStyle(GrainyColors.meterAmber)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)

                        Rectangle()
                            .fill(GrainyColors.hairlineSubtle)
                            .frame(height: 0.5)

                        LazyVGrid(columns: gridColumns, spacing: 14) {
                            ForEach(filteredStocks) { stock in
                                filmVisualGridTile(stock)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
            }
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .navigationTitle(L10n.t("Film Stocks", vi: "Chọn cuộn phim", language: language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(GrainyColors.warmBlack, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Rolls", vi: "Cuộn chụp", language: language)) {
                        onOpenRollManager()
                    }
                    .font(.system(size: 14, weight: .regular, design: .default))
                    .foregroundStyle(GrainyColors.etchedSilver)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("Done", vi: "Xong", language: language)) { dismiss() }
                        .font(.system(size: 14, weight: .semibold, design: .default))
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }
            .onAppear {
                useLiveCameraPreview = canShowLiveCamera
                if let store = liveFrameStore, priorSnapshot == nil {
                    let snap = store.snapshot()
                    priorSnapshot = (snap.activeProfile, snap.activeFilmStock, snap.activeRecipe, snap.isNormalMode)
                }
                if let stock = highlightedStock {
                    seedTuningValues(from: stock)
                    pushLivePreview(for: stock)
                }
            }
            .onDisappear {
                if !didCommitSelection, let store = liveFrameStore, let prior = priorSnapshot {
                    store.updateNormalMode(prior.isNormalMode)
                    if let prof = prior.profile {
                        store.updateActiveProfile(prof)
                    }
                    store.updateActiveFilmStock(prior.stock)
                    store.updateActiveRecipe(prior.recipe)
                }
            }
            .task {
                await calibrationViewModel.loadFilmStockPreviewsIfNeeded()
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Top Live Camera / Graded Sample Hero + Compact Action Row

    private func heroPreviewAndActionBar(_ stock: FilmStock) -> some View {
        let isLocked = !subscriptionState.canAccessFilmStock(stock)

        return VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                GrainyColors.darkGraphite

                if useLiveCameraPreview, let store = liveFrameStore, canShowLiveCamera {
                    #if canImport(UIKit)
                    MetalCameraPreviewView(frameStore: store)
                        .allowsHitTesting(false)
                    #endif
                } else {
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
                }

                LinearGradient(
                    colors: [Color.clear, Color.black.opacity(0.25), GrainyColors.warmBlack.opacity(0.90)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)

                HStack(alignment: .bottom, spacing: 12) {
                    FilmCanisterIllustrationView(stock: stock, compact: true)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(stock.name)
                                .font(.system(size: 17, weight: .semibold, design: .default))
                                .foregroundStyle(GrainyColors.warmWhite)
                            if isLocked {
                                DazzPremiumIndicator(compact: false)
                            }
                        }

                        Text("\(stock.isoLabel) · \(stock.category.displayName) · \(stock.grainNote)")
                            .font(.system(size: 11, weight: .medium, design: .default).monospacedDigit())
                            .foregroundStyle(GrainyColors.cream.opacity(0.88))
                            .lineLimit(1)

                        Text(stock.shortDescription)
                            .font(.system(size: 12, weight: .regular, design: .default))
                            .foregroundStyle(GrainyColors.etchedSilver)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 4)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
            .frame(height: 214)
            .frame(maxWidth: .infinity)
            .clipped()
            .overlay(alignment: .topLeading) {
                if useLiveCameraPreview && canShowLiveCamera {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(GrainyColors.safelightCrimson)
                            .frame(width: 6, height: 6)
                        Text(L10n.t("LIVE CAM", vi: "CAM TRỰC TIẾP", language: language))
                            .font(.system(size: 10, weight: .semibold, design: .default))
                            .foregroundStyle(GrainyColors.warmWhite)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.62))
                    .clipShape(Capsule())
                    .padding(10)
                }
            }
            .overlay(alignment: .topTrailing) {
                if canShowLiveCamera {
                    HStack(spacing: 4) {
                        modeToggleChip(
                            title: L10n.t("Live", vi: "Cam thật", language: language),
                            active: useLiveCameraPreview
                        ) {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            useLiveCameraPreview = true
                            pushLivePreview(for: stock)
                        }
                        modeToggleChip(
                            title: L10n.t("Sample", vi: "Ảnh mẫu", language: language),
                            active: !useLiveCameraPreview
                        ) {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            useLiveCameraPreview = false
                        }
                    }
                    .padding(3)
                    .background(Color.black.opacity(0.64))
                    .clipShape(Capsule())
                    .padding(10)
                }
            }

            // Action strip: Use Film · Load Roll · Live Color Tune toggle
            HStack(spacing: 8) {
                if isLocked {
                    Button {
                        onOpenPaywall(.lockedFilmStock(stockName: stock.name))
                    } label: {
                        Text(L10n.t("UNLOCK \(stock.name.uppercased())", vi: "MỞ KHÓA \(stock.name)", language: language))
                            .font(.system(size: 13, weight: .semibold, design: .default))
                            .foregroundStyle(GrainyColors.warmBlack)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(GrainyColors.meterAmber)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                        didCommitSelection = true
                        if hasModifiedColor, let onApplyTunedFilmStock {
                            onApplyTunedFilmStock(stock, makeTunedRecipe(for: stock))
                        } else {
                            onSelectFreestyle(stock)
                        }
                        dismiss()
                    } label: {
                        Text(hasModifiedColor
                            ? L10n.t("APPLY TUNED FILM", vi: "ÁP DỤNG MÀU ĐÃ CHỈNH", language: language)
                            : L10n.t("USE FILM", vi: "DÙNG PHIM NÀY", language: language))
                            .font(.system(size: 12.5, weight: .semibold, design: .default))
                            .lineLimit(1)
                            .minimumScaleFactor(0.84)
                            .foregroundStyle(GrainyColors.warmBlack)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(GrainyColors.warmWhite)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        GrainyHaptics.shutterRelease(style: .slrMechanical, enabled: hapticsEnabled)
                        didCommitSelection = true
                        onLoadAsRoll(stock)
                        dismiss()
                    } label: {
                        Text(L10n.t("ROLL \(stock.defaultExposures.displayLabel)", vi: "CUỘN \(stock.defaultExposures.displayLabel)", language: language))
                            .font(.system(size: 11.5, weight: .medium, design: .default).monospacedDigit())
                            .foregroundStyle(GrainyColors.warmWhite)
                            .padding(.horizontal, 12)
                            .frame(height: 40)
                            .background(GrainyColors.darkGraphite)
                            .overlay(Capsule().strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isTuningExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 12.5, weight: .medium))
                            Text(L10n.t("Tune", vi: "Chỉnh", language: language))
                                .font(.system(size: 12, weight: .semibold, design: .default))
                        }
                        .foregroundStyle(isTuningExpanded || hasModifiedColor ? GrainyColors.warmBlack : GrainyColors.warmWhite)
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(isTuningExpanded || hasModifiedColor ? GrainyColors.meterAmber : GrainyColors.darkGraphite)
                        .overlay(Capsule().strokeBorder(GrainyColors.hairlineDark, lineWidth: isTuningExpanded ? 0 : 0.75))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(GrainyColors.charcoalPrimary)
            .overlay(alignment: .bottom) {
                Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
            }
        }
    }

    private func modeToggleChip(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: active ? .semibold : .medium, design: .default))
                .foregroundStyle(active ? GrainyColors.warmBlack : GrainyColors.warmWhite.opacity(0.88))
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(active ? GrainyColors.warmWhite : Color.clear)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Inline Real-Time Color Tuning Panel

    private func liveColorTuningDrawer(for stock: FilmStock) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(L10n.t("LIVE FILM COLOR TUNING", vi: "CHỈNH MÀU TRỰC TIẾP TRÊN CAM", language: language))
                    .font(.system(size: 11, weight: .semibold, design: .default))
                    .foregroundStyle(GrainyColors.meterAmber)
                Spacer()
                if hasModifiedColor {
                    Button(L10n.t("Reset", vi: "Đặt lại", language: language)) {
                        GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                        seedTuningValues(from: stock)
                        pushLivePreview(for: stock)
                    }
                    .font(.system(size: 12, weight: .medium, design: .default))
                    .foregroundStyle(GrainyColors.etchedSilver)
                    .buttonStyle(.plain)
                }
            }

            MechanicalDialSlider(
                title: L10n.t("Exposure", vi: "Bù sáng EV", language: language),
                value: Binding(get: { tuneEV }, set: { tuneEV = $0; onTuningChanged(for: stock) }),
                range: -2.0...2.0,
                step: 0.1,
                defaultValue: Double(stock.toneResponse.exposureEV),
                unitSuffix: "EV",
                isDark: true,
                hapticsEnabled: hapticsEnabled
            )

            MechanicalDialSlider(
                title: L10n.t("Temperature", vi: "Nhiệt độ màu", language: language),
                value: Binding(get: { tuneTemp }, set: { tuneTemp = $0; onTuningChanged(for: stock) }),
                range: 3200...8000,
                step: 50,
                defaultValue: Double(stock.colorScience.whiteBalanceKelvin),
                unitSuffix: "K",
                isDark: true,
                hapticsEnabled: hapticsEnabled
            )

            MechanicalDialSlider(
                title: L10n.t("Contrast", vi: "Tương phản", language: language),
                value: Binding(get: { tuneContrast }, set: { tuneContrast = $0; onTuningChanged(for: stock) }),
                range: 0.6...1.55,
                step: 0.05,
                defaultValue: Double(stock.toneResponse.contrast),
                unitSuffix: "×",
                isDark: true,
                hapticsEnabled: hapticsEnabled
            )

            MechanicalDialSlider(
                title: L10n.t("Saturation", vi: "Độ bão hòa", language: language),
                value: Binding(get: { tuneSaturation }, set: { tuneSaturation = $0; onTuningChanged(for: stock) }),
                range: 0.0...1.8,
                step: 0.05,
                defaultValue: Double(stock.colorScience.saturation),
                unitSuffix: "×",
                isDark: true,
                hapticsEnabled: hapticsEnabled
            )

            MechanicalDialSlider(
                title: L10n.t("Film Grain", vi: "Hạt phim", language: language),
                value: Binding(get: { tuneGrain }, set: { tuneGrain = $0; onTuningChanged(for: stock) }),
                range: 0.0...1.0,
                step: 0.02,
                defaultValue: Double(stock.texture.filmGrainIntensity),
                unitSuffix: "",
                isDark: true,
                hapticsEnabled: hapticsEnabled
            )

            MechanicalDialSlider(
                title: L10n.t("Matte Fade", vi: "Độ mờ phim", language: language),
                value: Binding(get: { tuneFade }, set: { tuneFade = $0; onTuningChanged(for: stock) }),
                range: 0.0...0.25,
                step: 0.01,
                defaultValue: Double(stock.toneResponse.fadeBlackPoint),
                unitSuffix: "",
                isDark: true,
                hapticsEnabled: hapticsEnabled
            )
        }
        .padding(14)
        .background(GrainyColors.darkGraphite)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(GrainyColors.meterAmber.opacity(0.28), lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                        Text(brand.localizedTitle(language: language))
                            .font(.system(size: 12.5, weight: selected ? .semibold : .medium, design: .default))
                            .foregroundStyle(selected ? GrainyColors.warmBlack : GrainyColors.etchedSilver)
                            .padding(.horizontal, 14)
                            .frame(height: 32)
                            .background(selected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func activeRollBanner(_ roll: FilmRoll) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "film")
                .foregroundStyle(GrainyColors.meterAmber)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t("LOADED ROLL · \(roll.filmStockName ?? roll.title)", vi: "CUỘN ĐANG LẮP · \(roll.filmStockName ?? roll.title)", language: language))
                    .font(.system(size: 11.5, weight: .semibold, design: .default))
                    .foregroundStyle(GrainyColors.warmWhite)
                Text(L10n.t(
                    "\(roll.remainingExposures) of \(roll.capacity.rawValue) frames left",
                    vi: "Còn \(roll.remainingExposures) / \(roll.capacity.rawValue) tấm",
                    language: language
                ))
                .font(.system(size: 11.5, weight: .regular, design: .default).monospacedDigit())
                .foregroundStyle(GrainyColors.etchedSilver)
            }
            Spacer()
            Button(L10n.t("Manage", vi: "Quản lý", language: language)) {
                onOpenRollManager()
            }
            .font(.system(size: 12, weight: .semibold, design: .default))
            .foregroundStyle(GrainyColors.meterAmber)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(GrainyColors.darkGraphite)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Visual Film Stock Photography Card

    private func filmVisualGridTile(_ stock: FilmStock) -> some View {
        let isPreviewed = highlightedStock?.id == stock.id
        let isActiveInCamera = activeFilmStockID == stock.id
        let isLocked = !subscriptionState.canAccessFilmStock(stock)

        return Button {
            GrainyHaptics.dialTick(enabled: hapticsEnabled)
            withAnimation(.easeInOut(duration: 0.16)) {
                previewedStock = stock
                seedTuningValues(from: stock)
                pushLivePreview(for: stock)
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
                        colors: [Color.clear, Color.black.opacity(0.18), Color.black.opacity(0.78)],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    HStack(alignment: .bottom) {
                        FilmCanisterIllustrationView(stock: stock, compact: true)
                            .scaleEffect(0.78, anchor: .bottomLeading)

                        Spacer()

                        VStack(alignment: .trailing, spacing: 4) {
                            if isLocked {
                                DazzPremiumIndicator(compact: false)
                            } else if isActiveInCamera {
                                Text(L10n.t("ACTIVE", vi: "ĐANG BẬT", language: language))
                                    .font(.system(size: 8.5, weight: .bold, design: .default))
                                    .foregroundStyle(GrainyColors.warmBlack)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(GrainyColors.warmWhite)
                                    .clipShape(Capsule())
                            }

                            Text(stock.isoLabel)
                                .font(.system(size: 9.5, weight: .semibold, design: .default).monospacedDigit())
                                .foregroundStyle(GrainyColors.warmWhite)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.black.opacity(0.65))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(8)
                }
                .frame(height: 132)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isPreviewed ? GrainyColors.warmWhite : Color.white.opacity(0.08),
                            lineWidth: isPreviewed ? 1.75 : 0.6
                        )
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(stock.name)
                        .font(.system(size: 13.5, weight: .semibold, design: .default))
                        .foregroundStyle(GrainyColors.warmWhite)
                        .lineLimit(1)
                    Text("\(stock.category.displayName) · \(stock.contrastNote)")
                        .font(.system(size: 11, weight: .regular, design: .default))
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Live Frame Sync Helpers

    private func seedTuningValues(from stock: FilmStock) {
        hasModifiedColor = false
        tuneEV = Double(stock.toneResponse.exposureEV)
        tuneTemp = Double(stock.colorScience.whiteBalanceKelvin)
        tuneContrast = Double(stock.toneResponse.contrast)
        tuneSaturation = Double(stock.colorScience.saturation)
        tuneGrain = Double(stock.texture.filmGrainIntensity)
        tuneFade = Double(stock.toneResponse.fadeBlackPoint)
    }

    private func onTuningChanged(for stock: FilmStock) {
        hasModifiedColor = true
        pushLivePreview(for: stock)
    }

    private func makeTunedRecipe(for stock: FilmStock) -> CameraRecipe {
        CameraRecipe(
            name: "\(stock.name) Custom",
            baseCameraID: activeCamera.id,
            exposure: Float(tuneEV),
            contrast: Float(tuneContrast),
            saturation: Float(tuneSaturation),
            temperature: Float(tuneTemp),
            tint: stock.colorScience.tint,
            fade: Float(tuneFade),
            grain: Float(tuneGrain),
            bloom: activeCamera.optics.bloomIntensity,
            halation: min(1.0, activeCamera.optics.halationIntensity + stock.halationBoost),
            vignette: activeCamera.optics.vignetteIntensity,
            sharpness: stock.texture.sharpness
        )
    }

    private func pushLivePreview(for stock: FilmStock) {
        guard let store = liveFrameStore else { return }
        store.updateNormalMode(false)
        store.updateActiveProfile(activeCamera)
        store.updateActiveFilmStock(stock)
        if hasModifiedColor {
            store.updateActiveRecipe(makeTunedRecipe(for: stock))
        } else {
            store.updateActiveRecipe(nil)
        }
    }
}
