import Foundation
import GrainyCore
import GrainyUI
import Observation
import SwiftUI

#if canImport(CoreMotion)
import CoreMotion
#endif

@Observable
@MainActor
private final class HorizonLevelController {
    var rollRadians: Double = 0.0
    var isLevel: Bool = true
    var isVisibleTilt: Bool = false

    private var wasLevel: Bool = true
    #if canImport(CoreMotion)
    private var motionManager: CMMotionManager? = nil
    #endif

    func start(hapticsEnabled: Bool) {
        #if canImport(CoreMotion)
        guard motionManager == nil else { return }
        let manager = CMMotionManager()
        guard manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 0.05
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let gravity = motion?.gravity else { return }
            let angle = atan2(gravity.x, -gravity.y)
            let clamped = min(max(angle, -0.55), 0.55)
            let degrees = abs(clamped * 180.0 / .pi)
            let nowLevel = degrees < 1.35

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.rollRadians = nowLevel ? 0.0 : clamped
                self.isVisibleTilt = degrees < 32.0
                if nowLevel && !self.wasLevel {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                }
                self.wasLevel = nowLevel
                self.isLevel = nowLevel
            }
        }
        motionManager = manager
        #endif
    }

    func stop() {
        #if canImport(CoreMotion)
        motionManager?.stopDeviceMotionUpdates()
        motionManager = nil
        #endif
    }
}

/// Leica / Fujifilm-inspired Electronic Spirit Horizon Level powered by CoreMotion accelerometer/gyro.
/// Tilts smoothly in real time and snaps cleanly to warm amber + subtle haptic click when dead level (< 1.35°).
public struct HorizonLevelOverlayView: View {
    private let hapticsEnabled: Bool
    @State private var controller = HorizonLevelController()

    public init(hapticsEnabled: Bool = true) {
        self.hapticsEnabled = hapticsEnabled
    }

    public var body: some View {
        ZStack {
            HStack(spacing: 56) {
                Rectangle()
                    .fill(GrainyColors.warmWhite.opacity(0.32))
                    .frame(width: 14, height: 1)
                Rectangle()
                    .fill(GrainyColors.warmWhite.opacity(0.32))
                    .frame(width: 14, height: 1)
            }

            Capsule()
                .fill(controller.isLevel ? GrainyColors.meterAmber : GrainyColors.warmWhite.opacity(0.75))
                .frame(width: controller.isLevel ? 48 : 40, height: controller.isLevel ? 2.0 : 1.25)
                .shadow(
                    color: controller.isLevel ? GrainyColors.meterAmber.opacity(0.65) : Color.black.opacity(0.5),
                    radius: controller.isLevel ? 4 : 2
                )
                .rotationEffect(.radians(-controller.rollRadians))
                .animation(.interactiveSpring(response: 0.14, dampingFraction: 0.82), value: controller.rollRadians)
        }
        .opacity(controller.isVisibleTilt ? 0.92 : 0.65)
        .allowsHitTesting(false)
        .onAppear {
            controller.start(hapticsEnabled: hapticsEnabled)
        }
        .onDisappear {
            controller.stop()
        }
    }
}

/// Real-time 24-bin Luminance Histogram overlay sampled cleanly from LiveFrameStore at ~8Hz.
public struct LiveHistogramOverlayView: View {
    private let frameStore: LiveFrameStore

    public init(frameStore: LiveFrameStore) {
        self.frameStore = frameStore
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 0.12)) { _ in
            let bins = frameStore.latestHistogram()
            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(Array(bins.enumerated()), id: \.offset) { idx, level in
                    let isShadow = idx < 3
                    let isHighlight = idx >= 21
                    RoundedRectangle(cornerRadius: 1)
                        .fill(
                            isHighlight
                                ? GrainyColors.meterAmber.opacity(0.92)
                                : (isShadow ? GrainyColors.etchedSilver.opacity(0.75) : GrainyColors.warmWhite.opacity(0.84))
                        )
                        .frame(width: 2.5, height: max(2, CGFloat(min(max(level, 0), 1)) * 22))
                }
            }
            .frame(height: 24, alignment: .bottom)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.black.opacity(0.56))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
            )
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .allowsHitTesting(false)
    }
}
