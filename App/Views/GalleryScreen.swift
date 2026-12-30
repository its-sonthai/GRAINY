import Foundation
import GrainyCore
import GrainyStorage
import GrainyUI
import SwiftData
import SwiftUI

/// Personal analog photography collection:
/// - Edge-to-edge tight photo grid with zero visual clutter
/// - Optional 35mm Contact Sheet negative-strip mode
/// - Film Roll, Camera-based, Date-based, Favorites, and Album organization.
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
            VStack(spacing: 0) {
                minimalGalleryHeader
                filterStrip

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        if viewModel.selectedFilter == .filmRolls {
                            filmRollsSection
                                .padding(.horizontal, 18)
                                .padding(.top, 14)
                        } else if viewModel.selectedFilter == .albums {
                            albumsSection
                                .padding(.horizontal, 18)
                                .padding(.top, 14)
                        } else if filteredPhotos.isEmpty {
                            emptyArchiveCard
                                .padding(.horizontal, 18)
                                .padding(.top, 24)
                        } else if viewModel.selectedFilter == .byCamera {
                            groupedByCameraSection(photos: filteredPhotos)
                                .padding(.top, 10)
                        } else if viewModel.selectedFilter == .byDate {
                            groupedByDateSection(photos: filteredPhotos)
                                .padding(.top, 10)
                        } else if viewModel.isContactSheetMode {
                            contactSheetStrip(photos: filteredPhotos)
                                .padding(.horizontal, 10)
                                .padding(.top, 10)
                        } else {
                            edgeToEdgePhotoGrid(photos: filteredPhotos)
                                .padding(.top, 4)
                        }

                        if let summary = viewModel.storageSummary, summary.totalBytes > 0 {
                            storageFooter(summary)
                                .padding(.horizontal, 18)
                                .padding(.bottom, viewModel.isSelectionMode ? 88 : 24)
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if viewModel.isSelectionMode {
                    batchSelectionActionBar
                }
            }
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .preferredColorScheme(.dark)
            .toolbar(.hidden, for: .navigationBar)
            .task {
                await viewModel.refreshStorageSummary()
            }
            .fullScreenCover(item: $activeViewerSession) { session in
                PhotoDetailScreen(
                    viewModel: session.detailViewModel,
                    hapticsEnabled: hapticsEnabled,
                    language: language,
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

    // MARK: - Dazz Cam-Inspired Minimal Gallery Header, Multi-Select & Contact Sheet Switcher

    private var minimalGalleryHeader: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t("Gallery", vi: "Thư viện", language: language))
                    .font(.system(size: 24, weight: .semibold, design: .default))
                    .foregroundStyle(GrainyColors.warmWhite)

                Text(L10n.t("\(photoEntities.count) photos", vi: "\(photoEntities.count) ảnh", language: language))
                    .font(.system(size: 12, weight: .regular, design: .default).monospacedDigit())
                    .foregroundStyle(GrainyColors.etchedSilver)
            }

            Spacer()

            if !filteredPhotos.isEmpty && viewModel.selectedFilter != .filmRolls && viewModel.selectedFilter != .albums {
                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    withAnimation(.easeInOut(duration: 0.16)) {
                        viewModel.toggleSelectionMode()
                    }
                } label: {
                    Text(viewModel.isSelectionMode
                        ? L10n.t("Cancel", vi: "Hủy", language: language)
                        : L10n.t("Select", vi: "Chọn", language: language))
                        .font(.system(size: 12, weight: .medium, design: .default))
                        .foregroundStyle(viewModel.isSelectionMode ? GrainyColors.warmBlack : GrainyColors.warmWhite)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(viewModel.isSelectionMode ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            // Optional 35mm Contact Sheet toggle
            if (viewModel.selectedFilter == .all || viewModel.selectedFilter == .favorites) && !viewModel.isSelectionMode {
                Button {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    withAnimation(.easeInOut(duration: 0.2)) {
                        viewModel.isContactSheetMode.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: viewModel.isContactSheetMode ? "square.grid.3x3" : "film")
                            .font(.system(size: 12, weight: .medium))
                        Text(viewModel.isContactSheetMode
                            ? L10n.t("Grid", vi: "Lưới", language: language)
                            : L10n.t("35mm", vi: "Phim 35mm", language: language))
                            .font(.system(size: 11.5, weight: .medium, design: .default))
                    }
                    .foregroundStyle(viewModel.isContactSheetMode ? GrainyColors.warmBlack : GrainyColors.etchedSilver)
                    .padding(.horizontal, 11)
                    .frame(height: 30)
                    .background(viewModel.isContactSheetMode ? GrainyColors.meterAmber : GrainyColors.darkGraphite)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var batchSelectionActionBar: some View {
        let count = viewModel.selectedPhotoIDs.count
        return HStack(spacing: 12) {
            Button {
                GrainyHaptics.dialTick(enabled: hapticsEnabled)
                viewModel.selectAllPhotos(filteredPhotos)
            } label: {
                Text(L10n.t("All", vi: "Chọn hết", language: language))
                    .font(.system(size: 12.5, weight: .medium, design: .default))
                    .foregroundStyle(GrainyColors.warmWhite)
                    .padding(.horizontal, 14)
                    .frame(height: 40)
                    .background(GrainyColors.darkGraphite)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Button {
                GrainyHaptics.cameraSwitch(enabled: hapticsEnabled)
                Task { await viewModel.batchExportSelected(from: filteredPhotos) }
            } label: {
                HStack(spacing: 6) {
                    if viewModel.isBatchProcessing {
                        ProgressView().tint(GrainyColors.warmBlack).scaleEffect(0.8)
                    } else {
                        Image(systemName: "arrow.down.to.line")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    Text(L10n.t("Save (\(count))", vi: "Lưu (\(count))", language: language))
                        .font(.system(size: 13, weight: .semibold, design: .default).monospacedDigit())
                }
                .foregroundStyle(GrainyColors.warmBlack)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(count > 0 ? GrainyColors.warmWhite : GrainyColors.mutedSilver.opacity(0.4))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(count == 0 || viewModel.isBatchProcessing)

            Button {
                GrainyHaptics.dialTick(enabled: hapticsEnabled)
                Task { await viewModel.batchDeleteSelected(from: filteredPhotos) }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(count > 0 ? GrainyColors.safelightCrimson : GrainyColors.mutedSilver)
                    .frame(width: 40, height: 40)
                    .background(GrainyColors.darkGraphite)
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(count == 0 || viewModel.isBatchProcessing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            GrainyColors.charcoalPrimary
                .overlay(alignment: .top) {
                    Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
                }
        )
    }

    private var filterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(GalleryFilter.allCases) { filter in
                    let isSelected = viewModel.selectedFilter == filter
                    Button {
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        withAnimation(.easeInOut(duration: 0.16)) {
                            viewModel.selectedFilter = filter
                        }
                    } label: {
                        Text(L10n.galleryFilterTitle(filter, language: language))
                            .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? GrainyColors.warmBlack : GrainyColors.etchedSilver)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 6)
                            .background(isSelected ? GrainyColors.warmWhite : GrainyColors.darkGraphite)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
        }
    }

    // MARK: - Dazz Cam-Style Edge-to-Edge Photographic Grid

    private func edgeToEdgePhotoGrid(photos: [CapturedPhoto]) -> some View {
        let columns = [
            GridItem(.flexible(), spacing: 2),
            GridItem(.flexible(), spacing: 2),
            GridItem(.flexible(), spacing: 2)
        ]

        return LazyVGrid(columns: columns, spacing: 2) {
            ForEach(photos) { photo in
                let isSelected = viewModel.selectedPhotoIDs.contains(photo.id)
                let shortBadge = shortCameraBadge(for: photo)

                Button {
                    if viewModel.isSelectionMode {
                        GrainyHaptics.dialTick(enabled: hapticsEnabled)
                        viewModel.togglePhotoSelection(photo.id)
                    } else {
                        openViewer(photos: photos, initialPhotoID: photo.id)
                    }
                } label: {
                    Color.clear
                        .aspectRatio(0.86, contentMode: .fit)
                        .overlay {
                            VaultThumbnailView(
                                relativePath: photo.thumbnailRelativePath,
                                fallbackLabel: "",
                                photoVault: photoVault
                            )
                        }
                        .clipped()
                        .overlay(
                            LinearGradient(
                                colors: [Color.clear, Color.clear, Color.black.opacity(0.48)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(alignment: .bottomLeading) {
                            Text(shortBadge)
                                .font(.system(size: 9, weight: .semibold, design: .default))
                                .foregroundStyle(GrainyColors.warmWhite.opacity(0.92))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(Color.black.opacity(0.55))
                                .clipShape(Capsule())
                                .padding(5)
                        }
                        .overlay(alignment: .topTrailing) {
                            if viewModel.isSelectionMode {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundStyle(isSelected ? GrainyColors.meterAmber : GrainyColors.warmWhite.opacity(0.85))
                                    .shadow(color: Color.black.opacity(0.65), radius: 2)
                                    .padding(6)
                            } else if photo.isFavorite {
                                Image(systemName: "heart.fill")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(GrainyColors.warmWhite)
                                    .shadow(color: Color.black.opacity(0.6), radius: 2)
                                    .padding(6)
                            }
                        }
                        .overlay {
                            if viewModel.isSelectionMode && isSelected {
                                Rectangle()
                                    .strokeBorder(GrainyColors.meterAmber, lineWidth: 2)
                            }
                        }
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button {
                        viewModel.toggleFavorite(photo)
                    } label: {
                        Label(
                            photo.isFavorite
                                ? L10n.t("Remove Favorite", vi: "Bỏ yêu thích", language: language)
                                : L10n.t("Favorite", vi: "Yêu thích", language: language),
                            systemImage: photo.isFavorite ? "heart.slash" : "heart"
                        )
                    }

                    Button(role: .destructive) {
                        Task { await viewModel.deletePhoto(photo) }
                    } label: {
                        Label(L10n.t("Delete Photograph", vi: "Xóa ảnh", language: language), systemImage: "trash")
                    }
                }
            }
        }
    }

    private func shortCameraBadge(for photo: CapturedPhoto) -> String {
        if photo.simulationName == "Normal (Neutral)" {
            return "NORMAL"
        }
        if let stock = photo.filmStockName, !stock.isEmpty {
            return String(stock.prefix(10))
        }
        if let profile = viewModel.cameraProfile(for: photo.cameraID) {
            return profile.experience.filmStockCode
        }
        return String(photo.cameraDisplayName.prefix(10))
    }

    // MARK: - 35mm Film Negative Contact Sheet Mode

    private func contactSheetStrip(photos: [CapturedPhoto]) -> some View {
        let columns = [
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10)
        ]

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("GRAINY SAFETY FILM 5063")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .tracking(1.6)
                    .foregroundStyle(GrainyColors.meterAmber.opacity(0.85))
                Spacer()
                Text("\(photos.count) EXP")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(GrainyColors.meterAmber.opacity(0.85))
            }
            .padding(.horizontal, 8)

            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                    Button {
                        openViewer(photos: photos, initialPhotoID: photo.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            // Top 35mm sprocket holes row
                            HStack(spacing: 6) {
                                ForEach(0..<5, id: \.self) { _ in
                                    RoundedRectangle(cornerRadius: 1)
                                        .fill(GrainyColors.warmBlack)
                                        .frame(width: 10, height: 6)
                                }
                                Spacer()
                                Text(String(format: "%02dA", index + 1))
                                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(GrainyColors.meterAmber)
                            }
                            .padding(.horizontal, 6)
                            .padding(.top, 6)

                            VaultThumbnailView(
                                relativePath: photo.thumbnailRelativePath,
                                fallbackLabel: photo.cameraDisplayName,
                                photoVault: photoVault
                            )
                            .aspectRatio(CGFloat(photo.aspectRatio.portraitRatio), contentMode: .fit)
                            .frame(maxWidth: .infinity)
                            .clipped()
                            .padding(.horizontal, 6)

                            HStack {
                                Text(photo.filmStockName ?? photo.simulationName ?? photo.cameraDisplayName)
                                    .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(GrainyColors.cream.opacity(0.75))
                                    .lineLimit(1)
                                Spacer()
                                Text(photo.createdAt.formatted(.dateTime.month(.twoDigits).day(.twoDigits)))
                                    .font(.system(size: 8.5, design: .monospaced))
                                    .foregroundStyle(GrainyColors.mutedSilver)
                            }
                            .padding(.horizontal, 6)
                            .padding(.bottom, 7)
                        }
                        .background(Color(red: 0.08, green: 0.075, blue: 0.07))
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Grouped By Camera

    private func groupedByCameraSection(photos: [CapturedPhoto]) -> some View {
        let grouped = Dictionary(grouping: photos, by: \.cameraID)
        let sortedCameraIDs = grouped.keys.sorted { lhs, rhs in
            let lDate = grouped[lhs]?.first?.createdAt ?? .distantPast
            let rDate = grouped[rhs]?.first?.createdAt ?? .distantPast
            return lDate > rDate
        }

        return VStack(alignment: .leading, spacing: 24) {
            ForEach(sortedCameraIDs, id: \.self) { cameraID in
                if let camPhotos = grouped[cameraID], let first = camPhotos.first {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            if let profile = viewModel.cameraProfile(for: cameraID) {
                                CameraBodyIllustrationView(
                                    style: profile.experience.bodyStyle,
                                    accentHex: profile.experience.accentHex,
                                    focalLengthMM: profile.experience.focalLengthHintMM,
                                    badgeCode: profile.experience.filmStockCode,
                                    compact: true
                                )
                                .frame(width: 44, height: 32)
                            }
                            VStack(alignment: .leading, spacing: 1) {
                                Text(first.cameraDisplayName)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(GrainyColors.warmWhite)
                                Text("\(camPhotos.count) FRAMES")
                                    .font(GrainyTypography.instrumentSmall)
                                    .foregroundStyle(GrainyColors.mutedSilver)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 16)

                        edgeToEdgePhotoGrid(photos: camPhotos)
                    }
                }
            }
        }
    }

    // MARK: - Grouped By Shooting Date

    private func groupedByDateSection(photos: [CapturedPhoto]) -> some View {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: photos) { photo in
            calendar.startOfDay(for: photo.createdAt)
        }
        let sortedDays = grouped.keys.sorted(by: >)

        return VStack(alignment: .leading, spacing: 22) {
            ForEach(sortedDays, id: \.self) { day in
                if let dayPhotos = grouped[day] {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(day.formatted(date: .abbreviated, time: .omitted))
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(GrainyColors.warmWhite)
                            Spacer()
                            Text("\(dayPhotos.count)")
                                .font(GrainyTypography.instrumentSmall)
                                .foregroundStyle(GrainyColors.mutedSilver)
                        }
                        .padding(.horizontal, 16)

                        edgeToEdgePhotoGrid(photos: dayPhotos)
                    }
                }
            }
        }
    }

    // MARK: - Film Rolls & Albums

    private var filmRollsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("FILM ROLLS (\(rollEntities.count))")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.etchedSilver)
                Spacer()
                Button {
                    isLoadRollSheetPresented = true
                } label: {
                    Text("+ LOAD ROLL")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.warmBlack)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(GrainyColors.warmWhite)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if rollEntities.isEmpty {
                emptyStateBlock(
                    kicker: "35MM FILM ROLLS",
                    headline: "No Film Rolls Loaded",
                    detail: "Load a 12, 24, or 36-exposure roll, shoot through to the last frame, and develop a full 35mm contact sheet."
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rollEntities.enumerated()), id: \.element.id) { idx, entity in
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
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(roll.title)
                                        .font(GrainyTypography.uiTitle)
                                        .foregroundStyle(GrainyColors.warmWhite)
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
                            .padding(.vertical, 14)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                filmRollViewModel.deleteRoll(roll)
                            } label: {
                                Label("Delete Film Roll", systemImage: "trash")
                            }
                        }

                        if idx < rollEntities.count - 1 {
                            Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
                        }
                    }
                }
            }
        }
    }

    private var albumsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("ALBUMS")
                    .font(GrainyTypography.sectionKicker)
                    .tracking(1.1)
                    .foregroundStyle(GrainyColors.etchedSilver)
                Spacer()
                Button {
                    viewModel.isCreateAlbumPresented = true
                } label: {
                    Text("+ NEW ALBUM")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.warmBlack)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(GrainyColors.warmWhite)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            if albumEntities.isEmpty {
                emptyStateBlock(
                    kicker: "COLLECTIONS",
                    headline: "No Albums Yet",
                    detail: "Curate personal series and trips without duplicating image files."
                )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(albumEntities.enumerated()), id: \.element.id) { idx, entity in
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
                                    GrainyColors.darkGraphite
                                    if let cover = albumPhotos.first {
                                        VaultThumbnailView(
                                            relativePath: cover.thumbnailRelativePath,
                                            fallbackLabel: "",
                                            photoVault: photoVault
                                        )
                                    } else {
                                        Image(systemName: "photo")
                                            .foregroundStyle(GrainyColors.mutedSilver)
                                    }
                                }
                                .frame(width: 52, height: 52)
                                .clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 6))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(album.title)
                                        .font(GrainyTypography.uiTitle)
                                        .foregroundStyle(GrainyColors.warmWhite)
                                    Text("\(albumPhotos.count) FRAMES")
                                        .font(GrainyTypography.instrumentSmall)
                                        .foregroundStyle(GrainyColors.mutedSilver)
                                }

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11))
                                    .foregroundStyle(GrainyColors.mutedSilver)
                            }
                            .padding(.vertical, 10)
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

                        if idx < albumEntities.count - 1 {
                            Rectangle().fill(GrainyColors.hairlineSubtle).frame(height: 0.5)
                        }
                    }
                }
            }
        }
    }

    private func rollStatusLabel(_ roll: FilmRoll) -> String {
        switch roll.state {
        case .active: roll.isBlindMode ? "Blind Roll" : "Shooting"
        case .readyToDevelop: "Ready to Develop"
        case .developed: "Developed"
        }
    }

    private var emptyArchiveCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            emptyStateBlock(
                kicker: viewModel.selectedFilter == .favorites ? "FAVORITES" : "DARKROOM ARCHIVE",
                headline: viewModel.selectedFilter == .favorites ? "No Favorite Photographs Yet" : "Your Archive Awaits Its First Frame",
                detail: "Captured photographs preserve both the untouched original and the camera simulation render."
            )

            Button(action: onOpenCamera) {
                Text("OPEN CAMERA")
                    .font(.system(size: 12.5, weight: .semibold))
                    .tracking(0.8)
                    .foregroundStyle(GrainyColors.warmBlack)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(GrainyColors.warmWhite)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private func storageFooter(_ summary: PhotoVaultStorageSummary) -> some View {
        let total = ByteCountFormatter.string(fromByteCount: summary.totalBytes, countStyle: .file)
        return HStack {
            Text("LOCAL VAULT · \(total.uppercased())")
            Spacer()
            Text("DISPLAY P3")
        }
        .font(GrainyTypography.instrumentSmall)
        .foregroundStyle(GrainyColors.mutedSilver)
        .padding(.top, 8)
    }

    private func emptyStateBlock(kicker: String, headline: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(kicker)
                .font(GrainyTypography.sectionKicker)
                .tracking(1.2)
                .foregroundStyle(GrainyColors.meterAmber)
            Text(headline)
                .font(GrainyTypography.editorialTitle)
                .foregroundStyle(GrainyColors.warmWhite)
            Text(detail)
                .font(GrainyTypography.uiBody)
                .foregroundStyle(GrainyColors.etchedSilver)
                .fixedSize(horizontal: false, vertical: true)
        }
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
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(album.title)
                        .font(.system(size: 22, weight: .light))
                        .foregroundStyle(GrainyColors.warmWhite)
                    Text("\(photos.count) FRAMES")
                        .font(GrainyTypography.instrumentSmall)
                        .foregroundStyle(GrainyColors.mutedSilver)
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)

                if photos.isEmpty {
                    Text("No photographs assigned to this album yet.")
                        .font(GrainyTypography.uiBody)
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .padding(.horizontal, 18)
                } else {
                    LazyVGrid(columns: columns, spacing: 2) {
                        ForEach(photos) { photo in
                            Button {
                                onSelectPhoto(photo.id)
                            } label: {
                                VaultThumbnailView(
                                    relativePath: photo.thumbnailRelativePath,
                                    fallbackLabel: "",
                                    photoVault: photoVault
                                )
                                .aspectRatio(1.0, contentMode: .fill)
                                .clipped()
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .background(GrainyColors.warmBlack.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .navigationBarTitleDisplayMode(.inline)
    }
}
