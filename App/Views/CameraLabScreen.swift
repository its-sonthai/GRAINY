import Foundation
import GrainyCore
import GrainyUI
import PhotosUI
import SwiftUI

/// Camera-native Fujifilm-Inspired Film Simulation & Recipe Menu:
/// - Clean live GPU preview with Before/After split compare and sample photo import
/// - Four focused camera menu groups: Film, Color, Tone, Image
/// - Expandable Advanced section keeping Optics, Base Camera Body & JSON Import/Export tucked away
/// - Full working support for selecting, editing, saving, duplicating, restoring defaults, and shooting recipes.
struct CameraLabScreen: View {
    @Bindable var viewModel: CameraLabViewModel
    let hapticsEnabled: Bool
    let onUseRecipeInCamera: (CameraRecipe) -> Void
    let onPhotoReRendered: ((CapturedPhoto) -> Void)?
    var onOpenPaywall: (PaywallContext) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    @State private var pickedPhotoItem: PhotosPickerItem? = nil
    @State private var isExportSheetPresented: Bool = false
    @State private var isAdvancedExpanded: Bool = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Live GPU Preview Viewport
                previewViewport
                    .frame(height: 256)
                    .padding(.horizontal, 12)
                    .padding(.top, 4)

                if let status = viewModel.statusMessage {
                    labStatusBanner(status)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                }

                // Compact Camera Menu Group Selector (Film · Color · Tone · Image)
                parameterGroupBar
                    .padding(.top, 10)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        savedRecipesStrip
                        parameterControlsPanel
                        advancedDisclosureSection
                        primaryActionsSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                }
            }
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .navigationTitle(viewModel.draftRecipe.fujifilmSettings?.filmSimulation.displayName ?? "Film Simulation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(GrainyColors.warmBlack, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(GrainyColors.etchedSilver)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            viewModel.isSplitCompareActive.toggle()
                        } label: {
                            Image(systemName: "rectangle.lefthalf.inset.filled.arrow.left")
                                .foregroundStyle(viewModel.isSplitCompareActive ? GrainyColors.meterAmber : GrainyColors.warmWhite)
                        }
                        .accessibilityLabel("Toggle before and after comparison")

                        if viewModel.targetPhoto == nil {
                            PhotosPicker(selection: $pickedPhotoItem, matching: .images) {
                                Image(systemName: "photo")
                                    .foregroundStyle(GrainyColors.warmWhite)
                            }
                            .accessibilityLabel("Choose preview photograph")
                        }

                        Button("Save") {
                            viewModel.presentSaveDialog()
                        }
                        .font(.system(size: 14, weight: .semibold))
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
            .alert("Save Recipe", isPresented: $viewModel.isSaveSheetPresented) {
                TextField("Recipe name", text: $viewModel.saveRecipeNameInput)
                if viewModel.isEditingExistingSavedRecipe {
                    Button("Update Existing") {
                        _ = viewModel.saveDraftRecipe(asNewCopy: false)
                    }
                    Button("Save as Duplicate") {
                        _ = viewModel.saveDraftRecipe(asNewCopy: true)
                    }
                } else {
                    Button("Save Recipe") {
                        _ = viewModel.saveDraftRecipe(asNewCopy: false)
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                if let remaining = viewModel.remainingFreeRecipeSlots {
                    Text("Free custom recipe slots remaining: \(remaining) of \(SubscriptionState.freeTierCustomRecipeLimit).")
                } else {
                    Text("GRAINY Pro: Unlimited saved recipes.")
                }
            }
            .alert("Rename Recipe", isPresented: Binding(
                get: { viewModel.renamingRecipe != nil },
                set: { if !$0 { viewModel.renamingRecipe = nil } }
            )) {
                TextField("Recipe name", text: $viewModel.renameInput)
                Button("Save") { viewModel.commitRename() }
                Button("Cancel", role: .cancel) { viewModel.renamingRecipe = nil }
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

    // MARK: - Live Preview Viewport

    private var previewViewport: some View {
        ZStack(alignment: .bottomLeading) {
            BeforeAfterSplitView(
                processedImageData: viewModel.simulatedPreviewData ?? viewModel.originalPreviewData,
                originalImageData: viewModel.originalPreviewData,
                isSplitModeActive: viewModel.isSplitCompareActive,
                hapticsEnabled: hapticsEnabled
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))

            if viewModel.targetPhoto == nil && viewModel.sourceImageData == nil {
                HStack(spacing: 6) {
                    ForEach(CalibrationSceneKind.allCases) { scene in
                        let isActive = viewModel.previewScene == scene
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            viewModel.selectPreviewScene(scene)
                        } label: {
                            Text(scene.shortLabel)
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(isActive ? GrainyColors.warmBlack : GrainyColors.warmWhite)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(isActive ? GrainyColors.warmWhite : Color.black.opacity(0.62))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
            }
        }
    }

    // MARK: - Compact Camera Menu Group Tabs (Film · Color · Tone · Image)

    private var parameterGroupBar: some View {
        HStack(spacing: 0) {
            ForEach(LabParameterGroup.allCases) { group in
                let isSelected = (viewModel.selectedGroup == group)
                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    viewModel.selectedGroup = group
                } label: {
                    VStack(spacing: 7) {
                        Text(group.rawValue)
                            .font(.system(size: 11, weight: isSelected ? .semibold : .regular, design: .monospaced))
                            .tracking(0.9)
                            .foregroundStyle(isSelected ? GrainyColors.warmWhite : GrainyColors.mutedSilver)

                        Rectangle()
                            .fill(isSelected ? GrainyColors.warmWhite : Color.clear)
                            .frame(width: 26, height: 1.5)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
        }
    }

    // MARK: - Saved Recipes Strip (Compact Pills)

    @ViewBuilder
    private var savedRecipesStrip: some View {
        if !viewModel.savedRecipes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("RECIPES")
                        .font(GrainyTypography.sectionKicker)
                        .tracking(1.1)
                        .foregroundStyle(GrainyColors.etchedSilver)
                    Spacer()
                    if let remaining = viewModel.remainingFreeRecipeSlots, remaining == 0 {
                        Button("UNLOCK UNLIMITED") {
                            onOpenPaywall(.cameraLabRecipeLimit)
                        }
                        .font(GrainyTypography.instrumentSmall)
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
                                .padding(.vertical, 6.5)
                                .background(isSelected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                                .clipShape(Capsule())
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

    // MARK: - Grouped Fujifilm-Inspired Camera Menu Controls

    private var parameterControlsPanel: some View {
        let isFuji = viewModel.draftRecipe.fujifilmSettings != nil
        let fuji = viewModel.activeFujifilmSettings

        return VStack(alignment: .leading, spacing: 18) {
            switch viewModel.selectedGroup {
            case .film:
                if isFuji {
                    simulationPickerStrip(selected: fuji.filmSimulation)

                    segmentedRow(
                        title: "GRAIN EFFECT",
                        options: GrainEffectStrength.allCases,
                        selected: fuji.grainStrength,
                        label: { $0.displayLabel }
                    ) { next in
                        viewModel.updateFujifilmSetting { $0.grainStrength = next }
                    }

                    segmentedRow(
                        title: "GRAIN SIZE",
                        options: GrainEffectSize.allCases,
                        selected: fuji.grainSize,
                        label: { $0.displayLabel }
                    ) { next in
                        viewModel.updateFujifilmSetting { $0.grainSize = next }
                    }

                    segmentedRow(
                        title: "COLOR CHROME EFFECT",
                        options: ColorChromeStrength.allCases,
                        selected: fuji.colorChromeEffect,
                        label: { $0.displayLabel }
                    ) { next in
                        viewModel.updateFujifilmSetting { $0.colorChromeEffect = next }
                    }

                    segmentedRow(
                        title: "COLOR CHROME FX BLUE",
                        options: ColorChromeStrength.allCases,
                        selected: fuji.colorChromeFXBlue,
                        label: { $0.displayLabel }
                    ) { next in
                        viewModel.updateFujifilmSetting { $0.colorChromeFXBlue = next }
                    }
                } else {
                    dialSlider("Film Grain", keyPath: \.grain, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.grain, unit: "")
                    dialSlider("Matte Fade", keyPath: \.fade, range: 0.0...0.25, step: 0.01, defaultVal: viewModel.baselineRecipe.fade, unit: "")
                }

            case .color:
                if isFuji {
                    fujiDialSlider("Color", value: Double(fuji.color), range: -4.0...4.0, step: 0.5, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.color = Float(val) }
                    }

                    whiteBalancePresetStrip(selected: fuji.whiteBalancePreset)

                    if fuji.whiteBalancePreset == .customKelvin {
                        fujiDialSlider("Kelvin", value: Double(fuji.customKelvin), range: 2500...10000, step: 100, defaultVal: 5500, unit: "K") { val in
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
                    dialSlider("Temperature", keyPath: \.temperature, range: 3200...8000, step: 50, defaultVal: viewModel.baselineRecipe.temperature, unit: "K")
                    dialSlider("Tint", keyPath: \.tint, range: -50...50, step: 1, defaultVal: viewModel.baselineRecipe.tint, unit: "")
                    dialSlider("Saturation", keyPath: \.saturation, range: 0.0...2.0, step: 0.05, defaultVal: viewModel.baselineRecipe.saturation, unit: "×")
                }

            case .tone:
                if isFuji {
                    fujiDialSlider("Highlight Tone", value: Double(fuji.highlightTone), range: -2.0...4.0, step: 0.5, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.highlightTone = Float(val) }
                    }

                    fujiDialSlider("Shadow Tone", value: Double(fuji.shadowTone), range: -2.0...4.0, step: 0.5, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.shadowTone = Float(val) }
                    }

                    segmentedRow(
                        title: "DYNAMIC RANGE",
                        options: DynamicRangeMode.allCases,
                        selected: fuji.dynamicRange,
                        label: { $0.displayLabel }
                    ) { next in
                        viewModel.updateFujifilmSetting { $0.dynamicRange = next }
                    }
                }

                dialSlider("Exposure Comp", keyPath: \.exposure, range: -2.0...2.0, step: 0.1, defaultVal: viewModel.baselineRecipe.exposure, unit: "EV")
                dialSlider("Contrast", keyPath: \.contrast, range: 0.5...1.6, step: 0.05, defaultVal: viewModel.baselineRecipe.contrast, unit: "×")

            case .image:
                if isFuji {
                    fujiDialSlider("Sharpness", value: Double(fuji.sharpnessStep), range: -4.0...4.0, step: 1.0, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.sharpnessStep = Float(val) }
                    }

                    fujiDialSlider("Clarity", value: Double(fuji.clarity), range: -5.0...5.0, step: 1.0, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.clarity = Float(val) }
                    }

                    fujiDialSlider("Noise Reduction", value: Double(fuji.highISONoiseReduction), range: -4.0...4.0, step: 1.0, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.highISONoiseReduction = Float(val) }
                    }
                } else {
                    dialSlider("Sharpness", keyPath: \.sharpness, range: -0.5...1.2, step: 0.05, defaultVal: viewModel.baselineRecipe.sharpness, unit: "")
                    dialSlider("Bloom", keyPath: \.bloom, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.bloom, unit: "")
                }
            }
        }
    }

    // MARK: - Expandable Advanced Section (Keeps Default Menu Clean & Authentic)

    private var advancedDisclosureSection: some View {
        let isFuji = viewModel.draftRecipe.fujifilmSettings != nil
        let fuji = viewModel.activeFujifilmSettings

        return VStack(alignment: .leading, spacing: 14) {
            Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)

            Button {
                GrainyHaptics.dialTick(enabled: hapticsEnabled)
                withAnimation(.easeInOut(duration: 0.2)) {
                    isAdvancedExpanded.toggle()
                }
            } label: {
                HStack {
                    Text("ADVANCED · OPTICS, BODY & SHARE")
                        .font(GrainyTypography.sectionKicker)
                        .tracking(1.0)
                        .foregroundStyle(GrainyColors.etchedSilver)
                    Spacer()
                    Image(systemName: isAdvancedExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(GrainyColors.mutedSilver)
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)

            if isAdvancedExpanded {
                VStack(alignment: .leading, spacing: 18) {
                    // Base Camera & Engine Toggle
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("BASE CAMERA BODY")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.etchedSilver)
                            Spacer()
                            Button("RESTORE DEFAULTS") {
                                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                                viewModel.resetToBaseCamera()
                            }
                            .font(GrainyTypography.instrumentSmall)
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
                                        HStack(spacing: 5) {
                                            Text(camera.displayName)
                                                .font(GrainyTypography.instrumentSmall)
                                                .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.warmWhite)
                                            if locked {
                                                Image(systemName: "lock.fill")
                                                    .font(.system(size: 8))
                                                    .foregroundStyle(GrainyColors.meterAmber)
                                            }
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(isSelected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                                        .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Toggle(isOn: Binding(
                            get: { viewModel.draftRecipe.fujifilmSettings != nil },
                            set: { viewModel.toggleFujifilmRecipeMode($0) }
                        )) {
                            Text("Fujifilm-Inspired Simulation Engine")
                                .font(GrainyTypography.uiCaption)
                                .foregroundStyle(GrainyColors.warmWhite)
                        }
                        .tint(GrainyColors.meterAmber)
                    }

                    // Lens & Analog Optics
                    dialSlider("Optical Bloom", keyPath: \.bloom, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.bloom, unit: "")
                    dialSlider("Film Halation", keyPath: \.halation, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.halation, unit: "")
                    dialSlider("Lens Vignette", keyPath: \.vignette, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.vignette, unit: "")

                    if isFuji {
                        fujiDialSlider("Light Leak", value: Double(fuji.lightLeakIntensity), range: 0.0...1.0, step: 0.05, defaultVal: 0.0, unit: "") { val in
                            viewModel.updateFujifilmSetting { $0.lightLeakIntensity = Float(val) }
                        }

                        fujiDialSlider(
                            "Aperture (SIM Vignette)",
                            value: fuji.simulatedApertureF ?? 2.8,
                            range: 1.4...11.0,
                            step: 0.2,
                            defaultVal: 2.8,
                            unit: "f"
                        ) { val in
                            viewModel.updateFujifilmSetting { $0.simulatedApertureF = val }
                        }
                    }

                    // Duplicate, Share Card, Export JSON, Import JSON
                    HStack(spacing: 8) {
                        ShareLink(item: viewModel.shareableRecipeCardText) {
                            Text("SHARE")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.warmWhite)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(GrainyColors.darkGraphite)
                                .clipShape(Capsule())
                        }

                        Button {
                            if viewModel.subscriptionState.canUseRecipeImportExport {
                                _ = viewModel.prepareExportJSON()
                                isExportSheetPresented = true
                            } else {
                                onOpenPaywall(.recipeStudioPro)
                            }
                        } label: {
                            Text("EXPORT")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.warmWhite)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(GrainyColors.darkGraphite)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            if viewModel.subscriptionState.canUseRecipeImportExport {
                                viewModel.isImportSheetPresented = true
                            } else {
                                onOpenPaywall(.recipeStudioPro)
                            }
                        } label: {
                            Text("IMPORT")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.warmWhite)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(GrainyColors.darkGraphite)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .transition(.opacity)
            }
        }
    }

    // MARK: - Controls Helpers

    private func simulationPickerStrip(selected: FilmSimulationType) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("FILM SIMULATION")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.0)
                .foregroundStyle(GrainyColors.etchedSilver)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(FilmSimulationType.allCases) { sim in
                        let isSelected = sim == selected
                        let isLocked = !viewModel.subscriptionState.canAccessSimulation(sim)
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            if isLocked {
                                onOpenPaywall(.lockedSimulation(simulationName: sim.displayName))
                            } else {
                                viewModel.selectFilmSimulation(sim)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(GrainyColors.fromHex(sim.accentHex))
                                    .frame(width: 6, height: 6)
                                Text(sim.displayName)
                                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.warmWhite)
                                if isLocked {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 8))
                                        .foregroundStyle(GrainyColors.meterAmber)
                                }
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .background(isSelected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func whiteBalancePresetStrip(selected: WhiteBalancePreset) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("WHITE BALANCE")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.0)
                .foregroundStyle(GrainyColors.etchedSilver)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(WhiteBalancePreset.allCases) { preset in
                        let isSelected = preset == selected
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            viewModel.updateFujifilmSetting { $0.whiteBalancePreset = preset }
                        } label: {
                            Text(preset.displayName)
                                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                                .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.warmWhite)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6.5)
                                .background(isSelected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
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
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(GrainyTypography.sectionKicker)
                .tracking(1.0)
                .foregroundStyle(GrainyColors.etchedSilver)

            HStack(spacing: 6) {
                ForEach(options) { option in
                    let active = option == selected
                    Button {
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        onSelect(option)
                    } label: {
                        Text(label(option))
                            .font(.system(size: 11.5, weight: active ? .semibold : .regular, design: .monospaced))
                            .foregroundStyle(active ? GrainyColors.warmBlack : GrainyColors.warmWhite)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(active ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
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

    // MARK: - Primary Actions & Sheets

    private var primaryActionsSection: some View {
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
                        Text(viewModel.isApplyingFullRes ? "RENDERING..." : "APPLY TO PHOTOGRAPH")
                            .font(.system(size: 12.5, weight: .semibold))
                            .tracking(0.8)
                    }
                    .foregroundStyle(GrainyColors.warmBlack)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(GrainyColors.meterAmber)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isApplyingFullRes)
            }

            Button {
                onUseRecipeInCamera(viewModel.draftRecipe)
                dismiss()
            } label: {
                Text("SHOOT WITH THIS RECIPE")
                    .font(.system(size: 12.5, weight: .semibold))
                    .tracking(0.9)
                    .foregroundStyle(GrainyColors.warmBlack)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(GrainyColors.warmWhite)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 4)
    }

    private var recipeImportSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Paste a GRAINY recipe JSON to load all simulation and color parameters.")
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.etchedSilver)

                TextEditor(text: $viewModel.importJSONInput)
                    .font(.system(size: 11, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .background(GrainyColors.darkGraphite)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                Button {
                    _ = viewModel.importRecipeFromJSON(viewModel.importJSONInput)
                } label: {
                    Text("IMPORT RECIPE")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(GrainyColors.warmBlack)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(GrainyColors.warmWhite)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(20)
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .navigationTitle("Import Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { viewModel.isImportSheetPresented = false }
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var recipeExportSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Share this recipe JSON so another photographer can load the exact settings.")
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.etchedSilver)

                ScrollView {
                    Text(viewModel.exportedRecipeJSON ?? "")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(GrainyColors.warmWhite)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .background(GrainyColors.darkGraphite)
                .clipShape(RoundedRectangle(cornerRadius: 10))

                if let json = viewModel.exportedRecipeJSON {
                    ShareLink(item: json) {
                        Text("SHARE RECIPE JSON")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(GrainyColors.warmBlack)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(GrainyColors.warmWhite)
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(20)
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .navigationTitle("Export Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { isExportSheetPresented = false }
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func labStatusBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Text(message)
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.warmWhite)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button {
                viewModel.statusMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(GrainyColors.etchedSilver)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(GrainyColors.darkGraphite)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
