import Foundation
import SwiftUI

/// Vernier-scale tactile slider for Exposure Bias (EV) and Fujifilm-inspired recipe parameters.
/// Formats Kelvin, f-stops, multipliers, percentages, and signed steps cleanly like a real camera menu.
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title.uppercased())
                    .font(GrainyTypography.sectionKicker)
                    .tracking(0.6)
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
                                .fill((isDark ? GrainyColors.ivoryPrimary : GrainyColors.inkPrimary).opacity(isMajor ? 0.36 : 0.14))
                                .frame(width: 1, height: isMajor ? 13 : 7)
                            if index < tickCount - 1 {
                                Spacer(minLength: 0)
                            }
                        }
                    }

                    // Active warm amber vernier needle
                    Capsule()
                        .fill(GrainyColors.meterAmber)
                        .frame(width: 2.5, height: 22)
                        .offset(x: CGFloat(progress) * (width - 2.5))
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
            .frame(height: 26)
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

    /// Formats values naturally according to camera nomenclature (5600K, f/2.8, 1.10×, 32%, +1.5, 0).
    nonisolated public static func formatDisplayValue(
        _ value: Double,
        range: ClosedRange<Double>,
        step: Double,
        unitSuffix: String
    ) -> String {
        if unitSuffix == "K" {
            return "\(Int(value.rounded()))K"
        }
        if unitSuffix == "f" {
            return String(format: "f/%.1f", value)
        }
        if unitSuffix == "×" {
            return String(format: "%.2f×", value)
        }
        if unitSuffix == "%" {
            return "\(Int((value * 100).rounded()))%"
        }
        if range.lowerBound >= 0 && range.upperBound <= 1.0 && unitSuffix.isEmpty {
            return "\(Int((value * 100).rounded()))%"
        }
        if abs(value) < (step * 0.25) {
            return unitSuffix.isEmpty ? "0" : "0 \(unitSuffix)"
        }
        let sign = (range.lowerBound < 0 && value > 0) ? "+" : ""
        let formatted: String
        if step >= 1.0 {
            formatted = "\(Int(value.rounded()))"
        } else if step <= 0.02 {
            formatted = String(format: "%.2f", value)
        } else {
            formatted = String(format: "%.1f", value)
        }
        return unitSuffix.isEmpty ? "\(sign)\(formatted)" : "\(sign)\(formatted) \(unitSuffix)"
    }

    private var formattedValue: String {
        Self.formatDisplayValue(value, range: range, step: step, unitSuffix: unitSuffix)
    }
}
