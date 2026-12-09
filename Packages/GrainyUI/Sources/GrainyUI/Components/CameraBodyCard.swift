import Foundation
import GrainyCore
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Tactile camera selector card evoking an anodized camera top plate, film canister label,
/// and optional live GPU-rendered look swatch.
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
            VStack(alignment: .leading, spacing: 9) {
                #if canImport(UIKit)
                if let decodedPreview {
                    Image(uiImage: decodedPreview)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 54)
                        .frame(maxWidth: .infinity)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                                .strokeBorder(isDark ? GrainyColors.hairlineDark : GrainyColors.hairlineLight, lineWidth: 0.5)
                        )
                }
                #endif

                HStack(alignment: .center) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(GrainyColors.fromHex(profile.experience.accentHex))
                        .frame(width: 24, height: 5)

                    Spacer()

                    if isLocked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(isDark ? GrainyColors.etchedSilver : GrainyColors.inkSecondary)
                    } else {
                        Text(profile.experience.filmStockCode)
                            .font(GrainyTypography.instrumentSmall)
                            .monospacedDigit()
                            .foregroundStyle(isDark ? GrainyColors.etchedSilver : GrainyColors.inkSecondary)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(profile.displayName)
                        .font(GrainyTypography.cameraPlate)
                        .tracking(1.0)
                        .foregroundStyle(isDark ? GrainyColors.ivoryPrimary : GrainyColors.inkPrimary)
                        .lineLimit(1)

                    Text(profile.subtitle)
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(isDark ? GrainyColors.etchedSilver : GrainyColors.inkSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 2)

                HStack(spacing: 8) {
                    Text("\(profile.experience.focalLengthHintMM)MM")
                    Text("·")
                    Text(profile.framing.defaultAspectRatio.displayLabel)
                    Spacer()
                    Text(profile.experience.isoLabel)
                }
                .font(GrainyTypography.instrumentSmall)
                .monospacedDigit()
                .foregroundStyle(isSelected ? GrainyColors.meterAmber : (isDark ? GrainyColors.etchedSilver : GrainyColors.inkSecondary))
            }
            .padding(12)
            .frame(width: 184, height: previewImageData != nil ? 178 : 126, alignment: .topLeading)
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
        .accessibilityLabel("\(profile.displayName), \(profile.subtitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
