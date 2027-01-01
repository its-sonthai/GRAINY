import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Unified Collection Hub combining:
/// 1. Hero Camera Showcase (55–70% dominant physical camera stage + horizontal miniature camera carousel)
/// 2. Visual Film Stock Library (Kodak, Fujifilm, CineStill, Ilford, Experimental with canisters & live GPU samples)
/// 3. Fujifilm-Inspired Film Simulations & Recipe Gallery
struct CameraCollectionScreen: View {
    @Binding var selectedSection: CollectionSection
    let cameras: [CameraProfile]
    let filmStocks: [FilmStock]
    let builtInRecipes: [BuiltInRecipePreset]
    let savedRecipes: [CameraRecipe]
    let activeCameraID: String
    let activeFilmStockID: String?
    let activeSimulation: FilmSimulationType
    let activeFilmRoll: FilmRoll?
    let subscriptionState: SubscriptionState
    let calibrationViewModel: CalibrationViewModel
    let hapticsEnabled: Bool
    let language: AppLanguage
    let onSelectCamera: (CameraProfile) -> Void
    let onLoadFilmStockWithCamera: (CameraProfile, FilmStock) -> Void
    let onSelectSimulationWithCamera: (CameraProfile, FilmSimulationType) -> Void
    let onLoadFilmStock: (FilmStock, Bool) -> Void
    let onSelectSimulation: (FilmSimulationType) -> Void
    let onShootRecipe: (CameraRecipe) -> Void
    let onOpenRecipeStudio: (CameraRecipe?) -> Void
    let onOpenSettings: () -> Void
    let onOpenPaywall: (PaywallContext) -> Void

    @State private var selectedGroup: CameraCollectionGroup? = nil
    @State private var focusedCameraID: String = ""
    @State private var inspectedCamera: CameraProfile? = nil
    @State private var selectedBrand: FilmBrandFilter = .all
    @State private var inspectedStock: FilmStock? = nil

    private var filteredCameras: [CameraProfile] {
        guard let group = selectedGroup else { return cameras }
        return cameras.filter { $0.experience.collectionGroup == group }
    }

    private var focusedCamera: CameraProfile? {
        filteredCameras.first(where: { $0.id == focusedCameraID })
            ?? filteredCameras.first(where: { $0.id == activeCameraID })
            ?? filteredCameras.first
    }

    private var filteredStocks: [FilmStock] {
        filmStocks.filter { selectedBrand.matches($0) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                minimalHeaderBar

                switch selectedSection {
                case .cameras:
                    heroCameraShowcaseView
                case .film:
                    visualFilmCollectionView
                case .recipes:
                    fujifilmRecipesCollectionView
                }
            }
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                if focusedCameraID.isEmpty || !filteredCameras.contains(where: { $0.id == focusedCameraID }) {
                    focusedCameraID = activeCameraID
                }
            }
            .onChange(of: selectedGroup) { _, _ in
                if let current = filteredCameras.first(where: { $0.id == focusedCameraID }) {
                    focusedCameraID = current.id
                } else if let first = filteredCameras.first {
                    focusedCameraID = first.id
                }
            }
            .task(id: selectedSection) {
                switch selectedSection {
                case .cameras:
                    if calibrationViewModel.simulatedImagesByCameraID.isEmpty {
                        await calibrationViewModel.loadCurrentScene()
                    }
                case .film:
                    await calibrationViewModel.loadFilmStockPreviewsIfNeeded()
                case .recipes:
                    await calibrationViewModel.loadSimulationPreviewsIfNeeded()
                    await calibrationViewModel.loadRecipePreviewsIfNeeded()
                }
            }
            .navigationDestination(item: $inspectedCamera) { profile in
                CameraDetailScreen(
                    profile: profile,
                    compatibleFilmStocks: compatibleStocks(for: profile),
                    isActive: profile.id == activeCameraID,
                    isLocked: !subscriptionState.canAccess(profile.accessTier),
                    subscriptionState: subscriptionState,
                    calibrationViewModel: calibrationViewModel,
                    hapticsEnabled: hapticsEnabled,
                    language: language,
                    onSelectCamera: onSelectCamera,
                    onSelectFilmStock: { stock in
                        onLoadFilmStockWithCamera(profile, stock)
                    },
                    onSelectSimulation: { sim in
                        onSelectSimulationWithCamera(profile, sim)
                    },
                    onOpenPaywall: onOpenPaywall
                )
            }
            .sheet(item: $inspectedStock) { stock in
                CollectionFilmStockSheet(
                    stock: stock,
                    previewData: calibrationViewModel.filmStockImagesByID[stock.id],
                    isLocked: !subscriptionState.canAccessFilmStock(stock),
                    hapticsEnabled: hapticsEnabled,
                    onShootFreestyle: {
                        inspectedStock = nil
                        onLoadFilmStock(stock, false)
                    },
                    onLoadAsFilmRoll: {
                        inspectedStock = nil
                        onLoadFilmStock(stock, true)
                    },
                    onOpenPaywall: {
                        inspectedStock = nil
                        onOpenPaywall(.lockedFilmStock(stockName: stock.name))
                    }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(GrainyColors.warmBlack)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func compatibleStocks(for profile: CameraProfile) -> [FilmStock] {
        guard profile.experience.supportsFilmRollSelection else { return [] }
        let allowed = Set(profile.experience.supportedFilmStockCategories)
        return filmStocks.filter { allowed.contains($0.category) }
    }

    // MARK: - Top Minimalist Header (Wordmark · Collection Mode · Pro · Settings)

    private var minimalHeaderBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                // Minimalist app logo / wordmark
                HStack(spacing: 6) {
                    Circle()
                        .fill(GrainyColors.meterAmber)
                        .frame(width: 6, height: 6)
                    Text("GRAINY")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .tracking(2.2)
                        .foregroundStyle(GrainyColors.warmWhite)
                }

                Spacer()

                // Quiet Premium icon
                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    onOpenPaywall(.generalMembership)
                } label: {
                    Image(systemName: subscriptionState.isProActive ? "checkmark.seal" : "sparkles")
                        .font(.system(size: 15, weight: .light))
                        .foregroundStyle(GrainyColors.meterAmber)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("GRAINY Pro Collection")

                // Settings shortcut
                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    onOpenSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .light))
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)

            // Quiet inline section tabs: Cameras · Film · Recipes
            HStack(spacing: 24) {
                ForEach(CollectionSection.allCases) { section in
                    let isSelected = selectedSection == section
                    Button {
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        withAnimation(.easeInOut(duration: 0.18)) {
                            selectedSection = section
                        }
                    } label: {
                        VStack(spacing: 6) {
                            Text(L10n.collectionSectionTitle(section, language: language))
                                .font(.system(size: 14, weight: isSelected ? .medium : .regular))
                                .foregroundStyle(isSelected ? GrainyColors.warmWhite : GrainyColors.mutedSilver)

                            Rectangle()
                                .fill(isSelected ? GrainyColors.warmWhite : Color.clear)
                                .frame(width: 22, height: 1.5)
                        }
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.horizontal, 18)
            .overlay(alignment: .bottom) {
                Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
            }
        }
    }

    // MARK: - 1. Hero Camera Showcase (Dazz Cam Dominant Camera Stage + Carousel)

    private var heroCameraShowcaseView: some View {
        VStack(spacing: 0) {
            // Minimal category filter row
            HStack(spacing: 16) {
                minimalCategoryButton(
                    title: L10n.t("All", vi: "Tất cả", language: language),
                    isSelected: selectedGroup == nil
                ) {
                    selectedGroup = nil
                }

                ForEach(CameraCollectionGroup.allCases) { group in
                    minimalCategoryButton(
                        title: group.displayName.replacingOccurrences(of: " Cameras", with: ""),
                        isSelected: selectedGroup == group
                    ) {
                        selectedGroup = group
                    }
                }
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 4)

            // 55–70% Main Visual Area: Swipeable Hero Camera Body Stage
            GeometryReader { geo in
                TabView(selection: $focusedCameraID) {
                    ForEach(filteredCameras) { profile in
                        heroCameraPage(profile: profile, stageHeight: geo.size.height)
                            .tag(profile.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .onChange(of: focusedCameraID) { _, _ in
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Subtle hairline above bottom horizontal camera carousel
            Rectangle()
                .fill(GrainyColors.hairlineSubtle)
                .frame(height: 0.5)

            // Synchronized Horizontal Camera Carousel (Dazz Cam bottom strip)
            DazzCameraCarouselView(
                cameras: filteredCameras,
                selectedCameraID: focusedCamera?.id ?? activeCameraID,
                isLocked: { !subscriptionState.canAccess($0.accessTier) },
                onSelect: { profile in
                    GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                        focusedCameraID = profile.id
                    }
                }
            )
            .padding(.vertical, 8)
            .background(GrainyColors.warmBlack)
        }
    }

    private func heroCameraPage(profile: CameraProfile, stageHeight: CGFloat) -> some View {
        let isLocked = !subscriptionState.canAccess(profile.accessTier)
        let isActiveInCamera = profile.id == activeCameraID
        let accent = GrainyColors.fromHex(profile.experience.accentHex)
        let heroBodyHeight = min(max(stageHeight * 0.50, 165), 250)

        return VStack(spacing: 0) {
            Spacer(minLength: 4)

            // Tap the dominant camera body to open its digital camera catalogue Detail page
            Button {
                GrainyHaptics.dialTick(enabled: hapticsEnabled)
                inspectedCamera = profile
            } label: {
                ZStack {
                    // Subtle warm darkroom studio spotlight glow
                    RadialGradient(
                        colors: [
                            accent.opacity(0.16),
                            Color.white.opacity(0.03),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 12,
                        endRadius: heroBodyHeight * 0.92
                    )
                    .frame(height: heroBodyHeight * 1.15)

                    CameraBodyIllustrationView(
                        style: profile.experience.bodyStyle,
                        accentHex: profile.experience.accentHex,
                        focalLengthMM: profile.experience.focalLengthHintMM,
                        badgeCode: profile.experience.filmStockCode,
                        compact: false
                    )
                    .frame(maxWidth: min(heroBodyHeight * 1.48, 320), maxHeight: heroBodyHeight)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Inspect \(profile.displayName) details")

            Spacer(minLength: 6)

            // Restrained Typography Stack: Category indicator · Camera Name · Short Description
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    Text("\(profile.experience.collectionGroup.shortLabel) · \(profile.experience.focalLengthHintMM)MM · \(profile.experience.isoLabel)")
                        .font(GrainyTypography.sectionKicker)
                        .tracking(1.3)
                        .foregroundStyle(GrainyColors.etchedSilver)

                    if isLocked {
                        DazzPremiumIndicator(compact: false)
                    } else if isActiveInCamera {
                        Text("ACTIVE")
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .tracking(0.8)
                            .foregroundStyle(GrainyColors.meterAmber)
                    }
                }

                Text(profile.displayName)
                    .font(GrainyTypography.cameraDisplay)
                    .tracking(1.6)
                    .foregroundStyle(GrainyColors.warmWhite)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(profile.subtitle)
                    .font(GrainyTypography.uiBody)
                    .foregroundStyle(GrainyColors.etchedSilver)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 28)

                // Live GPU Real-Photo Lookbook Swatch right inside the Camera Hero Stage
                if let sampleData = calibrationViewModel.simulatedImagesByCameraID[profile.id] {
                    #if canImport(UIKit)
                    if let uiImg = UIImage(data: sampleData) {
                        HStack(spacing: 10) {
                            Image(uiImage: uiImg)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 78, height: 52)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.t("COLOR SIGNATURE", vi: "CHẤT MÀU ĐẶC TRƯNG", language: language))
                                    .font(.system(size: 9.5, weight: .semibold, design: .default))
                                    .foregroundStyle(GrainyColors.meterAmber)
                                Text("\(Int(profile.colorScience.whiteBalanceKelvin))K · \(profile.experience.filmStockCode) · \(profile.framing.defaultAspectRatio.displayLabel)")
                                    .font(.system(size: 11.5, weight: .medium, design: .default).monospacedDigit())
                                    .foregroundStyle(GrainyColors.warmWhite)
                            }

                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(GrainyColors.darkGraphite.opacity(0.9))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .padding(.horizontal, 24)
                        .padding(.top, 4)
                    }
                    #endif
                }
            }

            // Primary Tactile Shooting Action + Subtle Catalogue Details Link
            HStack(spacing: 12) {
                Button {
                    GrainyHaptics.shutterRelease(style: profile.experience.shutterStyle, enabled: hapticsEnabled)
                    if isLocked {
                        let packID: String? = if case .cameraPack(let id) = profile.accessTier { id } else { nil }
                        onOpenPaywall(.lockedCamera(cameraName: profile.displayName, packID: packID))
                    } else {
                        onSelectCamera(profile)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isLocked ? "sparkles" : "camera.aperture")
                            .font(.system(size: 13, weight: .medium))
                        Text(isLocked
                            ? L10n.t("UNLOCK CAMERA", vi: "MỞ KHÓA MÁY", language: language)
                            : (isActiveInCamera
                                ? L10n.t("OPEN VIEWFINDER", vi: "VÀO KHUNG NGẮM", language: language)
                                : L10n.t("SHOOT NOW", vi: "CHỤP NGAY", language: language)))
                            .font(.system(size: 12, weight: .semibold, design: .default))
                            .tracking(1.0)
                    }
                    .foregroundStyle(GrainyColors.warmBlack)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(isLocked ? GrainyColors.meterAmber : GrainyColors.warmWhite)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    inspectedCamera = profile
                } label: {
                    Text(L10n.t("DETAILS", vi: "CHI TIẾT", language: language))
                        .font(.system(size: 12, weight: .medium, design: .default))
                        .tracking(0.6)
                        .foregroundStyle(GrainyColors.warmWhite.opacity(0.82))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(GrainyColors.darkGraphite)
                        .overlay(Capsule().strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 16)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 16)
    }

    private func minimalCategoryButton(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            GrainyHaptics.dialTick(enabled: hapticsEnabled)
            withAnimation(.easeInOut(duration: 0.16)) {
                action()
            }
        } label: {
            Text(title)
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.etchedSilver)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(isSelected ? GrainyColors.warmWhite : Color.clear)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 2. Visual Film Stock Collection (Kodak · Fujifilm · CineStill · Ilford · Experimental)

    private var visualFilmCollectionView: some View {
        let gridColumns = [
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12)
        ]

        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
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
                                    .padding(.vertical, 6)
                                    .background(selected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 18)
                }
                .padding(.top, 12)

                if let activeRoll = activeFilmRoll {
                    HStack(spacing: 10) {
                        Image(systemName: "film")
                            .foregroundStyle(GrainyColors.meterAmber)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("LOADED · \(activeRoll.filmStockName ?? activeRoll.title)")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.warmWhite)
                            Text("\(activeRoll.remainingExposures) of \(activeRoll.capacity.rawValue) exposures remaining")
                                .font(GrainyTypography.uiCaption)
                                .foregroundStyle(GrainyColors.etchedSilver)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(GrainyColors.darkGraphite)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal, 18)
                }

                LazyVGrid(columns: gridColumns, spacing: 14) {
                    ForEach(filteredStocks) { stock in
                        filmStockCollectionTile(stock)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
        }
    }

    private func filmStockCollectionTile(_ stock: FilmStock) -> some View {
        let isLoaded = activeFilmStockID == stock.id
        let isLocked = !subscriptionState.canAccessFilmStock(stock)

        return Button {
            GrainyHaptics.dialTick(enabled: hapticsEnabled)
            inspectedStock = stock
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
                        LinearGradient(
                            colors: [GrainyColors.fromHex(stock.canisterHex).opacity(0.35), GrainyColors.charcoalPrimary],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    }
                    #endif

                    LinearGradient(
                        colors: [Color.clear, Color.black.opacity(0.75)],
                        startPoint: .center,
                        endPoint: .bottom
                    )

                    HStack(alignment: .bottom) {
                        FilmCanisterIllustrationView(stock: stock, compact: true)
                            .scaleEffect(0.78, anchor: .bottomLeading)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            if isLocked {
                                DazzPremiumIndicator(compact: false)
                            } else if isLoaded {
                                Text("LOADED")
                                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                                    .foregroundStyle(GrainyColors.warmBlack)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(GrainyColors.warmWhite)
                                    .clipShape(Capsule())
                            }
                            Text(stock.isoLabel)
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(GrainyColors.warmWhite)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(Color.black.opacity(0.65))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(8)
                }
                .frame(height: 132)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(isLoaded ? GrainyColors.meterAmber : Color.white.opacity(0.06), lineWidth: isLoaded ? 1.25 : 0.6)
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(stock.name)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(GrainyColors.warmWhite)
                        .lineLimit(1)
                    Text("\(stock.category.displayName) · \(stock.defaultExposures.displayLabel)")
                        .font(.system(size: 11))
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - 3. Fujifilm Film Simulations & Recipe Collection

    private var fujifilmRecipesCollectionView: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                // Create Custom Recipe sleek studio trigger
                Button {
                    GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                    onOpenRecipeStudio(nil)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("FILM SIMULATION MENU")
                                .font(GrainyTypography.sectionKicker)
                                .tracking(1.1)
                                .foregroundStyle(GrainyColors.meterAmber)
                            Text("Craft a Fujifilm-Inspired Recipe")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(GrainyColors.warmWhite)
                        }
                        Spacer()
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 16, weight: .light))
                            .foregroundStyle(GrainyColors.warmWhite)
                            .frame(width: 38, height: 38)
                            .background(GrainyColors.anodizedMetal)
                            .clipShape(Circle())
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .background(GrainyColors.darkGraphite)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 18)
                .padding(.top, 14)

                // Horizontal Visual Film Simulations Row (11 Simulations)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("FILM SIMULATIONS")
                            .font(GrainyTypography.sectionKicker)
                            .tracking(1.2)
                            .foregroundStyle(GrainyColors.etchedSilver)
                        Spacer()
                        Text("\(FilmSimulationType.allCases.count) PROFILES")
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.mutedSilver)
                    }
                    .padding(.horizontal, 18)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(FilmSimulationType.allCases) { sim in
                                filmSimulationVisualCard(sim)
                            }
                        }
                        .padding(.horizontal, 18)
                    }
                }

                // Saved Custom Recipes Strip
                if !savedRecipes.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("YOUR SAVED RECIPES (\(savedRecipes.count))")
                            .font(GrainyTypography.sectionKicker)
                            .tracking(1.2)
                            .foregroundStyle(GrainyColors.etchedSilver)
                            .padding(.horizontal, 18)

                        VStack(spacing: 0) {
                            ForEach(Array(savedRecipes.enumerated()), id: \.element.id) { idx, recipe in
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(recipe.name)
                                            .font(GrainyTypography.uiTitle)
                                            .foregroundStyle(GrainyColors.warmWhite)
                                        if let fuji = recipe.fujifilmSettings {
                                            Text("\(fuji.filmSimulation.displayName) · \(fuji.dynamicRange.displayLabel) · \(fuji.formattedWBShift)")
                                                .font(GrainyTypography.instrumentSmall)
                                                .foregroundStyle(GrainyColors.etchedSilver)
                                        }
                                    }
                                    Spacer()
                                    Button("Edit") {
                                        onOpenRecipeStudio(recipe)
                                    }
                                    .font(.system(size: 12))
                                    .foregroundStyle(GrainyColors.etchedSilver)
                                    .padding(.trailing, 8)
                                    .buttonStyle(.plain)

                                    Button("Shoot") {
                                        onShootRecipe(recipe)
                                    }
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(GrainyColors.warmBlack)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(GrainyColors.warmWhite)
                                    .clipShape(Capsule())
                                    .buttonStyle(.plain)
                                }
                                .padding(.vertical, 12)
                                .padding(.horizontal, 18)

                                if idx < savedRecipes.count - 1 {
                                    Rectangle()
                                        .fill(GrainyColors.hairlineSubtle)
                                        .frame(height: 0.5)
                                        .padding(.leading, 18)
                                }
                            }
                        }
                    }
                }

                // Visual Curated Recipe Gallery (Photography-first cards)
                VStack(alignment: .leading, spacing: 14) {
                    Text("RECIPE GALLERY")
                        .font(GrainyTypography.sectionKicker)
                        .tracking(1.2)
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .padding(.horizontal, 18)

                    ForEach(builtInRecipes) { preset in
                        curatedRecipeVisualCard(preset)
                    }
                }
                .padding(.bottom, 28)
            }
        }
    }

    private func filmSimulationVisualCard(_ sim: FilmSimulationType) -> some View {
        let isLocked = !subscriptionState.canAccessSimulation(sim)
        let isActive = activeSimulation == sim

        return Button {
            GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
            if isLocked {
                onOpenPaywall(.lockedSimulation(simulationName: sim.displayName))
            } else {
                onSelectSimulation(sim)
            }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                ZStack(alignment: .bottomLeading) {
                    GrainyColors.darkGraphite
                    #if canImport(UIKit)
                    if let data = calibrationViewModel.simulationImagesByType[sim],
                       let img = UIImage(data: data) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Rectangle().fill(GrainyColors.fromHex(sim.accentHex).opacity(0.32))
                    }
                    #endif

                    LinearGradient(colors: [Color.clear, Color.black.opacity(0.68)], startPoint: .center, endPoint: .bottom)

                    HStack {
                        Text(sim.shortCode)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(GrainyColors.warmWhite)
                        Spacer()
                        if isLocked {
                            DazzPremiumIndicator(compact: true)
                        }
                    }
                    .padding(8)
                }
                .frame(width: 118, height: 118)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(isActive ? GrainyColors.warmWhite : Color.white.opacity(0.08), lineWidth: isActive ? 1.5 : 0.6)
                )

                Text(sim.displayName)
                    .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                    .foregroundStyle(isActive ? GrainyColors.warmWhite : GrainyColors.cream.opacity(0.85))
                    .lineLimit(1)
            }
            .frame(width: 118)
        }
        .buttonStyle(.plain)
    }

    private func curatedRecipeVisualCard(_ preset: BuiltInRecipePreset) -> some View {
        let isLocked = !subscriptionState.canAccess(preset.accessTier)

        return VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .bottomLeading) {
                GrainyColors.darkGraphite
                #if canImport(UIKit)
                if let data = calibrationViewModel.recipeImagesByID[preset.id],
                   let img = UIImage(data: data) {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                } else {
                    Rectangle().fill(GrainyColors.fromHex(preset.accentHex).opacity(0.26))
                }
                #endif

                LinearGradient(colors: [Color.clear, Color.black.opacity(0.80)], startPoint: .center, endPoint: .bottom)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        if let fuji = preset.recipe.fujifilmSettings {
                            Text("\(fuji.filmSimulation.displayName.uppercased()) · \(fuji.dynamicRange.displayLabel)")
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(GrainyColors.meterAmber)
                        }
                        Spacer()
                        if isLocked {
                            DazzPremiumIndicator(compact: false)
                        }
                    }

                    Text(preset.title)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(GrainyColors.warmWhite)

                    Text(preset.subtitle)
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.cream.opacity(0.82))
                        .lineLimit(2)
                }
                .padding(14)
            }
            .frame(height: 176)
            .frame(maxWidth: .infinity)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 10))

            HStack(spacing: 10) {
                Button {
                    GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                    if isLocked {
                        onOpenPaywall(.recipeStudioPro)
                    } else {
                        onShootRecipe(preset.recipe)
                    }
                } label: {
                    Text(isLocked ? "UNLOCK WITH PRO" : "SHOOT RECIPE")
                        .font(.system(size: 11.5, weight: .semibold))
                        .tracking(0.8)
                        .foregroundStyle(GrainyColors.warmBlack)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(isLocked ? GrainyColors.meterAmber : GrainyColors.warmWhite)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    if isLocked {
                        onOpenPaywall(.recipeStudioPro)
                    } else {
                        onOpenRecipeStudio(preset.recipe.duplicated(newName: preset.title))
                    }
                } label: {
                    Text("TUNE")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.warmWhite)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .background(GrainyColors.darkGraphite)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
    }
}

// MARK: - Film Stock Detail & Load Sheet

private struct CollectionFilmStockSheet: View {
    let stock: FilmStock
    let previewData: Data?
    let isLocked: Bool
    let hapticsEnabled: Bool
    let onShootFreestyle: () -> Void
    let onLoadAsFilmRoll: () -> Void
    let onOpenPaywall: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ZStack(alignment: .bottomLeading) {
                        GrainyColors.darkGraphite
                        #if canImport(UIKit)
                        if let previewData, let img = UIImage(data: previewData) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                        } else {
                            ProgressView().tint(GrainyColors.meterAmber)
                        }
                        #endif

                        LinearGradient(colors: [Color.clear, GrainyColors.warmBlack.opacity(0.85)], startPoint: .center, endPoint: .bottom)

                        HStack(alignment: .bottom, spacing: 14) {
                            FilmCanisterIllustrationView(stock: stock, compact: false)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(stock.category.displayName.uppercased()) · \(stock.isoLabel)")
                                    .font(GrainyTypography.sectionKicker)
                                    .foregroundStyle(GrainyColors.meterAmber)
                                Text(stock.name)
                                    .font(GrainyTypography.editorialTitle)
                                    .foregroundStyle(GrainyColors.warmWhite)
                                Text("\(stock.defaultExposures.displayLabel) · \(stock.code)")
                                    .font(GrainyTypography.instrumentSmall)
                                    .foregroundStyle(GrainyColors.cream.opacity(0.8))
                            }
                        }
                        .padding(16)
                    }
                    .frame(height: 240)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    Text(stock.shortDescription)
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.cream.opacity(0.9))

                    VStack(spacing: 0) {
                        specRow("Dynamic Range", stock.dynamicRangeNote)
                        Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
                        specRow("Contrast", stock.contrastNote)
                        Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
                        specRow("Grain Character", stock.grainNote)
                        Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
                        specRow("Color Balance", "\(Int(stock.colorScience.whiteBalanceKelvin))K")
                    }

                    if isLocked {
                        Button(action: onOpenPaywall) {
                            Text("UNLOCK \(stock.name.uppercased()) WITH PRO")
                                .font(GrainyTypography.cameraPlate)
                                .tracking(0.8)
                                .foregroundStyle(GrainyColors.warmBlack)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(GrainyColors.meterAmber)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    } else {
                        VStack(spacing: 10) {
                            Button {
                                GrainyHaptics.shutterRelease(style: .slrMechanical, enabled: hapticsEnabled)
                                onLoadAsFilmRoll()
                            } label: {
                                Text("LOAD AS FILM ROLL")
                                    .font(GrainyTypography.cameraPlate)
                                    .tracking(0.8)
                                    .foregroundStyle(GrainyColors.warmBlack)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(GrainyColors.warmWhite)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)

                            Button {
                                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                                onShootFreestyle()
                            } label: {
                                Text("SHOOT FREESTYLE")
                                    .font(GrainyTypography.instrumentSmall)
                                    .tracking(0.8)
                                    .foregroundStyle(GrainyColors.warmWhite)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(GrainyColors.darkGraphite)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(18)
            }
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func specRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.etchedSilver)
            Spacer()
            Text(value)
                .font(GrainyTypography.instrumentReadout)
                .foregroundStyle(GrainyColors.warmWhite)
        }
        .padding(.vertical, 11)
    }
}
