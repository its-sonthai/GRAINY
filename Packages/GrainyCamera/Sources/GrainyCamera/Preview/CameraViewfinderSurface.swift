import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Interactive camera viewfinder encapsulating the live Metal preview surface, camera-specific optical overlays,
/// live date-stamp parity, tap-to-focus reticle, pinch-to-zoom gesture, shutter curtain, and timer countdown.
public struct CameraViewfinderSurface: View {
    private let frameStore: LiveFrameStore?
    private let sessionState: CameraSessionState
    private let activeCamera: CameraProfile
    private let aspectRatio: AspectRatioPreset
    private let flashMode: FlashMode
    private let dateStampStyle: DateStampStyle
    private let dateStampFormat: DateStampFormat
    private let dateStampPosition: DateStampPosition
    private let instantFrameStyle: InstantFrameStyle
    private let currentZoomFactor: Double
    private let minZoomFactor: Double
    private let maxZoomFactor: Double
    private let showFramelines: Bool
    private let showCompositionGrid: Bool
    private let showHorizonLevel: Bool
    private let showLiveHistogram: Bool
    private let hapticsEnabled: Bool
    private let isRecordingVideo: Bool
    private let recordingDurationSeconds: Int
    private let doubleExposureGhostData: Data?
    private let shutterAnimationID: Int
    private let useFlashStrobeOnShutter: Bool
    private let isFilmAdvancing: Bool
    private let isFlashCharging: Bool
    private let activeSimulationLabel: String?
    private let countdownRemaining: Int?
    private let onFocusTap: (NormalizedPoint) -> Void
    private let onZoomChanged: (Double) -> Void
    private let onCancelCountdown: () -> Void

    @State private var focusReticlePoint: CGPoint? = nil
    @State private var focusReticleVisible: Bool = false
    @State private var focusFadeTask: Task<Void, Never>? = nil
    @State private var pinchStartZoom: Double? = nil
    @State private var shutterCurtainOpacity: Double = 0.0
    #if canImport(UIKit)
    @State private var decodedGhostImage: UIImage? = nil
    #endif

    public init(
        frameStore: LiveFrameStore?,
        sessionState: CameraSessionState,
        activeCamera: CameraProfile,
        aspectRatio: AspectRatioPreset,
        flashMode: FlashMode = .auto,
        dateStampStyle: DateStampStyle? = nil,
        dateStampFormat: DateStampFormat = .apostropheYMD,
        dateStampPosition: DateStampPosition = .bottomRight,
        instantFrameStyle: InstantFrameStyle = .none,
        currentZoomFactor: Double,
        minZoomFactor: Double,
        maxZoomFactor: Double,
        showFramelines: Bool,
        showCompositionGrid: Bool = false,
        showHorizonLevel: Bool = false,
        showLiveHistogram: Bool = false,
        hapticsEnabled: Bool = true,
        isRecordingVideo: Bool = false,
        recordingDurationSeconds: Int = 0,
        doubleExposureGhostData: Data? = nil,
        shutterAnimationID: Int,
        useFlashStrobeOnShutter: Bool,
        isFilmAdvancing: Bool = false,
        isFlashCharging: Bool = false,
        activeSimulationLabel: String? = nil,
        countdownRemaining: Int?,
        onFocusTap: @escaping (NormalizedPoint) -> Void,
        onZoomChanged: @escaping (Double) -> Void,
        onCancelCountdown: @escaping () -> Void
    ) {
        self.frameStore = frameStore
        self.sessionState = sessionState
        self.activeCamera = activeCamera
        self.aspectRatio = aspectRatio
        self.flashMode = flashMode
        self.dateStampStyle = dateStampStyle ?? activeCamera.framing.defaultDateStamp
        self.dateStampFormat = dateStampFormat
        self.dateStampPosition = dateStampPosition
        self.instantFrameStyle = instantFrameStyle
        self.currentZoomFactor = currentZoomFactor
        self.minZoomFactor = minZoomFactor
        self.maxZoomFactor = maxZoomFactor
        self.showFramelines = showFramelines
        self.showCompositionGrid = showCompositionGrid
        self.showHorizonLevel = showHorizonLevel
        self.showLiveHistogram = showLiveHistogram
        self.hapticsEnabled = hapticsEnabled
        self.isRecordingVideo = isRecordingVideo
        self.recordingDurationSeconds = recordingDurationSeconds
        self.doubleExposureGhostData = doubleExposureGhostData
        self.shutterAnimationID = shutterAnimationID
        self.useFlashStrobeOnShutter = useFlashStrobeOnShutter
        self.isFilmAdvancing = isFilmAdvancing
        self.isFlashCharging = isFlashCharging
        self.activeSimulationLabel = activeSimulationLabel
        self.countdownRemaining = countdownRemaining
        self.onFocusTap = onFocusTap
        self.onZoomChanged = onZoomChanged
        self.onCancelCountdown = onCancelCountdown
    }

    public var body: some View {
        GeometryReader { proxy in
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(GrainyColors.charcoalPrimary)

                #if canImport(UIKit)
                if let frameStore, sessionState == .running || sessionState == .interrupted {
                    MetalCameraPreviewView(frameStore: frameStore)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                // Translucent Double Exposure Frame 1 ghost overlay for exact live alignment of Frame 2
                if let ghost = decodedGhostImage {
                    Image(uiImage: ghost)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .opacity(0.42)
                        .blendMode(.screen)
                        .allowsHitTesting(false)
                }
                #endif

                Group {
                    if sessionState != .running {
                        sessionStatusOverlay
                    }

                    if showCompositionGrid {
                        CompositionGridOverlay()
                            .allowsHitTesting(false)
                    }

                    if showHorizonLevel && sessionState == .running {
                        HorizonLevelOverlayView(hapticsEnabled: hapticsEnabled)
                    }

                    if showLiveHistogram, let frameStore, sessionState == .running {
                        VStack {
                            HStack {
                                LiveHistogramOverlayView(frameStore: frameStore)
                                    .padding(.leading, 10)
                                    .padding(.top, 10)
                                Spacer()
                            }
                            Spacer()
                        }
                        .allowsHitTesting(false)
                    }

                    if isRecordingVideo {
                        VStack {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(GrainyColors.safelightCrimson)
                                    .frame(width: 8, height: 8)
                                Text(String(format: "REC %02d:%02d", recordingDurationSeconds / 60, recordingDurationSeconds % 60))
                                    .font(.system(size: 11.5, weight: .semibold, design: .default).monospacedDigit())
                                    .foregroundStyle(GrainyColors.warmWhite)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.68))
                            .overlay(Capsule().strokeBorder(GrainyColors.safelightCrimson.opacity(0.55), lineWidth: 0.8))
                            .clipShape(Capsule())
                            .padding(.top, 10)
                            Spacer()
                        }
                        .allowsHitTesting(false)
                    }
                }

                Group {
                    if showFramelines {
                        OpticalViewfinderGuides(
                            profile: activeCamera,
                            flashMode: flashMode,
                            dateStamp: dateStampStyle,
                            dateStampFormat: dateStampFormat,
                            dateStampPosition: dateStampPosition,
                            isFlashCharging: isFlashCharging,
                            activeSimulationLabel: activeSimulationLabel
                        )
                    } else if dateStampStyle != .none {
                        LiveDateStampOverlay(
                            style: dateStampStyle,
                            format: dateStampFormat,
                            position: dateStampPosition
                        )
                    }

                    if isFilmAdvancing {
                        HStack(spacing: 6) {
                            Image(systemName: "film")
                                .font(.system(size: 11, weight: .semibold))
                            Text("ADVANCING FILM...")
                                .font(GrainyTypography.instrumentSmall)
                                .tracking(1.1)
                        }
                        .foregroundStyle(GrainyColors.meterAmber)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(GrainyColors.charcoalPrimary.opacity(0.84))
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                .strokeBorder(GrainyColors.meterAmber.opacity(0.5), lineWidth: 0.75)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                        .allowsHitTesting(false)
                    }

                    if let reticlePoint = focusReticlePoint, focusReticleVisible {
                        FocusReticleView(
                            accentColor: activeCamera.category == .ccdDigital
                                ? GrainyColors.sageOlive
                                : GrainyColors.meterAmber
                        )
                        .position(reticlePoint)
                        .allowsHitTesting(false)
                    }

                    if let seconds = countdownRemaining {
                        countdownOverlay(seconds: seconds)
                    }
                }

                // Mechanical shutter blackout curtain or direct xenon flash strobe feedback
                Rectangle()
                    .fill(useFlashStrobeOnShutter ? GrainyColors.ivoryPrimary : GrainyColors.warmBlack)
                    .opacity(shutterCurtainOpacity)
                    .allowsHitTesting(false)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
            .padding(
                instantFrameStyle == .none
                    ? EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0)
                    : EdgeInsets(top: 14, leading: 12, bottom: 38, trailing: 12)
            )
            .background {
                if instantFrameStyle != .none {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(GrainyColors.fromHex(instantFrameStyle.borderHex))
                        .overlay(alignment: .bottom) {
                            Text(activeCamera.displayName)
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .tracking(1.6)
                                .foregroundStyle(
                                    instantFrameStyle.isDarkBorder
                                        ? GrainyColors.warmWhite.opacity(0.55)
                                        : GrainyColors.warmBlack.opacity(0.45)
                                )
                                .padding(.bottom, 12)
                        }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture()
                    .onEnded { value in
                        guard sessionState == .running,
                              proxy.size.width > 0,
                              proxy.size.height > 0 else { return }
                        let normalized = NormalizedPoint(
                            x: Double(value.location.x / proxy.size.width),
                            y: Double(value.location.y / proxy.size.height)
                        )
                        showFocusReticle(at: value.location)
                        onFocusTap(normalized)
                    }
            )
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { value in
                        guard sessionState == .running else { return }
                        let base = pinchStartZoom ?? currentZoomFactor
                        if pinchStartZoom == nil {
                            pinchStartZoom = base
                        }
                        let target = min(max(base * Double(value.magnification), minZoomFactor), maxZoomFactor)
                        onZoomChanged(target)
                    }
                    .onEnded { _ in
                        pinchStartZoom = nil
                    }
            )
        }
        .aspectRatio(CGFloat(aspectRatio.portraitRatio), contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: shutterAnimationID) { _, _ in
            runShutterAnimation()
        }
        .task(id: doubleExposureGhostData) {
            #if canImport(UIKit)
            if let data = doubleExposureGhostData {
                decodedGhostImage = await Task.detached(priority: .userInitiated) {
                    UIImage(data: data)
                }.value
            } else {
                decodedGhostImage = nil
            }
            #endif
        }
        .onDisappear {
            focusFadeTask?.cancel()
        }
    }

    private var sessionStatusOverlay: some View {
        VStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(GrainyColors.fromHex(activeCamera.experience.accentHex))
                .frame(width: 28, height: 3)

            Text(activeCamera.displayName)
                .font(GrainyTypography.editorialHeadline)
                .foregroundStyle(GrainyColors.ivoryPrimary)

            Text(statusMessage)
                .font(GrainyTypography.instrumentSmall)
                .multilineTextAlignment(.center)
                .foregroundStyle(GrainyColors.etchedSilver)
                .padding(.horizontal, 24)
        }
        .padding(GrainySpacing.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GrainyColors.charcoalElevated.opacity(sessionState == .interrupted ? 0.78 : 1.0))
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
    }

    private var statusMessage: String {
        switch sessionState {
        case .idle, .configuring:
            "INITIALIZING OPTICAL SENSOR..."
        case .interrupted:
            "CAMERA SESSION INTERRUPTED · RESUMING"
        case .hardwareUnavailable:
            "NO PHYSICAL CAMERA SENSOR DETECTED (IOS SIMULATOR) · RUN ON AN IPHONE FOR LIVE AVFOUNDATION & METAL CAPTURE"
        case .failed:
            "UNABLE TO START CAMERA HARDWARE"
        case .running:
            ""
        }
    }

    private func countdownOverlay(seconds: Int) -> some View {
        VStack(spacing: 14) {
            Text("\(seconds)")
                .font(.system(size: 72, weight: .light, design: .default))
                .monospacedDigit()
                .foregroundStyle(GrainyColors.ivoryPrimary)
                .shadow(color: GrainyColors.charcoalPrimary.opacity(0.65), radius: 10)

            Button(action: onCancelCountdown) {
                Text("CANCEL TIMER")
                    .font(GrainyTypography.instrumentSmall)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.ivoryPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(GrainyColors.charcoalPrimary.opacity(0.75))
                    .overlay(
                        RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                            .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GrainyColors.charcoalPrimary.opacity(0.28))
    }

    private func showFocusReticle(at point: CGPoint) {
        focusFadeTask?.cancel()
        focusReticlePoint = point
        withAnimation(.easeOut(duration: 0.14)) {
            focusReticleVisible = true
        }
        focusFadeTask = Task {
            try? await Task.sleep(for: .milliseconds(1350))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                focusReticleVisible = false
            }
        }
    }

    private func runShutterAnimation() {
        let holdDurationMs: Int = switch activeCamera.experience.shutterStyle {
        case .leafShutter: 65
        case .compactElectronic: 75
        case .slrMechanical: 95
        case .disposableSnap: 110
        }

        withAnimation(.easeIn(duration: 0.035)) {
            shutterCurtainOpacity = useFlashStrobeOnShutter ? 0.88 : 0.94
        }
        Task {
            try? await Task.sleep(for: .milliseconds(holdDurationMs))
            withAnimation(.easeOut(duration: 0.14)) {
                shutterCurtainOpacity = 0.0
            }
        }
    }
}

private struct FocusReticleView: View {
    let accentColor: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2)
                .strokeBorder(accentColor, lineWidth: 1.25)
                .frame(width: 66, height: 66)

            Rectangle()
                .fill(accentColor)
                .frame(width: 1, height: 8)
                .offset(y: -29)
            Rectangle()
                .fill(accentColor)
                .frame(width: 1, height: 8)
                .offset(y: 29)
            Rectangle()
                .fill(accentColor)
                .frame(width: 8, height: 1)
                .offset(x: -29)
            Rectangle()
                .fill(accentColor)
                .frame(width: 8, height: 1)
                .offset(x: 29)
        }
    }
}

private struct CompositionGridOverlay: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height

            let gridPath = Path { path in
                // 3x3 Rule-of-Thirds square composition grid
                path.move(to: CGPoint(x: w / 3.0, y: 0))
                path.addLine(to: CGPoint(x: w / 3.0, y: h))
                path.move(to: CGPoint(x: 2.0 * w / 3.0, y: 0))
                path.addLine(to: CGPoint(x: 2.0 * w / 3.0, y: h))

                path.move(to: CGPoint(x: 0, y: h / 3.0))
                path.addLine(to: CGPoint(x: w, y: h / 3.0))
                path.move(to: CGPoint(x: 0, y: 2.0 * h / 3.0))
                path.addLine(to: CGPoint(x: w, y: 2.0 * h / 3.0))
            }

            ZStack {
                gridPath
                    .stroke(Color.black.opacity(0.32), lineWidth: 1.25)
                gridPath
                    .stroke(GrainyColors.ivoryPrimary.opacity(0.62), lineWidth: 0.65)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct OpticalViewfinderGuides: View {
    let profile: CameraProfile
    let flashMode: FlashMode
    let dateStamp: DateStampStyle
    let dateStampFormat: DateStampFormat
    let dateStampPosition: DateStampPosition
    let isFlashCharging: Bool
    let activeSimulationLabel: String?

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let accent = GrainyColors.fromHex(profile.experience.accentHex)

            ZStack {
                switch profile.framing.viewfinderOverlay {
                case .digitalEVF:
                    // Minimalist Fujifilm / Leica-inspired hybrid EVF corner ticks & level horizon
                    Path { path in
                        let inset: CGFloat = 14
                        let arm: CGFloat = 14
                        path.move(to: CGPoint(x: inset, y: inset + arm))
                        path.addLine(to: CGPoint(x: inset, y: inset))
                        path.addLine(to: CGPoint(x: inset + arm, y: inset))

                        path.move(to: CGPoint(x: w - inset - arm, y: inset))
                        path.addLine(to: CGPoint(x: w - inset, y: inset))
                        path.addLine(to: CGPoint(x: w - inset, y: inset + arm))

                        path.move(to: CGPoint(x: inset, y: h - inset - arm))
                        path.addLine(to: CGPoint(x: inset, y: h - inset))
                        path.addLine(to: CGPoint(x: inset + arm, y: h - inset))

                        path.move(to: CGPoint(x: w - inset - arm, y: h - inset))
                        path.addLine(to: CGPoint(x: w - inset, y: h - inset))
                        path.addLine(to: CGPoint(x: w - inset, y: h - inset - arm))

                        // Subtle center horizon level marks
                        let cy = h * 0.5
                        path.move(to: CGPoint(x: w * 0.36, y: cy))
                        path.addLine(to: CGPoint(x: w * 0.43, y: cy))
                        path.move(to: CGPoint(x: w * 0.57, y: cy))
                        path.addLine(to: CGPoint(x: w * 0.64, y: cy))
                    }
                    .stroke(GrainyColors.ivoryPrimary.opacity(0.38), lineWidth: 0.85)

                    VStack {
                        HStack {
                            Text(activeSimulationLabel ?? profile.experience.filmStockCode)
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.meterAmber)
                            Spacer()
                            Text("\(profile.experience.defaultShutterLabel) · \(profile.experience.defaultApertureLabel)")
                                .font(GrainyTypography.instrumentSmall)
                                .monospacedDigit()
                                .foregroundStyle(GrainyColors.ivoryPrimary.opacity(0.75))
                        }
                        Spacer()
                    }
                    .padding(14)

                case .slrSplitPrism:
                    // Classic 1970s mechanical SLR microprism collar & horizontal split-image circle
                    ZStack {
                        Circle()
                            .strokeBorder(GrainyColors.ivoryPrimary.opacity(0.32), lineWidth: 1.0)
                            .frame(width: 58, height: 58)
                        Circle()
                            .strokeBorder(GrainyColors.ivoryPrimary.opacity(0.22), style: StrokeStyle(lineWidth: 2, dash: [2, 2]))
                            .frame(width: 44, height: 44)
                        Rectangle()
                            .fill(GrainyColors.ivoryPrimary.opacity(0.32))
                            .frame(width: 26, height: 0.75)
                    }

                case .mediumFormatWaist:
                    // 6x6 waist-level ground glass grid & center cross
                    Path { path in
                        path.move(to: CGPoint(x: w * 0.5, y: 16))
                        path.addLine(to: CGPoint(x: w * 0.5, y: h - 16))
                        path.move(to: CGPoint(x: 16, y: h * 0.5))
                        path.addLine(to: CGPoint(x: w - 16, y: h * 0.5))
                    }
                    .stroke(GrainyColors.ivoryPrimary.opacity(0.16), lineWidth: 0.75)

                    RoundedRectangle(cornerRadius: 2)
                        .strokeBorder(accent.opacity(0.45), lineWidth: 1)
                        .padding(12)

                case .instantFrame:
                    // Instant film framing margin guide
                    RoundedRectangle(cornerRadius: 2)
                        .strokeBorder(GrainyColors.ivoryPrimary.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .padding(14)

                    VStack {
                        HStack {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(isFlashCharging ? GrainyColors.safelightCrimson : GrainyColors.sageOlive)
                                    .frame(width: 6, height: 6)
                                Text(isFlashCharging ? "FLASH CHARGING" : "INSTANT READY")
                                    .font(GrainyTypography.instrumentSmall)
                                    .foregroundStyle(isFlashCharging ? GrainyColors.safelightCrimson : GrainyColors.ivoryPrimary.opacity(0.8))
                            }
                            Spacer()
                            Text(profile.experience.isoLabel)
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.ivoryPrimary.opacity(0.75))
                        }
                        Spacer()
                    }
                    .padding(14)

                case .nightMeter:
                    // Low-light tungsten exposure meter & subtle red night-vision ticks
                    VStack {
                        HStack {
                            Text("800T · TUNGSTEN")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.safelightCrimson)
                            Spacer()
                            Text("HALATION ACTIVE")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.meterAmber.opacity(0.85))
                        }
                        Spacer()
                    }
                    .padding(14)

                    Circle()
                        .strokeBorder(GrainyColors.safelightCrimson.opacity(0.42), lineWidth: 1)
                        .frame(width: 34, height: 34)

                case .rangefinderFramelines:
                    Path { path in
                        let inset: CGFloat = 18
                        let corner: CGFloat = 18
                        path.move(to: CGPoint(x: inset, y: inset + corner))
                        path.addLine(to: CGPoint(x: inset, y: inset))
                        path.addLine(to: CGPoint(x: inset + corner, y: inset))

                        path.move(to: CGPoint(x: w - inset - corner, y: inset))
                        path.addLine(to: CGPoint(x: w - inset, y: inset))
                        path.addLine(to: CGPoint(x: w - inset, y: inset + corner))

                        path.move(to: CGPoint(x: inset, y: h - inset - corner))
                        path.addLine(to: CGPoint(x: inset, y: h - inset))
                        path.addLine(to: CGPoint(x: inset + corner, y: h - inset))

                        path.move(to: CGPoint(x: w - inset - corner, y: h - inset))
                        path.addLine(to: CGPoint(x: w - inset, y: h - inset))
                        path.addLine(to: CGPoint(x: w - inset, y: h - inset - corner))
                    }
                    .stroke(accent.opacity(0.45), lineWidth: 1)

                    // Subtle center rangefinder alignment patch
                    Path { path in
                        let cx = w * 0.5
                        let cy = h * 0.5
                        let arm: CGFloat = 6
                        path.move(to: CGPoint(x: cx - arm, y: cy))
                        path.addLine(to: CGPoint(x: cx + arm, y: cy))
                        path.move(to: CGPoint(x: cx, y: cy - arm))
                        path.addLine(to: CGPoint(x: cx, y: cy + arm))
                    }
                    .stroke(GrainyColors.ivoryPrimary.opacity(0.24), lineWidth: 0.75)

                case .portraitGrid:
                    Path { path in
                        path.move(to: CGPoint(x: w / 3, y: 0))
                        path.addLine(to: CGPoint(x: w / 3, y: h))
                        path.move(to: CGPoint(x: 2 * w / 3, y: 0))
                        path.addLine(to: CGPoint(x: 2 * w / 3, y: h))
                        path.move(to: CGPoint(x: 0, y: h / 3))
                        path.addLine(to: CGPoint(x: w, y: h / 3))
                        path.move(to: CGPoint(x: 0, y: 2 * h / 3))
                        path.addLine(to: CGPoint(x: w, y: 2 * h / 3))
                    }
                    .stroke(GrainyColors.ivoryPrimary.opacity(0.16), lineWidth: 0.75)

                    Circle()
                        .strokeBorder(GrainyColors.ivoryPrimary.opacity(0.22), lineWidth: 0.75)
                        .frame(width: 44, height: 44)

                case .ccdLCD:
                    VStack {
                        HStack(spacing: 8) {
                            Text("CCD · FINE · 5.0M")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.sageOlive)
                            Spacer()
                            if flashMode == .on {
                                Image(systemName: "bolt.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(GrainyColors.meterAmber)
                            }
                            Text(profile.experience.filmStockCode)
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.ivoryPrimary.opacity(0.82))
                            Image(systemName: "battery.75percent")
                                .font(.system(size: 10))
                                .foregroundStyle(GrainyColors.sageOlive.opacity(0.85))
                        }
                        Spacer()
                    }
                    .padding(14)

                    // Early-2000s compact digicam central AF bracket
                    RoundedRectangle(cornerRadius: 1)
                        .strokeBorder(GrainyColors.sageOlive.opacity(0.45), lineWidth: 1)
                        .frame(width: 42, height: 32)

                case .disposableMark:
                    VStack {
                        HStack {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(isFlashCharging ? GrainyColors.safelightCrimson : (flashMode == .on ? GrainyColors.meterAmber : GrainyColors.etchedSilver.opacity(0.35)))
                                    .frame(width: 6, height: 6)
                                Text(isFlashCharging ? "FLASH CHARGING..." : (flashMode == .on ? "FLASH READY" : "FLASH OFF"))
                                    .font(GrainyTypography.instrumentSmall)
                                    .foregroundStyle(isFlashCharging ? GrainyColors.safelightCrimson : (flashMode == .on ? GrainyColors.meterAmber : GrainyColors.etchedSilver.opacity(0.6)))
                            }
                            Spacer()
                            Text(profile.experience.isoLabel)
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.ivoryPrimary.opacity(0.75))
                        }
                        Spacer()
                    }
                    .padding(14)

                    Circle()
                        .strokeBorder(GrainyColors.ivoryPrimary.opacity(0.32), lineWidth: 1)
                        .frame(width: 28, height: 28)

                case .halfFrameSplit:
                    Path { path in
                        let inset: CGFloat = 16
                        path.addRect(CGRect(x: inset, y: inset, width: w - inset * 2, height: h - inset * 2))
                    }
                    .stroke(accent.opacity(0.40), style: StrokeStyle(lineWidth: 1, dash: [6, 4]))

                    VStack {
                        HStack {
                            Text("HALF-FRAME 18×24")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.meterAmber)
                            Spacer()
                            Text(profile.experience.isoLabel)
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.ivoryPrimary.opacity(0.75))
                        }
                        Spacer()
                    }
                    .padding(14)

                case .super8Gate:
                    Path { path in
                        let inset: CGFloat = 14
                        let corner: CGFloat = 14
                        path.move(to: CGPoint(x: inset, y: inset + corner))
                        path.addLine(to: CGPoint(x: inset, y: inset))
                        path.addLine(to: CGPoint(x: inset + corner, y: inset))
                        path.move(to: CGPoint(x: w - inset - corner, y: inset))
                        path.addLine(to: CGPoint(x: w - inset, y: inset))
                        path.addLine(to: CGPoint(x: w - inset, y: inset + corner))
                        path.move(to: CGPoint(x: inset, y: h - inset - corner))
                        path.addLine(to: CGPoint(x: inset, y: h - inset))
                        path.addLine(to: CGPoint(x: inset + corner, y: h - inset))
                        path.move(to: CGPoint(x: w - inset - corner, y: h - inset))
                        path.addLine(to: CGPoint(x: w - inset, y: h - inset))
                        path.addLine(to: CGPoint(x: w - inset, y: h - inset - corner))
                    }
                    .stroke(GrainyColors.meterAmber.opacity(0.55), lineWidth: 1)

                    VStack {
                        HStack {
                            Text("16MM CINE GATE · 24FPS")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.meterAmber)
                            Spacer()
                            Text(profile.experience.filmStockCode)
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.ivoryPrimary.opacity(0.75))
                        }
                        Spacer()
                    }
                    .padding(14)

                case .minimal:
                    EmptyView()
                }

                if dateStamp != .none {
                    LiveDateStampOverlay(
                        style: dateStamp,
                        format: dateStampFormat,
                        position: dateStampPosition
                    )
                }
            }
        }
        .allowsHitTesting(false)
    }
}

private struct LiveDateStampOverlay: View {
    let style: DateStampStyle
    let format: DateStampFormat
    let position: DateStampPosition

    var body: some View {
        VStack {
            if position == .bottomLeft || position == .bottomRight {
                Spacer()
            }
            HStack {
                if position == .bottomRight || position == .topRight {
                    Spacer()
                }
                Text(format.format(.now))
                    .font(GrainyTypography.instrumentReadout)
                    .monospacedDigit()
                    .foregroundStyle(Self.stampColor(for: style))
                    .shadow(color: Self.stampColor(for: style).opacity(0.5), radius: 3)
                    .padding(14)
                if position == .bottomLeft || position == .topLeft {
                    Spacer()
                }
            }
            if position == .topLeft || position == .topRight {
                Spacer()
            }
        }
        .allowsHitTesting(false)
    }

    private static func stampColor(for style: DateStampStyle) -> Color {
        switch style {
        case .quartzAmber: GrainyColors.meterAmber
        case .ccdRed: GrainyColors.safelightCrimson
        case .classicWhite: GrainyColors.ivoryPrimary
        case .ccdIceBlue: Color(red: 0.42, green: 0.72, blue: 0.96)
        case .none: .clear
        }
    }
}
