import GrainyCore
import GrainyUI
import SwiftUI

/// Five-tab photography-workflow primary navigation container built around a cohesive
/// darkroom aesthetic (Warm Black, Charcoal, Cream, Muted Silver & Tungsten Amber):
/// 1. Camera (Primary shooting viewfinder)
/// 2. Cameras (Digital, Analog & Special Camera Collection + Detail pages)
/// 3. Film (19 Film Stocks, 11 Fujifilm-inspired Simulations, & Recipe Gallery)
/// 4. Gallery (Captured Photos, Film Rolls, Contact Sheets & Export)
/// 5. Profile (Membership, Saved Recipes, Owned Bag & Settings)
struct RootTabView: View {
    let container: AppContainer

    @State private var studioSheetRecipe: CameraRecipe? = nil
    @State private var isStudioSheetPresented: Bool = false

    var body: some View {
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
                        onOpenFilmLibrary: { container.router.openFilm() },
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

                case .cameras:
                    CameraCollectionScreen(
                        cameras: container.catalogService.allProfiles(),
                        filmStocks: container.catalogService.allFilmStocks(),
                        activeCameraID: container.cameraViewModel.activeCamera.id,
                        subscriptionState: container.cameraViewModel.subscriptionState,
                        calibrationViewModel: container.calibrationViewModel,
                        hapticsEnabled: container.settingsStore.settings.shutterHapticsEnabled,
                        language: container.settingsStore.settings.language,
                        onSelectCamera: { profile in
                            container.activateCameraInViewfinder(profile)
                        },
                        onLoadFilmStockWithCamera: { profile, stock in
                            container.cameraViewModel.selectCamera(profile)
                            container.activateFilmStockInViewfinder(stock, asRoll: false)
                        },
                        onSelectSimulationWithCamera: { profile, sim in
                            container.cameraViewModel.selectCamera(profile)
                            container.activateSimulationInViewfinder(sim)
                        },
                        onOpenPaywall: { context in
                            container.router.presentPaywall(context)
                        }
                    )

                case .film:
                    FilmLibraryScreen(
                        filmStocks: container.catalogService.allFilmStocks(),
                        builtInRecipes: container.catalogService.builtInRecipePresets(),
                        savedRecipes: container.cameraViewModel.savedRecipes,
                        activeFilmStockID: container.cameraViewModel.activeFilmStock?.id,
                        activeSimulation: container.cameraViewModel.activeSimulation,
                        activeFilmRoll: container.cameraViewModel.activeFilmRoll,
                        subscriptionState: container.cameraViewModel.subscriptionState,
                        calibrationViewModel: container.calibrationViewModel,
                        hapticsEnabled: container.settingsStore.settings.shutterHapticsEnabled,
                        language: container.settingsStore.settings.language,
                        onLoadFilmStock: { stock, asRoll in
                            container.activateFilmStockInViewfinder(stock, asRoll: asRoll)
                        },
                        onSelectSimulation: { sim in
                            container.activateSimulationInViewfinder(sim)
                        },
                        onShootRecipe: { recipe in
                            container.activateCustomRecipeInViewfinder(recipe)
                        },
                        onOpenRecipeStudio: { seedRecipe in
                            studioSheetRecipe = seedRecipe
                            isStudioSheetPresented = true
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
                language: container.settingsStore.settings.language
            )
        }
        .background(GrainyColors.charcoalPrimary)
        .preferredColorScheme(.dark)
        .fullScreenCover(isPresented: $isStudioSheetPresented, onDismiss: {
            container.cameraViewModel.refreshSavedRecipes()
            container.profileViewModel.refreshRecipes()
        }) {
            CameraLabScreen(
                viewModel: container.makeCameraLabViewModel(
                    baseCamera: studioSheetRecipe.flatMap { container.catalogService.profile(for: $0.baseCameraID) },
                    initialRecipe: studioSheetRecipe
                ),
                hapticsEnabled: container.settingsStore.settings.shutterHapticsEnabled,
                onUseRecipeInCamera: { recipe in
                    container.activateCustomRecipeInViewfinder(recipe)
                },
                onPhotoReRendered: nil,
                onOpenPaywall: { context in
                    isStudioSheetPresented = false
                    container.router.presentPaywall(context)
                }
            )
        }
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
    let language: AppLanguage

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(GrainyColors.hairlineDark)
                .frame(height: 0.75)

            HStack(spacing: 0) {
                ForEach(RootTab.allCases) { tab in
                    let isSelected = selectedTab == tab
                    Button {
                        selectedTab = tab
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.symbolName)
                                .font(.system(size: 17, weight: isSelected ? .medium : .regular))
                                .foregroundStyle(isSelected ? GrainyColors.meterAmber : GrainyColors.etchedSilver.opacity(0.7))

                            Text(L10n.tabTitle(tab, language: language))
                                .font(.system(size: 9, weight: isSelected ? .semibold : .medium, design: .monospaced))
                                .tracking(0.6)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .foregroundStyle(isSelected ? GrainyColors.ivoryPrimary : GrainyColors.etchedSilver.opacity(0.65))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 9)
                        .padding(.bottom, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tab.title)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
            .padding(.horizontal, 6)
            .background(GrainyColors.charcoalPrimary)
        }
    }
}
