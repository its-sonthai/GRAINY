import Foundation
import GrainyCore
import SwiftUI

/// Reusable Dazz Cam-inspired hardware UI components:
/// - Floating miniature camera selector tile with crisp warm-white active pill
/// - Smooth snapping horizontal camera carousel
/// - Glossy optical glass orb buttons for simulations & effects
/// - Translucent viewfinder telemetry pill
/// - Restrained subtle Premium badge
public struct DazzCameraTile: View {
    private let profile: CameraProfile
    private let isSelected: Bool
    private let isLocked: Bool
    private let bodyWidth: CGFloat
    private let bodyHeight: CGFloat
    private let action: @MainActor () -> Void

    public init(
        profile: CameraProfile,
        isSelected: Bool,
        isLocked: Bool,
        bodyWidth: CGFloat = 76,
        bodyHeight: CGFloat = 56,
        action: @escaping @MainActor () -> Void
    ) {
        self.profile = profile
        self.isSelected = isSelected
        self.isLocked = isLocked
        self.bodyWidth = bodyWidth
        self.bodyHeight = bodyHeight
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    CameraBodyIllustrationView(
                        style: profile.experience.bodyStyle,
                        accentHex: profile.experience.accentHex,
                        focalLengthMM: profile.experience.focalLengthHintMM,
                        badgeCode: profile.experience.filmStockCode,
                        compact: true
                    )
                    .frame(width: bodyWidth, height: bodyHeight)
                    .scaleEffect(isSelected ? 1.06 : 0.95)
                    .opacity(isLocked ? 0.74 : 1.0)
                    .animation(.spring(response: 0.28, dampingFraction: 0.72), value: isSelected)

                    if isLocked {
                        DazzPremiumIndicator(compact: true)
                            .offset(x: 2, y: -2)
                    }
                }

                Text(shortCameraLabel)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium, design: .default))
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.ivoryPrimary.opacity(0.88))
                    .padding(.horizontal, isSelected ? 10 : 4)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule()
                            .fill(isSelected ? GrainyColors.warmWhite : Color.clear)
                    )
            }
            .frame(width: max(bodyWidth + 14, 86))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(profile.displayName), \(isLocked ? "Pro" : "Available")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var shortCameraLabel: String {
        profile.displayName
            .replacingOccurrences(of: "VINTAGE ", with: "")
            .replacingOccurrences(of: "DISPOSABLE ", with: "DISP ")
    }
}

/// Synchronized horizontal camera carousel styled directly after physical camera drawers.
public struct DazzCameraCarouselView: View {
    private let cameras: [CameraProfile]
    private let selectedCameraID: String
    private let isLocked: @MainActor (CameraProfile) -> Bool
    private let onSelect: @MainActor (CameraProfile) -> Void

    public init(
        cameras: [CameraProfile],
        selectedCameraID: String,
        isLocked: @escaping @MainActor (CameraProfile) -> Bool,
        onSelect: @escaping @MainActor (CameraProfile) -> Void
    ) {
        self.cameras = cameras
        self.selectedCameraID = selectedCameraID
        self.isLocked = isLocked
        self.onSelect = onSelect
    }

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(cameras) { profile in
                        DazzCameraTile(
                            profile: profile,
                            isSelected: profile.id == selectedCameraID,
                            isLocked: isLocked(profile)
                        ) {
                            onSelect(profile)
                        }
                        .id(profile.id)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 6)
            }
            .onChange(of: selectedCameraID) { _, newID in
                withAnimation(.easeInOut(duration: 0.24)) {
                    proxy.scrollTo(newID, anchor: .center)
                }
            }
        }
    }
}

/// Glossy darkroom optical glass orb used in the camera switcher drawer's attachment & simulation row.
public struct DazzOpticalAttachmentOrb: View {
    private let title: String
    private let tintColor: Color
    private let isSelected: Bool
    private let isLocked: Bool
    private let action: @MainActor () -> Void

    public init(
        title: String,
        tintColor: Color,
        isSelected: Bool,
        isLocked: Bool = false,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.tintColor = tintColor
        self.isSelected = isSelected
        self.isLocked = isLocked
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    tintColor.opacity(0.85),
                                    tintColor.opacity(0.35),
                                    Color(white: 0.08)
                                ],
                                center: UnitPoint(x: 0.32, y: 0.30),
                                startRadius: 1,
                                endRadius: 21
                            )
                        )
                        .frame(width: 40, height: 40)

                    // Curved glass highlight
                    Circle()
                        .fill(Color.white.opacity(0.28))
                        .frame(width: 12, height: 12)
                        .offset(x: -7, y: -7)

                    if title == "STAR" {
                        Image(systemName: "sparkles")
                            .font(.system(size: 14, weight: .light))
                            .foregroundStyle(Color.white.opacity(0.92))
                    } else if title == "GLOW" {
                        Circle()
                            .strokeBorder(Color.white.opacity(0.55), lineWidth: 1.4)
                            .blur(radius: 1.5)
                            .frame(width: 20, height: 20)
                    }

                    Circle()
                        .strokeBorder(
                            isSelected ? GrainyColors.warmWhite : Color.white.opacity(0.22),
                            lineWidth: isSelected ? 1.8 : 0.9
                        )
                        .frame(width: 40, height: 40)

                    if isLocked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(GrainyColors.warmWhite.opacity(0.85))
                    }
                }

                Text(title)
                    .font(.system(size: 9.5, weight: isSelected ? .semibold : .regular, design: .default))
                    .foregroundStyle(isSelected ? GrainyColors.warmWhite : GrainyColors.etchedSilver)
                    .lineLimit(1)
            }
            .frame(width: 48)
        }
        .buttonStyle(.plain)
    }
}

/// Translucent floating circular or capsule pill used along the viewfinder edge.
public struct DazzViewfinderPill<Content: View>: View {
    private let isActive: Bool
    private let content: Content

    public init(isActive: Bool = false, @ViewBuilder content: () -> Content) {
        self.isActive = isActive
        self.content = content()
    }

    public var body: some View {
        content
            .foregroundStyle(isActive ? GrainyColors.warmBlack : GrainyColors.warmWhite)
            .padding(.horizontal, 11)
            .frame(height: 34)
            .background(
                Capsule()
                    .fill(isActive ? GrainyColors.warmWhite.opacity(0.94) : Color.black.opacity(0.56))
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isActive ? Color.clear : Color.white.opacity(0.14),
                        lineWidth: 0.65
                    )
            )
    }
}

/// Restrained, minimalist Pro indicator avoiding loud banners or gaudy crowns.
public struct DazzPremiumIndicator: View {
    private let compact: Bool

    public init(compact: Bool = false) {
        self.compact = compact
    }

    public var body: some View {
        if compact {
            Circle()
                .fill(GrainyColors.meterAmber)
                .frame(width: 7, height: 7)
                .overlay(
                    Circle()
                        .strokeBorder(GrainyColors.warmBlack, lineWidth: 1.2)
                )
        } else {
            Text("PRO")
                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                .tracking(0.8)
                .foregroundStyle(GrainyColors.meterAmber)
                .padding(.horizontal, 6)
                .padding(.vertical, 2.5)
                .background(GrainyColors.meterAmber.opacity(0.14))
                .overlay(
                    Capsule()
                        .strokeBorder(GrainyColors.meterAmber.opacity(0.45), lineWidth: 0.75)
                )
                .clipShape(Capsule())
        }
    }
}
