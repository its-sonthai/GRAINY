import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Dedicated Camera Detail Page showcasing large camera body visual, GPU-rendered example photographs
/// across lighting scenes, rendering characteristic bars, supported film stocks/simulations,
/// camera-specific technical specs, and Free/Pro selection CTA.
struct CameraDetailScreen: View {
    let profile: CameraProfile
    let compatibleFilmStocks: [FilmStock]
    let isActive: Bool
    let isLocked: Bool
    let subscriptionState: SubscriptionState
    let calibrationViewModel: CalibrationViewModel
    let hapticsEnabled: Bool
    let language: AppLanguage
    let onSelectCamera: (CameraProfile) -> Void
    let onSelectFilmStock: (FilmStock) -> Void
    let onSelectSimulation: (FilmSimulationType) -> Void
    let onOpenPaywall: (PaywallContext) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedSampleScene: CalibrationSceneKind = .goldenHour
    @State private var sampleImagesByScene: [CalibrationSceneKind: Data] = [:]

    var body: some View {
        ZStack(alignment: .bottom) {
            GrainyColors.charcoalPrimary.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                    cameraHeroVisual
                    titleAndDescriptionSection
                    samplePhotographsSection
                    renderingCharacteristicsSection

                    if profile.experience.supportsFilmSimulations {
                        supportedSimulationsSection
                    }

                    if !compatibleFilmStocks.isEmpty {
                        supportedFilmStocksSection
                    }

                    cameraTechnicalSpecsSection
                }
                .padding(.horizontal, GrainySpacing.md)
                .padding(.top, GrainySpacing.sm)
                .padding(.bottom, 108)
            }

            stickySelectFooter
        }
        .navigationTitle(profile.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(GrainyColors.charcoalPrimary, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .preferredColorScheme(.dark)
        .task {
            await loadSampleScene(selectedSampleScene)
        }
    }

    // MARK: - Large Camera Body Hero

    private var cameraHeroVisual: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .fill(
                    LinearGradient(
                        colors: [GrainyColors.anodizedMetal, GrainyColors.charcoalElevated],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                        .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                )

            CameraBodyIllustrationView(
                style: profile.experience.bodyStyle,
                accentHex: profile.experience.accentHex,
                focalLengthMM: profile.experience.focalLengthHintMM,
                badgeCode: profile.experience.filmStockCode,
                compact: false
            )
            .padding(.horizontal, 36)
            .padding(.vertical, 26)

            HStack(spacing: 6) {
                Text(profile.experience.collectionGroup.shortLabel)
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.ivoryPrimary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(GrainyColors.charcoalPrimary.opacity(0.8))
                    .clipShape(RoundedRectangle(cornerRadius: 3))

                Text(isLocked ? "GRAINY PRO" : (profile.accessTier.isFree ? "FREE" : "UNLOCKED"))
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(isLocked ? GrainyColors.charcoalPrimary : GrainyColors.meterAmber)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(isLocked ? GrainyColors.meterAmber : GrainyColors.charcoalPrimary.opacity(0.8))
                    .clipShape(RoundedRectangle(cornerRadius: 3))
            }
            .padding(12)
        }
        .frame(height: 186)
    }

    // MARK: - Title & Editorial Story

    private var titleAndDescriptionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(profile.category.displayName.uppercased()) · \(profile.experience.filmStockCode)")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.meterAmber)
                Spacer()
                Text("\(profile.experience.focalLengthHintMM)MM · \(profile.experience.isoLabel)")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.etchedSilver)
            }

            Text(profile.displayName)
                .font(GrainyTypography.editorialTitle)
                .foregroundStyle(GrainyColors.ivoryPrimary)

            Text(profile.subtitle)
                .font(GrainyTypography.uiTitle)
                .foregroundStyle(GrainyColors.etchedSilver)

            Text(profile.storyBlurb)
                .font(GrainyTypography.uiBody)
                .foregroundStyle(GrainyColors.ivoryPrimary.opacity(0.88))
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            if profile.experience.supportsFilmSimulations {
                Text("Inspired software simulation — supports customizable film simulations, dynamic range, Color Chrome, and custom recipes.")
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.etchedSilver)
                    .padding(.top, 2)
            }
        }
    }

    // MARK: - Real GPU Sample Photographs

    private var samplePhotographsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("EXAMPLE PHOTOGRAPHS")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.2)
                    .foregroundStyle(GrainyColors.etchedSilver)
                Spacer()
                Text("LIVE GPU RENDER")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.meterAmber)
            }

            ZStack(alignment: .bottomLeading) {
                GrainyColors.charcoalElevated

                #if canImport(UIKit)
                if let data = sampleImagesByScene[selectedSampleScene] ?? calibrationViewModel.simulatedImagesByCameraID[profile.id],
                   let uiImage = UIImage(data: data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    ProgressView().tint(GrainyColors.meterAmber)
                }
                #endif

                Text("\(selectedSampleScene.displayName.uppercased()) · \(profile.experience.filmStockCode)")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.ivoryPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(GrainyColors.charcoalPrimary.opacity(0.75))
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .padding(10)
            }
            .frame(height: 196)
            .frame(maxWidth: .infinity)
            .clipped()
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CalibrationSceneKind.allCases) { scene in
                        let selected = selectedSampleScene == scene
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            selectedSampleScene = scene
                            Task { await loadSampleScene(scene) }
                        } label: {
                            Text(scene.displayName.uppercased())
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(selected ? GrainyColors.charcoalPrimary : GrainyColors.etchedSilver)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(selected ? GrainyColors.ivoryPrimary : GrainyColors.charcoalElevated)
                                .overlay(
                                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                        .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Rendering Characteristic Meters

    private var renderingCharacteristicsSection: some View {
        let grainVal = Double(max(profile.texture.filmGrainIntensity, profile.texture.digitalNoiseIntensity))
        let contrastNorm = min(max(Double((profile.toneResponse.contrast - 0.7) / 0.7), 0.05), 1.0)
        let rolloffVal = Double(profile.toneResponse.highlightRolloff)
        let vignetteVal = Double(profile.optics.vignetteIntensity)
        let halationVal = Double(profile.optics.halationIntensity)
        let lightLeakVal = Double(profile.optics.lightLeakIntensity)

        return VStack(alignment: .leading, spacing: 10) {
            Text("RENDERING CHARACTERISTICS")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            VStack(spacing: 10) {
                characteristicBar(label: "Grain / Sensor Texture", value: grainVal)
                characteristicBar(label: "Contrast Punch", value: contrastNorm)
                characteristicBar(label: "Highlight Roll-off", value: rolloffVal)
                characteristicBar(label: "Lens Vignetting", value: vignetteVal)
                characteristicBar(label: "Specular Halation", value: halationVal)
                if lightLeakVal > 0.01 {
                    characteristicBar(label: "Analog Light Leaks", value: lightLeakVal)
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
    }

    private func characteristicBar(label: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.ivoryPrimary)
                Spacer()
                Text("\(Int((value * 100).rounded()))%")
                    .font(GrainyTypography.instrumentSmall)
                    .monospacedDigit()
                    .foregroundStyle(GrainyColors.etchedSilver)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(GrainyColors.charcoalPrimary)
                    Capsule()
                        .fill(GrainyColors.fromHex(profile.experience.accentHex))
                        .frame(width: max(4, geo.size.width * min(max(value, 0), 1)))
                }
            }
            .frame(height: 5)
        }
    }

    // MARK: - Supported Film Simulations (Digital Cameras)

    private var supportedSimulationsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SUPPORTED FILM SIMULATIONS")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FilmSimulationType.allCases) { sim in
                        let simLocked = !subscriptionState.canAccessSimulation(sim)
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            if isLocked {
                                onOpenPaywall(.lockedCamera(cameraName: profile.displayName, packID: nil))
                            } else if simLocked {
                                onOpenPaywall(.lockedSimulation(simulationName: sim.displayName))
                            } else {
                                onSelectSimulation(sim)
                                dismiss()
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Circle()
                                        .fill(GrainyColors.fromHex(sim.accentHex))
                                        .frame(width: 7, height: 7)
                                    Text(sim.shortCode)
                                        .font(GrainyTypography.instrumentSmall)
                                        .foregroundStyle(GrainyColors.meterAmber)
                                    Spacer()
                                    if simLocked {
                                        Text("PRO")
                                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                                            .foregroundStyle(GrainyColors.etchedSilver)
                                    }
                                }
                                Text(sim.displayName)
                                    .font(GrainyTypography.uiCaption)
                                    .foregroundStyle(GrainyColors.ivoryPrimary)
                                    .lineLimit(1)
                            }
                            .padding(10)
                            .frame(width: 146, alignment: .leading)
                            .background(GrainyColors.charcoalElevated)
                            .overlay(
                                RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Supported Film Stocks (Analog Cameras)

    private var supportedFilmStocksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("COMPATIBLE FILM ROLLS (\(compatibleFilmStocks.count))")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(compatibleFilmStocks) { stock in
                        let stockLocked = !subscriptionState.canAccessFilmStock(stock)
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            if isLocked {
                                onOpenPaywall(.lockedCamera(cameraName: profile.displayName, packID: nil))
                            } else if stockLocked {
                                onOpenPaywall(.lockedFilmStock(stockName: stock.name))
                            } else {
                                onSelectFilmStock(stock)
                                dismiss()
                            }
                        } label: {
                            HStack(spacing: 10) {
                                FilmCanisterIllustrationView(stock: stock, compact: true)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(stock.name)
                                        .font(GrainyTypography.uiCaption)
                                        .foregroundStyle(GrainyColors.ivoryPrimary)
                                        .lineLimit(1)
                                    Text("\(stock.isoLabel) · \(stock.defaultExposures.displayLabel)")
                                        .font(GrainyTypography.instrumentSmall)
                                        .foregroundStyle(GrainyColors.etchedSilver)
                                    Text(stockLocked ? "PRO STOCK" : "LOAD STOCK →")
                                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(stockLocked ? GrainyColors.etchedSilver : GrainyColors.meterAmber)
                                }
                            }
                            .padding(10)
                            .background(GrainyColors.charcoalElevated)
                            .overlay(
                                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: - Technical Specs

    private var cameraTechnicalSpecsSection: some View {
        let rows: [(String, String)] = [
            ("Camera Type", profile.category.displayName),
            ("Lens Hint", "\(profile.experience.focalLengthHintMM)mm · \(profile.experience.defaultApertureLabel)"),
            ("White Balance", "\(Int(profile.colorScience.whiteBalanceKelvin)) K"),
            ("Aspect Ratios", profile.framing.allowedAspectRatios.map(\.displayLabel).joined(separator: " · ")),
            ("Default Flash", profile.flash.defaultMode.displayLabel),
            ("Date Imprint", profile.framing.defaultDateStamp.displayLabel),
            ("Film Rolls", profile.experience.supportsFilmRollSelection ? "Interchangeable" : "Fixed Emulsion / Digital")
        ]

        return VStack(alignment: .leading, spacing: 10) {
            Text("CAMERA SPECIFICATIONS")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
                    HStack {
                        Text(row.0)
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.etchedSilver)
                        Spacer()
                        Text(row.1)
                            .font(GrainyTypography.instrumentReadout)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                            .multilineTextAlignment(.trailing)
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)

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

    // MARK: - Sticky Bottom CTA

    private var stickySelectFooter: some View {
        VStack(spacing: 0) {
            Rectangle().fill(GrainyColors.hairlineDark).frame(height: 0.75)

            Button {
                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                if isLocked {
                    let packID: String? = if case .cameraPack(let id) = profile.accessTier { id } else { nil }
                    onOpenPaywall(.lockedCamera(cameraName: profile.displayName, packID: packID))
                } else {
                    onSelectCamera(profile)
                    dismiss()
                }
            } label: {
                Text(ctaLabel)
                    .font(GrainyTypography.cameraPlate)
                    .tracking(1.0)
                    .foregroundStyle(GrainyColors.charcoalPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(isLocked ? GrainyColors.meterAmber : GrainyColors.ivoryPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, GrainySpacing.md)
            .padding(.vertical, 12)
            .background(GrainyColors.charcoalPrimary)
        }
    }

    private var ctaLabel: String {
        if isLocked {
            return L10n.t("UNLOCK \(profile.displayName) WITH PRO", vi: "MỞ KHÓA \(profile.displayName) VỚI PRO", language: language)
        }
        if isActive {
            return L10n.t("ACTIVE IN CAMERA · SHOOT NOW", vi: "ĐANG CHỌN · CHỤP NGAY", language: language)
        }
        return L10n.t("SELECT \(profile.displayName)", vi: "CHỌN MÁY \(profile.displayName)", language: language)
    }

    private func loadSampleScene(_ scene: CalibrationSceneKind) async {
        if sampleImagesByScene[scene] != nil { return }
        if let data = await calibrationViewModel.renderPreview(for: profile, scene: scene) {
            sampleImagesByScene[scene] = data
        }
    }
}
