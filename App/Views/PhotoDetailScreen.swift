import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

/// Dazz Cam-inspired darkroom full-screen photo viewer:
/// - Smooth horizontal swipe paging between EVERY photograph (`TabView(.page)` with per-page preloaded images)
/// - Synchronized Dazz-style bottom filmstrip thumbnail scrubber so you can swipe OR tap any frame
/// - Press-and-hold Original peek, conflict-free Before/After split curtain, EXIF metadata, Lab edit & export.
struct PhotoDetailScreen: View {
    @Bindable var viewModel: PhotoDetailViewModel
    let hapticsEnabled: Bool
    var language: AppLanguage = .english
    let onShootWithCamera: (CameraProfile) -> Void
    let onShootWithRecipe: (CameraRecipe) -> Void
    let makeLabViewModelForPhoto: (CapturedPhoto) -> CameraLabViewModel
    var onOpenPaywall: (PaywallContext) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    @State private var isLabPresented: Bool = false

    var body: some View {
        ZStack {
            GrainyColors.warmBlack.ignoresSafeArea()

            if viewModel.isSplitCompareActive {
                // Dedicated view outside TabView so dragging the split curtain never fights horizontal paging.
                BeforeAfterSplitView(
                    processedImageData: viewModel.processedImageData,
                    originalImageData: viewModel.originalImageData,
                    isSplitModeActive: true,
                    hapticsEnabled: hapticsEnabled
                )
                .ignoresSafeArea(edges: .horizontal)
            } else {
                TabView(selection: $viewModel.currentPhotoID) {
                    ForEach(viewModel.photos) { photo in
                        SwipeablePhotoPageView(
                            photo: photo,
                            viewModel: viewModel,
                            hapticsEnabled: hapticsEnabled,
                            onSingleTap: {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    viewModel.isChromeVisible.toggle()
                                }
                            }
                        )
                        .tag(photo.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .ignoresSafeArea(edges: .horizontal)
            }

            if viewModel.isChromeVisible {
                VStack(spacing: 0) {
                    topBar
                    Spacer()
                    if let message = viewModel.statusMessage {
                        statusToast(message)
                            .padding(.horizontal, GrainySpacing.md)
                            .padding(.bottom, GrainySpacing.xs)
                    }
                    if viewModel.photos.count > 1 && !viewModel.isSplitCompareActive {
                        bottomFilmstripScrubber
                    }
                    bottomToolbar
                }
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .task(id: viewModel.currentPhotoID) {
            await viewModel.loadCurrentPhotoDetails()
        }
        .sheet(isPresented: $viewModel.isInfoSheetPresented) {
            if let photo = viewModel.currentPhoto {
                PhotoInfoSheet(
                    photo: photo,
                    processedBytes: viewModel.processedByteSize,
                    originalBytes: viewModel.originalByteSize,
                    cameraProfile: viewModel.cameraProfileForCurrentPhoto(),
                    language: language,
                    onRemoveOriginalOnly: {
                        Task { await viewModel.removeOriginalCopyOnly() }
                    },
                    onShootWithCamera: { profile in
                        viewModel.isInfoSheetPresented = false
                        dismiss()
                        onShootWithCamera(profile)
                    }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: $viewModel.isAlbumPickerPresented) {
            AlbumPickerSheet(viewModel: viewModel)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $viewModel.isExportSheetPresented) {
            PhotoExportSheet(
                viewModel: viewModel,
                language: language,
                onOpenPaywall: { context in
                    viewModel.isExportSheetPresented = false
                    dismiss()
                    onOpenPaywall(context)
                }
            )
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $isLabPresented) {
            if let photo = viewModel.currentPhoto {
                CameraLabScreen(
                    viewModel: makeLabViewModelForPhoto(photo),
                    hapticsEnabled: hapticsEnabled,
                    language: language,
                    onUseRecipeInCamera: { recipe in
                        dismiss()
                        onShootWithRecipe(recipe)
                    },
                    onPhotoReRendered: { _ in
                        Task { await viewModel.loadCurrentPhotoDetails() }
                    },
                    onOpenPaywall: { context in
                        isLabPresented = false
                        dismiss()
                        onOpenPaywall(context)
                    }
                )
            }
        }
        .confirmationDialog(
            L10n.t("Delete this photograph permanently?", vi: "Xóa vĩnh viễn bức ảnh này?", language: language),
            isPresented: $viewModel.isDeleteConfirmPresented,
            titleVisibility: .visible
        ) {
            Button(L10n.t("Delete Photograph & Original", vi: "Xóa ảnh và bản gốc", language: language), role: .destructive) {
                Task {
                    let isEmpty = await viewModel.deleteCurrentPhoto()
                    if isEmpty { dismiss() }
                }
            }
            Button(L10n.t("Cancel", vi: "Hủy", language: language), role: .cancel) {}
        } message: {
            Text(L10n.t(
                "This removes the photograph from GRAINY's archive, albums, and local vault.",
                vi: "Ảnh sẽ bị xóa khỏi thư viện GRAINY, các album và bộ nhớ cục bộ.",
                language: language
            ))
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(GrainyColors.ivoryPrimary)
                    .frame(width: 36, height: 36)
                    .background(GrainyColors.charcoalElevated.opacity(0.9))
                    .overlay(Circle().strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close viewer")

            Spacer()

            if let photo = viewModel.currentPhoto {
                VStack(spacing: 2) {
                    HStack(spacing: 6) {
                        Text(photo.cameraDisplayName)
                            .font(.system(size: 13.5, weight: .semibold, design: .default))
                            .foregroundStyle(GrainyColors.warmWhite)

                        if viewModel.photos.count > 1 {
                            Text("\(viewModel.currentIndex + 1)/\(viewModel.photos.count)")
                                .font(.system(size: 10.5, weight: .medium, design: .default).monospacedDigit())
                                .foregroundStyle(GrainyColors.meterAmber)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(GrainyColors.darkGraphite)
                                .clipShape(Capsule())
                        }
                    }

                    let filmOrSim = photo.filmStockName ?? photo.simulationName ?? photo.recipeName
                    Text([filmOrSim, photo.createdAt.formatted(date: .abbreviated, time: .shortened)]
                        .compactMap { $0 }
                        .joined(separator: " · "))
                        .font(.system(size: 11, weight: .regular, design: .default).monospacedDigit())
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .lineLimit(1)
                }
            }

            Spacer()

            if let shareURL = viewModel.shareFileURL {
                ShareLink(item: shareURL) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                        .frame(width: 36, height: 36)
                        .background(GrainyColors.charcoalElevated.opacity(0.9))
                        .overlay(Circle().strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75))
                        .clipShape(Circle())
                }
                .accessibilityLabel("Share photograph")
            } else {
                Color.clear.frame(width: 36, height: 36)
            }
        }
        .padding(.horizontal, GrainySpacing.md)
        .padding(.vertical, GrainySpacing.sm)
        .background(
            LinearGradient(
                colors: [GrainyColors.warmBlack.opacity(0.92), GrainyColors.warmBlack.opacity(0.68), Color.clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
        )
    }

    // MARK: - Dazz Cam-Style Bottom Filmstrip Thumbnail Scrubber

    private var bottomFilmstripScrubber: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(viewModel.photos) { photo in
                        let isActive = (photo.id == viewModel.currentPhotoID)
                        Button {
                            GrainyHaptics.dialTick(enabled: hapticsEnabled)
                            withAnimation(.easeInOut(duration: 0.2)) {
                                viewModel.currentPhotoID = photo.id
                            }
                        } label: {
                            VaultThumbnailView(
                                relativePath: photo.thumbnailRelativePath,
                                fallbackLabel: "",
                                photoVault: viewModel.photoVault
                            )
                            .frame(width: isActive ? 46 : 34, height: isActive ? 54 : 44)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(isActive ? GrainyColors.warmWhite : Color.clear, lineWidth: 1.5)
                            )
                            .opacity(isActive ? 1.0 : 0.62)
                        }
                        .buttonStyle(.plain)
                        .id(photo.id)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
            }
            .background(GrainyColors.warmBlack.opacity(0.86))
            .onAppear {
                proxy.scrollTo(viewModel.currentPhotoID, anchor: .center)
            }
            .onChange(of: viewModel.currentPhotoID) { _, nextID in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo(nextID, anchor: .center)
                }
            }
        }
    }

    // MARK: - Bottom Action Bar

    private var bottomToolbar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(GrainyColors.hairlineSubtle)
                .frame(height: 0.5)

            HStack {
                toolbarAction(
                    icon: (viewModel.currentPhoto?.isFavorite == true) ? "heart.fill" : "heart",
                    label: L10n.t("Like", vi: "Thích", language: language),
                    isActive: viewModel.currentPhoto?.isFavorite == true
                ) {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    viewModel.toggleFavorite()
                }

                toolbarAction(
                    icon: "rectangle.lefthalf.inset.filled.arrow.left",
                    label: L10n.t("Compare", vi: "So sánh", language: language),
                    isActive: viewModel.isSplitCompareActive
                ) {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    viewModel.toggleSplitCompare()
                }
                .opacity(viewModel.hasOriginalCopy ? 1.0 : 0.4)

                toolbarAction(
                    icon: "slider.horizontal.3",
                    label: L10n.t("Edit", vi: "Chỉnh", language: language),
                    isActive: false
                ) {
                    guard viewModel.hasOriginalCopy else {
                        viewModel.statusMessage = L10n.t(
                            "Untouched original required for non-destructive Camera Lab editing.",
                            vi: "Cần ảnh gốc nguyên bản để chỉnh sửa không phá hủy trong phòng công thức.",
                            language: language
                        )
                        return
                    }
                    isLabPresented = true
                }
                .opacity(viewModel.hasOriginalCopy ? 1.0 : 0.4)

                toolbarAction(
                    icon: "info.circle",
                    label: L10n.t("Info", vi: "Thông tin", language: language),
                    isActive: false
                ) {
                    viewModel.isInfoSheetPresented = true
                }

                toolbarAction(
                    icon: "folder",
                    label: L10n.t("Album", vi: "Album", language: language),
                    isActive: !viewModel.memberAlbumIDs.isEmpty
                ) {
                    viewModel.isAlbumPickerPresented = true
                }

                toolbarAction(
                    icon: "arrow.down.to.line",
                    label: L10n.t("Save", vi: "Lưu", language: language),
                    isActive: false
                ) {
                    viewModel.isExportSheetPresented = true
                }

                toolbarAction(
                    icon: "trash",
                    label: L10n.t("Delete", vi: "Xóa", language: language),
                    isActive: false
                ) {
                    viewModel.isDeleteConfirmPresented = true
                }
            }
            .padding(.horizontal, GrainySpacing.sm)
            .padding(.vertical, 12)
            .background(GrainyColors.warmBlack.opacity(0.95).ignoresSafeArea(edges: .bottom))
        }
    }

    private func toolbarAction(icon: String, label: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .regular))
                Text(label)
                    .font(.system(size: 10, weight: .medium, design: .default))
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? GrainyColors.meterAmber : GrainyColors.ivoryPrimary)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private func statusToast(_ message: String) -> some View {
        HStack(spacing: 8) {
            Text(message)
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.ivoryPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button {
                viewModel.statusMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(GrainyColors.etchedSilver)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(GrainyColors.charcoalElevated)
        .overlay(
            RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
    }
}

/// Independent page view inside `TabView(.page)` that loads its own high-res image from cache/vault
/// so swiping left and right between photographs is always smooth and immediate.
private struct SwipeablePhotoPageView: View {
    let photo: CapturedPhoto
    @Bindable var viewModel: PhotoDetailViewModel
    let hapticsEnabled: Bool
    let onSingleTap: @MainActor () -> Void

    var body: some View {
        let isCurrent = (photo.id == viewModel.currentPhotoID)
        let pageData = viewModel.processedDataCache[photo.id] ?? (isCurrent ? viewModel.processedImageData : nil)

        BeforeAfterSplitView(
            processedImageData: pageData,
            originalImageData: isCurrent ? viewModel.originalImageData : nil,
            isSplitModeActive: false,
            hapticsEnabled: hapticsEnabled,
            onSingleTap: onSingleTap
        )
        .task(id: photo.id) {
            await viewModel.ensureProcessedDataLoaded(for: photo)
        }
    }
}

// MARK: - Archival EXIF, Camera Stock & Storage Sheet

private struct PhotoInfoSheet: View {
    let photo: CapturedPhoto
    let processedBytes: Int64
    let originalBytes: Int64
    let cameraProfile: CameraProfile?
    var language: AppLanguage = .english
    let onRemoveOriginalOnly: () -> Void
    let onShootWithCamera: (CameraProfile) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                    EditorialSectionHeader(
                        kicker: L10n.t("FRAME METADATA · EXIF", vi: "THÔNG SỐ ẢNH · EXIF", language: language),
                        title: photo.cameraDisplayName,
                        trailingLabel: photo.aspectRatio.displayLabel,
                        isDark: true
                    )

                    infoBlock(title: L10n.t("CAMERA, FILM & RECIPE", vi: "MÁY ẢNH, PHIM & CÔNG THỨC", language: language), rows: [
                        (L10n.t("Camera", vi: "Máy ảnh", language: language), photo.cameraDisplayName),
                        (L10n.t("Film Stock", vi: "Cuộn phim", language: language), photo.filmStockName ?? L10n.t("Camera Native", vi: "Mặc định máy", language: language)),
                        (L10n.t("Film Simulation", vi: "Giả lập màu", language: language), photo.simulationName ?? "—"),
                        (L10n.t("Recipe", vi: "Công thức", language: language), photo.recipeName ?? L10n.t("Baseline", vi: "Mặc định", language: language)),
                        (L10n.t("Date", vi: "Ngày chụp", language: language), photo.createdAt.formatted(date: .abbreviated, time: .shortened)),
                        (L10n.t("Resolution", vi: "Độ phân giải", language: language), "\(photo.pixelWidth) × \(photo.pixelHeight) px")
                    ])

                    infoBlock(title: L10n.t("EXPOSURE & OPTICS", vi: "PHƠI SÁNG & QUANG HỌC", language: language), rows: [
                        (L10n.t("Focal Length", vi: "Tiêu cự", language: language), photo.exif.focalLengthMM.map { String(format: "%.0f mm", $0) } ?? "—"),
                        (L10n.t("Aperture", vi: "Khẩu độ", language: language), photo.exif.apertureFNumber.map { String(format: "f/%.1f", $0) } ?? "—"),
                        ("ISO", photo.exif.iso.map { "\($0)" } ?? "—"),
                        (L10n.t("Shutter Speed", vi: "Tốc độ màn trập", language: language), photo.exif.shutterSpeedDescription ?? "—"),
                        ("Flash", photo.exif.flashFired ? L10n.t("Fired", vi: "Có bật", language: language) : L10n.t("Off", vi: "Tắt", language: language))
                    ])

                    infoBlock(title: L10n.t("VAULT STORAGE", vi: "DUNG LƯỢNG LƯU TRỮ", language: language), rows: [
                        (L10n.t("Simulated Render", vi: "Ảnh đã tráng màu", language: language), formatBytes(processedBytes)),
                        (L10n.t("Untouched Original", vi: "Ảnh gốc nguyên bản", language: language), photo.originalRelativePath != nil ? formatBytes(originalBytes) : L10n.t("Not Stored", vi: "Không lưu", language: language))
                    ])

                    if let cameraProfile {
                        Button {
                            onShootWithCamera(cameraProfile)
                        } label: {
                            Text(L10n.t("SHOOT WITH \(cameraProfile.displayName)", vi: "CHỤP VỚI \(cameraProfile.displayName)", language: language))
                                .font(GrainyTypography.primaryAction)
                                .foregroundStyle(GrainyColors.charcoalPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(GrainyColors.ivoryPrimary)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    if photo.originalRelativePath != nil {
                        Button {
                            onRemoveOriginalOnly()
                            dismiss()
                        } label: {
                            Text(L10n.t("Remove Original Copy Only", vi: "Chỉ xóa bản gốc (giữ ảnh màu)", language: language))
                                .font(.system(size: 12.5, weight: .medium, design: .default))
                                .foregroundStyle(GrainyColors.safelightCrimson)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .overlay(
                                    Capsule().strokeBorder(GrainyColors.safelightCrimson.opacity(0.5), lineWidth: 0.75)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(GrainySpacing.lg)
            }
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("Done", vi: "Xong", language: language)) { dismiss() }
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func infoBlock(title: String, rows: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(GrainyTypography.sectionKicker)
                .foregroundStyle(GrainyColors.meterAmber)

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { idx, row in
                    HStack {
                        Text(row.0)
                            .font(GrainyTypography.uiCaption)
                            .foregroundStyle(GrainyColors.etchedSilver)
                        Spacer()
                        Text(row.1)
                            .font(GrainyTypography.instrumentReadout)
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)

                    if idx < rows.count - 1 {
                        Rectangle().fill(GrainyColors.hairlineDark).frame(height: 0.5)
                    }
                }
            }
            .background(GrainyColors.darkGraphite)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

// MARK: - Album Membership Picker Sheet

private struct AlbumPickerSheet: View {
    @Bindable var viewModel: PhotoDetailViewModel
    @State private var newAlbumName: String = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: GrainySpacing.md) {
                HStack(spacing: 8) {
                    TextField("New album title...", text: $newAlbumName)
                        .font(GrainyTypography.uiBody)
                        .padding(10)
                        .background(GrainyColors.darkGraphite)
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))

                    Button("Create") {
                        viewModel.createAndAssignAlbum(title: newAlbumName)
                        newAlbumName = ""
                    }
                    .font(GrainyTypography.cameraPlate)
                    .foregroundStyle(GrainyColors.charcoalPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(GrainyColors.ivoryPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    .disabled(newAlbumName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if viewModel.availableAlbums.isEmpty {
                    Text("Create your first album above to organize shoots and film rolls.")
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.etchedSilver)
                        .padding(.top, 8)
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(viewModel.availableAlbums) { album in
                                let isMember = viewModel.memberAlbumIDs.contains(album.id)
                                Button {
                                    viewModel.toggleAlbumMembership(album.id)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(album.title)
                                                .font(GrainyTypography.uiTitle)
                                                .foregroundStyle(GrainyColors.ivoryPrimary)
                                            Text("\(album.photoCount) PHOTOS")
                                                .font(GrainyTypography.instrumentSmall)
                                                .foregroundStyle(GrainyColors.etchedSilver)
                                        }
                                        Spacer()
                                        Image(systemName: isMember ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(isMember ? GrainyColors.meterAmber : GrainyColors.etchedSilver)
                                    }
                                    .padding(12)
                                    .background(GrainyColors.darkGraphite)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                            .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Spacer()
            }
            .padding(GrainySpacing.lg)
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .navigationTitle("Add to Albums")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Export Options Sheet

private struct PhotoExportSheet: View {
    @Bindable var viewModel: PhotoDetailViewModel
    var language: AppLanguage = .english
    let onOpenPaywall: (PaywallContext) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: GrainySpacing.md) {
                Text(L10n.t(
                    "EXIF metadata and Display P3 color profiles are preserved on every export.",
                    vi: "Thông số EXIF và không gian màu Display P3 luôn được giữ nguyên khi xuất ảnh.",
                    language: language
                ))
                .font(GrainyTypography.uiCaption)
                .foregroundStyle(GrainyColors.etchedSilver)

                exportRow(
                    title: L10n.t("Standard Export to Photos", vi: "Lưu chuẩn vào Thư viện Ảnh", language: language),
                    subtitle: L10n.t("Crisp 2400px Display P3 · Included in Free Tier", vi: "Sắc nét 2400px Display P3 · Gói Miễn phí", language: language),
                    isLocked: false
                ) {
                    Task {
                        await viewModel.exportCurrentPhoto(variant: .processedStandard)
                        dismiss()
                    }
                }

                exportRow(
                    title: L10n.t("Full Native Resolution to Photos", vi: "Lưu độ phân giải gốc vào Ảnh", language: language),
                    subtitle: L10n.t("Untouched 12MP–48MP sensor dimensions · GRAINY Pro", vi: "Giữ nguyên độ phân giải cảm biến 12MP–48MP · GRAINY Pro", language: language),
                    isLocked: !viewModel.subscriptionState.isProActive
                ) {
                    if !viewModel.subscriptionState.isProActive {
                        onOpenPaywall(.highResolutionExport)
                    } else {
                        Task {
                            await viewModel.exportCurrentPhoto(variant: .processedFullResolution)
                            dismiss()
                        }
                    }
                }

                if viewModel.hasOriginalCopy {
                    exportRow(
                        title: L10n.t("Export Untouched Original", vi: "Lưu ảnh gốc chưa chỉnh màu", language: language),
                        subtitle: L10n.t("Raw unsimulated camera capture from vault", vi: "Bản chụp nguyên bản từ cảm biến", language: language),
                        isLocked: false
                    ) {
                        Task {
                            await viewModel.exportCurrentPhoto(variant: .untouchedOriginal)
                            dismiss()
                        }
                    }
                }

                if let shareURL = viewModel.shareFileURL {
                    ShareLink(item: shareURL) {
                        HStack {
                            Image(systemName: "square.and.arrow.up")
                            Text(L10n.t("SHARE PHOTOGRAPH", vi: "CHIA SẺ ẢNH", language: language))
                                .font(GrainyTypography.primaryAction)
                        }
                        .foregroundStyle(GrainyColors.charcoalPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(GrainyColors.ivoryPrimary)
                        .clipShape(Capsule())
                    }
                }

                Spacer()
            }
            .padding(GrainySpacing.lg)
            .background(GrainyColors.warmBlack.ignoresSafeArea())
            .navigationTitle(L10n.t("Export Photograph", vi: "Xuất ảnh", language: language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.t("Close", vi: "Đóng", language: language)) { dismiss() }
                        .foregroundStyle(GrainyColors.meterAmber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func exportRow(title: String, subtitle: String, isLocked: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(GrainyTypography.uiTitle)
                        .foregroundStyle(GrainyColors.ivoryPrimary)
                    Text(subtitle)
                        .font(GrainyTypography.uiCaption)
                        .foregroundStyle(GrainyColors.etchedSilver)
                }
                Spacer()
                Image(systemName: isLocked ? "lock.fill" : "arrow.down.to.line")
                    .foregroundStyle(isLocked ? GrainyColors.etchedSilver : GrainyColors.meterAmber)
            }
            .padding(14)
            .background(GrainyColors.darkGraphite)
            .overlay(
                RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                    .strokeBorder(GrainyColors.hairlineDark, lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
        }
        .buttonStyle(.plain)
        .disabled(viewModel.isExporting)
    }
}
