import GrainyCore
import GrainyUI
import SwiftUI

/// Dedicated Camera Shelf Manager opened from the `MANAGE` pill in the camera drawer:
/// - Star favorite cameras to pin them at the top of the switcher
/// - Show/hide cameras to keep the shelf concise (always retains at least 1 visible camera)
/// - Drag to reorder camera order across the shelf
/// - One-tap reset to curated default order.
struct CameraShelfManagerSheet: View {
    @Bindable var viewModel: CameraViewModel
    let hapticsEnabled: Bool
    var language: AppLanguage = .english
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(viewModel.allShelfOrderedCameras) { profile in
                        let isFav = viewModel.isCameraFavorite(profile.id)
                        let isHidden = viewModel.isCameraHidden(profile.id)

                        HStack(spacing: 12) {
                            CameraBodyIllustrationView(
                                style: profile.experience.bodyStyle,
                                accentHex: profile.experience.accentHex,
                                focalLengthMM: profile.experience.focalLengthHintMM,
                                badgeCode: profile.experience.filmStockCode,
                                compact: true
                            )
                            .frame(width: 48, height: 36)
                            .opacity(isHidden ? 0.35 : 1.0)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(profile.displayName)
                                    .font(.system(size: 13.5, weight: .semibold))
                                    .foregroundStyle(isHidden ? GrainyColors.mutedSilver : GrainyColors.warmWhite)
                                Text("\(profile.experience.collectionGroup.shortLabel) · \(profile.subtitle)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(GrainyColors.etchedSilver)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            Button {
                                GrainyHaptics.dialTick(enabled: hapticsEnabled)
                                viewModel.toggleCameraFavorite(profile.id)
                            } label: {
                                Image(systemName: isFav ? "star.fill" : "star")
                                    .font(.system(size: 15, weight: .regular))
                                    .foregroundStyle(isFav ? GrainyColors.meterAmber : GrainyColors.mutedSilver)
                                    .frame(width: 30, height: 30)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(isFav ? "Unfavorite \(profile.displayName)" : "Favorite \(profile.displayName)")

                            Toggle("", isOn: Binding(
                                get: { !isHidden },
                                set: { _ in
                                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                                    viewModel.toggleCameraHidden(profile.id)
                                }
                            ))
                            .labelsHidden()
                            .tint(GrainyColors.meterAmber)
                        }
                        .listRowBackground(GrainyColors.charcoalPrimary)
                    }
                    .onMove { offsets, destination in
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        viewModel.moveCameraShelf(fromOffsets: offsets, toOffset: destination)
                    }
                } header: {
                    Text(L10n.t(
                        "Drag to reorder · Star to pin to Favorites · Toggle visibility",
                        vi: "Kéo để sắp xếp · Gắn sao để ghim · Bật/tắt hiển thị trên kệ máy",
                        language: language
                    ))
                    .font(.system(size: 11))
                    .foregroundStyle(GrainyColors.etchedSilver)
                    .textCase(nil)
                }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .navigationTitle(L10n.t("Manage Cameras", vi: "Quản lý máy ảnh", language: language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.t("Reset", vi: "Mặc định", language: language)) {
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        viewModel.resetCameraShelfOrder()
                    }
                    .foregroundStyle(GrainyColors.etchedSilver)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("Done", vi: "Xong", language: language)) {
                        dismiss()
                    }
                    .foregroundStyle(GrainyColors.meterAmber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
