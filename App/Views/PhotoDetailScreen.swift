import Foundation
import GrainyCore
import GrainyUI
import SwiftUI

/// Darkroom full-screen photo viewer with swipeable paging, press-and-hold Original peek,
/// conflict-free Before/After split curtain, EXIF/camera stock info, album picker, and high-res export/share.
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
            GrainyColors.charcoalPrimary.ignoresSafeArea()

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
                        let isCurrent = (photo.id == viewModel.currentPhotoID)
                        BeforeAfterSplitView(
                            processedImageData: isCurrent ? viewModel.processedImageData : nil,
                            originalImageData: isCurrent ? viewModel.originalImageData : nil,
                            isSplitModeActive: false,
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
            "Delete this photograph permanently?",
            isPresented: $viewModel.isDeleteConfirmPresented,
            titleVisibility: .visible
        ) {
            Button("Delete Photograph & Original", role: .destructive) {
                Task {
                    let isEmpty = await viewModel.deleteCurrentPhoto()
                    if isEmpty { dismiss() }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes the photograph from GRAINY's archive, albums, and local vault.")
        }
    }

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
                    Text(photo.cameraDisplayName)
                        .font(GrainyTypography.cameraPlate)
                        .tracking(1.1)
                        .foregroundStyle(GrainyColors.warmWhite)

                    let filmOrSim = photo.filmStockName ?? photo.simulationName ?? photo.recipeName
                    Text([filmOrSim, photo.createdAt.formatted(date: .abbreviated, time: .omitted)]
                        .compactMap { $0 }
                        .joined(separator: " · "))
                        .font(GrainyTypography.instrumentSmall)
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
        .background(GrainyColors.charcoalPrimary.opacity(0.86))
    }

    private var bottomToolbar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(GrainyColors.hairlineDark)
                .frame(height: 0.5)

            HStack {
                toolbarAction(
                    icon: (viewModel.currentPhoto?.isFavorite == true) ? "heart.fill" : "heart",
                    label: "FAVORITE",
                    isActive: viewModel.currentPhoto?.isFavorite == true
                ) {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    viewModel.toggleFavorite()
                }

                toolbarAction(
                    icon: "rectangle.lefthalf.inset.filled.arrow.left",
                    label: "COMPARE",
                    isActive: viewModel.isSplitCompareActive
                ) {
                    GrainyHaptics.dialTick(enabled: hapticsEnabled)
                    viewModel.toggleSplitCompare()
                }
                .opacity(viewModel.hasOriginalCopy ? 1.0 : 0.4)

                toolbarAction(
                    icon: "slider.horizontal.3",
                    label: "LAB",
                    isActive: false
                ) {
                    guard viewModel.hasOriginalCopy else {
                        viewModel.statusMessage = "Untouched original required for non-destructive Camera Lab editing."
                        return
                    }
                    isLabPresented = true
                }
                .opacity(viewModel.hasOriginalCopy ? 1.0 : 0.4)

                toolbarAction(
                    icon: "info.circle",
                    label: "INFO",
                    isActive: false
                ) {
                    viewModel.isInfoSheetPresented = true
                }

                toolbarAction(
                    icon: "folder",
                    label: "ALBUMS",
                    isActive: !viewModel.memberAlbumIDs.isEmpty
                ) {
                    viewModel.isAlbumPickerPresented = true
                }

                toolbarAction(
                    icon: "arrow.down.to.line",
                    label: "EXPORT",
                    isActive: false
                ) {
                    viewModel.isExportSheetPresented = true
                }

                toolbarAction(
                    icon: "trash",
                    label: "DELETE",
                    isActive: false
                ) {
                    viewModel.isDeleteConfirmPresented = true
                }
            }
            .padding(.horizontal, GrainySpacing.sm)
            .padding(.vertical, 12)
            .background(GrainyColors.charcoalPrimary.opacity(0.92))
        }
    }

    private func toolbarAction(icon: String, label: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .regular))
                Text(label)
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .tracking(0.6)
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

// MARK: - Archival EXIF, Camera Stock & Storage Sheet

private struct PhotoInfoSheet: View {
    let photo: CapturedPhoto
    let processedBytes: Int64
    let originalBytes: Int64
    let cameraProfile: CameraProfile?
    let onRemoveOriginalOnly: () -> Void
    let onShootWithCamera: (CameraProfile) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GrainySpacing.lg) {
                    EditorialSectionHeader(
                        kicker: "FRAME METADATA · EXIF",
                        title: photo.cameraDisplayName,
                        trailingLabel: photo.aspectRatio.displayLabel,
                        isDark: true
                    )

                    infoBlock(title: "CAMERA, FILM & RECIPE", rows: [
                        ("Camera", photo.cameraDisplayName),
                        ("Film Stock", photo.filmStockName ?? "Camera Native"),
                        ("Film Simulation", photo.simulationName ?? "—"),
                        ("Recipe", photo.recipeName ?? "Baseline"),
                        ("Date", photo.createdAt.formatted(date: .abbreviated, time: .shortened)),
                        ("Resolution", "\(photo.pixelWidth) × \(photo.pixelHeight) px")
                    ])

                    infoBlock(title: "EXPOSURE & OPTICS", rows: [
                        ("Focal Length", photo.exif.focalLengthMM.map { String(format: "%.0f mm", $0) } ?? "—"),
                        ("Aperture", photo.exif.apertureFNumber.map { String(format: "f/%.1f", $0) } ?? "—"),
                        ("ISO", photo.exif.iso.map { "\($0)" } ?? "—"),
                        ("Shutter Speed", photo.exif.shutterSpeedDescription ?? "—"),
                        ("Flash", photo.exif.flashFired ? "Fired" : "Did Not Fire")
                    ])

                    infoBlock(title: "VAULT ASSET MANAGEMENT", rows: [
                        ("Simulated Render", formatBytes(processedBytes)),
                        ("Untouched Original", photo.originalRelativePath != nil ? formatBytes(originalBytes) : "Not Stored")
                    ])

                    if let cameraProfile {
                        Button {
                            onShootWithCamera(cameraProfile)
                        } label: {
                            Text("SHOOT WITH \(cameraProfile.displayName)")
                                .font(GrainyTypography.cameraPlate)
                                .tracking(1.0)
                                .foregroundStyle(GrainyColors.charcoalPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(GrainyColors.ivoryPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                        }
                        .buttonStyle(.plain)
                    }

                    if photo.originalRelativePath != nil {
                        Button {
                            onRemoveOriginalOnly()
                            dismiss()
                        } label: {
                            Text("REMOVE ORIGINAL COPY ONLY (KEEP SIMULATED)")
                                .font(GrainyTypography.instrumentSmall)
                                .tracking(0.8)
                                .foregroundStyle(GrainyColors.safelightCrimson)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .overlay(
                                    RoundedRectangle(cornerRadius: GrainySpacing.controlRadius)
                                        .strokeBorder(GrainyColors.safelightCrimson.opacity(0.5), lineWidth: 0.75)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(GrainySpacing.lg)
            }
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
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
                .tracking(1.2)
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
                            .monospacedDigit()
                            .foregroundStyle(GrainyColors.ivoryPrimary)
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)

                    if idx < rows.count - 1 {
                        Rectangle().fill(GrainyColors.hairlineDark).frame(height: 0.5)
                    }
                }
            }
            .background(GrainyColors.charcoalElevated)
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
                        .background(GrainyColors.charcoalElevated)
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
                                    .background(GrainyColors.charcoalElevated)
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
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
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
    let onOpenPaywall: (PaywallContext) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: GrainySpacing.md) {
                Text("EXIF metadata and Display P3 color profiles are preserved on every export.")
                    .font(GrainyTypography.uiCaption)
                    .foregroundStyle(GrainyColors.etchedSilver)

                exportRow(
                    title: "Standard Export to Photos",
                    subtitle: "Crisp 2400px Display P3 · Included in Free Tier",
                    isLocked: false
                ) {
                    Task {
                        await viewModel.exportCurrentPhoto(variant: .processedStandard)
                        dismiss()
                    }
                }

                exportRow(
                    title: "Full Native Resolution to Photos",
                    subtitle: "Untouched 12MP–48MP sensor dimensions · GRAINY Pro",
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
                        title: "Export Untouched Original",
                        subtitle: "Raw unsimulated camera capture from vault",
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
                            Text("OPEN SYSTEM SHARE SHEET")
                                .font(GrainyTypography.cameraPlate)
                                .tracking(1.0)
                        }
                        .foregroundStyle(GrainyColors.charcoalPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(GrainyColors.ivoryPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: GrainySpacing.controlRadius))
                    }
                }

                Spacer()
            }
            .padding(GrainySpacing.lg)
            .background(GrainyColors.charcoalPrimary.ignoresSafeArea())
            .navigationTitle("Export Photograph")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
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
            .background(GrainyColors.charcoalElevated)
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
