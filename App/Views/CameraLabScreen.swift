import Foundation
import GrainyCore
import GrainyUI
import PhotosUI
import SwiftUI

/// Interactive 11-parameter darkroom recipe studio with live GPU preview, split/hold compare,
/// base-camera selection, saved recipes shelf (save, rename, duplicate, favorite, delete),
/// PhotosPicker sample import, live shooting activation, and non-destructive Gallery re-rendering.
struct CameraLabScreen: View {
    @Bindable var viewModel: CameraLabViewModel
    let hapticsEnabled: Bool
    let onUseRecipeInCamera: (CameraRecipe) -> Void
    let onPhotoReRendered: ((CapturedPhoto) -> Void)?
    var onOpenPaywall: (PaywallContext) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    @State private var pickedPhotoItem: PhotosPickerItem? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                previewViewport
                    .frame(height: 270)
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
                        baseCameraStrip
                        parameterGroupBar
                        parameterSlidersPanel
                        actionButtonsRow
                    }
                    .padding(GrainySpacing.md)
                }
            }
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .navigationTitle("Camera Lab")
            .navigationBarTitleDisplayMode(.inline)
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

    // MARK: - Base Camera Emulsion Selector

    private var baseCameraStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("BASE EMULSION")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.etchedSilver)
                Spacer()
                Button("RESET TO BASE") {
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
                        Button {
                            GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                            viewModel.selectBaseCamera(camera)
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(GrainyColors.fromHex(camera.experience.accentHex))
                                    .frame(width: 6, height: 6)
                                Text(camera.displayName)
                                    .font(GrainyTypography.instrumentSmall)
                                    .foregroundStyle(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.etchedSilver)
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
        }
    }

    // MARK: - Grouped 11-Parameter Controls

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
                            .font(GrainyTypography.instrumentSmall)
                            .tracking(1.0)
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

    private var parameterSlidersPanel: some View {
        VStack(spacing: GrainySpacing.md) {
            switch viewModel.selectedGroup {
            case .tone:
                dialSlider("Exposure", keyPath: \.exposure, range: -2.0...2.0, step: 0.1, defaultVal: viewModel.baselineRecipe.exposure, unit: "EV")
                dialSlider("Contrast", keyPath: \.contrast, range: 0.5...1.6, step: 0.05, defaultVal: viewModel.baselineRecipe.contrast, unit: "×")
                dialSlider("Fade", keyPath: \.fade, range: 0.0...0.25, step: 0.01, defaultVal: viewModel.baselineRecipe.fade, unit: "")

            case .color:
                dialSlider("Temperature", keyPath: \.temperature, range: 3200...8000, step: 50, defaultVal: viewModel.baselineRecipe.temperature, unit: "K")
                dialSlider("Tint", keyPath: \.tint, range: -50...50, step: 1, defaultVal: viewModel.baselineRecipe.tint, unit: "")
                dialSlider("Saturation", keyPath: \.saturation, range: 0.0...2.0, step: 0.05, defaultVal: viewModel.baselineRecipe.saturation, unit: "×")

            case .optics:
                dialSlider("Bloom", keyPath: \.bloom, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.bloom, unit: "")
                dialSlider("Halation", keyPath: \.halation, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.halation, unit: "")
                dialSlider("Vignette", keyPath: \.vignette, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.vignette, unit: "")

            case .texture:
                dialSlider("Grain", keyPath: \.grain, range: 0.0...1.0, step: 0.02, defaultVal: viewModel.baselineRecipe.grain, unit: "")
                dialSlider("Sharpness", keyPath: \.sharpness, range: -0.5...1.2, step: 0.05, defaultVal: viewModel.baselineRecipe.sharpness, unit: "")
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
