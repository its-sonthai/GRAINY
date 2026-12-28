import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif

/// Dedicated Cameras tab showcasing GRAINY's full collection organized into
/// Digital Cameras (Fujifilm-inspired), Analog Film Cameras, and Special Cameras.
struct CameraCollectionScreen: View {
    let cameras: [CameraProfile]
    let filmStocks: [FilmStock]
    let activeCameraID: String
    let subscriptionState: SubscriptionState
    let calibrationViewModel: CalibrationViewModel
    let hapticsEnabled: Bool
    let language: AppLanguage
    let onSelectCamera: (CameraProfile) -> Void
    let onLoadFilmStockWithCamera: (CameraProfile, FilmStock) -> Void
    let onSelectSimulationWithCamera: (CameraProfile, FilmSimulationType) -> Void
    let onOpenPaywall: (PaywallContext) -> Void

    @State private var selectedGroup: CameraCollectionGroup? = nil
    @State private var inspectedCamera: CameraProfile? = nil

    private var filteredCameras: [CameraProfile] {
        guard let group = selectedGroup else { return cameras }
        return cameras.filter { $0.experience.collectionGroup == group }
    }

    private let gridColumns = [
        GridItem(.flexible(), spacing: GrainySpacing.sm),
        GridItem(.flexible(), spacing: GrainySpacing.sm)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                    EditorialSectionHeader(
                        kicker: L10n.t("CAMERA COLLECTION · \(cameras.count) BODIES", vi: "BỘ SƯU TẬP MÁY ẢNH · \(cameras.count) THÂN MÁY", language: language),
                        title: L10n.t("Cameras", vi: "Máy ảnh", language: language),
                        trailingLabel: subscriptionState.isProActive ? "PRO BAG" : "CURATED",
                        isDark: true
                    )

                    categoryFilterBar

                    if selectedGroup == nil {
                        ForEach(CameraCollectionGroup.allCases) { group in
                            let groupCameras = cameras.filter { $0.experience.collectionGroup == group }
                            if !groupCameras.isEmpty {
                                categoryShelfSection(group: group, profiles: groupCameras)
                            }
                        }
                    } else {
                        if let group = selectedGroup {
                            Text(group.editorialDescription)
                                .font(GrainyTypography.uiCaption)
                                .foregroundStyle(GrainyColors.etchedSilver)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        LazyVGrid(columns: gridColumns, spacing: GrainySpacing.sm) {
                            ForEach(filteredCameras) { profile in
                                cameraGridTile(profile)
                            }
                        }
                    }
                }
                .padding(GrainySpacing.md)
            }
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .task {
                if calibrationViewModel.simulatedImagesByCameraID.isEmpty {
                    await calibrationViewModel.loadCurrentScene()
                }
            }
            .navigationDestination(item: $inspectedCamera) { profile in
                CameraDetailScreen(
                    profile: profile,
                    compatibleFilmStocks: compatibleStocks(for: profile),
                    isActive: profile.id == activeCameraID,
                    isLocked: !subscriptionState.canAccess(profile.accessTier),
                    subscriptionState: subscriptionState,
                    calibrationViewModel: calibrationViewModel,
                    hapticsEnabled: hapticsEnabled,
                    language: language,
                    onSelectCamera: { selected in
                        onSelectCamera(selected)
                    },
                    onSelectFilmStock: { stock in
                        onLoadFilmStockWithCamera(profile, stock)
                    },
                    onSelectSimulation: { sim in
                        onSelectSimulationWithCamera(profile, sim)
                    },
                    onOpenPaywall: onOpenPaywall
                )
            }
        }
        .preferredColorScheme(.dark)
    }

    private func compatibleStocks(for profile: CameraProfile) -> [FilmStock] {
        guard profile.experience.supportsFilmRollSelection else { return [] }
        let allowed = Set(profile.experience.supportedFilmStockCategories)
        return filmStocks.filter { allowed.contains($0.category) }
    }

    // MARK: - Category Filter Strip

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                groupChip(
                    title: L10n.t("ALL (\(cameras.count))", vi: "TẤT CẢ (\(cameras.count))", language: language),
                    isSelected: selectedGroup == nil
                ) {
                    selectedGroup = nil
                }

                ForEach(CameraCollectionGroup.allCases) { group in
                    let count = cameras.filter { $0.experience.collectionGroup == group }.count
                    groupChip(
                        title: "\(group.shortLabel) (\(count))",
                        isSelected: selectedGroup == group
                    ) {
                        selectedGroup = group
                    }
                }
            }
        }
    }

    private func groupChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            GrainyHaptics.dialTick(enabled: hapticsEnabled)
            withAnimation(.easeInOut(duration: 0.16)) {
                action()
            }
        } label: {
            Text(title)
                .font(GrainyTypography.instrumentSmall)
                .tracking(0.8)
                .foregroundStyle(isSelected ? GrainyColors.charcoalPrimary : GrainyColors.etchedSilver)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.charcoalElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: GrainySpacing.printRadius)
                        .strokeBorder(isSelected ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: 0.75)
                )
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Horizontal Category Shelf

    private func categoryShelfSection(group: CameraCollectionGroup, profiles: [CameraProfile]) -> some View {
        VStack(alignment: .leading, spacing: GrainySpacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(group.displayName.uppercased())
                        .font(GrainyTypography.sectionKicker)
                        .tracking(1.2)
                        .foregroundStyle(GrainyColors.meterAmber)
                    Text(group.editorialDescription)
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    withAnimation(.easeInOut(duration: 0.18)) {
                        selectedGroup = group
                    }
                } label: {
                    Text("SEE ALL →")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: GrainySpacing.sm) {
                    ForEach(profiles) { profile in
                        CameraBodyCard(
                            profile: profile,
                            isSelected: profile.id == activeCameraID,
                            isLocked: !subscriptionState.canAccess(profile.accessTier),
                            isDark: true,
                            previewImageData: calibrationViewModel.simulatedImagesByCameraID[profile.id]
                        ) {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            inspectedCamera = profile
                        }
                    }
                }
            }
        }
    }

    // MARK: - Grid Card Tile

    private func cameraGridTile(_ profile: CameraProfile) -> some View {
        let isSelected = profile.id == activeCameraID
        let isLocked = !subscriptionState.canAccess(profile.accessTier)

        return Button {
            GrainyHaptics.dialTick(enabled: hapticsEnabled)
            inspectedCamera = profile
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(GrainyColors.fromHex(profile.experience.accentHex))
                        .frame(width: 16, height: 3.5)
                    Spacer()
                    Text(isLocked ? "PRO" : (profile.accessTier.isFree ? "FREE" : "OWNED"))
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(isLocked ? GrainyColors.charcoalPrimary : GrainyColors.etchedSilver)
                        .padding(.horizontal, isLocked ? 5 : 0)
                        .padding(.vertical, isLocked ? 2 : 0)
                        .background(isLocked ? GrainyColors.meterAmber : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 2.5))
                }

                ZStack {
                    GrainyColors.charcoalPrimary
                    #if canImport(UIKit)
                    if let data = calibrationViewModel.simulatedImagesByCameraID[profile.id],
                       let uiImg = UIImage(data: data) {
                        Image(uiImage: uiImg)
                            .resizable()
                            .scaledToFill()
                            .opacity(0.32)
                    }
                    #endif

                    CameraBodyIllustrationView(
                        style: profile.experience.bodyStyle,
                        accentHex: profile.experience.accentHex,
                        focalLengthMM: profile.experience.focalLengthHintMM,
                        badgeCode: profile.experience.filmStockCode,
                        compact: true
                    )
                    .padding(10)
                }
                .frame(height: 82)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))

                Text(profile.displayName)
                    .font(GrainyTypography.cameraPlate)
                    .tracking(0.8)
                    .foregroundStyle(GrainyColors.ivoryPrimary)
                    .lineLimit(1)

                Text(profile.subtitle)
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.etchedSilver)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 4) {
                    Text("\(profile.experience.focalLengthHintMM)MM")
                    Text("·")
                    Text(profile.framing.defaultAspectRatio.displayLabel)
                    Spacer()
                    Text(profile.experience.filmStockCode)
                }
                .font(GrainyTypography.instrumentSmall)
                .foregroundStyle(isSelected ? GrainyColors.meterAmber : GrainyColors.etchedSilver)
                .lineLimit(1)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GrainyColors.charcoalElevated)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                    .strokeBorder(isSelected ? GrainyColors.meterAmber : GrainyColors.hairlineDark, lineWidth: isSelected ? 1.5 : 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
        }
        .buttonStyle(.plain)
    }
}
