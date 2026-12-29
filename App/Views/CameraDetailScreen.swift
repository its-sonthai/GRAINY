import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Digital camera catalogue detail screen:
/// 1. Large studio-lit camera visual floating over warm-black
/// 2. Camera name & concise evocative description
/// 3. Edge-to-edge swipeable GPU sample photographs (making photography dominant)
/// 4. Restrained characteristic bars, supported film simulations / stocks, and shooting modes
/// 5. Clean sticky Select Camera CTA.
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
            GrainyColors.warmBlack.ignoresSafeArea()

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 26) {
                    cameraStudioHero
                    titleAndBlurbSection
                    samplePhotographyShowcase
                    characteristicSummarySection

                    if profile.experience.supportsFilmSimulations {
                        supportedSimulationsSection
                    }

                    if !compatibleFilmStocks.isEmpty {
                        compatibleFilmStocksSection
                    }

                    shootingModesStrip
                }
                .padding(.bottom, 108)
            }

            stickySelectFooter
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(GrainyColors.warmBlack, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .preferredColorScheme(.dark)
        .task {
            await loadSampleScene(.goldenHour)
            await loadSampleScene(.daylightPortrait)
        }
    }

    // MARK: - 1. Large Studio Camera Hero

    private var cameraStudioHero: some View {
        let accent = GrainyColors.fromHex(profile.experience.accentHex)

        return ZStack {
            RadialGradient(
                colors: [
                    accent.opacity(0.18),
                    Color.white.opacity(0.03),
                    Color.clear
                ],
                center: .center,
                startRadius: 12,
                endRadius: 175
            )

            CameraBodyIllustrationView(
                style: profile.experience.bodyStyle,
                accentHex: profile.experience.accentHex,
                focalLengthMM: profile.experience.focalLengthHintMM,
                badgeCode: profile.experience.filmStockCode,
                compact: false
            )
            .frame(maxWidth: 270, maxHeight: 196)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 236)
        .padding(.top, 4)
    }

    // MARK: - 2. Name & Restrained Story

    private var titleAndBlurbSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("\(profile.experience.collectionGroup.shortLabel) · \(profile.experience.focalLengthHintMM)MM · \(profile.experience.isoLabel)")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.3)
                    .foregroundStyle(GrainyColors.etchedSilver)

                Spacer()

                if isLocked {
                    DazzPremiumIndicator(compact: false)
                } else if isActive {
                    Text("IN CAMERA")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }

            Text(profile.displayName)
                .font(GrainyTypography.cameraDisplay)
                .tracking(1.4)
                .foregroundStyle(GrainyColors.warmWhite)

            Text(profile.storyBlurb)
                .font(GrainyTypography.uiBody)
                .foregroundStyle(GrainyColors.cream.opacity(0.84))
                .lineSpacing(3.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20)
    }

    // MARK: - 3. Edge-to-Edge Sample Photography Lookbook

    private var samplePhotographyShowcase: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("SAMPLE PHOTOGRAPHS")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.2)
                    .foregroundStyle(GrainyColors.etchedSilver)
                Spacer()
                Text(selectedSampleScene.displayName.uppercased())
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.meterAmber)
            }
            .padding(.horizontal, 20)

            TabView(selection: $selectedSampleScene) {
                ForEach(CalibrationSceneKind.allCases) { scene in
                    ZStack(alignment: .bottomLeading) {
                        GrainyColors.charcoalPrimary

                        #if canImport(UIKit)
                        if let data = sampleImagesByScene[scene] ?? (scene == .goldenHour ? calibrationViewModel.simulatedImagesByCameraID[profile.id] : nil),
                           let uiImage = UIImage(data: data) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                        } else {
                            ProgressView().tint(GrainyColors.meterAmber)
                        }
                        #endif

                        LinearGradient(
                            colors: [Color.clear, Color.black.opacity(0.55)],
                            startPoint: .center,
                            endPoint: .bottom
                        )

                        Text("\(profile.displayName) · \(scene.displayName)")
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.warmWhite.opacity(0.9))
                            .padding(.horizontal, 16)
                            .padding(.bottom, 12)
                    }
                    .frame(maxWidth: .infinity)
                    .clipped()
                    .tag(scene)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 272)
            .onChange(of: selectedSampleScene) { _, next in
                Task { await loadSampleScene(next) }
            }

            // Clean scene pill switcher
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CalibrationSceneKind.allCases) { scene in
                        let selected = selectedSampleScene == scene
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            withAnimation(.easeInOut(duration: 0.18)) {
                                selectedSampleScene = scene
                            }
                            Task { await loadSampleScene(scene) }
                        } label: {
                            Text(scene.displayName)
                                .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                                .foregroundStyle(selected ? GrainyColors.warmBlack : GrainyColors.etchedSilver)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(selected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - 4. Concise Rendering Characteristics (Zero Heavy Cards)

    private var characteristicSummarySection: some View {
        let grainVal = Double(max(profile.texture.filmGrainIntensity, profile.texture.digitalNoiseIntensity))
        let contrastNorm = min(max(Double((profile.toneResponse.contrast - 0.7) / 0.7), 0.08), 1.0)
        let rolloffVal = Double(profile.toneResponse.highlightRolloff)
        let vignetteVal = Double(profile.optics.vignetteIntensity)
        let halationVal = Double(profile.optics.halationIntensity)

        return VStack(alignment: .leading, spacing: 14) {
            Text("CHARACTER")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            VStack(spacing: 12) {
                minimalMeterRow(label: "Grain & Texture", value: grainVal)
                minimalMeterRow(label: "Contrast", value: contrastNorm)
                minimalMeterRow(label: "Highlight Roll-off", value: rolloffVal)
                minimalMeterRow(label: "Lens Vignette", value: vignetteVal)
                if halationVal > 0.04 {
                    minimalMeterRow(label: "Halation Glow", value: halationVal)
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private func minimalMeterRow(label: String, value: Double) -> some View {
        HStack(spacing: 14) {
            Text(label)
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.cream.opacity(0.82))
                .frame(width: 116, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(GrainyColors.fromHex(profile.experience.accentHex))
                        .frame(width: max(4, geo.size.width * min(max(value, 0), 1)))
                }
            }
            .frame(height: 3.5)

            Text("\(Int((value * 100).rounded()))")
                .font(GrainyTypography.instrumentSmall)
                .monospacedDigit()
                .foregroundStyle(GrainyColors.mutedSilver)
                .frame(width: 26, alignment: .trailing)
        }
    }

    // MARK: - 5. Supported Film Simulations / Compatible Film Stocks

    private var supportedSimulationsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("FILM SIMULATIONS")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)
                .padding(.horizontal, 20)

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
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(GrainyColors.fromHex(sim.accentHex))
                                    .frame(width: 7, height: 7)
                                Text(sim.displayName)
                                    .font(.system(size: 12.5, weight: .regular))
                                    .foregroundStyle(GrainyColors.warmWhite)
                                if simLocked {
                                    DazzPremiumIndicator(compact: true)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(GrainyColors.darkGraphite)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var compatibleFilmStocksSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("COMPATIBLE FILM ROLLS")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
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
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(stock.name)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(GrainyColors.warmWhite)
                                        .lineLimit(1)
                                    Text("\(stock.isoLabel) · \(stock.defaultExposures.displayLabel)")
                                        .font(GrainyTypography.instrumentSmall)
                                        .foregroundStyle(GrainyColors.etchedSilver)
                                }
                                if stockLocked {
                                    DazzPremiumIndicator(compact: true)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(GrainyColors.darkGraphite)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - 6. Available Shooting Modes Strip

    private var shootingModesStrip: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SHOOTING MODES")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.etchedSilver)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(profile.framing.allowedAspectRatios) { ratio in
                        modeChip(ratio.displayLabel)
                    }
                    modeChip("\(profile.experience.focalLengthHintMM)mm · \(profile.experience.defaultApertureLabel)")
                    modeChip("Flash \(profile.flash.defaultMode.displayLabel)")
                    if profile.framing.defaultDateStamp != .none {
                        modeChip("Date Imprint")
                    }
                    if profile.experience.supportsFilmRollSelection {
                        modeChip("35mm Rolls")
                    }
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private func modeChip(_ text: String) -> some View {
        Text(text)
            .font(GrainyTypography.instrumentSmall)
            .foregroundStyle(GrainyColors.cream.opacity(0.82))
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(GrainyColors.darkGraphite)
            .clipShape(Capsule())
    }

    // MARK: - 7. Minimal Sticky Select Footer

    private var stickySelectFooter: some View {
        VStack(spacing: 0) {
            Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)

            Button {
                GrainyHaptics.shutterRelease(style: profile.experience.shutterStyle, enabled: hapticsEnabled)
                if isLocked {
                    let packID: String? = if case .cameraPack(let id) = profile.accessTier { id } else { nil }
                    onOpenPaywall(.lockedCamera(cameraName: profile.displayName, packID: packID))
                } else {
                    onSelectCamera(profile)
                    dismiss()
                }
            } label: {
                Text(ctaLabel)
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(1.0)
                    .foregroundStyle(GrainyColors.warmBlack)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(isLocked ? GrainyColors.meterAmber : GrainyColors.warmWhite)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(GrainyColors.warmBlack.opacity(0.96))
        }
    }

    private var ctaLabel: String {
        if isLocked {
            return L10n.t("UNLOCK \(profile.displayName) WITH PRO", vi: "MỞ KHÓA \(profile.displayName)", language: language)
        }
        if isActive {
            return L10n.t("ACTIVE IN CAMERA · SHOOT NOW", vi: "ĐANG CHỌN · CHỤP NGAY", language: language)
        }
        return L10n.t("SELECT \(profile.displayName)", vi: "CHỌN \(profile.displayName)", language: language)
    }

    private func loadSampleScene(_ scene: CalibrationSceneKind) async {
        if sampleImagesByScene[scene] != nil { return }
        if let data = await calibrationViewModel.renderPreview(for: profile, scene: scene) {
            sampleImagesByScene[scene] = data
        }
    }
}
