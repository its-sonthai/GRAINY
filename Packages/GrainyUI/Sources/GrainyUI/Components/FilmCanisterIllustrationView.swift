import Foundation
import GrainyCore
import SwiftUI

/// Realistic 35mm film canister illustration with crimped metal caps, central spool spindle,
/// color-coded emulsion label, ISO marking, and film leader tongue.
public struct FilmCanisterIllustrationView: View {
    private let stock: FilmStock
    private let compact: Bool

    public init(stock: FilmStock, compact: Bool = false) {
        self.stock = stock
        self.compact = compact
    }

    public var body: some View {
        let canisterColor = GrainyColors.fromHex(stock.canisterHex)
        let accent = GrainyColors.fromHex(stock.accentHex)

        HStack(spacing: 0) {
            // Film leader tongue peeking out right/left
            VStack(spacing: 0) {
                // Top central spool spindle
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color(white: 0.25))
                    .frame(width: compact ? 14 : 20, height: compact ? 5 : 7)

                // Top metallic end cap
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(white: 0.18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 2)
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                    )
                    .frame(width: compact ? 38 : 54, height: compact ? 5 : 7)

                // Main canister barrel with emulsion band
                ZStack {
                    canisterColor

                    VStack(spacing: 2) {
                        Rectangle()
                            .fill(accent)
                            .frame(height: compact ? 5 : 8)

                        Spacer(minLength: 0)

                        Text(stock.code)
                            .font(.system(size: compact ? 8 : 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        Text("\(stock.iso)")
                            .font(.system(size: compact ? 7 : 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(GrainyColors.ivoryPrimary.opacity(0.82))

                        Spacer(minLength: 0)

                        Rectangle()
                            .fill(Color.black.opacity(0.32))
                            .frame(height: compact ? 4 : 6)
                    }
                }
                .frame(width: compact ? 34 : 48, height: compact ? 44 : 64)
                .overlay(
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.18), Color.clear, Color.black.opacity(0.32)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                )

                // Bottom metallic end cap
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(white: 0.18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 2)
                            .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
                    )
                    .frame(width: compact ? 38 : 54, height: compact ? 5 : 7)
            }

            // Film strip leader tab
            VStack(spacing: 3) {
                HStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 0.5).fill(Color.black.opacity(0.7)).frame(width: 3, height: 2.5)
                    RoundedRectangle(cornerRadius: 0.5).fill(Color.black.opacity(0.7)).frame(width: 3, height: 2.5)
                }
                Spacer(minLength: 0)
                HStack(spacing: 3) {
                    RoundedRectangle(cornerRadius: 0.5).fill(Color.black.opacity(0.7)).frame(width: 3, height: 2.5)
                    RoundedRectangle(cornerRadius: 0.5).fill(Color.black.opacity(0.7)).frame(width: 3, height: 2.5)
                }
            }
            .padding(.vertical, 3)
            .frame(width: compact ? 12 : 16, height: compact ? 28 : 40)
            .background(Color(red: 0.32, green: 0.22, blue: 0.15))
            .clipShape(
                UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 4,
                    topTrailingRadius: 8
                )
            )
            .offset(y: compact ? 3 : 4)
        }
        .accessibilityHidden(true)
    }
}
