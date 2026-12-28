import Foundation
import GrainyCamera
import GrainyCore
import GrainyStorage
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Adaptive camera-first shooting interface that transforms between Digital Simulation mode
/// (Fujifilm-inspired live simulations, DR, WB, EV, collapsible quick control drawer)
/// and Analog Film mode (loaded film canister, remaining exposure counter, film advance & flash recharge cues).
struct CameraScreen: View {
    @Bindable var viewModel: CameraViewModel
    let calibrationViewModel: CalibrationViewModel
    let filmRollViewModel: FilmRollViewModel
    let photoVault: any PhotoVaultServicing
    let settingsStore: AppSettingsStore
    let onOpenGallery: () -> Void
    let onOpenGalleryRolls: () -> Void
    let onOpenFilmLibrary: () -> Void
    let makeLabViewModel: () -> CameraLabViewModel
    var onOpenPaywall: (PaywallContext) -> Void = { _ in }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var inspectedRoll: FilmRoll? = nil

    private var lang: AppLanguage {
        settingsStore.settings.language
    }

    var body: some View {
        VStack(spacing: 0) {
            topControlBar
                .padding(.horizontal, GrainySpacing.md)
                .padding(.top, GrainySpacing.xs)
                .padding(.bottom, 6)

            adaptiveTelemetryStrip
                .padding(.horizontal, GrainySpacing.md)
                .padding(.bottom, 6)

            viewfinderSection
                .padding(.horizontal, GrainySpacing.sm)

            if viewModel.isQuickControlDrawerVisible {
                quickControlDrawer
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if viewModel.isExposureDialVisible {
                MechanicalDialSlider(
                    title: L10n.t("Exposure Bias (HW)", vi: "Bù sáng EV (HW)", language: lang),
                    value: Binding(
                        get: { viewModel.exposureBiasEV },
                        set: { viewModel.applyExposureBias($0) }
                    ),
                    range: Double(viewModel.capabilities.minExposureBias)...Double(viewModel.capabilities.maxExposureBias),
                    step: 0.1,
                    defaultValue: Double(viewModel.activeCamera.toneResponse.exposureEV),
                    unitSuffix: "EV",
                    isDark: true,
                    hapticsEnabled: settingsStore.settings.shutterHapticsEnabled
                )
                .padding(.horizontal, GrainySpacing.lg)
                .padding(.vertical, GrainySpacing.sm)
                .background(GrainyColors.charcoalElevated)
                .overlay(alignment: .top) {
                    Rectangle().fill(GrainyColors.hairlineDark).frame(height: 0.5)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let notice = viewModel.statusNotice {
                noticeBanner(notice)
                    .padding(.horizontal, GrainySpacing.md)
                    .padding(.top, GrainySpacing.xs)
            }

            bottomShutterDeck
                .padding(.horizontal, GrainySpacing.lg)
                .padding(.top, GrainySpacing.sm)
                .padding(.bottom, GrainySpacing.sm)
        }
        .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
        .task {
            await viewModel.onCameraAppear()
        }
        .onDisappear {
            Task {
                await viewModel.onCameraDisappear()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            Task {
                await viewModel.handleSceneActiveChange(newPhase == .active)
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
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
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

    // MARK: - Adaptive Camera Telemetry Strip (Digital vs. Analog)

    private var adaptiveTelemetryStrip: some View {
        HStack(spacing: 8) {
            if viewModel.isDigitalSimulationMode {
                let fuji = viewModel.activeDigitalFujifilmSettings
                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    withAnimation(.easeInOut(duration: 0.18)) {
                        viewModel.isQuickControlDrawerVisible.toggle()
                        if viewModel.isQuickControlDrawerVisible {
                            viewModel.isExposureDialVisible = false
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(GrainyColors.fromHex(fuji.filmSimulation.accentHex))
                            .frame(width: 6, height: 6)
                        Text(fuji.filmSimulation.shortCode)
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.meterAmber)
                        Text(fuji.dynamicRange.displayLabel)
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                        Text("·")
                            .foregroundStyle(GrainyColors.etchedSilver)
                        Text(fuji.whiteBalancePreset.shortCode)
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.etchedSilver)
                        Image(systemName: viewModel.isQuickControlDrawerVisible ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(GrainyColors.etchedSilver)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(GrainyColors.charcoalElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                            .strokeBorder(viewModel.isQuickControlDrawerVisible ? GrainyColors.meterAmber.opacity(0.6) : GrainyColors.hairlineDark, lineWidth: 0.75)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                }
                .buttonStyle(.plain)

                Spacer()

                Text("\(viewModel.activeISODisplayLabel) · \(viewModel.activeCamera.experience.defaultShutterLabel)")
                    .font(GrainyTypography.instrumentSmall)
                    .monospacedDigit()
                    .foregroundStyle(GrainyColors.etchedSilver)
            } else {
                // Analog / Special mode readout
                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    if viewModel.activeCamera.experience.supportsFilmRollSelection {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            viewModel.isQuickControlDrawerVisible.toggle()
                            if viewModel.isQuickControlDrawerVisible {
                                viewModel.isExposureDialVisible = false
                            }
                        }
                    } else {
                        viewModel.isCameraSpecsPresented = true
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "film")
                            .font(.system(size: 10))
                            .foregroundStyle(GrainyColors.meterAmber)
                        Text(viewModel.activeFilmStock?.name.uppercased() ?? viewModel.activeCamera.experience.filmStockCode)
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                            .lineLimit(1)
                        if viewModel.activeCamera.experience.supportsFilmRollSelection {
                            Image(systemName: viewModel.isQuickControlDrawerVisible ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(GrainyColors.etchedSilver)
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(GrainyColors.charcoalElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                            .strokeBorder(viewModel.isQuickControlDrawerVisible ? GrainyColors.meterAmber.opacity(0.6) : GrainyColors.hairlineDark, lineWidth: 0.75)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                }
                .buttonStyle(.plain)

                Spacer()

                if let roll = viewModel.activeFilmRoll {
                    Text("EXP \(roll.remainingExposures) LEFT · \(viewModel.activeISODisplayLabel)")
                        .font(GrainyTypography.instrumentSmall)
                        .monospacedDigit()
                        .foregroundStyle(GrainyColors.meterAmber)
                } else {
                    Text("\(viewModel.activeISODisplayLabel) · \(viewModel.activeCamera.experience.focalLengthHintMM)MM")
                        .font(GrainyTypography.instrumentSmall)
                        .monospacedDigit()
                        .foregroundStyle(GrainyColors.etchedSilver)
                }
            }
        }
    }

    // MARK: - Collapsible Quick Control Drawer (Digital Simulation OR Analog Film Stock Picker)

    private var quickControlDrawer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if viewModel.isDigitalSimulationMode {
                let fuji = viewModel.activeDigitalFujifilmSettings

                HStack {
                    Text("FILM SIMULATION (SIM)")
                        .font(GrainyTypography.instrumentSmall)
                        .tracking(0.9)
                        .foregroundStyle(GrainyColors.etchedSilver)
                    Spacer()
                    Button("RECIPE STUDIO →") {
                        viewModel.isQuickControlDrawerVisible = false
                        viewModel.isCameraLabPresented = true
                    }
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.meterAmber)
                    .buttonStyle(.plain)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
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
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(GrainyColors.fromHex(sim.accentHex))
                                        .frame(width: 6, height: 6)
                                    Text(sim.shortCode)
                                        .font(GrainyTypography.instrumentSmall)
                                        .foregroundStyle(selected ? GrainyColors.charcoalPrimary : GrainyColors.ivoryPrimary)
                                    if locked {
                                        Image(systemName: "lock.fill")
                                            .font(.system(size: 8))
                                            .foregroundStyle(GrainyColors.meterAmber)
                                    }
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(selected ? GrainyColors.ivoryPrimary : GrainyColors.charcoalPrimary)
                                .overlay(
                                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                        .strokeBorder(selected ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: 0.75)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Quick Digital Dials: DR, WB, Grain, Color Chrome
                HStack(spacing: 6) {
                    quickCyclePill(label: "DR", value: fuji.dynamicRange.displayLabel) {
                        let all = DynamicRangeMode.allCases
                        let idx = all.firstIndex(of: fuji.dynamicRange) ?? 0
                        let next = all[(idx + 1) % all.count]
                        viewModel.updateQuickFujifilmSetting { $0.dynamicRange = next }
                    }
                    quickCyclePill(label: "WB", value: fuji.whiteBalancePreset.shortCode) {
                        let all = WhiteBalancePreset.allCases
                        let idx = all.firstIndex(of: fuji.whiteBalancePreset) ?? 0
                        let next = all[(idx + 1) % all.count]
                        viewModel.updateQuickFujifilmSetting { $0.whiteBalancePreset = next }
                    }
                    quickCyclePill(label: "GRAIN", value: fuji.grainStrength.displayLabel) {
                        let all = GrainEffectStrength.allCases
                        let idx = all.firstIndex(of: fuji.grainStrength) ?? 0
                        let next = all[(idx + 1) % all.count]
                        viewModel.updateQuickFujifilmSetting { $0.grainStrength = next }
                    }
                    quickCyclePill(label: "CHROME", value: fuji.colorChromeEffect.displayLabel) {
                        let all = ColorChromeStrength.allCases
                        let idx = all.firstIndex(of: fuji.colorChromeEffect) ?? 0
                        let next = all[(idx + 1) % all.count]
                        viewModel.updateQuickFujifilmSetting { $0.colorChromeEffect = next }
                    }
                }
            } else {
                // Quick Analog Film Stock selector
                HStack {
                    Text("LOAD FILM STOCK INTO \(viewModel.activeCamera.displayName)")
                        .font(GrainyTypography.instrumentSmall)
                        .tracking(0.8)
                        .foregroundStyle(GrainyColors.etchedSilver)
                    Spacer()
                    Button("ALL 19 STOCKS →") {
                        viewModel.isQuickControlDrawerVisible = false
                        onOpenFilmLibrary()
                    }
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.meterAmber)
                    .buttonStyle(.plain)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Button {
                            GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                            viewModel.selectFilmStock(nil)
                        } label: {
                            Text("CAMERA NATIVE")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(viewModel.activeFilmStock == nil ? GrainyColors.charcoalPrimary : GrainyColors.ivoryPrimary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(viewModel.activeFilmStock == nil ? GrainyColors.ivoryPrimary : GrainyColors.charcoalPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                        }
                        .buttonStyle(.plain)

                        ForEach(viewModel.compatibleFilmStocks) { stock in
                            let selected = viewModel.activeFilmStock?.id == stock.id
                            let locked = viewModel.isFilmStockLocked(stock)
                            Button {
                                GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                                if locked {
                                    onOpenPaywall(.lockedFilmStock(stockName: stock.name))
                                } else {
                                    viewModel.selectFilmStock(stock)
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(GrainyColors.fromHex(stock.accentHex))
                                        .frame(width: 6, height: 6)
                                    Text(stock.code)
                                        .font(GrainyTypography.instrumentSmall)
                                        .foregroundStyle(selected ? GrainyColors.charcoalPrimary : GrainyColors.ivoryPrimary)
                                    if locked {
                                        Image(systemName: "lock.fill")
                                            .font(.system(size: 8))
                                            .foregroundStyle(GrainyColors.meterAmber)
                                    }
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(selected ? GrainyColors.ivoryPrimary : GrainyColors.charcoalPrimary)
                                .overlay(
                                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                        .strokeBorder(selected ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: 0.75)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, GrainySpacing.md)
        .padding(.vertical, 10)
        .background(GrainyColors.charcoalElevated)
        .overlay(alignment: .top) {
            Rectangle().fill(GrainyColors.hairlineDark).frame(height: 0.5)
        }
    }

    private func quickCyclePill(label: String, value: String, action: @escaping () -> Void) -> some View {
        Button {
            GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
            action()
        } label: {
            VStack(spacing: 2) {
                Text(label)
                    .font(.system(size: 8, weight: .semibold, design: .monospaced))
                    .foregroundStyle(GrainyColors.etchedSilver)
                Text(value)
                    .font(GrainyTypography.instrumentSmall)
                    .foregroundStyle(GrainyColors.meterAmber)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(GrainyColors.charcoalPrimary)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Viewfinder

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
                currentZoomFactor: viewModel.currentZoomFactor,
                minZoomFactor: viewModel.capabilities.minZoomFactor,
                maxZoomFactor: viewModel.capabilities.maxZoomFactor,
                showFramelines: settingsStore.settings.showFramelines,
                showCompositionGrid: settingsStore.settings.showCompositionGrid,
                shutterAnimationID: viewModel.shutterAnimationID,
                useFlashStrobeOnShutter: viewModel.flashMode == .on && viewModel.capabilities.isFlashSupported,
                isFilmAdvancing: viewModel.isFilmAdvancing,
                isFlashCharging: viewModel.isFlashCharging,
                activeSimulationLabel: viewModel.isDigitalSimulationMode ? viewModel.activeSimulation.shortCode : viewModel.activeFilmStock?.code,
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
        VStack(spacing: GrainySpacing.md) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(GrainyColors.meterAmber)
                .frame(width: 32, height: 3)

            Text("OPEN THE SHUTTER")
                .font(GrainyTypography.sectionKicker)
                .tracking(1.4)
                .foregroundStyle(GrainyColors.etchedSilver)

            Text("Camera Access Required")
                .font(GrainyTypography.editorialTitle)
                .foregroundStyle(GrainyColors.ivoryPrimary)

            Text("GRAINY uses your iPhone camera sensor to stream real-time film simulations through Metal and save full-resolution photographs.")
                .font(GrainyTypography.uiBody)
                .foregroundStyle(GrainyColors.etchedSilver)
                .multilineTextAlignment(.center)
                .padding(.horizontal, GrainySpacing.md)

            Button {
                Task { await viewModel.requestCameraPermission() }
            } label: {
                Text("ALLOW CAMERA ACCESS")
                    .font(GrainyTypography.cameraPlate)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.charcoalPrimary)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(GrainyColors.ivoryPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(GrainySpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
    }

    private var permissionDeniedCard: some View {
        VStack(spacing: GrainySpacing.md) {
            Image(systemName: "camera.fill")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(GrainyColors.etchedSilver)

            Text("Camera Permission Disabled")
                .font(GrainyTypography.editorialHeadline)
                .foregroundStyle(GrainyColors.ivoryPrimary)

            Text("Enable Camera access for GRAINY in iOS Settings to shoot live photos. You can still review your archive in Gallery.")
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.etchedSilver)
                .multilineTextAlignment(.center)
                .padding(.horizontal, GrainySpacing.md)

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
                        .tracking(1.0)
                        .foregroundStyle(GrainyColors.charcoalPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(GrainyColors.ivoryPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                }
                .buttonStyle(.plain)

                Button(action: onOpenGallery) {
                    Text("GALLERY")
                        .font(GrainyTypography.instrumentSmall)
                        .tracking(1.0)
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(GrainySpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
    }

    private var topControlBar: some View {
        HStack(spacing: 6) {
            hudPillButton(
                icon: viewModel.flashMode.symbolName,
                label: viewModel.flashMode.displayLabel,
                isActive: viewModel.flashMode == .on
            ) {
                GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                viewModel.cycleFlashMode()
            }
            .opacity(viewModel.selectedLens == .front ? 0.45 : 1.0)
            .accessibilityLabel("Flash mode, \(viewModel.flashMode.displayLabel)")

            hudPillButton(
                icon: nil,
                label: viewModel.aspectRatio.displayLabel,
                isActive: false
            ) {
                GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                withAnimation(.easeInOut(duration: 0.2)) {
                    viewModel.cycleAspectRatio()
                }
            }
            .accessibilityLabel("Aspect ratio, \(viewModel.aspectRatio.displayLabel)")

            hudPillButton(
                icon: "timer",
                label: viewModel.timerDuration.displayLabel,
                isActive: viewModel.timerDuration != .off
            ) {
                GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                viewModel.cycleTimer()
            }
            .accessibilityLabel("Self timer, \(viewModel.timerDuration.displayLabel)")

            hudPillButton(
                icon: "calendar",
                label: viewModel.dateStampStyle.displayLabel,
                isActive: viewModel.dateStampStyle != .none
            ) {
                GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                viewModel.cycleDateStampStyle()
            }
            .accessibilityLabel("Date stamp, \(viewModel.dateStampStyle.displayLabel)")

            Spacer(minLength: 2)

            hudPillButton(
                icon: "plusminus",
                label: abs(viewModel.exposureBiasEV) < 0.05 ? "0.0" : String(format: "%+.1f", viewModel.exposureBiasEV),
                isActive: viewModel.isExposureDialVisible || abs(viewModel.exposureBiasEV) > 0.05
            ) {
                GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                withAnimation(.easeInOut(duration: 0.18)) {
                    viewModel.isExposureDialVisible.toggle()
                    if viewModel.isExposureDialVisible {
                        viewModel.isQuickControlDrawerVisible = false
                    }
                }
            }
            .accessibilityLabel("Exposure bias, \(abs(viewModel.exposureBiasEV) < 0.05 ? "0.0" : String(format: "%+.1f", viewModel.exposureBiasEV)) EV")

            Button {
                GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                viewModel.isCameraLabPresented = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(viewModel.activeRecipe != nil ? GrainyColors.meterAmber : GrainyColors.ivoryPrimary)
                    .frame(width: 30, height: 30)
                    .background(GrainyColors.charcoalElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                            .strokeBorder(viewModel.activeRecipe != nil ? GrainyColors.meterAmber.opacity(0.6) : GrainyColors.hairlineDark, lineWidth: 0.75)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open Recipe Studio")
        }
    }

    private var bottomShutterDeck: some View {
        VStack(spacing: GrainySpacing.sm) {
            HStack(spacing: 8) {
                Button {
                    GrainyHaptics.cameraSwitch(enabled: settingsStore.settings.shutterHapticsEnabled)
                    viewModel.isCameraSwitcherPresented = true
                } label: {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(GrainyColors.fromHex(viewModel.activeCamera.experience.accentHex))
                            .frame(width: 8, height: 8)

                        Text(viewModel.activeCamera.displayName)
                            .font(GrainyTypography.cameraPlate)
                            .tracking(1.0)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                            .lineLimit(1)

                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(GrainyColors.etchedSilver)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(GrainyColors.charcoalElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                            .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Switch virtual camera, current \(viewModel.activeCamera.displayName)")

                Spacer(minLength: 4)

                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    settingsStore.settings.showCompositionGrid.toggle()
                } label: {
                    Image(systemName: "grid")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(settingsStore.settings.showCompositionGrid ? GrainyColors.meterAmber : GrainyColors.ivoryPrimary)
                        .frame(width: 32, height: 32)
                        .background(GrainyColors.charcoalElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                .strokeBorder(
                                    settingsStore.settings.showCompositionGrid ? GrainyColors.meterAmber.opacity(0.6) : GrainyColors.hairlineDark,
                                    lineWidth: 0.75
                                )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.t("Toggle 3x3 composition grid", vi: "Bật tắt lưới ô vuông 3×3", language: lang))

                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    viewModel.isFilmRollSheetPresented = true
                } label: {
                    if let roll = viewModel.activeFilmRoll {
                        FilmCounterBadge(
                            captured: roll.capturedCount,
                            capacity: roll.capacity.rawValue,
                            isBlindMode: roll.isBlindMode
                        )
                    } else {
                        HStack(spacing: 4) {
                            Image(systemName: "film")
                                .font(.system(size: 11))
                            Text(L10n.t("ROLL", vi: "CUỘN", language: lang))
                                .font(GrainyTypography.instrumentSmall)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(GrainyColors.charcoalElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(viewModel.activeFilmRoll != nil ? "Active film roll status" : "Load virtual film roll")

                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    viewModel.cycleRearLens()
                } label: {
                    Text(viewModel.formattedZoomLabel)
                        .font(GrainyTypography.instrumentReadout)
                        .monospacedDigit()
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                        .frame(minWidth: 44, minHeight: 32)
                        .padding(.horizontal, 6)
                        .background(GrainyColors.charcoalElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Switch focal length, current \(viewModel.formattedZoomLabel)")
            }

            HStack {
                filmstripGalleryButton

                Spacer()

                TactileShutterButton(
                    shutterStyle: viewModel.activeCamera.experience.shutterStyle,
                    isEnabled: !viewModel.isCapturing && !viewModel.isFlashCharging,
                    hapticsEnabled: settingsStore.settings.shutterHapticsEnabled
                ) {
                    let haptics = settingsStore.settings.shutterHapticsEnabled
                    viewModel.handleShutterTap {
                        GrainyHaptics.dialTick(enabled: haptics)
                    }
                }

                Spacer()

                Button {
                    GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
                    viewModel.toggleFrontRearCamera()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath.camera")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                        .frame(width: 48, height: 48)
                        .background(GrainyColors.charcoalElevated)
                        .overlay(
                            Circle()
                                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                        )
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Flip front or rear camera")
            }
        }
    }

    private var filmstripGalleryButton: some View {
        Button {
            GrainyHaptics.dialTick(enabled: settingsStore.settings.shutterHapticsEnabled)
            onOpenGallery()
        } label: {
            ZStack {
                GrainyColors.charcoalElevated

                #if canImport(UIKit)
                if viewModel.isFilmstripSealedByBlindRoll {
                    VStack(spacing: 2) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 14, weight: .semibold))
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
                    Image(systemName: "photo.stack")
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                }
                #else
                Image(systemName: "photo.stack")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(GrainyColors.ivoryPrimary)
                #endif
            }
            .frame(width: 48, height: 48)
            .clipped()
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open Gallery")
    }

    private func hudPillButton(icon: String?, label: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .medium))
                }
                Text(label)
                    .font(GrainyTypography.instrumentSmall)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(isActive ? GrainyColors.meterAmber : GrainyColors.ivoryPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
            .background(GrainyColors.charcoalElevated)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                    .strokeBorder(isActive ? GrainyColors.meterAmber.opacity(0.6) : GrainyColors.hairlineDark, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
        }
        .buttonStyle(.plain)
    }

    private func noticeBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(message)
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.ivoryPrimary)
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
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(GrainyColors.anodizedMetal)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }
}
