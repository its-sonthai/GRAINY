import Foundation
import SwiftUI

/// Interactive 2D Fujifilm-inspired White Balance Shift pad (-9...+9 Red/Cyan × -9...+9 Blue/Yellow).
/// Directly drives linear RGB white-balance shift uniforms in GrainyImaging's Metal shader.
public struct WhiteBalanceShiftPad: View {
    @Binding private var redShift: Int
    @Binding private var blueShift: Int
    private let hapticsEnabled: Bool

    public init(
        redShift: Binding<Int>,
        blueShift: Binding<Int>,
        hapticsEnabled: Bool = true
    ) {
        self._redShift = redShift
        self._blueShift = blueShift
        self.hapticsEnabled = hapticsEnabled
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("WHITE BALANCE SHIFT")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(0.6)
                    .foregroundStyle(GrainyColors.etchedSilver)

                Spacer()

                Text("R\(redShift >= 0 ? "+\(redShift)" : "\(redShift)")  B\(blueShift >= 0 ? "+\(blueShift)" : "\(blueShift)")")
                    .font(GrainyTypography.instrumentReadout)
                    .monospacedDigit()
                    .foregroundStyle(GrainyColors.meterAmber)

                if redShift != 0 || blueShift != 0 {
                    Button {
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        redShift = 0
                        blueShift = 0
                    } label: {
                        Text("0")
                            .font(GrainyTypography.instrumentSmall)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(GrainyColors.charcoalElevated)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            GeometryReader { geo in
                let size = min(geo.size.width, geo.size.height)
                let originX = (geo.size.width - size) * 0.5
                let originY = (geo.size.height - size) * 0.5

                ZStack {
                    // Subtle quadrant color field
                    ZStack {
                        GrainyColors.charcoalPrimary
                        LinearGradient(
                            colors: [Color.cyan.opacity(0.14), Color.clear, Color.red.opacity(0.16)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        LinearGradient(
                            colors: [Color.blue.opacity(0.16), Color.clear, Color.yellow.opacity(0.14)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }

                    // Grid lines
                    Path { path in
                        let step = size / 6.0
                        for i in 1..<6 {
                            let pos = step * CGFloat(i)
                            path.move(to: CGPoint(x: pos, y: 0))
                            path.addLine(to: CGPoint(x: pos, y: size))
                            path.move(to: CGPoint(x: 0, y: pos))
                            path.addLine(to: CGPoint(x: size, y: pos))
                        }
                    }
                    .stroke(GrainyColors.ivoryPrimary.opacity(0.10), lineWidth: 0.5)

                    // Primary axes
                    Path { path in
                        path.move(to: CGPoint(x: size * 0.5, y: 0))
                        path.addLine(to: CGPoint(x: size * 0.5, y: size))
                        path.move(to: CGPoint(x: 0, y: size * 0.5))
                        path.addLine(to: CGPoint(x: size, y: size * 0.5))
                    }
                    .stroke(GrainyColors.ivoryPrimary.opacity(0.28), lineWidth: 0.75)

                    // Axis Labels
                    Text("B")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(Color.blue.opacity(0.85))
                        .position(x: size * 0.5, y: 10)
                    Text("Y")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(Color.yellow.opacity(0.85))
                        .position(x: size * 0.5, y: size - 10)
                    Text("C")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(Color.cyan.opacity(0.85))
                        .position(x: 10, y: size * 0.5)
                    Text("R")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(Color.red.opacity(0.85))
                        .position(x: size - 10, y: size * 0.5)

                    // Active reticle dot
                    let normX = CGFloat(redShift + 9) / 18.0
                    let normY = CGFloat(9 - blueShift) / 18.0
                    Circle()
                        .fill(GrainyColors.meterAmber)
                        .frame(width: 12, height: 12)
                        .overlay(Circle().strokeBorder(GrainyColors.ivoryPrimary, lineWidth: 1.5))
                        .position(x: normX * size, y: normY * size)
                }
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                        .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                )
                .position(x: originX + size * 0.5, y: originY + size * 0.5)
                .contentShape(Rectangle())
                // Use iOS 17 coordinateSpace tap gesture so vertical ScrollView scrolling over the WB pad is never blocked.
                .onTapGesture(coordinateSpace: .local) { location in
                    let localX = min(max((location.x - originX) / max(size, 1), 0), 1)
                    let localY = min(max((location.y - originY) / max(size, 1), 0), 1)
                    let nextR = Int((localX * 18.0 - 9.0).rounded())
                    let nextB = Int((9.0 - localY * 18.0).rounded())
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    redShift = min(max(nextR, -9), 9)
                    blueShift = min(max(nextB, -9), 9)
                }
            }
            .frame(height: 148)

            // Fine 1-step tactile nudges (never interfere with ScrollView)
            HStack(spacing: 8) {
                nudgeButton("C -1") {
                    redShift = max(-9, redShift - 1)
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                }
                nudgeButton("R +1") {
                    redShift = min(9, redShift + 1)
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                }
                nudgeButton("Y -1") {
                    blueShift = max(-9, blueShift - 1)
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                }
                nudgeButton("B +1") {
                    blueShift = min(9, blueShift + 1)
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                }
            }
        }
    }

    private func nudgeButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(GrainyColors.warmWhite.opacity(0.88))
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(GrainyColors.darkGraphite)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
