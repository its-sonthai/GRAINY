import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

public enum FilmLibrarySection: String, CaseIterable, Identifiable, Hashable, Sendable {
    case filmStocks = "FILM STOCKS"
    case simulations = "SIMULATIONS"
    case recipes = "RECIPES"

    public var id: String { rawValue }
}

/// Dedicated Film Library tab uniting:
/// 1. All 19 Independent Analog & Experimental Film Stocks (Color Negative, Slide, B&W, Experimental)
/// 2. All 11 Fujifilm-Inspired Software Film Simulations
/// 3. Built-In & Custom Recipe Gallery with Recipe Studio creation
struct FilmLibraryScreen: View {
    let filmStocks: [FilmStock]
    let builtInRecipes: [BuiltInRecipePreset]
    let savedRecipes: [CameraRecipe]
    let activeFilmStockID: String?
    let activeSimulation: FilmSimulationType
    let activeFilmRoll: FilmRoll?
    let subscriptionState: SubscriptionState
    let calibrationViewModel: CalibrationViewModel
    let hapticsEnabled: Bool
    let language: AppLanguage
    let onLoadFilmStock: (FilmStock, Bool) -> Void
    let onSelectSimulation: (FilmSimulationType) -> Void
    let onShootRecipe: (CameraRecipe) -> Void
    let onOpenRecipeStudio: (CameraRecipe?) -> Void
    let onOpenPaywall: (PaywallContext) -> Void

    @State private var activeSection: FilmLibrarySection = .filmStocks
    @State private var selectedStockCategory: FilmStockCategory? = nil
    @State private var inspectedStock: FilmStock? = nil

    private var filteredStocks: [FilmStock] {
        guard let cat = selectedStockCategory else { return filmStocks }
        return filmStocks.filter { $0.category == cat }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                    EditorialSectionHeader(
                        kicker: L10n.t("ANALOG EMULSIONS & RECIPES", vi: "CUỘN PHIM & CÔNG THỨC MÀU", language: language),
                        title: L10n.t("Film Library", vi: "Thư viện phim", language: language),
                        trailingLabel: activeFilmRoll.map { "\($0.remainingExposures) REM" } ?? "\(filmStocks.count) STOCKS",
                        isDark: true
                    )

                    sectionPickerBar

                    switch activeSection {
                    case .filmStocks:
                        filmStocksContent
                    case .simulations:
                        simulationsContent
                    case .recipes:
                        recipesContent
                    }
                }
                .padding(GrainySpacing.md)
            }
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .task(id: activeSection) {
                switch activeSection {
                case .filmStocks:
                    await calibrationViewModel.loadFilmStockPreviewsIfNeeded()
                case .simulations:
                    await calibrationViewModel.loadSimulationPreviewsIfNeeded()
                case .recipes:
                    await calibrationViewModel.loadRecipePreviewsIfNeeded()
                }
            }
            .sheet(item: $inspectedStock) { stock in
                FilmStockDetailSheet(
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
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Top 3-Segment Section Bar

    private var sectionPickerBar: some View {
        HStack(spacing: 0) {
            ForEach(FilmLibrarySection.allCases) { section in
                let isSelected = activeSection == section
                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    withAnimation(.easeInOut(duration: 0.16)) {
                        activeSection = section
                    }
                } label: {
                    VStack(spacing: 7) {
                        Text(section.rawValue)
                            .font(GrainyTypography.instrumentSmall)
                            .tracking(0.9)
                            .foregroundStyle(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.etchedSilver)
                        Rectangle()
                            .fill(isSelected ? GrainyColors.meterAmber : Color.clear)
                            .frame(height: 2)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(GrainyColors.hairlineDark).frame(height: 0.5)
        }
    }

    // MARK: - 1. Film Stocks (19 Independent Emulsions)

    private var filmStocksContent: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.md) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    categoryChip(title: "ALL (\(filmStocks.count))", isSelected: selectedStockCategory == nil) {
                        selectedStockCategory = nil
                    }
                    ForEach(FilmStockCategory.allCases) { category in
                        let count = filmStocks.filter { $0.category == category }.count
                        categoryChip(title: "\(category.shortLabel) (\(count))", isSelected: selectedStockCategory == category) {
                            selectedStockCategory = category
                        }
                    }
                }
            }

            if let activeRoll = activeFilmRoll {
                HStack(spacing: 10) {
                    Image(systemName: "film")
                        .foregroundStyle(GrainyColors.meterAmber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("LOADED IN CAMERA: \(activeRoll.filmStockName ?? activeRoll.title)")
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                        Text("\(activeRoll.remainingExposures) of \(activeRoll.capacity.rawValue) exposures remaining on \(activeRoll.cameraDisplayName)")
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.etchedSilver)
                    }
                    Spacer()
                }
                .padding(12)
                .background(GrainyColors.charcoalElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                        .strokeBorder(GrainyColors.meterAmber.opacity(0.45), lineWidth: 0.75)
                )
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            }

            VStack(spacing: GrainySpacing.sm) {
                ForEach(filteredStocks) { stock in
                    filmStockRowCard(stock)
                }
            }
        }
    }

    private func filmStockRowCard(_ stock: FilmStock) -> some View {
        let isLoaded = activeFilmStockID == stock.id
        let isLocked = !subscriptionState.canAccessFilmStock(stock)

        return Button {
            GrainyHaptics.dialTick(enabled: hapticsEnabled)
            inspectedStock = stock
        } label: {
            HStack(spacing: 12) {
                FilmCanisterIllustrationView(stock: stock, compact: true)
                    .frame(width: 56)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(stock.name)
                            .font(GrainyTypography.uiTitle)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        if isLocked {
                            Text("PRO")
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(GrainyColors.charcoalPrimary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(GrainyColors.meterAmber)
                                .clipShape(RoundedRectangle(cornerRadius: 2.5))
                        } else if isLoaded {
                            Text("LOADED")
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(GrainyColors.meterAmber)
                        }
                    }

                    Text("\(stock.category.displayName) · \(stock.isoLabel) · \(stock.defaultExposures.displayLabel)")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.meterAmber.opacity(0.9))

                    Text(stock.shortDescription)
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Text("\(stock.grainNote) · \(stock.contrastNote)")
                        .font(.system(size: 10, weight: .regular, design: .monospaced))
                        .foregroundStyle(GrainyColors.etchedSilver.opacity(0.8))
                        .lineLimit(1)
                }

                // Live GPU sample swatch
                ZStack {
                    GrainyColors.charcoalPrimary
                    #if canImport(UIKit)
                    if let data = calibrationViewModel.filmStockImagesByID[stock.id],
                       let img = UIImage(data: data) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Rectangle()
                            .fill(GrainyColors.fromHex(stock.accentHex).opacity(0.25))
                    }
                    #endif
                }
                .frame(width: 62, height: 76)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                        .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.5)
                )
            }
            .padding(12)
            .background(GrainyColors.charcoalElevated)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                    .strokeBorder(isLoaded ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: isLoaded ? 1.25 : 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 2. Fujifilm-Inspired Film Simulations (All 11)

    private var simulationsContent: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.md) {
            VStack(alignment: .leading, spacing: 4) {
                Text("FUJIFILM-INSPIRED SOFTWARE SIMULATIONS")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.meterAmber)
                Text("Select any simulation to shoot live on digital camera profiles, or customize Dynamic Range, Color Chrome, Clarity, and WB Shift in Recipe Studio. Inspired software simulations — not official Fujifilm hardware profiles.")
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.etchedSilver)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(GrainyColors.charcoalElevated)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))

            ForEach(FilmSimulationType.allCases) { sim in
                simulationCard(sim)
            }
        }
    }

    private func simulationCard(_ sim: FilmSimulationType) -> some View {
        let isLocked = !subscriptionState.canAccessSimulation(sim)
        let isSelected = activeSimulation == sim

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack(alignment: .bottomLeading) {
                    GrainyColors.charcoalPrimary
                    #if canImport(UIKit)
                    if let data = calibrationViewModel.simulationImagesByType[sim],
                       let uiImg = UIImage(data: data) {
                        Image(uiImage: uiImg)
                            .resizable()
                            .scaledToFill()
                    } else {
                        Rectangle()
                            .fill(GrainyColors.fromHex(sim.accentHex).opacity(0.28))
                    }
                    #endif

                    Text(sim.shortCode)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(GrainyColors.charcoalPrimary.opacity(0.78))
                        .clipShape(RoundedRectangle(cornerRadius: 2))
                        .padding(5)
                }
                .frame(width: 92, height: 74)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(sim.displayName)
                            .font(GrainyTypography.uiTitle)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                        Spacer()
                        if isLocked {
                            Text("PRO")
                                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(GrainyColors.charcoalPrimary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(GrainyColors.meterAmber)
                                .clipShape(RoundedRectangle(cornerRadius: 2.5))
                        } else {
                            Text("FREE")
                                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(GrainyColors.etchedSilver)
                        }
                    }

                    Text(sim.subtitle)
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .lineLimit(2)

                    HStack(spacing: 8) {
                        Button {
                            GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                            if isLocked {
                                onOpenPaywall(.lockedSimulation(simulationName: sim.displayName))
                            } else {
                                onSelectSimulation(sim)
                            }
                        } label: {
                            Text(isLocked ? "UNLOCK" : "SHOOT LIVE")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.charcoalPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(isLocked ? GrainyColors.meterAmber : GrainyColors.ivoryPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                        }
                        .buttonStyle(.plain)

                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            if isLocked {
                                onOpenPaywall(.lockedSimulation(simulationName: sim.displayName))
                            } else {
                                var seed = CameraRecipe(
                                    name: "\(sim.displayName) Recipe",
                                    baseCameraID: "grainy.digital.x100_vintage",
                                    exposure: 0,
                                    contrast: sim.baselineProfile.contrast,
                                    saturation: sim.baselineProfile.saturation,
                                    temperature: 5500,
                                    tint: 0,
                                    fade: sim.baselineProfile.fadeBlackPoint,
                                    grain: 0.24,
                                    bloom: 0.10,
                                    halation: 0.08,
                                    vignette: 0.14,
                                    sharpness: 0.10,
                                    fujifilmSettings: FujifilmRecipeSettings(filmSimulation: sim)
                                )
                                seed.updatedAt = Date()
                                onOpenRecipeStudio(seed)
                            }
                        } label: {
                            Text("CUSTOMIZE")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.ivoryPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .overlay(
                                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                        .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 2)
                }
            }
        }
        .padding(12)
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(isSelected ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: isSelected ? 1.25 : 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    // MARK: - 3. Recipe Gallery & Custom Recipes

    private var recipesContent: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.lg) {
            Button {
                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                onOpenRecipeStudio(nil)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("FUJIFILM-INSPIRED RECIPE STUDIO")
                            .font(GrainyTypography.sectionKicker)
                            .foregroundStyle(GrainyColors.meterAmber)
                        Text("Create a Custom Recipe From Scratch")
                            .font(GrainyTypography.editorialHeadline)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                        Text("Tune Simulation, DR, Highlight/Shadow Tone, Color Chrome, Grain, Clarity & WB Shift.")
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.etchedSilver)
                    }
                    Spacer()
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(GrainyColors.meterAmber)
                }
                .padding(GrainySpacing.md)
                .background(GrainyColors.anodizedMetal)
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                        .strokeBorder(GrainyColors.meterAmber.opacity(0.45), lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            }
            .buttonStyle(.plain)

            if !savedRecipes.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("YOUR CUSTOM RECIPES (\(savedRecipes.count))")
                        .font(GrainyTypography.sectionKicker)
                        .tracking(1.1)
                        .foregroundStyle(GrainyColors.etchedSilver)

                    ForEach(savedRecipes) { recipe in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(recipe.name)
                                    .font(GrainyTypography.uiTitle)
                                    .foregroundStyle(GrainyColors.ivoryPrimary)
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
                                onOpenRecipeStudio(recipe)
                            }
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.etchedSilver)
                            .buttonStyle(.plain)

                            Button("SHOOT") {
                                onShootRecipe(recipe)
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

            VStack(alignment: .leading, spacing: 10) {
                Text("CURATED RECIPE GALLERY (\(builtInRecipes.count))")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.etchedSilver)

                ForEach(builtInRecipes) { preset in
                    builtInRecipeCard(preset)
                }
            }
        }
    }

    private func builtInRecipeCard(_ preset: BuiltInRecipePreset) -> some View {
        let isLocked = !subscriptionState.canAccess(preset.accessTier)

        return VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .bottomLeading) {
                GrainyColors.charcoalPrimary
                #if canImport(UIKit)
                if let data = calibrationViewModel.recipeImagesByID[preset.id],
                   let uiImg = UIImage(data: data) {
                    Image(uiImage: uiImg)
                        .resizable()
                        .scaledToFill()
                } else {
                    Rectangle().fill(GrainyColors.fromHex(preset.accentHex).opacity(0.28))
                }
                #endif

                HStack {
                    Text(preset.tag.uppercased())
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(GrainyColors.charcoalPrimary.opacity(0.78))
                        .clipShape(RoundedRectangle(cornerRadius: 3))

                    Spacer()

                    if isLocked {
                        Text("PRO RECIPE")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(GrainyColors.charcoalPrimary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(GrainyColors.meterAmber)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                }
                .padding(8)
            }
            .frame(height: 132)
            .frame(maxWidth: .infinity)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))

            VStack(alignment: .leading, spacing: 4) {
                Text(preset.title)
                    .font(GrainyTypography.editorialHeadline)
                    .foregroundStyle(GrainyColors.ivoryPrimary)

                Text(preset.subtitle)
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.etchedSilver)
                    .fixedSize(horizontal: false, vertical: true)

                if let fuji = preset.recipe.fujifilmSettings {
                    Text("\(fuji.filmSimulation.displayName) · \(fuji.dynamicRange.displayLabel) · H\(formatSigned(fuji.highlightTone)) S\(formatSigned(fuji.shadowTone)) · \(fuji.whiteBalancePreset.shortCode) \(fuji.formattedWBShift) · Grain \(fuji.grainStrength.displayLabel)")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.meterAmber)
                        .padding(.top, 2)
                }
            }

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
                        .font(GrainyTypography.cameraPlate)
                        .tracking(0.8)
                        .foregroundStyle(GrainyColors.charcoalPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(isLocked ? GrainyColors.meterAmber : GrainyColors.ivoryPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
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
                    Text("INSPECT / EDIT")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    private func categoryChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            GrainyHaptics.dialTick(enabled: hapticsEnabled)
            action()
        } label: {
            Text(title)
                .font(GrainyTypography.instrumentSmall)
                .tracking(0.8)
                .foregroundStyle(isSelected ? GrainyColors.charcoalPrimary : GrainyColors.etchedSilver)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.charcoalElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                        .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                )
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
        }
        .buttonStyle(.plain)
    }

    private func formatSigned(_ v: Float) -> String {
        if abs(v) < 0.05 { return "0" }
        return String(format: "%+.1f", v)
    }
}

// MARK: - Film Stock Detail & Load Sheet

private struct FilmStockDetailSheet: View {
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
                VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                    HStack(spacing: 16) {
                        FilmCanisterIllustrationView(stock: stock, compact: false)

                        VStack(alignment: .leading, spacing: 5) {
                            Text("\(stock.brand) · \(stock.category.displayName.uppercased())")
                                .font(GrainyTypography.sectionKicker)
                                .foregroundStyle(GrainyColors.meterAmber)
                            Text(stock.name)
                                .font(GrainyTypography.editorialTitle)
                                .foregroundStyle(GrainyColors.ivoryPrimary)
                            Text("\(stock.isoLabel) · \(stock.defaultExposures.displayLabel) · \(stock.code)")
                                .font(GrainyTypography.instrumentReadout)
                                .foregroundStyle(GrainyColors.etchedSilver)
                        }
                    }

                    Text(stock.shortDescription)
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.ivoryPrimary.opacity(0.9))

                    ZStack {
                        GrainyColors.charcoalElevated
                        #if canImport(UIKit)
                        if let previewData, let img = UIImage(data: previewData) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                        } else {
                            ProgressView().tint(GrainyColors.meterAmber)
                        }
                        #endif
                    }
                    .frame(height: 196)
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))

                    VStack(spacing: 0) {
                        specRow("Dynamic Range", stock.dynamicRangeNote)
                        Divider().background(GrainyColors.hairlineDark)
                        specRow("Contrast", stock.contrastNote)
                        Divider().background(GrainyColors.hairlineDark)
                        specRow("Grain Character", stock.grainNote)
                        Divider().background(GrainyColors.hairlineDark)
                        specRow("Color Balance", "\(Int(stock.colorScience.whiteBalanceKelvin)) K")
                    }
                    .background(GrainyColors.charcoalElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                            .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))

                    if isLocked {
                        Button(action: onOpenPaywall) {
                            Text("UNLOCK \(stock.name.uppercased()) WITH PRO")
                                .font(GrainyTypography.cameraPlate)
                                .tracking(0.9)
                                .foregroundStyle(GrainyColors.charcoalPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(GrainyColors.meterAmber)
                                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                        }
                        .buttonStyle(.plain)
                    } else {
                        VStack(spacing: 10) {
                            Button {
                                GrainyHaptics.shutterRelease(style: .slrMechanical, enabled: hapticsEnabled)
                                onLoadAsFilmRoll()
                            } label: {
                                Text("LOAD AS FILM ROLL INTO CAMERA")
                                    .font(GrainyTypography.cameraPlate)
                                    .tracking(0.9)
                                    .foregroundStyle(GrainyColors.charcoalPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(GrainyColors.ivoryPrimary)
                                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                            }
                            .buttonStyle(.plain)

                            Button {
                                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                                onShootFreestyle()
                            } label: {
                                Text("SHOOT FREESTYLE (UNLIMITED FRAMES)")
                                    .font(GrainyTypography.instrumentSmall)
                                    .tracking(0.9)
                                    .foregroundStyle(GrainyColors.ivoryPrimary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                            .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(GrainySpacing.lg)
            }
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func specRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.etchedSilver)
            Spacer()
            Text(value)
                .font(GrainyTypography.instrumentReadout)
                .foregroundStyle(GrainyColors.ivoryPrimary)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
    }
}
