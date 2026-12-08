import SwiftUI

/// Clean print-inspired editorial header with monospaced kicker, New York serif title, and architectural hairline.
public struct EditorialSectionHeader: View {
    private let kicker: String
    private let title: String
    private let trailingLabel: String?
    private let isDark: Bool

    public init(
        kicker: String,
        title: String,
        trailingLabel: String? = nil,
        isDark: Bool = false
    ) {
        self.kicker = kicker
        self.title = title
        self.trailingLabel = trailingLabel
        self.isDark = isDark
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(kicker.uppercased())
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.4)
                    .foregroundStyle(isDark ? GrainyColors.etchedSilver : GrainyColors.inkSecondary)

                Spacer()

                if let trailingLabel {
                    Text(trailingLabel.uppercased())
                        .font(GrainyTypography.instrumentSmall)
                        .monospacedDigit()
                        .foregroundStyle(isDark ? GrainyColors.meterAmber : GrainyColors.softBrown)
                }
            }

            Text(title)
                .font(GrainyTypography.editorialTitle)
                .foregroundStyle(isDark ? GrainyColors.ivoryPrimary : GrainyColors.inkPrimary)

            Rectangle()
                .fill(isDark ? GrainyColors.hairlineDark : GrainyColors.hairlineLight)
                .frame(height: 0.75)
                .padding(.top, GrainySpacing.xxs)
        }
    }
}
