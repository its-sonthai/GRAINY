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

                HStack(spacing: 6) {
                    if !isDefault {
                        Button {
                            value = defaultValue
                            GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(GrainyColors.etchedSilver)
                                .frame(width: 22, height: 22)
                                .background(GrainyColors.darkGraphite)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Reset \(title)")
                    }

                    Text(formattedValue)
                        .font(GrainyTypography.instrumentReadout)
                        .monospacedDigit()
                        .foregroundStyle(isDefault ? (isDark ? GrainyColors.ivoryPrimary : GrainyColors.inkPrimary) : GrainyColors.meterAmber)
                }
            }

            // Visual Leica/Fujifilm vernier scale underneath + native UIKit-backed SwiftUI Slider on top.
            // Native Slider negotiates horizontal scrubbing vs vertical ScrollView panning cleanly
            // so touching a slider never blocks scrolling down through settings.
            ZStack {
                GeometryReader { proxy in
                    let width = max(proxy.size.width, 1)
                    let progress = normalizedProgress
                    let tickCount = 29
                    let thumbRadius: CGFloat = 12
                    let usableWidth = max(width - thumbRadius * 2, 1)
                    let needleX = thumbRadius + CGFloat(progress) * usableWidth

                    ZStack(alignment: .leading) {
                        HStack(spacing: 0) {
                            ForEach(0..<tickCount, id: \.self) { index in
                                let isMajor = index % 4 == 0
                                Rectangle()
                                    .fill((isDark ? GrainyColors.ivoryPrimary : GrainyColors.inkPrimary).opacity(isMajor ? 0.38 : 0.15))
                                    .frame(width: 1, height: isMajor ? 14 : 7)
                                if index < tickCount - 1 {
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                        .padding(.horizontal, thumbRadius)

                        // Active warm amber vernier needle
                        Capsule()
                            .fill(GrainyColors.meterAmber)
                            .frame(width: 3, height: 22)
                            .shadow(color: GrainyColors.meterAmber.opacity(0.45), radius: 3)
                            .offset(x: needleX - 1.5)
                    }
                    .frame(maxHeight: .infinity)
                }
                .allowsHitTesting(false)

                Slider(value: $value, in: range, step: step)
                    .tint(.clear)
                    .opacity(0.025)
                    .onChange(of: value) { _, newValue in
                        let tickIndex = Int((newValue / max(step, 0.001)).rounded())
                        if tickIndex != lastTickIndex {
                            lastTickIndex = tickIndex
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        }
                    }
            }
            .frame(height: 32)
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
