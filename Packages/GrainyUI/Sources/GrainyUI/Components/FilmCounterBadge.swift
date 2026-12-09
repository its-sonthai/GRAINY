import Foundation
import SwiftUI

/// Mechanical exposure counter window inspired by analog 35mm top plates (e.g., "07 / 24").
public struct FilmCounterBadge: View {
    private let captured: Int
    private let capacity: Int
    private let isBlindMode: Bool

    public init(captured: Int, capacity: Int, isBlindMode: Bool = false) {
        self.captured = captured
        self.capacity = capacity
        self.isBlindMode = isBlindMode
    }

    public var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(isBlindMode ? GrainyColors.safelightCrimson : GrainyColors.meterAmber)
                .frame(width: 6, height: 6)

            Text(String(format: "%02d / %02d", captured, capacity))
                .font(GrainyTypography.instrumentReadout)
                .monospacedDigit()
                .foregroundStyle(GrainyColors.ivoryPrimary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
        .accessibilityLabel("Film roll frame \(captured) of \(capacity)")
    }
}
