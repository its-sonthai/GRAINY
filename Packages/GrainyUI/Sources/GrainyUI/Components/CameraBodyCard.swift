import Foundation
import GrainyCore
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Tactile camera selector card showcasing the camera's bespoke body illustration,
/// optional GPU-rendered look swatch, category, description, and Free/Pro status.
public struct CameraBodyCard: View {
    private let profile: CameraProfile
    private let isSelected: Bool
    private let isLocked: Bool
    private let isDark: Bool
    private let previewImageData: Data?
    private let action: @MainActor () -> Void
    #if canImport(UIKit)
    @State private var decodedPreview: UIImage? = nil
    #endif

    public init(
        profile: CameraProfile,
        isSelected: Bool,
        isLocked: Bool,
        isDark: Bool = true,
        previewImageData: Data? = nil,
        action: @escaping @MainActor () -> Void
    ) {
        self.profile = profile
        self.isSelected = isSelected
        self.isLocked = isLocked
        self.isDark = isDark
        self.previewImageData = previewImageData
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                // Header: Category tag + Free/Pro badge
                HStack(alignment: .center, spacing: 6) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(GrainyColors.fromHex(profile.experience.accentHex))
                        .frame(width: 18, height: 4)

                    Text(profile.experience.collectionGroup.shortLabel)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(isDark ? GrainyColors.etchedSilver : GrainyColors.inkSecondary)

                    Spacer()

                    if isLocked {
                        Text("PRO")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(GrainyColors.charcoalPrimary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(GrainyColors.meterAmber)
                            .clipShape(RoundedRectangle(cornerRadius: 2.5))
                    } else {
                        Text(profile.accessTier.isFree ? "FREE" : "UNLOCKED")
                            .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(isDark ? GrainyColors.etchedSilver : GrainyColors.inkSecondary)
                    }
                }

                // Visual stage: GPU look swatch + Camera body illustration
                ZStack {
                    #if canImport(UIKit)
                    if let decodedPreview {
                        Image(uiImage: decodedPreview)
                            .resizable()
                            .scaledToFill()
                            .opacity(0.32)
                    } else {
                        (isDark ? GrainyColors.charcoalPrimary : GrainyColors.mutedBeige.opacity(0.6))
                    }
                    #else
                    (isDark ? GrainyColors.charcoalPrimary : GrainyColors.mutedBeige.opacity(0.6))
                    #endif

                    CameraBodyIllustrationView(
                        style: profile.experience.bodyStyle,
                        accentHex: profile.experience.accentHex,
                        focalLengthMM: profile.experience.focalLengthHintMM,
                        badgeCode: profile.experience.filmStockCode,
                        compact: true
                    )
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                }
                .frame(height: 68)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                        .strokeBorder(isDark ? GrainyColors.hairlineDark : GrainyColors.hairlineLight, lineWidth: 0.5)
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.displayName)
                        .font(GrainyTypography.cameraPlate)
                        .tracking(0.9)
                        .foregroundStyle(isDark ? GrainyColors.ivoryPrimary : GrainyColors.inkPrimary)
                        .lineLimit(1)

                    Text(profile.subtitle)
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(isDark ? GrainyColors.etchedSilver : GrainyColors.inkSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 2)

                HStack(spacing: 6) {
                    Text("\(profile.experience.focalLengthHintMM)MM")
                    Text("·")
                    Text(profile.framing.defaultAspectRatio.displayLabel)
                    Spacer()
                    Text(profile.experience.isoLabel)
                }
                .font(GrainyTypography.instrumentSmall)
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(isSelected ? GrainyColors.meterAmber : (isDark ? GrainyColors.etchedSilver : GrainyColors.inkSecondary))
            }
            .padding(11)
            .frame(width: 186, height: 184, alignment: .topLeading)
            .background(isDark ? GrainyColors.charcoalElevated : GrainyColors.paperSecondary)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                    .strokeBorder(
                        isSelected ? GrainyColors.meterAmber : (isDark ? GrainyColors.hairlineDark : GrainyColors.hairlineLight),
                        lineWidth: isSelected ? 1.5 : 0.75
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
        }
        .buttonStyle(.plain)
        .task(id: previewImageData) {
            #if canImport(UIKit)
            decodedPreview = previewImageData.flatMap { UIImage(data: $0) }
            #endif
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(profile.displayName), \(profile.subtitle), \(isLocked ? "Pro" : "Available")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
