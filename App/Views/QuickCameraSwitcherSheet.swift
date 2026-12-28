import GrainyCore
import GrainyUI
import SwiftUI

/// Half-height darkroom shelf enabling single-tap virtual camera switching with live GPU-simulated swatches.
struct QuickCameraSwitcherSheet: View {
    @Bindable var viewModel: CameraViewModel
    let calibrationViewModel: CalibrationViewModel
    let hapticsEnabled: Bool
    let onOpenCalibrationMatrix: () -> Void
    let onOpenCameraSpecs: () -> Void
    let onOpenCameraLab: () -> Void
    var onOpenPaywall: (PaywallContext) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: GrainySpacing.md) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        categoryChip(title: "ALL (\(viewModel.availableCameras.count))", isSelected: viewModel.selectedCollectionGroupFilter == nil) {
                            viewModel.selectedCollectionGroupFilter = nil
                            viewModel.selectedCategoryFilter = nil
                        }
                        ForEach(CameraCollectionGroup.allCases) { group in
                            let count = viewModel.availableCameras.filter { $0.experience.collectionGroup == group }.count
                            if count > 0 {
                                categoryChip(
                                    title: "\(group.shortLabel) (\(count))",
                                    isSelected: viewModel.selectedCollectionGroupFilter == group
                                ) {
                                    viewModel.selectedCollectionGroupFilter = group
                                    viewModel.selectedCategoryFilter = nil
                                }
                            }
                        }
                    }
                    .padding(.horizontal, GrainySpacing.md)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: GrainySpacing.sm) {
                        ForEach(viewModel.filteredCameras) { profile in
                            CameraBodyCard(
                                profile: profile,
                                isSelected: profile.id == viewModel.activeCamera.id && viewModel.activeRecipe == nil,
                                isLocked: viewModel.isCameraLocked(profile),
                                isDark: true,
                                previewImageData: calibrationViewModel.simulatedImagesByCameraID[profile.id]
                            ) {
                                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                                if viewModel.isCameraLocked(profile) {
                                    let packID: String? = if case .cameraPack(let id) = profile.accessTier { id } else { nil }
                                    onOpenPaywall(.lockedCamera(cameraName: profile.displayName, packID: packID))
                                } else {
                                    viewModel.selectCamera(profile)
                                    dismiss()
                                }
                            }
                        }
                    }
                    .padding(.horizontal, GrainySpacing.md)
                }

                // Custom Camera Lab Recipes quick strip
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("CUSTOM LAB RECIPES (\(viewModel.savedRecipes.count))")
                            .font(GrainyTypography.sectionKicker)
                            .tracking(1.0)
                            .foregroundStyle(GrainyColors.etchedSilver)
                        Spacer()
                        Button {
                            onOpenCameraLab()
                        } label: {
                            Text("OPEN LAB +")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.meterAmber)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, GrainySpacing.md)

                    if !viewModel.savedRecipes.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(viewModel.savedRecipes) { recipe in
                                    let isSelected = (viewModel.activeRecipe?.id == recipe.id)
                                    Button {
                                        GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                                        viewModel.selectCustomRecipe(recipe)
                                        dismiss()
                                    } label: {
                                        HStack(spacing: 6) {
                                            if recipe.isFavorite {
                                                Image(systemName: "star.fill")
                                                    .font(.system(size: 9))
                                                    .foregroundStyle(GrainyColors.meterAmber)
                                            }
                                            Text(recipe.name.uppercased())
                                                .font(GrainyTypography.instrumentSmall)
                                                .foregroundStyle(isSelected ? GrainyColors.charcoalPrimary : GrainyColors.ivoryPrimary)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                        .background(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.charcoalElevated)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                                .strokeBorder(isSelected ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: 0.75)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, GrainySpacing.md)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(viewModel.activeCamera.displayName)
                            .font(GrainyTypography.cameraPlate)
                            .tracking(1.1)
                            .foregroundStyle(GrainyColors.ivoryPrimary)

                        Spacer()

                        HStack(spacing: 14) {
                            Button {
                                onOpenCameraSpecs()
                            } label: {
                                Text("SPECS")
                                    .font(GrainyTypography.instrumentSmall)
                                    .tracking(0.8)
                                    .foregroundStyle(GrainyColors.etchedSilver)
                            }
                            .buttonStyle(.plain)

                            Button {
                                onOpenCalibrationMatrix()
                            } label: {
                                Text("COMPARE LOOKS →")
                                    .font(GrainyTypography.instrumentSmall)
                                    .tracking(0.8)
                                    .foregroundStyle(GrainyColors.meterAmber)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text(viewModel.activeCamera.storyBlurb)
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, GrainySpacing.md)

                Spacer()
            }
            .padding(.top, GrainySpacing.sm)
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .navigationTitle("Camera Collection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .foregroundStyle(GrainyColors.meterAmber)
                }
            }
            .task {
                if calibrationViewModel.simulatedImagesByCameraID.isEmpty {
                    await calibrationViewModel.loadCurrentScene()
                }
            }
        }
        .preferredColorScheme(.dark)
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
                .padding(.horizontal, 10)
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
}

/// Read-only optical and sensitometric specification sheet for inspecting the active camera's calibrated profile.
struct CameraSpecsSheet: View {
    let profile: CameraProfile
    let onOpenCalibrationMatrix: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                    EditorialSectionHeader(
                        kicker: "\(profile.category.displayName) · \(profile.experience.filmStockCode)",
                        title: profile.displayName,
                        trailingLabel: profile.experience.isoLabel,
                        isDark: true
                    )

                    Text(profile.storyBlurb)
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.etchedSilver)

                    Button {
                        onOpenCalibrationMatrix()
                    } label: {
                        HStack {
                            Text("COMPARE ALL 5 LAUNCH CAMERAS")
                                .font(GrainyTypography.cameraPlate)
                                .tracking(1.0)
                            Spacer()
                            Image(systemName: "square.grid.2x2")
                        }
                        .foregroundStyle(GrainyColors.charcoalPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(GrainyColors.ivoryPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    }
                    .buttonStyle(.plain)

                    specGroup(title: "COLOR SCIENCE", rows: [
                        ("White Balance", "\(Int(profile.colorScience.whiteBalanceKelvin)) K"),
                        ("Tint Bias", String(format: "%+.0f", profile.colorScience.tint)),
                        ("Saturation", String(format: "%.2f×", profile.colorScience.saturation)),
                        ("Skin Protection", "\(Int(profile.colorScience.skinToneProtection * 100))%")
                    ])

                    specGroup(title: "TONE & SHOULDER RESPONSE", rows: [
                        ("Baseline Exposure", String(format: "%+.2f EV", profile.toneResponse.exposureEV)),
                        ("Midtone Contrast", String(format: "%.2f×", profile.toneResponse.contrast)),
                        ("Highlight Roll-off", "\(Int(profile.toneResponse.highlightRolloff * 100))%"),
                        ("Matte Black Fade", "\(Int(profile.toneResponse.fadeBlackPoint * 100))%")
                    ])

                    specGroup(title: "TEXTURE & OPTICS", rows: [
                        ("Texture Physics", profile.texture.grainModel.rawValue),
                        ("Grain / Noise", "\(Int(max(profile.texture.filmGrainIntensity, profile.texture.digitalNoiseIntensity) * 100))%"),
                        ("Halation", "\(Int(profile.optics.halationIntensity * 100))%"),
                        ("Diffusion Bloom", "\(Int(profile.optics.bloomIntensity * 100))%"),
                        ("Vignette", "\(Int(profile.optics.vignetteIntensity * 100))%"),
                        ("Sharpness", String(format: "%+.2f", profile.texture.sharpness))
                    ])

                    specGroup(title: "FLASH & FRAMING", rows: [
                        ("Default Flash", profile.flash.defaultMode.displayLabel),
                        ("Flash Falloff", "\(Int(profile.flash.flashFalloffStrength * 100))%"),
                        ("Default Ratio", profile.framing.defaultAspectRatio.displayLabel),
                        ("Date Stamp", profile.framing.defaultDateStamp.displayLabel)
                    ])
                }
                .padding(GrainySpacing.lg)
            }
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") {
                        dismiss()
                    }
                    .foregroundStyle(GrainyColors.meterAmber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func specGroup(title: String, rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.meterAmber)

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    HStack {
                        Text(row.0)
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.etchedSilver)
                        Spacer()
                        Text(row.1)
                            .font(GrainyTypography.instrumentReadout)
                            .monospacedDigit()
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)

                    if index < rows.count - 1 {
                        Rectangle()
                            .fill(GrainyColors.hairlineDark)
                            .frame(height: 0.5)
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
}
