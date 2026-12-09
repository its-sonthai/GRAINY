import GrainyCore
import GrainyUI
import SwiftUI

/// Four-tab primary navigation container switching cleanly between Darkroom chrome (Camera)
/// and Warm Archival Paper chrome (Gallery, Explore, Profile).
struct RootTabView: View {
    let container: AppContainer

    var body: some View {
        let isDarkroom = container.router.selectedTab == .camera

        VStack(spacing: 0) {
            ZStack {
                switch container.router.selectedTab {
                case .camera:
                    CameraScreen(
                        viewModel: container.cameraViewModel,
                        calibrationViewModel: container.calibrationViewModel,
                        filmRollViewModel: container.filmRollViewModel,
                        photoVault: container.photoVault,
                        settingsStore: container.settingsStore,
                        onOpenGallery: { container.router.openGallery() },
                        onOpenGalleryRolls: {
                            container.galleryViewModel.selectedFilter = .filmRolls
                            container.router.openGallery()
                        },
                        makeLabViewModel: {
                            container.makeCameraLabViewModel(
                                baseCamera: container.cameraViewModel.activeCamera,
                                initialRecipe: container.cameraViewModel.activeRecipe
                            )
                        },
                        onOpenPaywall: { context in
                            container.router.presentPaywall(context)
                        }
                    )
                case .gallery:
                    GalleryScreen(
                        viewModel: container.galleryViewModel,
                        filmRollViewModel: container.filmRollViewModel,
                        photoVault: container.photoVault,
                        hapticsEnabled: container.settingsStore.settings.shutterHapticsEnabled,
                        onOpenCamera: { container.router.openCamera() },
                        onLoadRollInCamera: { roll in
                            container.cameraViewModel.loadFilmRoll(roll)
                            container.router.openCamera()
                        },
                        onSelectCameraForShooting: { profile in
                            container.activateCameraInViewfinder(profile)
                        },
                        onSelectRecipeForShooting: { recipe in
                            container.activateCustomRecipeInViewfinder(recipe)
                        },
                        makeLabViewModelForPhoto: { photo in
                            container.makeCameraLabViewModel(targetPhoto: photo)
                        },
                        onOpenPaywall: { context in
                            container.router.presentPaywall(context)
                        },
                        language: container.settingsStore.settings.language
                    )
                case .explore:
                    ExploreScreen(
                        viewModel: container.exploreViewModel,
                        calibrationViewModel: container.calibrationViewModel,
                        activeCameraID: container.cameraViewModel.activeCamera.id,
                        onSelectCameraForShooting: { profile in
                            container.activateCameraInViewfinder(profile)
                        },
                        onSelectRecipeForShooting: { recipe in
                            container.activateCustomRecipeInViewfinder(recipe)
                        },
                        language: container.settingsStore.settings.language
                    )
                case .profile:
                    ProfileScreen(
                        viewModel: container.profileViewModel,
                        hapticsEnabled: container.settingsStore.settings.shutterHapticsEnabled,
                        onSelectCameraForShooting: { profile in
                            container.activateCameraInViewfinder(profile)
                        },
                        onSelectRecipeForShooting: { recipe in
                            container.activateCustomRecipeInViewfinder(recipe)
                        },
                        makeLabViewModel: { recipe in
                            container.makeCameraLabViewModel(initialRecipe: recipe)
                        },
                        onOpenPaywall: { context in
                            container.router.presentPaywall(context)
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            ArchitecturalTabBar(
                selectedTab: Binding(
                    get: { container.router.selectedTab },
                    set: { newTab in
                        GrainyHaptics.dialTick(enabled: container.settingsStore.settings.shutterHapticsEnabled)
                        container.router.selectedTab = newTab
                    }
                ),
                isDarkroom: isDarkroom,
                language: container.settingsStore.settings.language
            )
        }
        .background(isDarkroom ? GrainyColors.charcoalPrimary : GrainyColors.paperPrimary)
        .preferredColorScheme(isDarkroom ? .dark : .light)
        .sheet(
            item: Binding(
                get: { container.router.activePaywallContext },
                set: { container.router.activePaywallContext = $0 }
            )
        ) { context in
            PaywallScreen(
                viewModel: container.makePaywallViewModel(context: context),
                calibrationViewModel: container.calibrationViewModel,
                hapticsEnabled: container.settingsStore.settings.shutterHapticsEnabled,
                language: container.settingsStore.settings.language
            )
        }
    }
}

private struct ArchitecturalTabBar: View {
    @Binding var selectedTab: RootTab
    let isDarkroom: Bool
    let language: AppLanguage

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(isDarkroom ? GrainyColors.hairlineDark : GrainyColors.hairlineLight)
                .frame(height: 0.75)

            HStack(spacing: 0) {
                ForEach(RootTab.allCases) { tab in
                    let isSelected = selectedTab == tab
                    Button {
                        selectedTab = tab
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.symbolName)
                                .font(.system(size: 18, weight: isSelected ? .medium : .regular))
                                .foregroundStyle(foregroundColor(isSelected: isSelected))

                            Text(L10n.tabTitle(tab, language: language))
                                .font(GrainyTypography.instrumentSmall)
                                .tracking(0.8)
                                .lineLimit(1)
                                .foregroundStyle(foregroundColor(isSelected: isSelected))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 10)
                        .padding(.bottom, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tab.title)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
            .padding(.horizontal, 8)
            .background(isDarkroom ? GrainyColors.charcoalPrimary : GrainyColors.paperPrimary)
        }
    }

    private func foregroundColor(isSelected: Bool) -> Color {
        if isSelected {
            return isDarkroom ? GrainyColors.ivoryPrimary : GrainyColors.inkPrimary
        }
        return isDarkroom ? GrainyColors.etchedSilver.opacity(0.65) : GrainyColors.inkSecondary.opacity(0.7)
    }
}
