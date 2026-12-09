import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

/// Interactive camera viewfinder encapsulating the live Metal preview surface, camera-specific optical overlays,
/// live date-stamp parity, tap-to-focus reticle, pinch-to-zoom gesture, shutter curtain, and timer countdown.
public struct CameraViewfinderSurface: View {
    private let frameStore: LiveFrameStore?
    private let sessionState: CameraSessionState
    private let activeCamera: CameraProfile
    private let aspectRatio: AspectRatioPreset
    private let flashMode: FlashMode
    private let dateStampStyle: DateStampStyle
    private let currentZoomFactor: Double
    private let minZoomFactor: Double
    private let maxZoomFactor: Double
    private let showFramelines: Bool
    private let showCompositionGrid: Bool
    private let shutterAnimationID: Int
    private let useFlashStrobeOnShutter: Bool
    private let countdownRemaining: Int?
    private let onFocusTap: (NormalizedPoint) -> Void
    private let onZoomChanged: (Double) -> Void
    private let onCancelCountdown: () -> Void

    @State private var focusReticlePoint: CGPoint? = nil
    @State private var focusReticleVisible: Bool = false
    @State private var focusFadeTask: Task<Void, Never>? = nil
    @State private var pinchStartZoom: Double? = nil
    @State private var shutterCurtainOpacity: Double = 0.0

    public init(
        frameStore: LiveFrameStore?,
        sessionState: CameraSessionState,
        activeCamera: CameraProfile,
        aspectRatio: AspectRatioPreset,
        flashMode: FlashMode = .auto,
        dateStampStyle: DateStampStyle? = nil,
        currentZoomFactor: Double,
        minZoomFactor: Double,
        maxZoomFactor: Double,
        showFramelines: Bool,
        showCompositionGrid: Bool = false,
        shutterAnimationID: Int,
        useFlashStrobeOnShutter: Bool,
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
        self.currentZoomFactor = currentZoomFactor
        self.minZoomFactor = minZoomFactor
        self.maxZoomFactor = maxZoomFactor
        self.showFramelines = showFramelines
        self.showCompositionGrid = showCompositionGrid
        self.shutterAnimationID = shutterAnimationID
        self.useFlashStrobeOnShutter = useFlashStrobeOnShutter
        self.countdownRemaining = countdownRemaining
        self.onFocusTap = onFocusTap
        self.onZoomChanged = onZoomChanged
        self.onCancelCountdown = onCancelCountdown
    }

    public var body: some View {
        GeometryReader { proxy in
            ZStack {
                RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                    .fill(GrainyColors.charcoalElevated)

                #if canImport(UIKit)
                if let frameStore, sessionState == .running || sessionState == .interrupted {
                    MetalCameraPreviewView(frameStore: frameStore)
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                }
                #endif

                if sessionState != .running {
                    sessionStatusOverlay
                }

                if showCompositionGrid {
                    CompositionGridOverlay()
                        .allowsHitTesting(false)
                }

                if showFramelines {
                    OpticalViewfinderGuides(
                        profile: activeCamera,
                        flashMode: flashMode,
                        dateStamp: dateStampStyle
                    )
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

                // Mechanical shutter blackout curtain or direct xenon flash strobe feedback
                Rectangle()
                    .fill(useFlashStrobeOnShutter ? GrainyColors.ivoryPrimary : GrainyColors.charcoalPrimary)
                    .opacity(shutterCurtainOpacity)
                    .allowsHitTesting(false)
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))

                RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                    .allowsHitTesting(false)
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
                .font(.system(size: 72, weight: .light, design: .serif))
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

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let h = proxy.size.height
            let accent = GrainyColors.fromHex(profile.experience.accentHex)

            ZStack {
                switch profile.framing.viewfinderOverlay {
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
                                    .fill(flashMode == .on ? GrainyColors.meterAmber : GrainyColors.etchedSilver.opacity(0.35))
                                    .frame(width: 6, height: 6)
                                Text(flashMode == .on ? "FLASH READY" : "FLASH OFF")
                                    .font(GrainyTypography.instrumentSmall)
                                    .foregroundStyle(flashMode == .on ? GrainyColors.meterAmber : GrainyColors.etchedSilver.opacity(0.6))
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

                case .minimal, .halfFrameSplit, .super8Gate:
                    EmptyView()
                }

                if dateStamp != .none {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Text(Self.currentQuartzDateStamp())
                                .font(GrainyTypography.instrumentReadout)
                                .monospacedDigit()
                                .foregroundStyle(Self.stampColor(for: dateStamp))
                                .shadow(color: Self.stampColor(for: dateStamp).opacity(0.5), radius: 3)
                                .padding(14)
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    private static func stampColor(for style: DateStampStyle) -> Color {
        switch style {
        case .quartzAmber: GrainyColors.meterAmber
        case .ccdRed: GrainyColors.safelightCrimson
        case .classicWhite: GrainyColors.ivoryPrimary
        case .none: .clear
        }
    }

    private static func currentQuartzDateStamp(date: Date = .now) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let year = (components.year ?? 2026) % 100
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "'%02d %02d %02d", year, month, day)
    }
}
