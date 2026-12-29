import GrainyCore
import GrainyUI
import SwiftUI

/// Dazz Cam-inspired pitch-black camera shelf drawer:
/// - Top-right `SAMPLE` and `MANAGE` capsule pills plus quiet Pro icon
/// - Floating 3D-rendered camera bodies grouped into Digital, Analog & Special rows
///   with crisp warm-white capsule active highlights
/// - Bottom circular glossy optical simulation/film orbs, framing toggles, and circular dismiss chevron.
struct QuickCameraSwitcherSheet: View {
    @Bindable var viewModel: CameraViewModel
    let calibrationViewModel: CalibrationViewModel
    let hapticsEnabled: Bool
    let onOpenCalibrationMatrix: () -> Void
    var onOpenManageCollection: () -> Void = {}
    var onOpenWatermarkConfig: () -> Void = {}
    let onOpenCameraSpecs: () -> Void
    let onOpenCameraLab: () -> Void
    var onOpenPaywall: (PaywallContext) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            // Top Dazz-style action bar (SAMPLE · MANAGE · PRO)
            HStack(spacing: 10) {
                Spacer()

                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    onOpenCalibrationMatrix()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "camera.filters")
                            .font(.system(size: 12, weight: .medium))
                        Text("SAMPLE")
                            .font(.system(size: 11, weight: .semibold, design: .default))
                            .tracking(0.8)
                    }
                    .foregroundStyle(GrainyColors.warmWhite.opacity(0.88))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(GrainyColors.charcoalPrimary)
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.85))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    onOpenManageCollection()
                } label: {
                    Text("MANAGE")
                        .font(.system(size: 11, weight: .semibold, design: .default))
                        .tracking(0.8)
                        .foregroundStyle(GrainyColors.warmWhite.opacity(0.88))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(GrainyColors.charcoalPrimary)
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.85))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                if !viewModel.subscriptionState.isProActive {
                    Button {
                        GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                        onOpenPaywall(.generalMembership)
                    } label: {
                        Image(systemName: "sparkles")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(GrainyColors.meterAmber)
                            .frame(width: 32, height: 32)
                            .background(GrainyColors.charcoalPrimary)
                            .overlay(Circle().strokeBorder(GrainyColors.meterAmber.opacity(0.45), lineWidth: 0.85))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Explore GRAINY Pro")
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 10)

            // Scrollable camera shelves grouped by Favorites, Digital, Analog & Special
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    let favorites = viewModel.favoriteShelfCameras
                    if !favorites.isEmpty {
                        cameraShelfRow(title: "Favorites", cameras: favorites, includeNormalTile: false)
                    }

                    ForEach(CameraCollectionGroup.allCases) { group in
                        let cameras = viewModel.shelfCameras(in: group)
                        if !cameras.isEmpty || group == .digital {
                            cameraShelfRow(
                                title: group.displayName,
                                cameras: cameras,
                                includeNormalTile: group == .digital
                            )
                        }
                    }

                    // Saved custom recipes subtle quick shelf when present
                    if !viewModel.savedRecipes.isEmpty {
                        savedRecipeQuickRow
                    }
                }
                .padding(.vertical, 6)
            }

            // Hairline divider before bottom circular optical/framing row
            Rectangle()
                .fill(GrainyColors.hairlineDark)
                .frame(height: 0.5)
                .padding(.top, 4)

            // Bottom optical attachment orbs & hardware toggles (directly echoing Dazz Cam drawer footer)
            bottomOpticalAndDismissDeck
        }
        .background(GrainyColors.warmBlack.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .task {
            if calibrationViewModel.simulatedImagesByCameraID.isEmpty {
                await calibrationViewModel.loadCurrentScene()
            }
        }
    }

    // MARK: - Camera Category Shelf Row

    private func cameraShelfRow(
        title: String,
        cameras: [CameraProfile],
        includeNormalTile: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 13, weight: .medium, design: .default))
                    .foregroundStyle(GrainyColors.etchedSilver)
                    .padding(.horizontal, 18)

                Rectangle()
                    .fill(GrainyColors.hairlineSubtle)
                    .frame(height: 0.5)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    if includeNormalTile {
                        normalNeutralCameraTile
                    }

                    ForEach(cameras) { profile in
                        let isSelected = (!viewModel.isNormalModeEnabled && profile.id == viewModel.activeCamera.id && viewModel.activeRecipe == nil)
                        let isLocked = viewModel.isCameraLocked(profile)
                        DazzCameraTile(
                            profile: profile,
                            isSelected: isSelected,
                            isLocked: isLocked,
                            bodyWidth: 74,
                            bodyHeight: 54
                        ) {
                            GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                            if isLocked {
                                let packID: String? = if case .cameraPack(let id) = profile.accessTier { id } else { nil }
                                onOpenPaywall(.lockedCamera(cameraName: profile.displayName, packID: packID))
                            } else {
                                viewModel.selectCamera(profile)
                                dismiss()
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var savedRecipeQuickRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Custom Recipes")
                    .font(.system(size: 13, weight: .medium, design: .default))
                    .foregroundStyle(GrainyColors.etchedSilver)
                Spacer()
                Button("Recipe Menu →") {
                    onOpenCameraLab()
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(GrainyColors.meterAmber)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(viewModel.savedRecipes) { recipe in
                        let isSelected = (viewModel.activeRecipe?.id == recipe.id)
                        Button {
                            GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                            viewModel.selectCustomRecipe(recipe)
                            dismiss()
                        } label: {
                            HStack(spacing: 5) {
                                if recipe.isFavorite {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 9))
                                        .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.meterAmber)
                                }
                                Text(recipe.name)
                                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.warmWhite)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(isSelected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 18)
            }
        }
    }

    // MARK: - Bottom Optical Lens Attachment Orbs + Polaroid Frame & Date Stamp Toggles

    private var bottomOpticalAndDismissDeck: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    // GPU Optical Lens Attachments (Fisheye, Wide Fisheye, ND, Vintage, Prism)
                    ForEach(OpticalLensAttachment.allCases) { lens in
                        let selected = (!viewModel.isNormalModeEnabled && viewModel.activeLensAttachment == lens)
                        DazzOpticalAttachmentOrb(
                            title: lens.shortCode,
                            tintColor: GrainyColors.fromHex(lens.accentHex),
                            isSelected: selected
                        ) {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            viewModel.selectLensAttachment(lens)
                        }
                    }

                    Circle()
                        .fill(GrainyColors.mutedSilver)
                        .frame(width: 4, height: 4)

                    // Circular hardware toggles: Instant Frame, Aspect Ratio, Date Stamp Studio, Recipe Studio
                    circularHardwareToggle(
                        title: viewModel.activeInstantFrame == .none ? "FRAME" : viewModel.activeInstantFrame.shortCode,
                        isActive: viewModel.activeInstantFrame != .none
                    ) {
                        Image(systemName: "photo.artframe")
                            .font(.system(size: 15, weight: .light))
                    } action: {
                        viewModel.cycleInstantFrame()
                    }

                    circularHardwareToggle(
                        title: viewModel.aspectRatio.displayLabel,
                        isActive: false
                    ) {
                        Image(systemName: "aspectratio")
                            .font(.system(size: 16, weight: .light))
                    } action: {
                        viewModel.cycleAspectRatio()
                    }

                    circularHardwareToggle(
                        title: viewModel.dateStampStyle == .none ? "DATE" : viewModel.dateStampStyle.displayLabel,
                        isActive: viewModel.dateStampStyle != .none
                    ) {
                        Text(viewModel.dateStampStyle == .none ? "OFF" : "'26")
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    } action: {
                        onOpenWatermarkConfig()
                    }

                    circularHardwareToggle(
                        title: "RECIPE",
                        isActive: viewModel.activeRecipe != nil
                    ) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 15, weight: .light))
                    } action: {
                        onOpenCameraLab()
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
            }

            // Bottom row: Active camera caption + signature circular dismiss chevron
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(viewModel.isNormalModeEnabled ? "Normal" : viewModel.activeCamera.displayName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(GrainyColors.warmWhite)
                    Text(viewModel.isNormalModeEnabled ? "True neutral color-managed camera · zero filters" : viewModel.activeCamera.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .lineLimit(1)
                }

                Spacer()

                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(GrainyColors.warmWhite)
                        .frame(width: 46, height: 46)
                        .background(Color(white: 0.22))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss camera drawer")
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
    }

    private var normalNeutralCameraTile: some View {
        let isSelected = viewModel.isNormalModeEnabled
        return Button {
            GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
            viewModel.selectNormalMode()
            dismiss()
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(GrainyColors.charcoalElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .strokeBorder(
                                    isSelected ? GrainyColors.warmWhite.opacity(0.65) : Color.white.opacity(0.14),
                                    lineWidth: isSelected ? 1.25 : 0.8
                                )
                        )

                    VStack(spacing: 3) {
                        Image(systemName: "camera.aperture")
                            .font(.system(size: 22, weight: .light))
                            .foregroundStyle(GrainyColors.warmWhite)
                        Text("0 EV")
                            .font(.system(size: 8, weight: .medium, design: .monospaced))
                            .foregroundStyle(GrainyColors.etchedSilver)
                    }
                }
                .frame(width: 74, height: 54)

                Text("Normal")
                    .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.warmWhite.opacity(0.9))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3.5)
                    .background(isSelected ? GrainyColors.warmWhite : Color.clear)
                    .clipShape(Capsule())
                    .lineLimit(1)
            }
            .frame(width: 82)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Normal neutral camera mode")
    }

    private func circularHardwareToggle<Icon: View>(
        title: String,
        isActive: Bool,
        @ViewBuilder icon: () -> Icon,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            GrainyHaptics.dialTick(enabled: hapticsEnabled)
            action()
        } label: {
            VStack(spacing: 5) {
                icon()
                    .foregroundStyle(isActive ? GrainyColors.meterAmber : GrainyColors.warmWhite.opacity(0.88))
                    .frame(width: 40, height: 40)
                    .background(Color.white.opacity(isActive ? 0.12 : 0.04))
                    .overlay(
                        Circle().strokeBorder(
                            isActive ? GrainyColors.meterAmber.opacity(0.7) : Color.white.opacity(0.24),
                            lineWidth: 1.0
                        )
                    )
                    .clipShape(Circle())

                Text(title)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(isActive ? GrainyColors.meterAmber : GrainyColors.etchedSilver)
                    .lineLimit(1)
            }
            .frame(width: 48)
        }
        .buttonStyle(.plain)
    }
}

/// Clean optical & sensitometric specification sheet for inspecting the active camera's calibrated profile.
struct CameraSpecsSheet: View {
    let profile: CameraProfile
    let onOpenCalibrationMatrix: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                    HStack(spacing: 16) {
                        CameraBodyIllustrationView(
                            style: profile.experience.bodyStyle,
                            accentHex: profile.experience.accentHex,
                            focalLengthMM: profile.experience.focalLengthHintMM,
                            badgeCode: profile.experience.filmStockCode,
                            compact: false
                        )
                        .frame(width: 112, height: 82)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(profile.experience.collectionGroup.shortLabel) · \(profile.experience.filmStockCode)")
                                .font(GrainyTypography.sectionKicker)
                                .foregroundStyle(GrainyColors.meterAmber)
                            Text(profile.displayName)
                                .font(GrainyTypography.editorialTitle)
                                .foregroundStyle(GrainyColors.warmWhite)
                            Text("\(profile.experience.focalLengthHintMM)mm · \(profile.experience.isoLabel)")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.etchedSilver)
                        }
                    }

                    Text(profile.storyBlurb)
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.etchedSilver)

                    Button {
                        onOpenCalibrationMatrix()
                    } label: {
                        HStack {
                            Text("COMPARE CAMERA SAMPLES")
                                .font(GrainyTypography.cameraPlate)
                                .tracking(0.8)
                            Spacer()
                            Image(systemName: "square.grid.2x2")
                        }
                        .foregroundStyle(GrainyColors.warmBlack)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        .background(GrainyColors.warmWhite)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    specGroup(title: "COLOR SCIENCE", rows: [
                        ("White Balance", "\(Int(profile.colorScience.whiteBalanceKelvin))K"),
                        ("Saturation", String(format: "%.2f×", profile.colorScience.saturation)),
                        ("Skin Protection", "\(Int(profile.colorScience.skinToneProtection * 100))%")
                    ])

                    specGroup(title: "OPTICS & TEXTURE", rows: [
                        ("Contrast", String(format: "%.2f×", profile.toneResponse.contrast)),
                        ("Highlight Roll-off", "\(Int(profile.toneResponse.highlightRolloff * 100))%"),
                        ("Grain / Noise", "\(Int(max(profile.texture.filmGrainIntensity, profile.texture.digitalNoiseIntensity) * 100))%"),
                        ("Halation", "\(Int(profile.optics.halationIntensity * 100))%"),
                        ("Vignette", "\(Int(profile.optics.vignetteIntensity * 100))%")
                    ])
                }
                .padding(GrainySpacing.lg)
            }
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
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
                .tracking(1.1)
                .foregroundStyle(GrainyColors.etchedSilver)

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
                            .foregroundStyle(GrainyColors.warmWhite)
                    }
                    .padding(.vertical, 11)

                    if index < rows.count - 1 {
                        Rectangle()
                            .fill(GrainyColors.hairlineSubtle)
                            .frame(height: 0.5)
                    }
                }
            }
        }
    }
}

/// Interactive Date Stamp (6 LED formats, 5 colors, 4 corners) & Polaroid Instant Frame customizer sheet.
struct DateStampAndFrameSheet: View {
    @Bindable var viewModel: CameraViewModel
    let hapticsEnabled: Bool
    var language: AppLanguage = .english
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    // Date Stamp Color
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L10n.t("DATE STAMP COLOR", vi: "MÀU DẤU NGÀY", language: language))
                            .font(GrainyTypography.sectionKicker)
                            .foregroundStyle(GrainyColors.etchedSilver)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(DateStampStyle.allCases) { style in
                                    let active = viewModel.dateStampStyle == style
                                    Button {
                                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                                        viewModel.selectDateStampStyle(style)
                                    } label: {
                                        Text(style.displayLabel)
                                            .font(.system(size: 12, weight: active ? .semibold : .medium))
                                            .foregroundStyle(active ? GrainyColors.warmBlack : GrainyColors.warmWhite)
                                            .padding(.horizontal, 14)
                                            .frame(height: 34)
                                            .background(active ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    // 6 Authentic LED Date Stamp Formats
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L10n.t("DATE FORMAT (6 STYLES)", vi: "ĐỊNH DẠNG NGÀY (6 KIỂU)", language: language))
                            .font(GrainyTypography.sectionKicker)
                            .foregroundStyle(GrainyColors.etchedSilver)

                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            ForEach(DateStampFormat.allCases) { format in
                                let active = viewModel.dateStampFormat == format
                                Button {
                                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                                    viewModel.selectDateStampFormat(format)
                                } label: {
                                    Text(format.format(.now))
                                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(active ? GrainyColors.warmBlack : GrainyColors.meterAmber)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 40)
                                        .background(active ? GrainyColors.warmWhite : GrainyColors.charcoalPrimary)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // 4 Corner Positions
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L10n.t("CORNER POSITION", vi: "VỊ TRÍ GÓC", language: language))
                            .font(GrainyTypography.sectionKicker)
                            .foregroundStyle(GrainyColors.etchedSilver)

                        HStack(spacing: 8) {
                            ForEach(DateStampPosition.allCases) { pos in
                                let active = viewModel.dateStampPosition == pos
                                Button {
                                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                                    viewModel.selectDateStampPosition(pos)
                                } label: {
                                    Text(pos.shortCode)
                                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(active ? GrainyColors.warmBlack : GrainyColors.warmWhite)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 36)
                                        .background(active ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Polaroid / Instant Paper Print Frames
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L10n.t("INSTANT PRINT FRAME", vi: "KHUNG ẢNH POLAROID", language: language))
                            .font(GrainyTypography.sectionKicker)
                            .foregroundStyle(GrainyColors.etchedSilver)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(InstantFrameStyle.allCases) { frame in
                                    let active = viewModel.activeInstantFrame == frame
                                    Button {
                                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                                        viewModel.selectInstantFrame(frame)
                                    } label: {
                                        VStack(spacing: 6) {
                                            RoundedRectangle(cornerRadius: 6)
                                                .fill(frame == .none ? GrainyColors.darkGraphite : GrainyColors.fromHex(frame.borderHex))
                                                .frame(width: 44, height: 52)
                                                .overlay {
                                                    if frame == .none {
                                                        Image(systemName: "nosign")
                                                            .font(.system(size: 14))
                                                            .foregroundStyle(GrainyColors.etchedSilver)
                                                    } else {
                                                        RoundedRectangle(cornerRadius: 2)
                                                            .fill(GrainyColors.charcoalPrimary)
                                                            .padding(.top, 5)
                                                            .padding(.horizontal, 5)
                                                            .padding(.bottom, 14)
                                                    }
                                                }
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 6)
                                                        .strokeBorder(active ? GrainyColors.meterAmber : Color.white.opacity(0.14), lineWidth: active ? 2 : 0.75)
                                                )

                                            Text(frame.shortCode)
                                                .font(.system(size: 10, weight: active ? .semibold : .regular, design: .monospaced))
                                                .foregroundStyle(active ? GrainyColors.warmWhite : GrainyColors.etchedSilver)
                                        }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .navigationTitle(L10n.t("Date Stamp & Frame", vi: "Dấu ngày & Khung ảnh", language: language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("Done", vi: "Xong", language: language)) { dismiss() }
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
