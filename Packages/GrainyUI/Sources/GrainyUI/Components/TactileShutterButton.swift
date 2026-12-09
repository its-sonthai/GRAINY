import GrainyCore
import SwiftUI

/// Mechanical shutter button modeled after a physical 35mm release collar.
public struct TactileShutterButton: View {
    private let shutterStyle: ShutterFeedbackStyle
    private let isEnabled: Bool
    private let hapticsEnabled: Bool
    private let action: @MainActor () -> Void

    @State private var isPressed = false

    public init(
        shutterStyle: ShutterFeedbackStyle,
        isEnabled: Bool = true,
        hapticsEnabled: Bool = true,
        action: @escaping @MainActor () -> Void
    ) {
        self.shutterStyle = shutterStyle
        self.isEnabled = isEnabled
        self.hapticsEnabled = hapticsEnabled
        self.action = action
    }

    public var body: some View {
        Button {
            guard isEnabled else { return }
            GrainyHaptics.shutterRelease(style: shutterStyle, enabled: hapticsEnabled)
            action()
        } label: {
            ZStack {
                Circle()
                    .strokeBorder(GrainyColors.ivoryPrimary.opacity(isEnabled ? 0.92 : 0.35), lineWidth: 2.5)
                    .frame(width: 74, height: 74)

                Circle()
                    .strokeBorder(GrainyColors.charcoalPrimary, lineWidth: 2)
                    .frame(width: 64, height: 64)

                Circle()
                    .fill(isEnabled ? GrainyColors.ivoryPrimary : GrainyColors.etchedSilver.opacity(0.4))
                    .frame(width: 58, height: 58)
                    .scaleEffect(isPressed ? 0.91 : 1.0)

                Circle()
                    .strokeBorder(GrainyColors.inkPrimary.opacity(0.14), lineWidth: 0.75)
                    .frame(width: 44, height: 44)
                    .scaleEffect(isPressed ? 0.91 : 1.0)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard isEnabled, !isPressed else { return }
                    withAnimation(.easeOut(duration: 0.08)) {
                        isPressed = true
                    }
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.65)) {
                        isPressed = false
                    }
                }
        )
        .accessibilityLabel("Shutter Release")
        .accessibilityHint(isEnabled ? "Captures a full-resolution photograph" : "Camera session is initializing or unavailable")
    }
}
