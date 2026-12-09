import Foundation
import SwiftUI

/// Vernier-scale tactile slider for Exposure Bias (EV) and Camera Lab recipe parameters.
/// Double-tap resets cleanly to the camera's calibrated default value.
public struct MechanicalDialSlider: View {
    private let title: String
    @Binding private var value: Double
    private let range: ClosedRange<Double>
    private let step: Double
    private let defaultValue: Double
    private let unitSuffix: String
    private let isDark: Bool
    private let hapticsEnabled: Bool

    @State private var lastTickIndex: Int?

    public init(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double = 0.1,
        defaultValue: Double = 0.0,
        unitSuffix: String = "",
        isDark: Bool = true,
        hapticsEnabled: Bool = true
    ) {
        self.title = title
        self._value = value
        self.range = range
        self.step = step
        self.defaultValue = defaultValue
        self.unitSuffix = unitSuffix
        self.isDark = isDark
        self.hapticsEnabled = hapticsEnabled
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title.uppercased())
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.1)
                    .foregroundStyle(isDark ? GrainyColors.etchedSilver : GrainyColors.inkSecondary)

                Spacer()

                Text(formattedValue)
                    .font(GrainyTypography.instrumentReadout)
                    .monospacedDigit()
                    .foregroundStyle(isDefault ? (isDark ? GrainyColors.ivoryPrimary : GrainyColors.inkPrimary) : GrainyColors.meterAmber)
            }

            GeometryReader { proxy in
                let width = max(proxy.size.width, 1)
                let progress = normalizedProgress
                let tickCount = 29

                ZStack(alignment: .leading) {
                    HStack(spacing: 0) {
                        ForEach(0..<tickCount, id: \.self) { index in
                            let isMajor = index % 4 == 0
                            Rectangle()
                                .fill((isDark ? GrainyColors.ivoryPrimary : GrainyColors.inkPrimary).opacity(isMajor ? 0.45 : 0.18))
                                .frame(width: 1, height: isMajor ? 14 : 8)
                            if index < tickCount - 1 {
                                Spacer(minLength: 0)
                            }
                        }
                    }

                    // Active tungsten index needle
                    Rectangle()
                        .fill(GrainyColors.meterAmber)
                        .frame(width: 2, height: 22)
                        .offset(x: CGFloat(progress) * (width - 2))
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            let fraction = min(max(Double(gesture.location.x / width), 0.0), 1.0)
                            let raw = range.lowerBound + fraction * (range.upperBound - range.lowerBound)
                            let snapped = (raw / step).rounded() * step
                            let clamped = min(max(snapped, range.lowerBound), range.upperBound)
                            let tickIndex = Int((clamped / step).rounded())
                            if tickIndex != lastTickIndex {
                                lastTickIndex = tickIndex
                                GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            }
                            value = clamped
                        }
                        .onEnded { _ in
                            lastTickIndex = nil
                        }
                )
                .onTapGesture(count: 2) {
                    value = defaultValue
                    GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                }
            }
            .frame(height: 28)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityValue(formattedValue)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                value = min(range.upperBound, value + step)
            case .decrement:
                value = max(range.lowerBound, value - step)
            @unknown default:
                break
            }
        }
    }

    private var normalizedProgress: Double {
        let span = range.upperBound - range.lowerBound
        guard span > 0 else { return 0.5 }
        return min(max((value - range.lowerBound) / span, 0.0), 1.0)
    }

    private var isDefault: Bool {
        abs(value - defaultValue) < (step * 0.4)
    }

    private var formattedValue: String {
        let sign = value > 0.001 ? "+" : ""
        let formatted = String(format: "%.1f", value)
        return unitSuffix.isEmpty ? "\(sign)\(formatted)" : "\(sign)\(formatted) \(unitSuffix)"
    }
}
