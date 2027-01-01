import Foundation
import GrainyCamera
import GrainyCore
import GrainyStorage
import GrainyUI
import PhotosUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Dazz Cam-inspired physical camera shooting screen:
/// - Full-focus live Metal viewfinder on pure warm-black with minimal floating telemetry pills
/// - Adaptive experience across Digital (Fujifilm simulations & quick dials), Analog (film canister & exposure counter),
///   and CCD (compact digicam readouts)
/// - Crisp 5-icon minimalist action strip and tactile physical bottom deck featuring
///   recent photo thumbnail, large double-ring white shutter release, and the active 3D camera body switcher.
struct CameraScreen: View {
    @Bindable var viewModel: CameraViewModel
    let calibrationViewModel: CalibrationViewModel
    let filmRollViewModel: FilmRollViewModel
    let photoVault: any PhotoVaultServicing
    let settingsStore: AppSettingsStore
    let onOpenGallery: () -> Void
    let onOpenGalleryRolls: () -> Void
    var onOpenCollectionCameras: () -> Void = {}
    let onOpenFilmLibrary: () -> Void
    let makeLabViewModel: () -> CameraLabViewModel
    var onOpenPaywall: (PaywallContext) -> Void = { _ in }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var inspectedRoll: FilmRoll? = nil
    @State private var importedPhotoItem: PhotosPickerItem? = nil

    private var lang: AppLanguage {
        settingsStore.settings.language
    }

    private var isCCDMode: Bool {
        !viewModel.isNormalModeEnabled && viewModel.activeCamera.category == .ccdDigital
    }

    var body: some View {
        VStack(spacing: 0) {
            minimalTopBar
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 6)

            // Dominant live viewfinder with floating lower-edge Dazz-style circular telemetry pills
            // + live Double Exposure alignment HUD + Polaroid chemical developing eject card
            ZStack(alignment: .bottom) {
                viewfinderSection
                    .padding(.horizontal, 6)

                if viewModel.isDoubleExposureEnabled && viewModel.authorizationStatus == .authorized {
                    VStack {
                        doubleExposureStatusBanner
                            .padding(.top, 10)
                            .padding(.horizontal, 16)
                        Spacer()
                    }
                }

                if viewModel.authorizationStatus == .authorized {
                    floatingViewfinderTelemetryBar
                        .padding(.horizontal, 18)
                        .padding(.bottom, 14)
                }

                if let instantPrint = viewModel.developingInstantPrint {
                    PolaroidDevelopingCardOverlay(
                        instantPrint: instantPrint,
                        hapticsEnabled: settingsStore.settings.shutterHapticsEnabled,
                        language: lang,
                        onOpenGallery: {
                            viewModel.dismissDevelopingInstantPrint()
                            onOpenGallery()
                        },
                        onDismiss: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                viewModel.dismissDevelopingInstantPrint()
                            }
                        }
                    )
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .zIndex(20)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Contextual slide-in panel (Fujifilm simulation strip OR Hardware EV dial)
            if viewModel.isQuickControlDrawerVisible {
                contextualCameraControlStrip
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if viewModel.isExposureDialVisible {
                exposureBiasPanel
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let notice = viewModel.statusNotice {
                noticeBanner(notice)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }

            // Dazz Cam-inspired minimalist icon strip + PHOTO/VIDEO selector + physical bottom deck
            VStack(spacing: 12) {
                hardwareIconActionBar
                mediaModeStrip
                physicalBottomDeck
            }
            .padding(.horizontal, 22)
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
        .background(GrainyColors.warmBlack.ignoresSafeArea())
        .task {
            await viewModel.onCameraAppear()
        }
        .onDisappear {
            // Keep AVCaptureSession streaming while CameraLabScreen or FilmSelectorSheet
            // is presented on top so their live Metal viewfinder previews run at 60fps!
            guard !viewModel.isCameraLabPresented && !viewModel.isFilmSelectorPresented else { return }
            Task {
                await viewModel.onCameraDisappear()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            Task {
                await viewModel.handleSceneActiveChange(newPhase == .active)
            }
        }
        .onChange(of: viewModel.isFilmAdvancing) { _, advancing in
            if advancing {
                GrainyHaptics.filmAdvance(enabled: settingsStore.settings.shutterHapticsEnabled)
            }
        }
        .onChange(of: importedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    await viewModel.importPhotoFromLibrary(data: data)
                }
                importedPhotoItem = nil
            }
        }
        .sheet(isPresented: $viewModel.isCameraSwitcherPresented) {
            QuickCameraSwitcherSheet(
                viewModel: viewModel,
                calibrationViewModel: calibrationViewModel,
                hapticsEnabled: settingsStore.settings.shutterHapticsEnabled,
                onOpenCalibrationMatrix: {
                    viewModel.isCameraSwitcherPresented = false
                    viewModel.isCalibrationMatrixPresented = true
                },
                onOpenManageCollection: {
                    viewModel.isCameraSwitcherPresented = false
                    viewModel.isCameraShelfManagerPresented = true
                },
                onOpenWatermarkConfig: {
                    viewModel.isCameraSwitcherPresented = false
                    viewModel.isWatermarkConfigPresented = true
                },
                onOpenCameraSpecs: {
                    viewModel.isCameraSwitcherPresented = false
                    viewModel.isCameraSpecsPresented = true
                },
                onOpenCameraLab: {
                    viewModel.isCameraSwitcherPresented = false
                    viewModel.isCameraLabPresented = true
                },
                onOpenPaywall: { context in
                    viewModel.isCameraSwitcherPresented = false
                    onOpenPaywall(context)
                }
            )
            .presentationDetents([.fraction(0.72), .large])
            .presentationDragIndicator(.hidden)
            .presentationBackground(GrainyColors.warmBlack)
        }
        .sheet(isPresented: $viewModel.isCameraShelfManagerPresented) {
            CameraShelfManagerSheet(
                viewModel: viewModel,
                hapticsEnabled: settingsStore.settings.shutterHapticsEnabled,
                language: lang
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $viewModel.isWatermarkConfigPresented) {
            DateStampAndFrameSheet(
                viewModel: viewModel,
                hapticsEnabled: settingsStore.settings.shutterHapticsEnabled,
                language: lang
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $viewModel.isFilmSelectorPresented) {
            FilmSelectorSheet(
                filmStocks: viewModel.availableFilmStocks,
                activeFilmStockID: viewModel.activeFilmStock?.id,
                activeCamera: viewModel.activeCamera,
                activeFilmRoll: viewModel.activeFilmRoll,
                subscriptionState: viewModel.subscriptionState,
                calibrationViewModel: calibrationViewModel,
                hapticsEnabled: settingsStore.settings.shutterHapticsEnabled,
                liveFrameStore: viewModel.liveFrameStore,
                isLiveCameraAvailable: viewModel.sessionState == .running,
                language: lang,
                onSelectNative: {
                    viewModel.selectFilmStock(nil)
                },
                onSelectFreestyle: { stock in
                    viewModel.selectFilmStock(stock)
                },
                onLoadAsRoll: { stock in
                    if viewModel.isFilmStockLocked(stock) {
                        onOpenPaywall(.lockedFilmStock(stockName: stock.name))
                        return
                    }
                    viewModel.selectFilmStock(stock)
                    filmRollViewModel.selectedCamera = viewModel.activeCamera
                    filmRollViewModel.selectedFilmStock = stock
                    filmRollViewModel.selectedCapacity = filmRollViewModel.canSelectCapacity(stock.defaultExposures)
                        ? stock.defaultExposures
                        : .twelve
                    filmRollViewModel.newRollTitle = stock.name
                    filmRollViewModel.isBlindModeEnabled = false
                    if let roll = filmRollViewModel.createAndLoadRoll() {
                        viewModel.loadFilmRoll(roll)
                    }
                },
                onApplyTunedFilmStock: { stock, tunedRecipe in
                    viewModel.selectFilmStockWithTunedRecipe(stock, recipe: tunedRecipe)
                },
                onOpenRollManager: {
                    viewModel.isFilmSelectorPresented = false
                    viewModel.isFilmRollSheetPresented = true
                },
                onOpenPaywall: { context in
                    viewModel.isFilmSelectorPresented = false
                    onOpenPaywall(context)
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground(GrainyColors.warmBlack)
        }
        .sheet(isPresented: $viewModel.isCameraSpecsPresented) {
            CameraSpecsSheet(
                profile: viewModel.activeCamera,
                onOpenCalibrationMatrix: {
                    viewModel.isCameraSpecsPresented = false
                    viewModel.isCalibrationMatrixPresented = true
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $viewModel.isCalibrationMatrixPresented) {
            CameraCalibrationMatrixView(
                viewModel: calibrationViewModel,
                activeCameraID: viewModel.activeCamera.id,
                onSelectCamera: { profile in
                    GrainyHaptics.cameraSwitch(enabled: settingsStore.settings.shutterHapticsEnabled)
                    viewModel.selectCamera(profile)
                }
            )
        }
        .fullScreenCover(isPresented: $viewModel.isCameraLabPresented, onDismiss: {
            viewModel.refreshSavedRecipes()
        }) {
            CameraLabScreen(
                viewModel: makeLabViewModel(),
                hapticsEnabled: settingsStore.settings.shutterHapticsEnabled,
                language: lang,
                onUseRecipeInCamera: { recipe in
                    viewModel.selectCustomRecipe(recipe)
                },
                onPhotoReRendered: nil,
                onOpenPaywall: { context in
                    viewModel.isCameraLabPresented = false
                    onOpenPaywall(context)
                }
            )
        }
        .sheet(isPresented: $viewModel.isFilmRollSheetPresented) {
            FilmRollLoadSheet(
                viewModel: filmRollViewModel,
                activeRoll: viewModel.activeFilmRoll,
                hapticsEnabled: settingsStore.settings.shutterHapticsEnabled,
                onRollLoaded: { loadedRoll in
                    viewModel.loadFilmRoll(loadedRoll)
                },
                onUnloadActiveRoll: {
                    viewModel.unloadActiveRollFromViewfinder()
                },
                onOpenRollDetail: { roll in
                    inspectedRoll = roll
                },
                onOpenPaywall: { context in
                    viewModel.isFilmRollSheetPresented = false
                    onOpenPaywall(context)
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: Binding(
            get: { viewModel.completedRollReadyToDevelop ?? inspectedRoll },
            set: { newVal in
                if newVal == nil {
                    viewModel.completedRollReadyToDevelop = nil
                    inspectedRoll = nil
                }
            }
        )) { roll in
            NavigationStack {
                FilmRollDetailScreen(
                    viewModel: filmRollViewModel,
                    initialRoll: roll,
                    photoVault: photoVault,
                    hapticsEnabled: settingsStore.settings.shutterHapticsEnabled,
                    onReturnToCamera: {
                        viewModel.completedRollReadyToDevelop = nil
                        inspectedRoll = nil
                    },
                    onOpenPhoto: { _, _ in
                        viewModel.completedRollReadyToDevelop = nil
                        inspectedRoll = nil
                        onOpenGalleryRolls()
                    }
                )
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") {
                            viewModel.completedRollReadyToDevelop = nil
                            inspectedRoll = nil
                        }
                        .foregroundStyle(GrainyColors.meterAmber)
                    }
                }
            }
        }
    }

    // MARK: - Minimal Top Header Strip (Quiet Hardware Marking)

    private var minimalTopBar: some View {
        HStack(spacing: 10) {
            Button {
                GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                if viewModel.isNormalModeEnabled {
                    viewModel.isCameraSwitcherPresented = true
                } else {
                    viewModel.isCameraSpecsPresented = true
                }
            } label: {
                HStack(spacing: 6) {
                    Circle()
                        .fill(viewModel.isNormalModeEnabled ? GrainyColors.warmWhite : GrainyColors.fromHex(viewModel.activeCamera.experience.accentHex))
                        .frame(width: 6, height: 6)
                    Text(viewModel.isNormalModeEnabled ? "NORMAL" : viewModel.activeCamera.displayName)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(1.0)
                        .foregroundStyle(GrainyColors.warmWhite)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)

            Spacer(minLength: 6)

            // Quiet adaptive telemetry readout (Normal Neutral vs Digital ISO/Shutter vs Analog Stock/Roll vs CCD Mode)
            if viewModel.isNormalModeEnabled {
                Text("NEUTRAL · SDR P3")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.etchedSilver)
            } else if viewModel.isDigitalSimulationMode {
                Text("\(viewModel.activeISODisplayLabel) · \(viewModel.activeCamera.experience.defaultShutterLabel)")
                    .font(GrainyTypography.instrumentSmall)
                    .monospacedDigit()
                    .foregroundStyle(GrainyColors.etchedSilver)
            } else if isCCDMode {
                Text("CCD · FINE · \(viewModel.activeISODisplayLabel)")
                    .font(GrainyTypography.instrumentSmall)
                    .monospacedDigit()
                    .foregroundStyle(GrainyColors.sageOlive)
            } else if let roll = viewModel.activeFilmRoll {
                Text("\(roll.remainingExposures) EXP LEFT")
                    .font(GrainyTypography.instrumentSmall)
                    .monospacedDigit()
                    .foregroundStyle(GrainyColors.meterAmber)
            } else {
                Text(viewModel.activeFilmStock?.code ?? viewModel.activeCamera.experience.filmStockCode)
                    .font(GrainyTypography.instrumentSmall)
                    .monospacedDigit()
                    .foregroundStyle(GrainyColors.etchedSilver)
            }

            // Quick 1-tap Normal (Neutral) toggle pill
            Button {
                GrainyHaptics.cameraSwitch(enabled: settingsStore.settings.shutterHapticsEnabled)
                withAnimation(.easeInOut(duration: 0.18)) {
                    viewModel.toggleNormalMode()
                }
            } label: {
                Text("NORM")
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(viewModel.isNormalModeEnabled ? GrainyColors.warmBlack : GrainyColors.etchedSilver)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(viewModel.isNormalModeEnabled ? GrainyColors.warmWhite : Color.white.opacity(0.08))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(viewModel.isNormalModeEnabled ? "Normal neutral mode active" : "Switch to Normal neutral mode")

            // Live Photo indicator toggle when supported (or already enabled)
            if viewModel.capabilities.isLivePhotoSupported || settingsStore.settings.livePhotoEnabled {
                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    viewModel.toggleLivePhoto()
                } label: {
                    Image(systemName: settingsStore.settings.livePhotoEnabled ? "livephoto" : "livephoto.slash")
                        .font(.system(size: 13, weight: .regular))
                        .foregroundStyle(settingsStore.settings.livePhotoEnabled ? GrainyColors.meterAmber : GrainyColors.etchedSilver)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(settingsStore.settings.livePhotoEnabled ? "Live Photo on" : "Live Photo off")
            }

            // Aspect ratio subtle tap
            Button {
                GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                withAnimation(.easeInOut(duration: 0.2)) {
                    viewModel.cycleAspectRatio()
                }
            } label: {
                Text(viewModel.aspectRatio.displayLabel)
                    .font(GrainyTypography.instrumentSmall)
                    .monospacedDigit()
                    .foregroundStyle(GrainyColors.warmWhite.opacity(0.85))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Aspect ratio \(viewModel.aspectRatio.displayLabel)")

            HStack(spacing: 4) {
                // Subtle Live Histogram toggle (Leica/Fuji pro exposure meter)
                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    withAnimation(.easeInOut(duration: 0.16)) {
                        viewModel.toggleLiveHistogram()
                    }
                } label: {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.system(size: 12.5, weight: .regular))
                        .foregroundStyle(viewModel.isLiveHistogramEnabled ? GrainyColors.meterAmber : GrainyColors.etchedSilver)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Toggle live luminance histogram")

                // Subtle Electronic Spirit Horizon Level toggle
                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    withAnimation(.easeInOut(duration: 0.16)) {
                        viewModel.toggleHorizonLevel()
                    }
                } label: {
                    Image(systemName: "level")
                        .font(.system(size: 12.5, weight: .regular))
                        .foregroundStyle(viewModel.isHorizonLevelEnabled ? GrainyColors.meterAmber : GrainyColors.etchedSilver)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Toggle electronic horizon level")

                // Subtle 3x3 grid toggle
                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    settingsStore.settings.showCompositionGrid.toggle()
                } label: {
                    Image(systemName: "grid")
                        .font(.system(size: 12.5, weight: .regular))
                        .foregroundStyle(settingsStore.settings.showCompositionGrid ? GrainyColors.meterAmber : GrainyColors.etchedSilver)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Toggle composition grid")
            }
        }
    }

    // MARK: - Floating Lower-Edge Viewfinder Telemetry Pills (Dazz Cam Signature)

    private var floatingViewfinderTelemetryBar: some View {
        HStack(spacing: 8) {
            // Left circular pill: Film Roll / Film Counter OR Date Stamp
            Button {
                GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                if viewModel.activeCamera.experience.supportsFilmRollSelection {
                    viewModel.isFilmSelectorPresented = true
                } else if viewModel.isDigitalSimulationMode {
                    viewModel.isCameraLabPresented = true
                } else {
                    viewModel.cycleDateStampStyle()
                }
            } label: {
                DazzViewfinderPill(isActive: viewModel.activeFilmRoll != nil || (isCCDMode && viewModel.dateStampStyle != .none)) {
                    HStack(spacing: 4) {
                        if let roll = viewModel.activeFilmRoll {
                            Image(systemName: roll.isBlindMode ? "lock.fill" : "film")
                                .font(.system(size: 11, weight: .medium))
                            Text("\(roll.remainingExposures)")
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .monospacedDigit()
                        } else if viewModel.isDigitalSimulationMode {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 12, weight: .medium))
                        } else if viewModel.activeCamera.experience.supportsFilmRollSelection {
                            Image(systemName: "film")
                                .font(.system(size: 12, weight: .medium))
                        } else {
                            Text(viewModel.dateStampStyle == .none ? "DATE" : "'26")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(viewModel.isDigitalSimulationMode ? "Open Fujifilm Recipe Menu" : "Select Film Stock")

            Spacer(minLength: 4)

            // Center cluster: Mode/Sim/WB pill + Focal Length circle + Exposure Compensation pill
            HStack(spacing: 7) {
                // Active Simulation / Film Stock / Normal pill
                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    if viewModel.isNormalModeEnabled {
                        viewModel.isCameraSwitcherPresented = true
                    } else if viewModel.isDigitalSimulationMode {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            viewModel.isQuickControlDrawerVisible.toggle()
                            if viewModel.isQuickControlDrawerVisible {
                                viewModel.isExposureDialVisible = false
                            }
                        }
                    } else if viewModel.activeCamera.experience.supportsFilmRollSelection {
                        viewModel.isFilmSelectorPresented = true
                    } else {
                        viewModel.cycleDateStampStyle()
                    }
                } label: {
                    DazzViewfinderPill(isActive: viewModel.isNormalModeEnabled || viewModel.isQuickControlDrawerVisible || viewModel.isDigitalSimulationMode) {
                        HStack(spacing: 4) {
                            if viewModel.isNormalModeEnabled {
                                Text("NORMAL")
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            } else if viewModel.isDigitalSimulationMode {
                                Text(viewModel.activeDigitalFujifilmSettings.filmSimulation.shortCode)
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                            } else if let stock = viewModel.activeFilmStock {
                                Text(stock.code)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            } else {
                                Image(systemName: "thermometer.medium")
                                    .font(.system(size: 12, weight: .medium))
                            }
                        }
                    }
                }
                .buttonStyle(.plain)

                // Focal length / rear lens switcher circle ("26" / "13" / "52" mm)
                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    viewModel.cycleRearLens()
                } label: {
                    DazzViewfinderPill(isActive: false) {
                        Text(focalLengthPillLabel)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Switch focal length, current \(viewModel.formattedZoomLabel)")

                // Hardware ISP White Balance quick lock pill (AWB / 5500K / 6500K / 4000K / 2800K)
                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    viewModel.cycleHardwareWhiteBalance()
                } label: {
                    DazzViewfinderPill(isActive: viewModel.hardwareWBMode != .auto) {
                        Text(viewModel.hardwareWBMode.shortCode)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .monospacedDigit()
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hardware white balance \(viewModel.hardwareWBMode.displayName)")

                // Exposure Compensation pill (☀️ 0)
                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    withAnimation(.easeInOut(duration: 0.18)) {
                        viewModel.isExposureDialVisible.toggle()
                        if viewModel.isExposureDialVisible {
                            viewModel.isQuickControlDrawerVisible = false
                        }
                    }
                } label: {
                    DazzViewfinderPill(isActive: viewModel.isExposureDialVisible) {
                        HStack(spacing: 4) {
                            Image(systemName: "sun.max")
                                .font(.system(size: 12, weight: .medium))
                            Text(formattedEVShort)
                                .font(.system(size: 12, weight: .medium, design: .default).monospacedDigit())
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Exposure compensation \(formattedEVShort)")
            }

            Spacer(minLength: 4)

            // Right circular pill: Quick Optical Lens / Starlight / Dream Glow / Fisheye switcher
            Button {
                GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                let all = OpticalLensAttachment.allCases
                let idx = all.firstIndex(of: viewModel.activeLensAttachment) ?? 0
                viewModel.selectLensAttachment(all[(idx + 1) % all.count])
            } label: {
                DazzViewfinderPill(isActive: !viewModel.isNormalModeEnabled && viewModel.activeLensAttachment != .standard) {
                    HStack(spacing: 4) {
                        Image(systemName: viewModel.activeLensAttachment == .starlight ? "sparkles" : "camera.filters")
                            .font(.system(size: 11, weight: .medium))
                        Text(viewModel.activeLensAttachment == .standard ? "FX" : viewModel.activeLensAttachment.shortCode)
                            .font(.system(size: 10.5, weight: .semibold, design: .default))
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cycle optical lens attachment \(viewModel.activeLensAttachment.displayName)")
        }
    }

    private var doubleExposureStatusBanner: some View {
        let hasFirst = viewModel.doubleExposureFirstFrame != nil
        return HStack(spacing: 8) {
            Circle()
                .fill(hasFirst ? GrainyColors.meterAmber : GrainyColors.warmWhite)
                .frame(width: 6, height: 6)

            Text(hasFirst
                ? L10n.t("2× EXP · ALIGN FRAME 2", vi: "PHƠI KÉP · CĂN TẤM 2/2", language: lang)
                : L10n.t("2× EXP · SHOOT FRAME 1", vi: "PHƠI KÉP · CHỤP TẤM 1/2", language: lang))
                .font(.system(size: 11, weight: .semibold, design: .default))
                .foregroundStyle(GrainyColors.warmWhite)

            Button {
                GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                viewModel.cycleDoubleExposureBlendMode()
            } label: {
                Text(viewModel.doubleExposureBlendMode.displayLabel)
                    .font(.system(size: 10, weight: .bold, design: .default))
                    .foregroundStyle(GrainyColors.warmBlack)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(GrainyColors.meterAmber)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            if hasFirst {
                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    viewModel.cancelDoubleExposureFirstFrame()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(GrainyColors.etchedSilver)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.68))
        .overlay(Capsule().strokeBorder(GrainyColors.meterAmber.opacity(0.45), lineWidth: 0.75))
        .clipShape(Capsule())
    }

    private var mediaModeStrip: some View {
        HStack(spacing: 18) {
            ForEach(CaptureMediaMode.allCases) { mode in
                let active = viewModel.captureMediaMode == mode
                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    withAnimation(.easeInOut(duration: 0.16)) {
                        viewModel.selectCaptureMediaMode(mode)
                    }
                } label: {
                    Text(mode == .photo
                        ? L10n.t("PHOTO", vi: "ẢNH", language: lang)
                        : L10n.t("VIDEO", vi: "VIDEO", language: lang))
                        .font(.system(size: 11, weight: active ? .semibold : .regular, design: .default))
                        .tracking(0.9)
                        .foregroundStyle(active ? (mode == .video ? GrainyColors.safelightCrimson : GrainyColors.meterAmber) : GrainyColors.mutedSilver)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isRecordingVideo)
            }
        }
    }

    private var focalLengthPillLabel: String {
        if viewModel.selectedLens == .front { return "FR" }
        let mm = Int((Double(viewModel.activeCamera.experience.focalLengthHintMM) * viewModel.currentZoomFactor).rounded())
        return "\(mm)"
    }

    private var formattedEVShort: String {
        if abs(viewModel.exposureBiasEV) < 0.05 { return "0" }
        return String(format: "%+.1f", viewModel.exposureBiasEV)
    }

    // MARK: - Contextual Collapsible Trays (Fujifilm Quick Controls / Exposure Dial)

    private var contextualCameraControlStrip: some View {
        let fuji = viewModel.activeDigitalFujifilmSettings

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("FILM SIMULATION · \(fuji.filmSimulation.displayName.uppercased())")
                    .font(GrainyTypography.instrumentSmall)
                    .tracking(0.8)
                    .foregroundStyle(GrainyColors.etchedSilver)
                Spacer()
                Button {
                    viewModel.isQuickControlDrawerVisible = false
                    viewModel.isCameraLabPresented = true
                } label: {
                    Text("RECIPE MENU →")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.meterAmber)
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(FilmSimulationType.allCases) { sim in
                        let selected = fuji.filmSimulation == sim
                        let locked = viewModel.isSimulationLocked(sim)
                        Button {
                            GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                            if locked {
                                onOpenPaywall(.lockedSimulation(simulationName: sim.displayName))
                            } else {
                                viewModel.selectFilmSimulation(sim)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(GrainyColors.fromHex(sim.accentHex))
                                    .frame(width: 6, height: 6)
                                Text(sim.shortCode)
                                    .font(GrainyTypography.instrumentSmall)
                                    .foregroundStyle(selected ? GrainyColors.warmBlack : GrainyColors.warmWhite)
                                if locked {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 8))
                                        .foregroundStyle(GrainyColors.meterAmber)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(selected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 6) {
                compactDialChip(label: "DR", value: fuji.dynamicRange.displayLabel) {
                    let all = DynamicRangeMode.allCases
                    let idx = all.firstIndex(of: fuji.dynamicRange) ?? 0
                    viewModel.updateQuickFujifilmSetting { $0.dynamicRange = all[(idx + 1) % all.count] }
                }
                compactDialChip(label: "WB", value: fuji.whiteBalancePreset.shortCode) {
                    let all = WhiteBalancePreset.allCases
                    let idx = all.firstIndex(of: fuji.whiteBalancePreset) ?? 0
                    viewModel.updateQuickFujifilmSetting { $0.whiteBalancePreset = all[(idx + 1) % all.count] }
                }
                compactDialChip(label: "GRAIN", value: fuji.grainStrength.displayLabel) {
                    let all = GrainEffectStrength.allCases
                    let idx = all.firstIndex(of: fuji.grainStrength) ?? 0
                    viewModel.updateQuickFujifilmSetting { $0.grainStrength = all[(idx + 1) % all.count] }
                }
                compactDialChip(label: "CHROME", value: fuji.colorChromeEffect.displayLabel) {
                    let all = ColorChromeStrength.allCases
                    let idx = all.firstIndex(of: fuji.colorChromeEffect) ?? 0
                    viewModel.updateQuickFujifilmSetting { $0.colorChromeEffect = all[(idx + 1) % all.count] }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(GrainyColors.charcoalPrimary)
        .overlay(alignment: .top) {
            Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
        }
    }

    private func compactDialChip(label: String, value: String, action: @escaping () -> Void) -> some View {
        Button {
            GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
            action()
        } label: {
            VStack(spacing: 2) {
                Text(label)
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundStyle(GrainyColors.mutedSilver)
                Text(value)
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.warmWhite)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(GrainyColors.darkGraphite)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private var exposureBiasPanel: some View {
        MechanicalDialSlider(
            title: L10n.t("Exposure Compensation", vi: "Bù sáng EV", language: lang),
            value: Binding(
                get: { viewModel.exposureBiasEV },
                set: { viewModel.applyExposureBias($0) }
            ),
            range: Double(viewModel.capabilities.minExposureBias)...Double(viewModel.capabilities.maxExposureBias),
            step: 0.1,
            defaultValue: viewModel.isNormalModeEnabled ? 0.0 : Double(viewModel.activeCamera.toneResponse.exposureEV),
            unitSuffix: "EV",
            isDark: true,
            hapticsEnabled: settingsStore.settings.shutterHapticsEnabled
        )
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(GrainyColors.charcoalPrimary)
        .overlay(alignment: .top) {
            Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
        }
    }

    // MARK: - Minimalist 6-Icon Hardware Bar (Direct Dazz Cam Rhythm)

    private var hardwareIconActionBar: some View {
        HStack(spacing: 0) {
            // 1. Direct Photo Import from Apple Photos (applies active camera/lens/frame/recipe immediately)
            PhotosPicker(selection: $importedPhotoItem, matching: .images) {
                ZStack {
                    if viewModel.isImportingPhoto {
                        ProgressView()
                            .tint(GrainyColors.meterAmber)
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "photo.badge.plus")
                            .font(.system(size: 20, weight: .light))
                            .foregroundStyle(GrainyColors.warmWhite.opacity(0.92))
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Import photo from library")

            // 2. Signature Dazz Cam Double Exposure (2× EXP) toggle with live Frame 1/2 ghost alignment
            minimalIconAction(
                symbol: "square.on.square",
                badge: viewModel.isDoubleExposureEnabled ? (viewModel.doubleExposureFirstFrame != nil ? "1/2" : "2×") : nil,
                isActive: viewModel.isDoubleExposureEnabled,
                accessibility: "Toggle Double Exposure mode"
            ) {
                viewModel.toggleDoubleExposure()
            }
            .frame(maxWidth: .infinity)
            .opacity(viewModel.captureMediaMode == .video ? 0.35 : 1.0)
            .disabled(viewModel.captureMediaMode == .video)

            // 3. Contextual Primary Tool: Recipe Studio (Digital) or Film Stock (Analog)
            minimalIconAction(
                symbol: viewModel.isDigitalSimulationMode ? "slider.horizontal.3" : (viewModel.activeFilmRoll != nil ? "film.stack.fill" : "film"),
                badge: viewModel.activeFilmRoll.map { "\($0.remainingExposures)" },
                isActive: viewModel.activeRecipe != nil || viewModel.activeFilmStock != nil || viewModel.activeFilmRoll != nil,
                accessibility: viewModel.isDigitalSimulationMode ? "Recipe Studio" : "Film Stock & Roll"
            ) {
                if viewModel.isDigitalSimulationMode {
                    viewModel.isCameraLabPresented = true
                } else {
                    viewModel.isFilmSelectorPresented = true
                }
            }
            .frame(maxWidth: .infinity)

            // 4. Self-Timer
            minimalIconAction(
                symbol: "timer",
                badge: viewModel.timerDuration == .off ? nil : viewModel.timerDuration.displayLabel,
                isActive: viewModel.timerDuration != .off,
                accessibility: "Self timer \(viewModel.timerDuration.displayLabel)"
            ) {
                viewModel.cycleTimer()
            }
            .frame(maxWidth: .infinity)

            // 5. Flash
            minimalIconAction(
                symbol: viewModel.flashMode.symbolName,
                isActive: viewModel.flashMode == .on,
                accessibility: "Flash \(viewModel.flashMode.displayLabel)"
            ) {
                viewModel.cycleFlashMode()
            }
            .frame(maxWidth: .infinity)
            .opacity(viewModel.selectedLens == .front ? 0.35 : 1.0)

            // 6. Flip Camera
            minimalIconAction(
                symbol: "arrow.triangle.2.circlepath",
                isActive: viewModel.selectedLens == .front,
                accessibility: "Flip front and rear camera"
            ) {
                viewModel.toggleFrontRearCamera()
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func minimalIconAction(
        symbol: String,
        badge: String? = nil,
        isActive: Bool,
        accessibility: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
            action()
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .light))
                    .foregroundStyle(isActive ? GrainyColors.meterAmber : GrainyColors.warmWhite.opacity(0.92))
                    .frame(width: 38, height: 34)

                if let badge {
                    Text(badge)
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(GrainyColors.warmBlack)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(GrainyColors.meterAmber)
                        .clipShape(Capsule())
                        .offset(x: 6, y: -3)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibility)
    }

    // MARK: - Iconic Physical Bottom Deck (Thumbnail · Shutter · Active 3D Camera Body)

    private var physicalBottomDeck: some View {
        HStack(alignment: .center) {
            // Left: Soft-cornered recent photo thumbnail
            recentPhotoThumbnailButton

            Spacer()

            // Center: Iconic physical white double-ring shutter release (morphs to crimson REC button in Video mode)
            TactileShutterButton(
                shutterStyle: viewModel.activeCamera.experience.shutterStyle,
                isInstantCamera: !viewModel.isNormalModeEnabled && viewModel.activeCamera.experience.shootingMode == .instant,
                isVideoMode: viewModel.captureMediaMode == .video,
                isRecordingVideo: viewModel.isRecordingVideo,
                isEnabled: !viewModel.isCapturing && !viewModel.isFlashCharging,
                hapticsEnabled: settingsStore.settings.shutterHapticsEnabled,
                soundEnabled: settingsStore.settings.shutterSoundEnabled
            ) {
                let haptics = settingsStore.settings.shutterHapticsEnabled
                viewModel.handleShutterTap {
                    GrainyHaptics.dialTick(enabled: haptics)
                }
            }

            Spacer()

            // Right: Realistic miniature 3D body of the active camera (tap to open Dazz camera drawer!)
            activeCameraBodySwitcherButton
        }
    }

    private var recentPhotoThumbnailButton: some View {
        Button {
            GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
            onOpenGallery()
        } label: {
            ZStack {
                GrainyColors.darkGraphite

                #if canImport(UIKit)
                if viewModel.isFilmstripSealedByBlindRoll {
                    VStack(spacing: 2) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(GrainyColors.safelightCrimson)
                        Text("SEALED")
                            .font(.system(size: 7, weight: .bold, design: .monospaced))
                            .foregroundStyle(GrainyColors.etchedSilver)
                    }
                } else if let thumbData = viewModel.lastCapturedThumbnailData,
                          let uiImage = UIImage(data: thumbData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: 18, weight: .light))
                        .foregroundStyle(GrainyColors.etchedSilver)
                }
                #else
                Image(systemName: "photo")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(GrainyColors.etchedSilver)
                #endif
            }
            .frame(width: 54, height: 54)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open Gallery")
    }

    private var activeCameraBodySwitcherButton: some View {
        Button {
            GrainyHaptics.cameraSwitch(enabled: settingsStore.settings.shutterHapticsEnabled)
            viewModel.isCameraSwitcherPresented = true
        } label: {
            VStack(spacing: 4) {
                if viewModel.isNormalModeEnabled {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(GrainyColors.charcoalPrimary)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(GrainyColors.warmWhite.opacity(0.28), lineWidth: 1.0)
                            )
                        Image(systemName: "camera.aperture")
                            .font(.system(size: 22, weight: .light))
                            .foregroundStyle(GrainyColors.warmWhite)
                    }
                    .frame(width: 58, height: 46)
                } else {
                    CameraBodyIllustrationView(
                        style: viewModel.activeCamera.experience.bodyStyle,
                        accentHex: viewModel.activeCamera.experience.accentHex,
                        focalLengthMM: viewModel.activeCamera.experience.focalLengthHintMM,
                        badgeCode: viewModel.activeCamera.experience.filmStockCode,
                        compact: true
                    )
                    .frame(width: 64, height: 46)
                }

                Capsule()
                    .fill(viewModel.isNormalModeEnabled ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                    .overlay(
                        Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                    )
                    .overlay(
                        Text(viewModel.isNormalModeEnabled ? "NORMAL" : viewModel.activeCamera.experience.filmStockCode)
                            .font(.system(size: 8, weight: viewModel.isNormalModeEnabled ? .semibold : .medium, design: .monospaced))
                            .foregroundStyle(viewModel.isNormalModeEnabled ? GrainyColors.warmBlack : GrainyColors.etchedSilver)
                            .lineLimit(1)
                    )
                    .frame(width: 48, height: 15)
            }
            .frame(width: 68)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(viewModel.isNormalModeEnabled ? "Switch camera, currently Normal neutral mode" : "Switch camera, currently \(viewModel.activeCamera.displayName)")
    }

    // MARK: - Viewfinder Surface & Permission Cards

    @ViewBuilder
    private var viewfinderSection: some View {
        switch viewModel.authorizationStatus {
        case .notDetermined:
            permissionPrimerCard
        case .denied, .restricted:
            permissionDeniedCard
        case .authorized:
            CameraViewfinderSurface(
                frameStore: viewModel.liveFrameStore,
                sessionState: viewModel.sessionState,
                activeCamera: viewModel.activeCamera,
                aspectRatio: viewModel.aspectRatio,
                flashMode: viewModel.flashMode,
                dateStampStyle: viewModel.dateStampStyle,
                dateStampFormat: viewModel.dateStampFormat,
                dateStampPosition: viewModel.dateStampPosition,
                instantFrameStyle: viewModel.isNormalModeEnabled ? .none : viewModel.activeInstantFrame,
                currentZoomFactor: viewModel.currentZoomFactor,
                minZoomFactor: viewModel.capabilities.minZoomFactor,
                maxZoomFactor: viewModel.capabilities.maxZoomFactor,
                showFramelines: viewModel.isNormalModeEnabled ? false : settingsStore.settings.showFramelines,
                showCompositionGrid: settingsStore.settings.showCompositionGrid,
                showHorizonLevel: viewModel.isHorizonLevelEnabled,
                showLiveHistogram: viewModel.isLiveHistogramEnabled,
                hapticsEnabled: settingsStore.settings.shutterHapticsEnabled,
                isRecordingVideo: viewModel.isRecordingVideo,
                recordingDurationSeconds: viewModel.recordingDurationSeconds,
                doubleExposureGhostData: viewModel.doubleExposureGhostData,
                shutterAnimationID: viewModel.shutterAnimationID,
                useFlashStrobeOnShutter: viewModel.flashMode == .on && viewModel.capabilities.isFlashSupported,
                isFilmAdvancing: viewModel.isFilmAdvancing,
                isFlashCharging: viewModel.isFlashCharging,
                activeSimulationLabel: viewModel.isNormalModeEnabled ? "NORMAL" : (viewModel.isDigitalSimulationMode ? viewModel.activeSimulation.shortCode : viewModel.activeFilmStock?.code),
                countdownRemaining: viewModel.countdownRemaining,
                onFocusTap: { normalizedPoint in
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    viewModel.focusAndExpose(at: normalizedPoint)
                },
                onZoomChanged: { targetZoom in
                    viewModel.updatePinchZoom(targetZoom)
                },
                onCancelCountdown: {
                    viewModel.cancelCountdown()
                }
            )
        }
    }

    private var permissionPrimerCard: some View {
        VStack(spacing: 18) {
            CameraBodyIllustrationView(
                style: viewModel.activeCamera.experience.bodyStyle,
                accentHex: viewModel.activeCamera.experience.accentHex,
                focalLengthMM: viewModel.activeCamera.experience.focalLengthHintMM,
                badgeCode: viewModel.activeCamera.experience.filmStockCode,
                compact: false
            )
            .frame(width: 148, height: 108)

            VStack(spacing: 6) {
                Text("OPEN THE SHUTTER")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.6)
                    .foregroundStyle(GrainyColors.meterAmber)

                Text("Camera Access Required")
                    .font(GrainyTypography.editorialTitle)
                    .foregroundStyle(GrainyColors.warmWhite)

                Text("Allow camera access to shoot through GRAINY's real-time Metal film simulations.")
                    .font(GrainyTypography.uiBody)
                    .foregroundStyle(GrainyColors.etchedSilver)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            Button {
                Task { await viewModel.requestCameraPermission() }
            } label: {
                Text("ALLOW CAMERA ACCESS")
                    .font(GrainyTypography.cameraPlate)
                    .tracking(1.0)
                    .foregroundStyle(GrainyColors.warmBlack)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 13)
                    .background(GrainyColors.warmWhite)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GrainyColors.charcoalPrimary)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var permissionDeniedCard: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.aperture")
                .font(.system(size: 32, weight: .ultraLight))
                .foregroundStyle(GrainyColors.etchedSilver)

            Text("Camera Permission Disabled")
                .font(GrainyTypography.editorialHeadline)
                .foregroundStyle(GrainyColors.warmWhite)

            Text("Enable Camera access for GRAINY in iOS Settings to shoot live photos. Your gallery archive remains accessible.")
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.etchedSilver)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            HStack(spacing: 12) {
                Button {
                    #if canImport(UIKit)
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                    #endif
                } label: {
                    Text("OPEN SETTINGS")
                        .font(GrainyTypography.cameraPlate)
                        .foregroundStyle(GrainyColors.warmBlack)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .background(GrainyColors.warmWhite)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button(action: onOpenGallery) {
                    Text("GALLERY")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.warmWhite)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 11)
                        .overlay(Capsule().strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GrainyColors.charcoalPrimary)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func noticeBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Text(message)
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.warmWhite)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button {
                viewModel.dismissNotice()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(GrainyColors.etchedSilver)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss notice")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(GrainyColors.darkGraphite)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

/// Physical Polaroid / Instax print card that slides out of the camera after capture and
/// chemically develops from dark milky emulsion into a vibrant photograph over 3.2 seconds.
/// Tap once while developing to accelerate development; tap when developed to inspect in Gallery.
private struct PolaroidDevelopingCardOverlay: View {
    let instantPrint: CameraViewModel.DevelopingInstantPrint
    let hapticsEnabled: Bool
    let language: AppLanguage
    let onOpenGallery: () -> Void
    let onDismiss: () -> Void

    @State private var developProgress: Double = 0.0
    @State private var isEjected: Bool = false
    #if canImport(UIKit)
    @State private var decodedImage: UIImage? = nil
    #endif

    private var isDeveloped: Bool {
        developProgress >= 0.98
    }

    var body: some View {
        VStack(spacing: 10) {
            VStack(spacing: 0) {
                ZStack {
                    Color(red: 0.14, green: 0.17, blue: 0.19)

                    #if canImport(UIKit)
                    if let decodedImage {
                        Image(uiImage: decodedImage)
                            .resizable()
                            .scaledToFill()
                            .saturation(0.15 + 0.85 * developProgress)
                            .brightness(-0.42 * (1.0 - developProgress))
                            .contrast(0.68 + 0.32 * developProgress)
                            .opacity(0.20 + 0.80 * developProgress)
                    }
                    #endif

                    // Milky cyan-amber chemical fog fading out during development
                    Color(red: 0.16, green: 0.22, blue: 0.24)
                        .opacity(max(0, 0.72 * (1.0 - developProgress)))
                }
                .frame(width: 204, height: 220)
                .clipped()

                HStack {
                    Text(instantPrint.cameraName)
                        .font(.system(size: 10.5, weight: .semibold, design: .default))
                        .foregroundStyle(instantPrint.frameStyle.isDarkBorder ? GrainyColors.warmWhite.opacity(0.8) : GrainyColors.warmBlack.opacity(0.72))
                    Spacer()
                    Text(isDeveloped
                        ? L10n.t("READY", vi: "HOÀN TẤT", language: language)
                        : "\(Int((developProgress * 100).rounded()))%")
                        .font(.system(size: 10, weight: .semibold, design: .default).monospacedDigit())
                        .foregroundStyle(GrainyColors.meterAmber)
                }
                .padding(.horizontal, 12)
                .frame(height: 44)
            }
            .padding(.top, 12)
            .padding(.horizontal, 12)
            .background(GrainyColors.fromHex(instantPrint.frameStyle.borderHex))
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .shadow(color: Color.black.opacity(0.65), radius: 22, y: 12)
            .offset(y: isEjected ? 0 : 120)
            .onTapGesture {
                GrainyHaptics.dialTick(enabled: hapticsEnabled)
                if !isDeveloped {
                    withAnimation(.easeOut(duration: 0.45)) {
                        developProgress = 1.0
                    }
                } else {
                    onOpenGallery()
                }
            }

            HStack(spacing: 12) {
                Text(isDeveloped
                    ? L10n.t("Tap photo to open · Dismiss", vi: "Chạm ảnh để xem · Đóng", language: language)
                    : L10n.t("Developing print · Tap to speed up", vi: "Đang hiện ảnh · Chạm để hiện nhanh", language: language))
                    .font(.system(size: 11.5, weight: .medium, design: .default))
                    .foregroundStyle(GrainyColors.warmWhite.opacity(0.92))

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(GrainyColors.warmWhite)
                        .frame(width: 24, height: 24)
                        .background(Color.white.opacity(0.16))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(Color.black.opacity(0.75))
            .clipShape(Capsule())
        }
        .padding(.bottom, 58)
        .task(id: instantPrint.id) {
            #if canImport(UIKit)
            let rawData = instantPrint.imageData
            decodedImage = await Task.detached(priority: .userInitiated) {
                UIImage(data: rawData)
            }.value
            #endif
            withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) {
                isEjected = true
            }
            withAnimation(.easeInOut(duration: 3.2)) {
                developProgress = 1.0
            }
        }
    }
}
