import GrainyCore
import SwiftUI

/// Physical double-ring shutter button modeled directly after iconic compact and 35mm release buttons.
public struct TactileShutterButton: View {
    private let shutterStyle: ShutterFeedbackStyle
    private let isInstantCamera: Bool
    private let isEnabled: Bool
    private let hapticsEnabled: Bool
    private let soundEnabled: Bool
    private let action: @MainActor () -> Void

    @State private var isPressed = false

    public init(
        shutterStyle: ShutterFeedbackStyle,
        isInstantCamera: Bool = false,
        isEnabled: Bool = true,
        hapticsEnabled: Bool = true,
        soundEnabled: Bool = false,
        action: @escaping @MainActor () -> Void
    ) {
        self.shutterStyle = shutterStyle
        self.isInstantCamera = isInstantCamera
        self.isEnabled = isEnabled
        self.hapticsEnabled = hapticsEnabled
        self.soundEnabled = soundEnabled
        self.action = action
    }

    public var body: some View {
        Button {
            guard isEnabled else { return }
            GrainyHaptics.shutterRelease(
                style: shutterStyle,
                isInstantCamera: isInstantCamera,
                enabled: hapticsEnabled,
                soundEnabled: soundEnabled
            )
            action()
        } label: {
            ZStack {
                Circle()
                    .strokeBorder(GrainyColors.warmWhite.opacity(isEnabled ? 0.96 : 0.35), lineWidth: 2.6)
                    .frame(width: 76, height: 76)

                Circle()
                    .fill(GrainyColors.warmBlack)
                    .frame(width: 68, height: 68)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: isEnabled
                                ? [GrainyColors.warmWhite, GrainyColors.ivoryPrimary]
                                : [GrainyColors.mutedSilver.opacity(0.45), GrainyColors.mutedSilver.opacity(0.35)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 62, height: 62)
                    .scaleEffect(isPressed ? 0.90 : 1.0)
                    .shadow(color: Color.black.opacity(0.35), radius: 2, y: 1)
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard isEnabled, !isPressed else { return }
                    withAnimation(.easeOut(duration: 0.07)) {
                        isPressed = true
                    }
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.64)) {
                        isPressed = false
                    }
                }
        )
        .accessibilityLabel("Shutter Release")
        .accessibilityHint(isEnabled ? "Captures a full-resolution photograph" : "Camera session is initializing or unavailable")
    }
}
