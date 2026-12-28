import Foundation
import GrainyCore
import GrainyUI
import PhotosUI
import SwiftUI

/// Full Fujifilm-Inspired Recipe Studio & Camera Lab:
/// - All 11 Fujifilm-inspired Film Simulations
/// - Dynamic Range (DR100/200/400), Highlight/Shadow Tone, Color, Sharpness, High ISO NR,
///   Clarity, Grain Strength & Size, Color Chrome Effect, Color Chrome FX Blue,
///   White Balance Preset + Custom Kelvin + 2D Red/Blue Shift Pad, Simulated Aperture & Light Leaks
/// - Real-time GPU preview + Before/After split compare + PhotosPicker import
/// - Save, Edit, Rename, Duplicate, Favorite, Delete, Share Recipe Card, and JSON Import/Export
/// - Non-destructive full-resolution Gallery photo re-rendering.
struct CameraLabScreen: View {
    @Bindable var viewModel: CameraLabViewModel
    let hapticsEnabled: Bool
    let onUseRecipeInCamera: (CameraRecipe) -> Void
    let onPhotoReRendered: ((CapturedPhoto) -> Void)?
    var onOpenPaywall: (PaywallContext) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    @State private var pickedPhotoItem: PhotosPickerItem? = nil
    @State private var isExportSheetPresented: Bool = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                previewViewport
                    .frame(height: 248)
                    .padding(.horizontal, GrainySpacing.md)
                    .padding(.top, GrainySpacing.xs)

                if let status = viewModel.statusMessage {
                    labStatusBanner(status)
                        .padding(.horizontal, GrainySpacing.md)
                        .padding(.top, GrainySpacing.xs)
                }

                if let remaining = viewModel.remainingFreeRecipeSlots, remaining == 0 {
                    Button {
                        onOpenPaywall(.cameraLabRecipeLimit)
                    } label: {
                        HStack {
                            Text("FREE RECIPE QUOTA REACHED · UNLOCK UNLIMITED RECIPES")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.meterAmber)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(GrainyColors.meterAmber)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(GrainyColors.charcoalElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                .strokeBorder(GrainyColors.meterAmber.opacity(0.45), lineWidth: 0.75)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, GrainySpacing.md)
                    .padding(.top, GrainySpacing.xs)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: GrainySpacing.md) {
                        savedRecipesShelf
                        baseCameraAndModeStrip
                        parameterGroupBar
                        parameterControlsPanel
                        importExportShareRow
                        actionButtonsRow
                    }
                    .padding(GrainySpacing.md)
                }
            }
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .navigationTitle("Recipe Studio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") { dismiss() }
                        .foregroundStyle(GrainyColors.etchedSilver)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            viewModel.isSplitCompareActive.toggle()
                        } label: {
                            Image(systemName: "rectangle.lefthalf.inset.filled.arrow.left")
                                .foregroundStyle(viewModel.isSplitCompareActive ? GrainyColors.meterAmber : GrainyColors.ivoryPrimary)
                        }
                        .accessibilityLabel("Toggle before and after split comparison")

                        if viewModel.targetPhoto == nil {
                            PhotosPicker(selection: $pickedPhotoItem, matching: .images) {
                                Image(systemName: "photo.badge.plus")
                                    .foregroundStyle(GrainyColors.ivoryPrimary)
                            }
                            .accessibilityLabel("Import sample photo for preview")
                        }

                        Button("Save") {
                            viewModel.presentSaveDialog()
                        }
                        .font(GrainyTypography.cameraPlate)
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
            .alert("Save Custom Recipe", isPresented: $viewModel.isSaveSheetPresented) {
                TextField("Recipe name", text: $viewModel.saveRecipeNameInput)
                if viewModel.isEditingExistingSavedRecipe {
                    Button("Update Existing") {
                        _ = viewModel.saveDraftRecipe(asNewCopy: false)
                    }
                    Button("Save as New Copy") {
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
                    Text("Free tier custom recipe slots remaining: \(remaining) of \(SubscriptionState.freeTierCustomRecipeLimit).")
                } else {
                    Text("GRAINY Pro: Unlimited custom recipes.")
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

    // MARK: - Live GPU Viewport

    private var previewViewport: some View {
        ZStack(alignment: .bottomLeading) {
            BeforeAfterSplitView(
                processedImageData: viewModel.simulatedPreviewData ?? viewModel.originalPreviewData,
                originalImageData: viewModel.originalPreviewData,
                isSplitModeActive: viewModel.isSplitCompareActive,
                hapticsEnabled: hapticsEnabled
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
            )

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
                                .foregroundStyle(isActive ? GrainyColors.charcoalPrimary : GrainyColors.ivoryPrimary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(isActive ? GrainyColors.ivoryPrimary : GrainyColors.charcoalPrimary.opacity(0.75))
                                .clipShape(RoundedRectangle(cornerRadius: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(8)
            }
        }
    }

    // MARK: - Saved Recipes Shelf

    @ViewBuilder
    private var savedRecipesShelf: some View {
        if !viewModel.savedRecipes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("SAVED RECIPES (\(viewModel.savedRecipes.count))")
                        .font(GrainyTypography.sectionKicker)
                        .tracking(1.1)
                        .foregroundStyle(GrainyColors.etchedSilver)
                    Spacer()
                    if let remaining = viewModel.remainingFreeRecipeSlots {
                        Text("\(remaining) FREE LEFT")
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.meterAmber)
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
                                            .font(.system(size: 9))
                                            .foregroundStyle(GrainyColors.meterAmber)
                                    }
                                    Text(recipe.name.uppercased())
                                        .font(GrainyTypography.instrumentSmall)
                                        .tracking(0.6)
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

    // MARK: - Base Camera & Fujifilm Recipe Toggle

    private var baseCameraAndModeStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("BASE CAMERA BODY")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.etchedSilver)
                Spacer()
                Button("RESET") {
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
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(GrainyColors.fromHex(camera.experience.accentHex))
                                    .frame(width: 6, height: 6)
                                Text(camera.displayName)
                                    .font(GrainyTypography.instrumentSmall)
                                    .foregroundStyle(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.etchedSilver)
                                if locked {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 8))
                                        .foregroundStyle(GrainyColors.meterAmber)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(GrainyColors.charcoalElevated)
                            .overlay(
                                RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                    .strokeBorder(isSelected ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: isSelected ? 1.25 : 0.75)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Toggle(isOn: Binding(
                get: { viewModel.draftRecipe.fujifilmSettings != nil },
                set: { viewModel.toggleFujifilmRecipeMode($0) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fujifilm-Inspired Simulation Engine")
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                    Text("Enables 11 film simulations, DR100–400, Color Chrome, Clarity & 2D WB Shift.")
                        .font(.system(size: 10))
                        .foregroundStyle(GrainyColors.etchedSilver)
                }
            }
            .tint(GrainyColors.meterAmber)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(GrainyColors.charcoalElevated)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
        }
    }

    // MARK: - Grouped Parameter Tabs

    private var parameterGroupBar: some View {
        HStack(spacing: 0) {
            ForEach(LabParameterGroup.allCases) { group in
                let isSelected = (viewModel.selectedGroup == group)
                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    viewModel.selectedGroup = group
                } label: {
                    VStack(spacing: 6) {
                        Text(group.rawValue)
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .tracking(0.6)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.etchedSilver)

                        Rectangle()
                            .fill(isSelected ? GrainyColors.meterAmber : Color.clear)
                            .frame(height: 1.5)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(GrainyColors.hairlineDark).frame(height: 0.5)
        }
    }

    private var parameterControlsPanel: some View {
        let isFuji = viewModel.draftRecipe.fujifilmSettings != nil
        let fuji = viewModel.activeFujifilmSettings

        return VStack(alignment: .leading, spacing: GrainySpacing.md) {
            switch viewModel.selectedGroup {
            case .tone:
                if isFuji {
                    simulationPickerStrip(selected: fuji.filmSimulation)

                    segmentedRow(
                        title: "DYNAMIC RANGE",
                        options: DynamicRangeMode.allCases,
                        selected: fuji.dynamicRange,
                        label: { $0.displayLabel }
                    ) { next in
                        viewModel.updateFujifilmSetting { $0.dynamicRange = next }
                    }

                    fujiDialSlider("Highlight Tone", value: Double(fuji.highlightTone), range: -2.0...4.0, step: 0.5, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.highlightTone = Float(val) }
                    }
                    fujiDialSlider("Shadow Tone", value: Double(fuji.shadowTone), range: -2.0...4.0, step: 0.5, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.shadowTone = Float(val) }
                    }
                }

                dialSlider("Exposure Comp", keyPath: \.exposure, range: -2.0...2.0, step: 0.1, defaultVal: viewModel.baselineRecipe.exposure, unit: "EV")
                dialSlider("Contrast", keyPath: \.contrast, range: 0.5...1.6, step: 0.05, defaultVal: viewModel.baselineRecipe.contrast, unit: "×")
                dialSlider("Matte Fade", keyPath: \.fade, range: 0.0...0.25, step: 0.01, defaultVal: viewModel.baselineRecipe.fade, unit: "")

            case .color:
                if isFuji {
                    whiteBalancePresetStrip(selected: fuji.whiteBalancePreset)

                    if fuji.whiteBalancePreset == .customKelvin {
                        fujiDialSlider("Custom Kelvin", value: Double(fuji.customKelvin), range: 2500...10000, step: 100, defaultVal: 5500, unit: "K") { val in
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

                    fujiDialSlider("Color", value: Double(fuji.color), range: -4.0...4.0, step: 0.5, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.color = Float(val) }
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
                    dialSlider("Temperature", keyPath: \.temperature, range: 3200...8000, step: 50, defaultVal: viewModel.baselineRecipe.temperature, unit: "K")
                    dialSlider("Tint", keyPath: \.tint, range: -50...50, step: 1, defaultVal: viewModel.baselineRecipe.tint, unit: "")
                    dialSlider("Saturation", keyPath: \.saturation, range: 0.0...2.0, step: 0.05, defaultVal: viewModel.baselineRecipe.saturation, unit: "×")
                }

            case .texture:
                if isFuji {
                    segmentedRow(
                        title: "GRAIN EFFECT STRENGTH",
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

                    fujiDialSlider("Clarity", value: Double(fuji.clarity), range: -5.0...5.0, step: 1.0, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.clarity = Float(val) }
                    }
                    fujiDialSlider("Sharpness", value: Double(fuji.sharpnessStep), range: -4.0...4.0, step: 1.0, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.sharpnessStep = Float(val) }
                    }
                    fujiDialSlider("High ISO Noise Reduction", value: Double(fuji.highISONoiseReduction), range: -4.0...4.0, step: 1.0, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.highISONoiseReduction = Float(val) }
                    }
                } else {
                    dialSlider("Grain", keyPath: \.grain, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.grain, unit: "")
                    dialSlider("Sharpness", keyPath: \.sharpness, range: -0.5...1.2, step: 0.05, defaultVal: viewModel.baselineRecipe.sharpness, unit: "")
                }

            case .optics:
                dialSlider("Optical Bloom", keyPath: \.bloom, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.bloom, unit: "")
                dialSlider("Film Halation", keyPath: \.halation, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.halation, unit: "")
                dialSlider("Lens Vignette", keyPath: \.vignette, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.vignette, unit: "")

                if isFuji {
                    fujiDialSlider("Light Leak", value: Double(fuji.lightLeakIntensity), range: 0.0...1.0, step: 0.05, defaultVal: 0.0, unit: "") { val in
                        viewModel.updateFujifilmSetting { $0.lightLeakIntensity = Float(val) }
                    }

                    fujiDialSlider(
                        "Aperture (SIM · Optical Vignette)",
                        value: fuji.simulatedApertureF ?? 2.8,
                        range: 1.4...11.0,
                        step: 0.2,
                        defaultVal: 2.8,
                        unit: "f"
                    ) { val in
                        viewModel.updateFujifilmSetting { $0.simulatedApertureF = val }
                    }
                }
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

    private func simulationPickerStrip(selected: FilmSimulationType) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("FILM SIMULATION (INSPIRED SOFTWARE SIMULATION)")
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(GrainyColors.etchedSilver)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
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
                                    .font(GrainyTypography.instrumentSmall)
                                    .foregroundStyle(isSelected ? GrainyColors.charcoalPrimary : GrainyColors.ivoryPrimary)
                                if isLocked {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 8))
                                        .foregroundStyle(GrainyColors.meterAmber)
                                }
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.charcoalPrimary)
                            .overlay(
                                RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                    .strokeBorder(isSelected ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: 0.75)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func whiteBalancePresetStrip(selected: WhiteBalancePreset) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("WHITE BALANCE")
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(GrainyColors.etchedSilver)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(WhiteBalancePreset.allCases) { preset in
                        let isSelected = preset == selected
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            viewModel.updateFujifilmSetting { $0.whiteBalancePreset = preset }
                        } label: {
                            Text(preset.displayName.uppercased())
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(isSelected ? GrainyColors.charcoalPrimary : GrainyColors.ivoryPrimary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.charcoalPrimary)
                                .overlay(
                                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                        .strokeBorder(isSelected ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: 0.75)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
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
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(GrainyColors.etchedSilver)

            HStack(spacing: 6) {
                ForEach(options) { option in
                    let active = option == selected
                    Button {
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        onSelect(option)
                    } label: {
                        Text(label(option))
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(active ? GrainyColors.charcoalPrimary : GrainyColors.ivoryPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(active ? GrainyColors.ivoryPrimary : GrainyColors.charcoalPrimary)
                            .overlay(
                                RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                    .strokeBorder(active ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: 0.75)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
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

    // MARK: - Import, Export & Share Recipe

    private var importExportShareRow: some View {
        HStack(spacing: 8) {
            ShareLink(item: viewModel.shareableRecipeCardText) {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.arrow.up")
                    Text("SHARE CARD")
                }
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(GrainyColors.ivoryPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(GrainyColors.charcoalElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                        .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                )
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
            }

            Button {
                if viewModel.subscriptionState.canUseRecipeImportExport {
                    _ = viewModel.prepareExportJSON()
                    isExportSheetPresented = true
                } else {
                    onOpenPaywall(.recipeStudioPro)
                }
            } label: {
                HStack(spacing: 4) {
                    Text("EXPORT JSON")
                    if !viewModel.subscriptionState.canUseRecipeImportExport {
                        Image(systemName: "lock.fill").font(.system(size: 8))
                    }
                }
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(GrainyColors.ivoryPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(GrainyColors.charcoalElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                        .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                )
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
            }
            .buttonStyle(.plain)

            Button {
                if viewModel.subscriptionState.canUseRecipeImportExport {
                    viewModel.isImportSheetPresented = true
                } else {
                    onOpenPaywall(.recipeStudioPro)
                }
            } label: {
                HStack(spacing: 4) {
                    Text("IMPORT JSON")
                    if !viewModel.subscriptionState.canUseRecipeImportExport {
                        Image(systemName: "lock.fill").font(.system(size: 8))
                    }
                }
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(GrainyColors.ivoryPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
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

    private var recipeImportSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: GrainySpacing.md) {
                Text("Paste a GRAINY recipe JSON shared by another photographer to import all simulation and color settings.")
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.etchedSilver)

                TextEditor(text: $viewModel.importJSONInput)
                    .font(.system(size: 11, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .background(GrainyColors.charcoalElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                            .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))

                Button {
                    _ = viewModel.importRecipeFromJSON(viewModel.importJSONInput)
                } label: {
                    Text("IMPORT RECIPE")
                        .font(GrainyTypography.cameraPlate)
                        .tracking(1.0)
                        .foregroundStyle(GrainyColors.charcoalPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(GrainyColors.ivoryPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                }
                .buttonStyle(.plain)
            }
            .padding(GrainySpacing.lg)
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .navigationTitle("Import Recipe JSON")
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
            VStack(alignment: .leading, spacing: GrainySpacing.md) {
                Text("Share this recipe JSON so other photographers can import the exact simulation parameters.")
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.etchedSilver)

                ScrollView {
                    Text(viewModel.exportedRecipeJSON ?? "")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                .background(GrainyColors.charcoalElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                        .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                )
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))

                if let json = viewModel.exportedRecipeJSON {
                    ShareLink(item: json) {
                        Text("SHARE RECIPE JSON")
                            .font(GrainyTypography.cameraPlate)
                            .tracking(1.0)
                            .foregroundStyle(GrainyColors.charcoalPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(GrainyColors.ivoryPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    }
                }
            }
            .padding(GrainySpacing.lg)
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .navigationTitle("Export Recipe JSON")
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

    // MARK: - Primary Actions

    private var actionButtonsRow: some View {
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
                    HStack {
                        if viewModel.isApplyingFullRes {
                            ProgressView().tint(GrainyColors.charcoalPrimary)
                        }
                        Text(viewModel.isApplyingFullRes ? "RENDERING FULL RESOLUTION..." : "APPLY & RE-RENDER PHOTO (FULL RES)")
                            .font(GrainyTypography.cameraPlate)
                            .tracking(0.9)
                    }
                    .foregroundStyle(GrainyColors.charcoalPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(GrainyColors.meterAmber)
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isApplyingFullRes)
            }

            Button {
                onUseRecipeInCamera(viewModel.draftRecipe)
                dismiss()
            } label: {
                Text("SHOOT WITH THIS RECIPE IN CAMERA")
                    .font(GrainyTypography.cameraPlate)
                    .tracking(1.0)
                    .foregroundStyle(GrainyColors.charcoalPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(GrainyColors.ivoryPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 4)
    }

    private func labStatusBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Text(message)
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.ivoryPrimary)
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
        .background(GrainyColors.anodizedMetal)
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }
}
