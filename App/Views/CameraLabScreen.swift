import Foundation
import GrainyCamera
import GrainyCore
import GrainyUI
import PhotosUI
import SwiftUI

/// Refined Fujifilm-inspired Camera Recipe Editor:
/// - Clean, unobstructed 4:3 live GPU preview area with subtle rounded framing
/// - Dedicated horizontal lighting scene selector positioned cleanly beneath the preview
/// - Consistent SF Pro primary typography (full Vietnamese Unicode coverage) + restrained SF Mono numeric values
/// - Smooth matched-geometry underline tabs (`FILM`, `COLOR`, `TONE`, `IMAGE`)
/// - Uniform 36pt capsule settings controls and collapsible Advanced optics drawer
/// - Pinned full-width warm-ivory `SHOOT WITH THIS RECIPE` action bar with proper safe-area handling.
struct CameraLabScreen: View {
    @Bindable var viewModel: CameraLabViewModel
    let hapticsEnabled: Bool
    var language: AppLanguage = .english
    let onUseRecipeInCamera: (CameraRecipe) -> Void
    let onPhotoReRendered: ((CapturedPhoto) -> Void)?
    var onOpenPaywall: (PaywallContext) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    @Namespace private var tabIndicatorNamespace
    @State private var pickedPhotoItem: PhotosPickerItem? = nil
    @State private var isExportSheetPresented: Bool = false
    @State private var isAdvancedExpanded: Bool = false

    private let optionCapsuleHeight: CGFloat = 36
    private let sceneCapsuleHeight: CGFloat = 34

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 1. Dominant, unobstructed live GPU preview + dedicated scene selector below
                previewAndSceneSection
                    .padding(.top, 8)
                    .padding(.bottom, 12)

                if let status = viewModel.statusMessage {
                    labStatusBanner(status)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                }

                // 2. Refined 4-tab Recipe Editor Navigation (FILM · COLOR · TONE · IMAGE)
                parameterGroupBar

                // 3. Scrollable Settings Panel with pinned sticky CTA via safeAreaInset
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 22) {
                        savedRecipesStrip
                        parameterControlsPanel
                        advancedDisclosureSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 18)
                    .padding(.bottom, 24)
                }
            }
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) {
                stickyBottomActionBar
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(GrainyColors.warmBlack, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Close", vi: "Đóng", language: language)) {
                        dismiss()
                    }
                    .font(.system(size: 15, weight: .regular, design: .default))
                    .foregroundStyle(GrainyColors.etchedSilver)
                }

                ToolbarItem(placement: .principal) {
                    Text(navigationTitleText)
                        .font(GrainyTypography.screenTitle)
                        .foregroundStyle(GrainyColors.warmWhite)
                        .lineLimit(1)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            if viewModel.isLiveCameraMode {
                                viewModel.setLiveCameraMode(false)
                            }
                            viewModel.isSplitCompareActive.toggle()
                        } label: {
                            Image(systemName: "rectangle.lefthalf.inset.filled.arrow.left")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(viewModel.isSplitCompareActive ? GrainyColors.meterAmber : GrainyColors.warmWhite)
                        }
                        .accessibilityLabel("Toggle before and after comparison")

                        if viewModel.targetPhoto == nil {
                            PhotosPicker(selection: $pickedPhotoItem, matching: .images) {
                                Image(systemName: "photo")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(GrainyColors.warmWhite)
                            }
                            .accessibilityLabel("Choose preview photograph")
                        }

                        Button(L10n.t("Save", vi: "Lưu", language: language)) {
                            viewModel.presentSaveDialog()
                        }
                        .font(.system(size: 15, weight: .semibold, design: .default))
                        .foregroundStyle(GrainyColors.meterAmber)
                    }
                }
            }
            .task {
                await viewModel.onAppear()
            }
            .onDisappear {
                viewModel.onDisappear()
            }
            .onChange(of: pickedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self) {
                        viewModel.loadImportedPhotoData(data)
                    }
                }
            }
            .alert(L10n.t("Save Recipe", vi: "Lưu công thức", language: language), isPresented: $viewModel.isSaveSheetPresented) {
                TextField(L10n.t("Recipe name", vi: "Tên công thức", language: language), text: $viewModel.saveRecipeNameInput)
                if viewModel.isEditingExistingSavedRecipe {
                    Button(L10n.t("Update Existing", vi: "Cập nhật công thức", language: language)) {
                        _ = viewModel.saveDraftRecipe(asNewCopy: false)
                    }
                    Button(L10n.t("Save as Duplicate", vi: "Lưu thành bản sao", language: language)) {
                        _ = viewModel.saveDraftRecipe(asNewCopy: true)
                    }
                } else {
                    Button(L10n.t("Save Recipe", vi: "Lưu công thức", language: language)) {
                        _ = viewModel.saveDraftRecipe(asNewCopy: false)
                    }
                }
                Button(L10n.t("Cancel", vi: "Hủy", language: language), role: .cancel) {}
            } message: {
                if let remaining = viewModel.remainingFreeRecipeSlots {
                    Text(L10n.t(
                        "Free custom recipe slots remaining: \(remaining) of \(SubscriptionState.freeTierCustomRecipeLimit).",
                        vi: "Số công thức miễn phí còn lại: \(remaining) / \(SubscriptionState.freeTierCustomRecipeLimit).",
                        language: language
                    ))
                } else {
                    Text(L10n.t("GRAINY Pro: Unlimited saved recipes.", vi: "GRAINY Pro: Lưu công thức không giới hạn.", language: language))
                }
            }
            .alert(L10n.t("Rename Recipe", vi: "Đổi tên công thức", language: language), isPresented: Binding(
                get: { viewModel.renamingRecipe != nil },
                set: { if !$0 { viewModel.renamingRecipe = nil } }
            )) {
                TextField(L10n.t("Recipe name", vi: "Tên công thức", language: language), text: $viewModel.renameInput)
                Button(L10n.t("Save", vi: "Lưu", language: language)) { viewModel.commitRename() }
                Button(L10n.t("Cancel", vi: "Hủy", language: language), role: .cancel) { viewModel.renamingRecipe = nil }
            }
            .sheet(isPresented: $viewModel.isImportSheetPresented) {
                recipeImportSheet
            }
            .sheet(isPresented: $isExportSheetPresented) {
                recipeExportSheet
            }
        }
        .preferredColorScheme(.dark)
    }

    private var navigationTitleText: String {
        if let sim = viewModel.draftRecipe.fujifilmSettings?.filmSimulation {
            return sim.displayName
        }
        return L10n.t("Film Simulation", vi: "Giả lập phim", language: language)
    }

    // MARK: - 1. Dominant Preview Area & Dedicated Below-Preview Scene Selector

    private var previewAndSceneSection: some View {
        let canUseLiveCam = (viewModel.liveFrameStore != nil && viewModel.isLiveCameraAvailable && viewModel.targetPhoto == nil)

        return VStack(spacing: 12) {
            // Unobstructed 4:3 live camera OR graded sample viewport with clean rounded framing
            ZStack {
                if viewModel.isLiveCameraMode, let store = viewModel.liveFrameStore {
                    #if canImport(UIKit)
                    MetalCameraPreviewView(frameStore: store)
                        .allowsHitTesting(false)
                    #else
                    GrainyColors.darkGraphite
                    #endif
                } else {
                    BeforeAfterSplitView(
                        processedImageData: viewModel.simulatedPreviewData ?? viewModel.originalPreviewData,
                        originalImageData: viewModel.originalPreviewData,
                        isSplitModeActive: viewModel.isSplitCompareActive,
                        hapticsEnabled: hapticsEnabled
                    )
                }
            }
            .aspectRatio(4.0 / 3.0, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .frame(maxHeight: 248)
            .background(GrainyColors.darkGraphite)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(alignment: .topLeading) {
                if viewModel.isLiveCameraMode {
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
                if canUseLiveCam {
                    HStack(spacing: 4) {
                        previewModeChip(
                            title: L10n.t("Live", vi: "Cam thật", language: language),
                            active: viewModel.isLiveCameraMode
                        ) {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            withAnimation(.easeInOut(duration: 0.16)) {
                                viewModel.setLiveCameraMode(true)
                            }
                        }

                        previewModeChip(
                            title: L10n.t("Sample", vi: "Ảnh mẫu", language: language),
                            active: !viewModel.isLiveCameraMode
                        ) {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            withAnimation(.easeInOut(duration: 0.16)) {
                                viewModel.setLiveCameraMode(false)
                            }
                        }
                    }
                    .padding(3)
                    .background(Color.black.opacity(0.64))
                    .clipShape(Capsule())
                    .padding(8)
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
            )
            .padding(.horizontal, 16)

            // Scene selector placed cleanly outside the preview image (visible in Sample mode or when switching scenes)
            if viewModel.targetPhoto == nil && viewModel.sourceImageData == nil && !viewModel.isLiveCameraMode {
                sceneSelectorStrip
            } else if viewModel.targetPhoto == nil && viewModel.sourceImageData != nil && !viewModel.isLiveCameraMode {
                HStack(spacing: 10) {
                    Text(L10n.t("Custom preview photo", vi: "Ảnh mẫu tùy chọn", language: language))
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.etchedSilver)

                    Spacer()

                    Button {
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        viewModel.selectPreviewScene(viewModel.previewScene)
                    } label: {
                        Text(L10n.t("Reference Scenes", vi: "Cảnh mẫu", language: language))
                            .font(.system(size: 12, weight: .medium, design: .default))
                            .foregroundStyle(GrainyColors.warmWhite)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(GrainyColors.darkGraphite)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func previewModeChip(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: active ? .semibold : .medium, design: .default))
                .foregroundStyle(active ? GrainyColors.warmBlack : GrainyColors.warmWhite.opacity(0.86))
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(active ? GrainyColors.warmWhite : Color.clear)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var sceneSelectorStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(CalibrationSceneKind.allCases) { scene in
                    let isSelected = viewModel.previewScene == scene
                    Button {
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        withAnimation(.easeInOut(duration: 0.18)) {
                            viewModel.selectPreviewScene(scene)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            if isSelected {
                                Circle()
                                    .fill(GrainyColors.meterAmber)
                                    .frame(width: 5, height: 5)
                            }
                            Text(L10n.calibrationSceneLabel(scene, language: language))
                                .font(.system(size: 13, weight: isSelected ? .semibold : .medium, design: .default))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.warmWhite.opacity(0.80))
                        .padding(.horizontal, 14)
                        .frame(height: sceneCapsuleHeight)
                        .background(
                            Capsule()
                                .fill(isSelected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    isSelected ? Color.clear : Color.white.opacity(0.08),
                                    lineWidth: 0.5
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - 2. Refined Recipe Editor Navigation (FILM · COLOR · TONE · IMAGE)

    private var parameterGroupBar: some View {
        HStack(spacing: 0) {
            ForEach(LabParameterGroup.allCases) { group in
                let isSelected = (viewModel.selectedGroup == group)
                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.selectedGroup = group
                    }
                } label: {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)

                        Text(L10n.labGroupTitle(group, language: language))
                            .font(.system(size: 12, weight: isSelected ? .semibold : .medium, design: .default))
                            .tracking(0.6)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .foregroundStyle(isSelected ? GrainyColors.warmWhite : GrainyColors.etchedSilver)

                        Spacer(minLength: 0)

                        ZStack {
                            Color.clear.frame(height: 2)
                            if isSelected {
                                Capsule()
                                    .fill(GrainyColors.warmWhite)
                                    .frame(width: 32, height: 2)
                                    .matchedGeometryEffect(id: "recipeActiveTabIndicator", in: tabIndicatorNamespace)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.09))
                .frame(height: 0.5)
        }
    }

    // MARK: - Saved Recipes Strip

    @ViewBuilder
    private var savedRecipesStrip: some View {
        if !viewModel.savedRecipes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    sectionHeading(L10n.t("SAVED RECIPES", vi: "CÔNG THỨC ĐÃ LƯU", language: language))
                    Spacer()
                    if let remaining = viewModel.remainingFreeRecipeSlots, remaining == 0 {
                        Button(L10n.t("Unlock Unlimited", vi: "Mở khóa không giới hạn", language: language)) {
                            onOpenPaywall(.cameraLabRecipeLimit)
                        }
                        .font(.system(size: 12, weight: .medium, design: .default))
                        .foregroundStyle(GrainyColors.meterAmber)
                        .buttonStyle(.plain)
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(viewModel.savedRecipes) { recipe in
                            let isSelected = (recipe.id == viewModel.draftRecipe.id)
                            Button {
                                GrainyHaptics.dialTick(enabled: hapticsEnabled)
                                viewModel.loadSavedRecipe(recipe)
                            } label: {
                                HStack(spacing: 6) {
                                    if recipe.isFavorite {
                                        Image(systemName: "star.fill")
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.meterAmber)
                                    }
                                    Text(recipe.name)
                                        .font(.system(size: 13, weight: isSelected ? .semibold : .medium, design: .default))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.warmWhite.opacity(0.88))
                                .padding(.horizontal, 14)
                                .frame(height: optionCapsuleHeight)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(isSelected ? Color.clear : Color.white.opacity(0.07), lineWidth: 0.5)
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    viewModel.toggleFavorite(recipe)
                                } label: {
                                    Label(recipe.isFavorite ? "Unfavorite" : "Favorite", systemImage: recipe.isFavorite ? "star.slash" : "star")
                                }
                                Button {
                                    viewModel.beginRenaming(recipe)
                                } label: {
                                    Label("Rename", systemImage: "pencil")
                                }
                                Button {
                                    viewModel.duplicateRecipe(recipe)
                                } label: {
                                    Label("Duplicate", systemImage: "plus.square.on.square")
                                }
                                Button(role: .destructive) {
                                    viewModel.deleteRecipe(recipe)
                                } label: {
                                    Label("Delete Recipe", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - 3. Refined Settings Controls Panel

    private var parameterControlsPanel: some View {
        let isFuji = viewModel.draftRecipe.fujifilmSettings != nil
        let fuji = viewModel.activeFujifilmSettings

        return VStack(alignment: .leading, spacing: 20) {
            switch viewModel.selectedGroup {
            case .film:
                if isFuji {
                    simulationPickerStrip(selected: fuji.filmSimulation)

                    segmentedRow(
                        title: L10n.t("GRAIN EFFECT", vi: "HIỆU ỨNG HẠT PHIM", language: language),
                        options: GrainEffectStrength.allCases,
                        selected: fuji.grainStrength,
                        label: { grainStrengthLabel($0) }
                    ) { next in
                        viewModel.updateFujifilmSetting { $0.grainStrength = next }
                    }

                    segmentedRow(
                        title: L10n.t("GRAIN SIZE", vi: "KÍCH THƯỚC HẠT", language: language),
                        options: GrainEffectSize.allCases,
                        selected: fuji.grainSize,
                        label: { grainSizeLabel($0) }
                    ) { next in
                        viewModel.updateFujifilmSetting { $0.grainSize = next }
                    }

                    segmentedRow(
                        title: L10n.t("COLOR CHROME EFFECT", vi: "HIỆU ỨNG COLOR CHROME", language: language),
                        options: ColorChromeStrength.allCases,
                        selected: fuji.colorChromeEffect,
                        label: { colorChromeLabel($0) }
                    ) { next in
                        viewModel.updateFujifilmSetting { $0.colorChromeEffect = next }
                    }

                    segmentedRow(
                        title: L10n.t("COLOR CHROME FX BLUE", vi: "COLOR CHROME FX BLUE", language: language),
                        options: ColorChromeStrength.allCases,
                        selected: fuji.colorChromeFXBlue,
                        label: { colorChromeLabel($0) }
                    ) { next in
                        viewModel.updateFujifilmSetting { $0.colorChromeFXBlue = next }
                    }
                } else {
                    dialSlider(L10n.t("Film Grain", vi: "Hạt phim", language: language), keyPath: \.grain, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.grain, unit: "")
                    dialSlider(L10n.t("Matte Fade", vi: "Độ mờ phim", language: language), keyPath: \.fade, range: 0.0...0.25, step: 0.01, defaultVal: viewModel.baselineRecipe.fade, unit: "")
                }

            case .color:
                if isFuji {
                    fujiDialSlider(L10n.t("Color", vi: "Độ rực màu", language: language), value: Double(fuji.color), range: -4.0...4.0, step: 0.5, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.color = Float(val) }
                    }

                    whiteBalancePresetStrip(selected: fuji.whiteBalancePreset)

                    if fuji.whiteBalancePreset == .customKelvin {
                        fujiDialSlider(L10n.t("Kelvin", vi: "Nhiệt độ màu", language: language), value: Double(fuji.customKelvin), range: 2500...10000, step: 100, defaultVal: 5500, unit: "K") { val in
                            viewModel.updateFujifilmSetting { $0.customKelvin = Float(val) }
                        }
                    }

                    WhiteBalanceShiftPad(
                        redShift: Binding(
                            get: { viewModel.activeFujifilmSettings.wbShiftRed },
                            set: { val in viewModel.updateFujifilmSetting { $0.wbShiftRed = val } }
                        ),
                        blueShift: Binding(
                            get: { viewModel.activeFujifilmSettings.wbShiftBlue },
                            set: { val in viewModel.updateFujifilmSetting { $0.wbShiftBlue = val } }
                        ),
                        hapticsEnabled: hapticsEnabled
                    )
                } else {
                    dialSlider(L10n.t("Temperature", vi: "Nhiệt độ màu", language: language), keyPath: \.temperature, range: 3200...8000, step: 50, defaultVal: viewModel.baselineRecipe.temperature, unit: "K")
                    dialSlider(L10n.t("Tint", vi: "Sắc thái", language: language), keyPath: \.tint, range: -50...50, step: 1, defaultVal: viewModel.baselineRecipe.tint, unit: "")
                    dialSlider(L10n.t("Saturation", vi: "Độ bão hòa", language: language), keyPath: \.saturation, range: 0.0...2.0, step: 0.05, defaultVal: viewModel.baselineRecipe.saturation, unit: "×")
                }

            case .tone:
                if isFuji {
                    fujiDialSlider(L10n.t("Highlight Tone", vi: "Vùng sáng", language: language), value: Double(fuji.highlightTone), range: -2.0...4.0, step: 0.5, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.highlightTone = Float(val) }
                    }

                    fujiDialSlider(L10n.t("Shadow Tone", vi: "Vùng tối", language: language), value: Double(fuji.shadowTone), range: -2.0...4.0, step: 0.5, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.shadowTone = Float(val) }
                    }

                    segmentedRow(
                        title: L10n.t("DYNAMIC RANGE", vi: "DẢI TƯƠNG PHẢN", language: language),
                        options: DynamicRangeMode.allCases,
                        selected: fuji.dynamicRange,
                        label: { $0.displayLabel }
                    ) { next in
                        viewModel.updateFujifilmSetting { $0.dynamicRange = next }
                    }
                }

                dialSlider(L10n.t("Exposure Comp", vi: "Bù sáng EV", language: language), keyPath: \.exposure, range: -2.0...2.0, step: 0.1, defaultVal: viewModel.baselineRecipe.exposure, unit: "EV")
                dialSlider(L10n.t("Contrast", vi: "Tương phản", language: language), keyPath: \.contrast, range: 0.5...1.6, step: 0.05, defaultVal: viewModel.baselineRecipe.contrast, unit: "×")

            case .image:
                if isFuji {
                    fujiDialSlider(L10n.t("Sharpness", vi: "Độ sắc nét", language: language), value: Double(fuji.sharpnessStep), range: -4.0...4.0, step: 1.0, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.sharpnessStep = Float(val) }
                    }

                    fujiDialSlider(L10n.t("Clarity", vi: "Độ trong trẻo", language: language), value: Double(fuji.clarity), range: -5.0...5.0, step: 1.0, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.clarity = Float(val) }
                    }

                    fujiDialSlider(L10n.t("Noise Reduction", vi: "Khử nhiễu ISO cao", language: language), value: Double(fuji.highISONoiseReduction), range: -4.0...4.0, step: 1.0, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.highISONoiseReduction = Float(val) }
                    }
                } else {
                    dialSlider(L10n.t("Sharpness", vi: "Độ sắc nét", language: language), keyPath: \.sharpness, range: -0.5...1.2, step: 0.05, defaultVal: viewModel.baselineRecipe.sharpness, unit: "")
                    dialSlider(L10n.t("Bloom", vi: "Hào quang sáng", language: language), keyPath: \.bloom, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.bloom, unit: "")
                }
            }
        }
    }

    // MARK: - 4. Expandable Advanced Section (Optics, Body & Share)

    private var advancedDisclosureSection: some View {
        let isFuji = viewModel.draftRecipe.fujifilmSettings != nil
        let fuji = viewModel.activeFujifilmSettings

        return VStack(alignment: .leading, spacing: 16) {
            Button {
                GrainyHaptics.dialTick(enabled: hapticsEnabled)
                withAnimation(.easeInOut(duration: 0.22)) {
                    isAdvancedExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Text(L10n.t("ADVANCED · OPTICS, BODY & SHARE", vi: "NÂNG CAO · QUANG HỌC, THÂN MÁY & CHIA SẺ", language: language))
                        .font(GrainyTypography.sectionKicker)
                        .tracking(0.6)
                        .foregroundStyle(GrainyColors.warmWhite.opacity(0.86))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Spacer(minLength: 8)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .rotationEffect(.degrees(isAdvancedExpanded ? 180 : 0))
                }
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(GrainyColors.darkGraphite)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.5)
                )
            }
            .buttonStyle(.plain)

            if isAdvancedExpanded {
                VStack(alignment: .leading, spacing: 20) {
                    // Base Camera Body selector + Restore Defaults
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            sectionHeading(L10n.t("BASE CAMERA BODY", vi: "THÂN MÁY GỐC", language: language))
                            Spacer()
                            Button(L10n.t("Restore Defaults", vi: "Khôi phục mặc định", language: language)) {
                                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                                viewModel.resetToBaseCamera()
                            }
                            .font(.system(size: 12, weight: .medium, design: .default))
                            .foregroundStyle(GrainyColors.meterAmber)
                            .buttonStyle(.plain)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(viewModel.availableCameras) { camera in
                                    let isSelected = (camera.id == viewModel.selectedBaseCamera.id)
                                    let locked = !viewModel.subscriptionState.canAccess(camera.accessTier)
                                    Button {
                                        GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                                        if locked {
                                            onOpenPaywall(.lockedCamera(cameraName: camera.displayName, packID: nil))
                                        } else {
                                            viewModel.selectBaseCamera(camera)
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Text(camera.displayName)
                                                .font(.system(size: 13, weight: isSelected ? .semibold : .medium, design: .default))
                                                .lineLimit(1)
                                            if locked {
                                                Image(systemName: "lock.fill")
                                                    .font(.system(size: 9))
                                                    .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.meterAmber)
                                            }
                                        }
                                        .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.warmWhite.opacity(0.88))
                                        .padding(.horizontal, 14)
                                        .frame(height: optionCapsuleHeight)
                                        .background(
                                            Capsule()
                                                .fill(isSelected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                                        )
                                        .overlay(
                                            Capsule()
                                                .strokeBorder(isSelected ? Color.clear : Color.white.opacity(0.07), lineWidth: 0.5)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Toggle(isOn: Binding(
                            get: { viewModel.draftRecipe.fujifilmSettings != nil },
                            set: { viewModel.toggleFujifilmRecipeMode($0) }
                        )) {
                            Text(L10n.t("Fujifilm-Inspired Simulation Engine", vi: "Bộ xử lý giả lập kiểu Fujifilm", language: language))
                                .font(.system(size: 13.5, weight: .regular, design: .default))
                                .foregroundStyle(GrainyColors.warmWhite)
                        }
                        .tint(GrainyColors.meterAmber)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(GrainyColors.darkGraphite)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    // Lens & Analog Optics
                    dialSlider(L10n.t("Optical Bloom", vi: "Quầng sáng quang học", language: language), keyPath: \.bloom, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.bloom, unit: "")
                    dialSlider(L10n.t("Film Halation", vi: "Quầng đỏ Halation", language: language), keyPath: \.halation, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.halation, unit: "")
                    dialSlider(L10n.t("Lens Vignette", vi: "Tối góc ống kính", language: language), keyPath: \.vignette, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.vignette, unit: "")

                    if isFuji {
                        fujiDialSlider(L10n.t("Light Leak", vi: "Lọt sáng phim", language: language), value: Double(fuji.lightLeakIntensity), range: 0.0...1.0, step: 0.05, defaultVal: 0.0, unit: "") { val in
                            viewModel.updateFujifilmSetting { $0.lightLeakIntensity = Float(val) }
                        }

                        fujiDialSlider(
                            L10n.t("Aperture (Simulated)", vi: "Khẩu độ (Mô phỏng)", language: language),
                            value: fuji.simulatedApertureF ?? 2.8,
                            range: 1.4...11.0,
                            step: 0.2,
                            defaultVal: 2.8,
                            unit: "f"
                        ) { val in
                            viewModel.updateFujifilmSetting { $0.simulatedApertureF = val }
                        }
                    }

                    // Consistent Share / Export / Import capsule row
                    HStack(spacing: 8) {
                        ShareLink(item: viewModel.shareableRecipeCardText) {
                            Text(L10n.t("Share", vi: "Chia sẻ", language: language))
                                .font(.system(size: 13, weight: .medium, design: .default))
                                .foregroundStyle(GrainyColors.warmWhite)
                                .frame(maxWidth: .infinity)
                                .frame(height: optionCapsuleHeight)
                                .background(GrainyColors.darkGraphite)
                                .clipShape(Capsule())
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.07), lineWidth: 0.5))
                        }

                        Button {
                            if viewModel.subscriptionState.canUseRecipeImportExport {
                                _ = viewModel.prepareExportJSON()
                                isExportSheetPresented = true
                            } else {
                                onOpenPaywall(.recipeStudioPro)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(L10n.t("Export", vi: "Xuất", language: language))
                                    .font(.system(size: 13, weight: .medium, design: .default))
                                if !viewModel.subscriptionState.canUseRecipeImportExport {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 9))
                                        .foregroundStyle(GrainyColors.meterAmber)
                                }
                            }
                            .foregroundStyle(GrainyColors.warmWhite)
                            .frame(maxWidth: .infinity)
                            .frame(height: optionCapsuleHeight)
                            .background(GrainyColors.darkGraphite)
                            .clipShape(Capsule())
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.07), lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)

                        Button {
                            if viewModel.subscriptionState.canUseRecipeImportExport {
                                viewModel.isImportSheetPresented = true
                            } else {
                                onOpenPaywall(.recipeStudioPro)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(L10n.t("Import", vi: "Nhập", language: language))
                                    .font(.system(size: 13, weight: .medium, design: .default))
                                if !viewModel.subscriptionState.canUseRecipeImportExport {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 9))
                                        .foregroundStyle(GrainyColors.meterAmber)
                                }
                            }
                            .foregroundStyle(GrainyColors.warmWhite)
                            .frame(maxWidth: .infinity)
                            .frame(height: optionCapsuleHeight)
                            .background(GrainyColors.darkGraphite)
                            .clipShape(Capsule())
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.07), lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .transition(.opacity)
            }
        }
    }

    // MARK: - 5. Consistent Control Building Blocks

    private func sectionHeading(_ title: String) -> some View {
        Text(title)
            .font(GrainyTypography.sectionKicker)
            .tracking(0.7)
            .foregroundStyle(GrainyColors.etchedSilver)
    }

    private func simulationPickerStrip(selected: FilmSimulationType) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeading(L10n.t("FILM SIMULATION", vi: "GIẢ LẬP PHIM", language: language))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FilmSimulationType.allCases) { sim in
                        let isSelected = sim == selected
                        let isLocked = !viewModel.subscriptionState.canAccessSimulation(sim)
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            if isLocked {
                                onOpenPaywall(.lockedSimulation(simulationName: sim.displayName))
                            } else {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    viewModel.selectFilmSimulation(sim)
                                }
                            }
                        } label: {
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(GrainyColors.fromHex(sim.accentHex))
                                    .frame(width: 6.5, height: 6.5)

                                Text(sim.displayName)
                                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium, design: .default))
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)

                                if isLocked {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 9))
                                        .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.meterAmber)
                                }
                            }
                            .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.warmWhite.opacity(0.88))
                            .padding(.horizontal, 14)
                            .frame(height: optionCapsuleHeight)
                            .background(
                                Capsule()
                                    .fill(isSelected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(isSelected ? Color.clear : Color.white.opacity(0.07), lineWidth: 0.5)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
        }
    }

    private func whiteBalancePresetStrip(selected: WhiteBalancePreset) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeading(L10n.t("WHITE BALANCE", vi: "CÂN BẰNG TRẮNG", language: language))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(WhiteBalancePreset.allCases) { preset in
                        let isSelected = preset == selected
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            withAnimation(.easeInOut(duration: 0.16)) {
                                viewModel.updateFujifilmSetting { $0.whiteBalancePreset = preset }
                            }
                        } label: {
                            Text(preset.displayName)
                                .font(.system(size: 13, weight: isSelected ? .semibold : .medium, design: .default))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.warmWhite.opacity(0.88))
                                .padding(.horizontal, 14)
                                .frame(height: optionCapsuleHeight)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(isSelected ? Color.clear : Color.white.opacity(0.07), lineWidth: 0.5)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? .isSelected : [])
                    }
                }
            }
        }
    }

    private func segmentedRow<T: Identifiable & Equatable>(
        title: String,
        options: [T],
        selected: T,
        label: @escaping (T) -> String,
        onSelect: @escaping (T) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeading(title)

            HStack(spacing: 8) {
                ForEach(options) { option in
                    let active = option == selected
                    Button {
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        withAnimation(.easeInOut(duration: 0.16)) {
                            onSelect(option)
                        }
                    } label: {
                        Text(label(option))
                            .font(.system(size: 13, weight: active ? .semibold : .medium, design: .default))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .foregroundStyle(active ? GrainyColors.warmBlack : GrainyColors.warmWhite.opacity(0.86))
                            .frame(maxWidth: .infinity)
                            .frame(height: optionCapsuleHeight)
                            .background(
                                Capsule()
                                    .fill(active ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(active ? Color.clear : Color.white.opacity(0.07), lineWidth: 0.5)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
    }

    private func grainStrengthLabel(_ strength: GrainEffectStrength) -> String {
        switch strength {
        case .off: L10n.t("Off", vi: "Tắt", language: language)
        case .weak: L10n.t("Weak", vi: "Nhẹ", language: language)
        case .strong: L10n.t("Strong", vi: "Mạnh", language: language)
        }
    }

    private func grainSizeLabel(_ size: GrainEffectSize) -> String {
        switch size {
        case .small: L10n.t("Small", vi: "Nhỏ", language: language)
        case .large: L10n.t("Large", vi: "Lớn", language: language)
        }
    }

    private func colorChromeLabel(_ strength: ColorChromeStrength) -> String {
        switch strength {
        case .off: L10n.t("Off", vi: "Tắt", language: language)
        case .weak: L10n.t("Weak", vi: "Nhẹ", language: language)
        case .strong: L10n.t("Strong", vi: "Mạnh", language: language)
        }
    }

    private func fujiDialSlider(
        _ title: String,
        value: Double,
        range: ClosedRange<Double>,
        step: Double,
        defaultVal: Double,
        unit: String,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        MechanicalDialSlider(
            title: title,
            value: Binding(get: { value }, set: onChange),
            range: range,
            step: step,
            defaultValue: defaultVal,
            unitSuffix: unit,
            isDark: true,
            hapticsEnabled: hapticsEnabled
        )
    }

    private func dialSlider(
        _ title: String,
        keyPath: WritableKeyPath<CameraRecipe, Float> & Sendable,
        range: ClosedRange<Double>,
        step: Double,
        defaultVal: Float,
        unit: String
    ) -> some View {
        MechanicalDialSlider(
            title: title,
            value: Binding(
                get: { Double(viewModel.draftRecipe[keyPath: keyPath]) },
                set: { newValue in
                    viewModel.updateParameter { recipe in
                        recipe[keyPath: keyPath] = Float(newValue)
                    }
                }
            ),
            range: range,
            step: step,
            defaultValue: Double(defaultVal),
            unitSuffix: unit,
            isDark: true,
            hapticsEnabled: hapticsEnabled
        )
    }

    // MARK: - 6. Sticky Bottom Action Bar (Safe-Area Aware, Never Overlaps Content)

    private var stickyBottomActionBar: some View {
        VStack(spacing: 10) {
            if viewModel.canApplyToTargetPhoto {
                Button {
                    Task {
                        if let updated = await viewModel.applyToTargetPhoto() {
                            onPhotoReRendered?(updated)
                            dismiss()
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if viewModel.isApplyingFullRes {
                            ProgressView().tint(GrainyColors.warmBlack)
                        }
                        Text(viewModel.isApplyingFullRes
                            ? L10n.t("RENDERING…", vi: "ĐANG XỬ LÝ…", language: language)
                            : L10n.t("APPLY TO PHOTOGRAPH", vi: "ÁP DỤNG LÊN ẢNH", language: language))
                            .font(GrainyTypography.primaryAction)
                            .tracking(0.5)
                    }
                    .foregroundStyle(GrainyColors.warmBlack)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(GrainyColors.meterAmber)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isApplyingFullRes)
            }

            Button {
                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                viewModel.markCommittedToCamera()
                onUseRecipeInCamera(viewModel.draftRecipe)
                dismiss()
            } label: {
                Text(L10n.t("SHOOT WITH THIS RECIPE", vi: "CHỤP VỚI CÔNG THỨC NÀY", language: language))
                    .font(GrainyTypography.primaryAction)
                    .tracking(0.5)
                    .foregroundStyle(GrainyColors.warmBlack)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(GrainyColors.warmWhite)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
        .background(
            GrainyColors.warmBlack
                .ignoresSafeArea(edges: .bottom)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 0.5)
                }
        )
    }

    // MARK: - Import / Export Sheets & Status Banner

    private var recipeImportSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(L10n.t(
                    "Paste a GRAINY recipe JSON to load all simulation and color parameters.",
                    vi: "Dán chuỗi JSON công thức GRAINY để nhập toàn bộ thông số giả lập và màu sắc.",
                    language: language
                ))
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.etchedSilver)

                TextEditor(text: $viewModel.importJSONInput)
                    .font(.system(size: 11.5, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .background(GrainyColors.darkGraphite)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button {
                    _ = viewModel.importRecipeFromJSON(viewModel.importJSONInput)
                } label: {
                    Text(L10n.t("IMPORT RECIPE", vi: "NHẬP CÔNG THỨC", language: language))
                        .font(GrainyTypography.primaryAction)
                        .foregroundStyle(GrainyColors.warmBlack)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(GrainyColors.warmWhite)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(20)
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .navigationTitle(L10n.t("Import Recipe", vi: "Nhập công thức", language: language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("Cancel", vi: "Hủy", language: language)) {
                        viewModel.isImportSheetPresented = false
                    }
                    .foregroundStyle(GrainyColors.meterAmber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var recipeExportSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text(L10n.t(
                    "Share this recipe JSON so another photographer can load the exact settings.",
                    vi: "Chia sẻ mã JSON này để người khác nhập chính xác toàn bộ thông số công thức.",
                    language: language
                ))
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.etchedSilver)

                ScrollView {
                    Text(viewModel.exportedRecipeJSON ?? "")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(GrainyColors.warmWhite)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .background(GrainyColors.darkGraphite)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                if let json = viewModel.exportedRecipeJSON {
                    ShareLink(item: json) {
                        Text(L10n.t("SHARE RECIPE JSON", vi: "CHIA SẺ MÃ JSON", language: language))
                            .font(GrainyTypography.primaryAction)
                            .foregroundStyle(GrainyColors.warmBlack)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(GrainyColors.warmWhite)
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(20)
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .navigationTitle(L10n.t("Export Recipe", vi: "Xuất công thức", language: language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("Done", vi: "Xong", language: language)) {
                        isExportSheetPresented = false
                    }
                    .foregroundStyle(GrainyColors.meterAmber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func labStatusBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Text(message)
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.warmWhite)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button {
                viewModel.statusMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(GrainyColors.etchedSilver)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss status message")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(GrainyColors.darkGraphite)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
