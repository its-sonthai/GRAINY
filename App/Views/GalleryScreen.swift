import Foundation
import GrainyCore
import GrainyStorage
import GrainyUI
import SwiftData
import SwiftUI

/// Editorial photo archive wired to SwiftData entities, PhotoFileVault thumbnails,
/// full-screen Before/After viewer, favorites, album organization, and vault telemetry.
struct GalleryScreen: View {
    @Bindable var viewModel: GalleryViewModel
    let filmRollViewModel: FilmRollViewModel
    let photoVault: any PhotoVaultServicing
    let hapticsEnabled: Bool
    let onOpenCamera: () -> Void
    let onLoadRollInCamera: (FilmRoll) -> Void
    let onSelectCameraForShooting: (CameraProfile) -> Void
    let onSelectRecipeForShooting: (CameraRecipe) -> Void
    let makeLabViewModelForPhoto: (CapturedPhoto) -> CameraLabViewModel
    var onOpenPaywall: (PaywallContext) -> Void = { _ in }
    var language: AppLanguage = .english

    @Query(sort: \CapturedPhotoEntity.createdAt, order: .reverse)
    private var photoEntities: [CapturedPhotoEntity]

    @Query(sort: \FilmRollEntity.createdAt, order: .reverse)
    private var rollEntities: [FilmRollEntity]

    @Query(sort: \AlbumEntity.createdAt, order: .reverse)
    private var albumEntities: [AlbumEntity]

    @State private var activeViewerSession: PhotoViewerSession? = nil
    @State private var isLoadRollSheetPresented: Bool = false

    private var allPhotos: [CapturedPhoto] {
        photoEntities.map { $0.toDomain() }
    }

    private var filteredPhotos: [CapturedPhoto] {
        viewModel.filteredPhotos(from: allPhotos)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                    EditorialSectionHeader(
                        kicker: L10n.t("DARKROOM ARCHIVE", vi: "KHO ẢNH BUỒNG TỐI", language: language),
                        title: L10n.t("Gallery", vi: "Thư viện", language: language),
                        trailingLabel: L10n.t("\(photoEntities.count) FRAMES", vi: "\(photoEntities.count) TẤM", language: language),
                        isDark: true
                    )

                    filterStrip

                    if viewModel.selectedFilter == .filmRolls {
                        filmRollsSection
                    } else if viewModel.selectedFilter == .albums {
                        albumsSection
                    } else if filteredPhotos.isEmpty {
                        emptyArchiveCard
                    } else {
                        photoGrid(photos: filteredPhotos)
                    }

                    if let summary = viewModel.storageSummary, summary.totalBytes > 0 {
                        storageFooter(summary)
                    }
                }
                .padding(GrainySpacing.lg)
            }
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .preferredColorScheme(.dark)
            .task {
                await viewModel.refreshStorageSummary()
            }
            .fullScreenCover(item: $activeViewerSession) { session in
                PhotoDetailScreen(
                    viewModel: session.detailViewModel,
                    hapticsEnabled: hapticsEnabled,
                    onShootWithCamera: onSelectCameraForShooting,
                    onShootWithRecipe: onSelectRecipeForShooting,
                    makeLabViewModelForPhoto: makeLabViewModelForPhoto,
                    onOpenPaywall: { context in
                        activeViewerSession = nil
                        onOpenPaywall(context)
                    }
                )
            }
            .sheet(isPresented: $isLoadRollSheetPresented) {
                FilmRollLoadSheet(
                    viewModel: filmRollViewModel,
                    activeRoll: filmRollViewModel.activeRoll,
                    hapticsEnabled: hapticsEnabled,
                    onRollLoaded: { loadedRoll in
                        onLoadRollInCamera(loadedRoll)
                    },
                    onUnloadActiveRoll: {},
                    onOpenRollDetail: { _ in },
                    onOpenPaywall: { context in
                        isLoadRollSheetPresented = false
                        onOpenPaywall(context)
                    }
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
            .alert("New Album", isPresented: $viewModel.isCreateAlbumPresented) {
                TextField("Album title", text: $viewModel.newAlbumTitle)
                Button("Create") { viewModel.createAlbum() }
                Button("Cancel", role: .cancel) { viewModel.newAlbumTitle = "" }
            }
            .alert("Rename Album", isPresented: Binding(
                get: { viewModel.renamingAlbum != nil },
                set: { if !$0 { viewModel.renamingAlbum = nil } }
            )) {
                TextField("Album title", text: $viewModel.renameAlbumTitle)
                Button("Save") { viewModel.commitRenameAlbum() }
                Button("Cancel", role: .cancel) { viewModel.renamingAlbum = nil }
            }
            .alert("Gallery", isPresented: Binding(
                get: { viewModel.statusMessage != nil },
                set: { if !$0 { viewModel.statusMessage = nil } }
            )) {
                Button("OK", role: .cancel) { viewModel.statusMessage = nil }
            } message: {
                Text(viewModel.statusMessage ?? "")
            }
        }
    }

    private var filterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(GalleryFilter.allCases) { filter in
                    let isSelected = viewModel.selectedFilter == filter
                    Button {
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        viewModel.selectedFilter = filter
                    } label: {
                        Text(L10n.galleryFilterTitle(filter, language: language))
                            .font(GrainyTypography.instrumentSmall)
                            .tracking(0.9)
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
            }
        }
    }

    private func photoGrid(photos: [CapturedPhoto]) -> some View {
        let columns = [
            GridItem(.flexible(), spacing: 4),
            GridItem(.flexible(), spacing: 4),
            GridItem(.flexible(), spacing: 4)
        ]

        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(photos) { photo in
                Button {
                    openViewer(photos: photos, initialPhotoID: photo.id)
                } label: {
                    VaultThumbnailView(
                        relativePath: photo.thumbnailRelativePath,
                        fallbackLabel: photo.cameraDisplayName,
                        photoVault: photoVault
                    )
                    .aspectRatio(CGFloat(photo.aspectRatio.portraitRatio), contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                    .overlay(alignment: .bottomLeading) {
                        Text(photo.cameraDisplayName)
                            .font(.system(size: 8, weight: .semibold, design: .monospaced))
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 3)
                            .background(GrainyColors.charcoalPrimary.opacity(0.62))
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                            .padding(4)
                    }
                    .overlay(alignment: .topTrailing) {
                        if photo.isFavorite {
                            Image(systemName: "heart.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(GrainyColors.meterAmber)
                                .padding(5)
                        }
                    }
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button {
                        viewModel.toggleFavorite(photo)
                    } label: {
                        Label(photo.isFavorite ? "Remove Favorite" : "Favorite", systemImage: photo.isFavorite ? "heart.slash" : "heart")
                    }

                    Button(role: .destructive) {
                        Task { await viewModel.deletePhoto(photo) }
                    } label: {
                        Label("Delete Photograph", systemImage: "trash")
                    }
                }
            }
        }
    }

    private var albumsSection: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.md) {
            HStack {
                Text("CURATED ALBUMS")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.2)
                    .foregroundStyle(GrainyColors.etchedSilver)

                Spacer()

                Button {
                    viewModel.isCreateAlbumPresented = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text("NEW ALBUM")
                    }
                    .font(GrainyTypography.instrumentSmall)
                    .tracking(0.8)
                    .foregroundStyle(GrainyColors.charcoalPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(GrainyColors.ivoryPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                }
                .buttonStyle(.plain)
            }

            if albumEntities.isEmpty {
                emptyStateBlock(
                    kicker: "ALBUMS",
                    headline: "No Albums Created Yet",
                    detail: "Create albums to organize trips, portraits, and favorite camera stocks without duplicating image files."
                )
            } else {
                ForEach(albumEntities, id: \.id) { entity in
                    let album = entity.toDomain()
                    let albumPhotos = viewModel.photos(in: album, from: allPhotos)

                    NavigationLink {
                        AlbumDetailScreen(
                            album: album,
                            photos: albumPhotos,
                            photoVault: photoVault,
                            onSelectPhoto: { photoID in
                                openViewer(photos: albumPhotos, initialPhotoID: photoID)
                            }
                        )
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                GrainyColors.anodizedMetal
                                if let cover = albumPhotos.first {
                                    VaultThumbnailView(
                                        relativePath: cover.thumbnailRelativePath,
                                        fallbackLabel: "",
                                        photoVault: photoVault
                                    )
                                } else {
                                    Image(systemName: "photo.on.rectangle")
                                        .foregroundStyle(GrainyColors.etchedSilver)
                                }
                            }
                            .frame(width: 54, height: 54)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(album.title)
                                    .font(GrainyTypography.uiTitle)
                                    .foregroundStyle(GrainyColors.ivoryPrimary)
                                Text("\(albumPhotos.count) PHOTOGRAPHS")
                                    .font(GrainyTypography.instrumentSmall)
                                    .foregroundStyle(GrainyColors.etchedSilver)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(GrainyColors.etchedSilver)
                        }
                        .padding(12)
                        .background(GrainyColors.charcoalElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            viewModel.beginRenaming(album)
                        } label: {
                            Label("Rename Album", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            viewModel.deleteAlbum(album)
                        } label: {
                            Label("Delete Album", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }

    private var filmRollsSection: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.md) {
            HStack {
                Text("VIRTUAL FILM ROLLS (\(rollEntities.count))")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.2)
                    .foregroundStyle(GrainyColors.etchedSilver)

                Spacer()

                Button {
                    isLoadRollSheetPresented = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text("LOAD ROLL")
                    }
                    .font(GrainyTypography.instrumentSmall)
                    .tracking(0.8)
                    .foregroundStyle(GrainyColors.charcoalPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(GrainyColors.ivoryPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                }
                .buttonStyle(.plain)
            }

            if rollEntities.isEmpty {
                emptyStateBlock(
                    kicker: "ANALOG FILM ROLLS",
                    headline: "No Film Rolls Loaded",
                    detail: "Load 12, 24, or 36 exposures with a chosen camera stock, track remaining frames, generate a 35mm contact sheet, and export the complete roll."
                )
            } else {
                ForEach(rollEntities, id: \.id) { entity in
                    let roll = entity.toDomain()
                    NavigationLink {
                        FilmRollDetailScreen(
                            viewModel: filmRollViewModel,
                            initialRoll: roll,
                            photoVault: photoVault,
                            hapticsEnabled: hapticsEnabled,
                            onReturnToCamera: onOpenCamera,
                            onOpenPhoto: { rollPhotos, selectedID in
                                openViewer(photos: rollPhotos, initialPhotoID: selectedID)
                            }
                        )
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(roll.title)
                                    .font(GrainyTypography.uiTitle)
                                    .foregroundStyle(GrainyColors.ivoryPrimary)
                                Text("\(roll.cameraDisplayName)\(roll.filmStockName.map { " · \($0)" } ?? "") · \(rollStatusLabel(roll))")
                                    .font(GrainyTypography.uiCaption)
                                    .foregroundStyle(GrainyColors.etchedSilver)
                            }
                            Spacer()
                            FilmCounterBadge(
                                captured: roll.capturedCount,
                                capacity: roll.capacity.rawValue,
                                isBlindMode: roll.isBlindMode
                            )
                        }
                        .padding(GrainySpacing.md)
                        .background(GrainyColors.charcoalElevated)
                        .overlay(
                            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            filmRollViewModel.deleteRoll(roll)
                        } label: {
                            Label("Delete Film Roll", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }

    private func rollStatusLabel(_ roll: FilmRoll) -> String {
        switch roll.state {
        case .active:
            roll.isBlindMode ? "Blind Roll (Sealed)" : "Shooting"
        case .readyToDevelop:
            "Ready to Develop"
        case .developed:
            "Developed"
        }
    }

    private var emptyArchiveCard: some View {
        VStack(alignment: .leading, spacing: GrainySpacing.md) {
            emptyStateBlock(
                kicker: viewModel.selectedFilter == .favorites ? "FAVORITES" : "YOUR CONTACT SHEET",
                headline: viewModel.selectedFilter == .favorites ? "No Favorite Photographs Yet" : "Your Archive Awaits Its First Frame",
                detail: "Every frame captured in GRAINY preserves both its untouched original and its camera-simulated high-resolution render for before/after inspection."
            )

            Button(action: onOpenCamera) {
                HStack(spacing: 8) {
                    Image(systemName: "camera.aperture")
                    Text("RETURN TO CAMERA")
                        .font(GrainyTypography.cameraPlate)
                        .tracking(1.1)
                }
                .foregroundStyle(GrainyColors.charcoalPrimary)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(GrainyColors.ivoryPrimary)
                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
            }
            .buttonStyle(.plain)
        }
    }

    private func storageFooter(_ summary: PhotoVaultStorageSummary) -> some View {
        let total = ByteCountFormatter.string(fromByteCount: summary.totalBytes, countStyle: .file)
        let orig = ByteCountFormatter.string(fromByteCount: summary.originalBytes, countStyle: .file)
        let proc = ByteCountFormatter.string(fromByteCount: summary.processedBytes, countStyle: .file)

        return HStack {
            Text("VAULT STORAGE: \(total.uppercased())")
            Spacer()
            Text("ORIG \(orig) · SIM \(proc)")
        }
        .font(GrainyTypography.instrumentSmall)
        .foregroundStyle(GrainyColors.etchedSilver)
        .padding(.top, GrainySpacing.sm)
    }

    private func emptyStateBlock(kicker: String, headline: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(kicker)
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.meterAmber)

            Text(headline)
                .font(GrainyTypography.editorialHeadline)
                .foregroundStyle(GrainyColors.ivoryPrimary)

            Text(detail)
                .font(GrainyTypography.uiBody)
                .foregroundStyle(GrainyColors.etchedSilver)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(GrainySpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }

    private func openViewer(photos: [CapturedPhoto], initialPhotoID: UUID) {
        let detailVM = viewModel.makeDetailViewModel(photos: photos, initialPhotoID: initialPhotoID)
        activeViewerSession = PhotoViewerSession(id: initialPhotoID, detailViewModel: detailVM)
    }
}

private struct PhotoViewerSession: Identifiable {
    let id: UUID
    let detailViewModel: PhotoDetailViewModel
}

private struct AlbumDetailScreen: View {
    let album: PhotoAlbum
    let photos: [CapturedPhoto]
    let photoVault: any PhotoVaultServicing
    let onSelectPhoto: (UUID) -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 4),
        GridItem(.flexible(), spacing: 4),
        GridItem(.flexible(), spacing: 4)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                EditorialSectionHeader(
                    kicker: "ALBUM",
                    title: album.title,
                    trailingLabel: "\(photos.count) FRAMES",
                    isDark: true
                )

                if photos.isEmpty {
                    Text("No photographs assigned to this album yet. Open any photo in Gallery and tap Albums to add it.")
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.etchedSilver)
                } else {
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(photos) { photo in
                            Button {
                                onSelectPhoto(photo.id)
                            } label: {
                                VaultThumbnailView(
                                    relativePath: photo.thumbnailRelativePath,
                                    fallbackLabel: photo.cameraDisplayName,
                                    photoVault: photoVault
                                )
                                .aspectRatio(CGFloat(photo.aspectRatio.portraitRatio), contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.printRadius))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(GrainySpacing.lg)
        }
        .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .navigationBarTitleDisplayMode(.inline)
    }
}
