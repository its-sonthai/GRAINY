import GrainyCore
import GrainyUI
import SwiftUI

/// Minimal four-tab navigation built around an analog darkroom experience:
/// 1. Camera (Primary full-bleed shooting viewfinder)
/// 2. Collection (Hero Camera Showcase, Film Stocks, Fujifilm Simulations & Recipes)
/// 3. Gallery (Edge-to-edge personal photography archive & contact sheets)
/// 4. Profile (Membership, Saved Recipes & Settings)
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
                        onOpenCollectionCameras: {
                            container.router.openCameras()
                        },
                        onOpenFilmLibrary: {
                            container.router.openFilm()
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

                case .collection:
                    CameraCollectionScreen(
                        selectedSection: Binding(
                            get: { container.router.selectedCollectionSection },
                            set: { container.router.selectedCollectionSection = $0 }
                        ),
                        cameras: container.catalogService.allProfiles(),
                        filmStocks: container.catalogService.allFilmStocks(),
                        builtInRecipes: container.catalogService.builtInRecipePresets(),
                        savedRecipes: container.cameraViewModel.savedRecipes,
                        activeCameraID: container.cameraViewModel.activeCamera.id,
                        activeFilmStockID: container.cameraViewModel.activeFilmStock?.id,
                        activeSimulation: container.cameraViewModel.activeSimulation,
                        activeFilmRoll: container.cameraViewModel.activeFilmRoll,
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
                        onOpenSettings: {
                            container.router.openProfile()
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
                        },
                        onMirrorFrontCameraChanged: { mirrored in
                            container.cameraViewModel.setFrontCameraMirrored(mirrored)
                        },
                        onImportCubeLUT: { url in
                            container.cameraViewModel.importCubeLUT(from: url)
                        },
                        onSelectActiveLUT: { lut in
                            container.cameraViewModel.selectActiveLUT(lut)
                        },
                        onLUTStrengthChanged: { strength in
                            container.cameraViewModel.setActiveLUTStrength(strength)
                        },
                        onDeleteImportedLUT: { lut in
                            container.cameraViewModel.deleteImportedLUT(lut)
                        },
                        onTestProModeChanged: { enabled in
                            Task { await container.setTestProUnlocked(enabled) }
                        }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            MinimalDarkroomTabBar(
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
        .background(GrainyColors.warmBlack)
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
                language: container.settingsStore.settings.language,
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
                language: container.settingsStore.settings.language,
                onUnlockTestPro: {
                    await container.setTestProUnlocked(true)
                }
            )
        }
    }
}

/// Restrained, low-profile warm-black navigation strip that stays quiet behind photography.
private struct MinimalDarkroomTabBar: View {
    @Binding var selectedTab: RootTab
    let language: AppLanguage

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(GrainyColors.hairlineSubtle)
                .frame(height: 0.5)

            HStack(spacing: 0) {
                ForEach(RootTab.allCases) { tab in
                    let isSelected = selectedTab == tab
                    Button {
                        selectedTab = tab
                    } label: {
                        VStack(spacing: 3.5) {
                            Image(systemName: tab.symbolName)
                                .font(.system(size: 16.5, weight: isSelected ? .medium : .light))
                                .foregroundStyle(isSelected ? GrainyColors.warmWhite : GrainyColors.mutedSilver)

                            Text(L10n.tabTitle(tab, language: language))
                                .font(.system(size: 9.5, weight: isSelected ? .medium : .regular, design: .default))
                                .lineLimit(1)
                                .foregroundStyle(isSelected ? GrainyColors.warmWhite : GrainyColors.mutedSilver)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                        .padding(.bottom, 5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tab.title)
                    .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                }
            }
            .padding(.horizontal, 10)
            .background(GrainyColors.warmBlack)
        }
    }
}
