import Foundation
import GrainyCore
import Observation

public enum GalleryFilter: String, CaseIterable, Hashable, Sendable, Identifiable {
    case all = "All"
    case filmRolls = "Film Rolls"
    case byCamera = "Camera"
    case byDate = "Date"
    case favorites = "Favorites"
    case albums = "Albums"

    public var id: String { rawValue }
}

/// Manages gallery filtering, favorites, album CRUD, photo deletion, and storage summary.
@Observable
@MainActor
public final class GalleryViewModel {
    private let photoVault: any PhotoVaultServicing
    private let photoStore: (any PhotoRecordStoring)?
    private let rollStore: (any FilmRollRecordStoring)?
    private let photoExporter: any PhotoLibraryExporting
    private let catalogService: any CameraCatalogServicing
    private let entitlementService: any EntitlementServicing
    private let analyticsService: any AnalyticsServicing

    public var selectedFilter: GalleryFilter = .all
    public var isContactSheetMode: Bool = false
    public var isSelectionMode: Bool = false
    public var selectedPhotoIDs: Set<UUID> = []
    public private(set) var isBatchProcessing: Bool = false
    public var isCreateAlbumPresented: Bool = false
    public var newAlbumTitle: String = ""
    public var renamingAlbum: PhotoAlbum? = nil
    public var renameAlbumTitle: String = ""
    public private(set) var storageSummary: PhotoVaultStorageSummary? = nil
    public var statusMessage: String? = nil

    public init(
        photoVault: any PhotoVaultServicing,
        photoStore: (any PhotoRecordStoring)?,
        rollStore: (any FilmRollRecordStoring)? = nil,
        photoExporter: any PhotoLibraryExporting,
        catalogService: any CameraCatalogServicing,
        entitlementService: any EntitlementServicing,
        analyticsService: any AnalyticsServicing
    ) {
        self.photoVault = photoVault
        self.photoStore = photoStore
        self.rollStore = rollStore
        self.photoExporter = photoExporter
        self.catalogService = catalogService
        self.entitlementService = entitlementService
        self.analyticsService = analyticsService
    }

    public func filteredPhotos(from allPhotos: [CapturedPhoto]) -> [CapturedPhoto] {
        // Strictly hide photos belonging to any undeveloped Blind Roll across All/Favorites/Albums.
        let sealedIDs = (try? rollStore?.sealedBlindRollIDs()) ?? []
        let visiblePhotos = allPhotos.filter { photo in
            guard let rollID = photo.filmRollID else { return true }
            return !sealedIDs.contains(rollID)
        }

        switch selectedFilter {
        case .all, .byCamera, .byDate:
            return visiblePhotos
        case .favorites:
            return visiblePhotos.filter(\.isFavorite)
        case .albums:
            return visiblePhotos
        case .filmRolls:
            return visiblePhotos.filter { $0.filmRollID != nil }
        }
    }

    public func cameraProfile(for id: String) -> CameraProfile? {
        catalogService.profile(for: id)
    }

    public func photos(in album: PhotoAlbum, from allPhotos: [CapturedPhoto]) -> [CapturedPhoto] {
        guard let ids = try? photoStore?.photoIDs(inAlbum: album.id) else { return [] }
        let idSet = Set(ids)
        return allPhotos.filter { idSet.contains($0.id) }
    }

    public func toggleFavorite(_ photo: CapturedPhoto) {
        do {
            try photoStore?.setFavorite(!photo.isFavorite, for: photo.id)
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func createAlbum() {
        let title = newAlbumTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        do {
            _ = try photoStore?.createAlbum(title: title)
            newAlbumTitle = ""
            isCreateAlbumPresented = false
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func beginRenaming(_ album: PhotoAlbum) {
        renamingAlbum = album
        renameAlbumTitle = album.title
    }

    public func commitRenameAlbum() {
        guard let album = renamingAlbum else { return }
        let title = renameAlbumTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        do {
            try photoStore?.renameAlbum(id: album.id, newTitle: title)
            renamingAlbum = nil
            renameAlbumTitle = ""
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func deleteAlbum(_ album: PhotoAlbum) {
        do {
            try photoStore?.deleteAlbum(id: album.id)
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func deletePhoto(_ photo: CapturedPhoto) async {
        do {
            try photoStore?.deletePhoto(id: photo.id)
            await photoVault.deleteFiles(for: photo)
            await refreshStorageSummary()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func toggleSelectionMode() {
        isSelectionMode.toggle()
        if !isSelectionMode {
            selectedPhotoIDs.removeAll()
        }
    }

    public func togglePhotoSelection(_ photoID: UUID) {
        if selectedPhotoIDs.contains(photoID) {
            selectedPhotoIDs.remove(photoID)
        } else {
            selectedPhotoIDs.insert(photoID)
        }
    }

    public func selectAllPhotos(_ photos: [CapturedPhoto]) {
        selectedPhotoIDs = Set(photos.map(\.id))
    }

    public func batchExportSelected(from photos: [CapturedPhoto]) async {
        let targets = photos.filter { selectedPhotoIDs.contains($0.id) }
        guard !targets.isEmpty, !isBatchProcessing else { return }
        isBatchProcessing = true
        defer { isBatchProcessing = false }

        let state = await entitlementService.currentState()
        let variant: PhotoExportVariant = state.isProActive ? .processedFullResolution : .processedStandard
        var exportedCount = 0
        for photo in targets {
            let url = photoVault.fileURL(for: photo.processedRelativePath)
            if (try? await photoExporter.exportPhotoToLibrary(fileURL: url, variant: variant)) != nil {
                exportedCount += 1
            }
        }
        selectedPhotoIDs.removeAll()
        isSelectionMode = false
        statusMessage = exportedCount > 0
            ? "Saved \(exportedCount) photograph(s) to Apple Photos."
            : "Could not export selected photographs. Check Photos library permission."
    }

    public func batchDeleteSelected(from photos: [CapturedPhoto]) async {
        let targets = photos.filter { selectedPhotoIDs.contains($0.id) }
        guard !targets.isEmpty, !isBatchProcessing else { return }
        isBatchProcessing = true
        defer { isBatchProcessing = false }

        for photo in targets {
            try? photoStore?.deletePhoto(id: photo.id)
            await photoVault.deleteFiles(for: photo)
        }
        selectedPhotoIDs.removeAll()
        isSelectionMode = false
        await refreshStorageSummary()
    }

    public func refreshStorageSummary() async {
        storageSummary = await photoVault.storageSummary()
    }

    public func makeDetailViewModel(
        photos: [CapturedPhoto],
        initialPhotoID: UUID
    ) -> PhotoDetailViewModel {
        PhotoDetailViewModel(
            photos: photos,
            initialPhotoID: initialPhotoID,
            photoVault: photoVault,
            photoStore: photoStore,
            photoExporter: photoExporter,
            catalogService: catalogService,
            entitlementService: entitlementService,
            analyticsService: analyticsService
        )
    }
}

/// Manages full-screen paging inspection, Original/Simulated comparison assets, EXIF details,
/// album assignments, original cleanup, Apple Photos export, and native Share preparation.
@Observable
@MainActor
public final class PhotoDetailViewModel {
    public let photoVault: any PhotoVaultServicing
    private let photoStore: (any PhotoRecordStoring)?
    private let photoExporter: any PhotoLibraryExporting
    private let catalogService: any CameraCatalogServicing
    private let entitlementService: any EntitlementServicing
    private let analyticsService: any AnalyticsServicing

    public private(set) var photos: [CapturedPhoto]
    public var currentPhotoID: UUID

    public var isChromeVisible: Bool = true
    public var isSplitCompareActive: Bool = false
    public var isInfoSheetPresented: Bool = false
    public var isAlbumPickerPresented: Bool = false
    public var isExportSheetPresented: Bool = false
    public var isDeleteConfirmPresented: Bool = false

    public private(set) var processedDataCache: [UUID: Data] = [:]
    public private(set) var processedImageData: Data? = nil
    public private(set) var originalImageData: Data? = nil
    public private(set) var processedByteSize: Int64 = 0
    public private(set) var originalByteSize: Int64 = 0
    public private(set) var availableAlbums: [PhotoAlbum] = []
    public private(set) var memberAlbumIDs: Set<UUID> = []
    public private(set) var subscriptionState: SubscriptionState = .free
    public private(set) var shareFileURL: URL? = nil
    public private(set) var isExporting: Bool = false
    public var statusMessage: String? = nil

    public init(
        photos: [CapturedPhoto],
        initialPhotoID: UUID,
        photoVault: any PhotoVaultServicing,
        photoStore: (any PhotoRecordStoring)?,
        photoExporter: any PhotoLibraryExporting,
        catalogService: any CameraCatalogServicing,
        entitlementService: any EntitlementServicing,
        analyticsService: any AnalyticsServicing
    ) {
        self.photos = photos
        self.currentPhotoID = initialPhotoID
        self.photoVault = photoVault
        self.photoStore = photoStore
        self.photoExporter = photoExporter
        self.catalogService = catalogService
        self.entitlementService = entitlementService
        self.analyticsService = analyticsService
    }

    public var currentPhoto: CapturedPhoto? {
        photos.first { $0.id == currentPhotoID }
    }

    public var currentIndex: Int {
        photos.firstIndex { $0.id == currentPhotoID } ?? 0
    }

    public var hasOriginalCopy: Bool {
        currentPhoto?.originalRelativePath != nil
    }

    public func cameraProfileForCurrentPhoto() -> CameraProfile? {
        guard let photo = currentPhoto else { return nil }
        return catalogService.profile(for: photo.cameraID)
    }

    /// Ensures a specific page's full-quality processed image is loaded in the bounded paging cache
    /// so horizontal swipes between adjacent photographs render instantaneously with zero blank frames.
    public func ensureProcessedDataLoaded(for photo: CapturedPhoto) async {
        if processedDataCache[photo.id] != nil { return }
        if let data = await photoVault.loadData(for: photo.processedRelativePath) {
            processedDataCache[photo.id] = data
            trimProcessedDataCache()
        }
    }

    public func loadCurrentPhotoDetails() async {
        guard let photo = currentPhoto else { return }
        let targetID = photo.id

        subscriptionState = await entitlementService.currentState()
        refreshAlbumState(for: targetID)

        let processedData: Data? = if let cached = processedDataCache[targetID] {
            cached
        } else {
            await photoVault.loadData(for: photo.processedRelativePath)
        }
        let processedSize = await photoVault.fileSizeBytes(for: photo.processedRelativePath)

        var origData: Data? = nil
        var origSize: Int64 = 0
        if let originalPath = photo.originalRelativePath {
            origData = await photoVault.loadData(for: originalPath)
            origSize = await photoVault.fileSizeBytes(for: originalPath)
        }

        // Guard against stale async completion if user swiped quickly to another photo.
        guard currentPhotoID == targetID else { return }
        if let processedData {
            processedDataCache[targetID] = processedData
            trimProcessedDataCache()
        }
        processedImageData = processedData
        originalImageData = origData
        processedByteSize = processedSize
        originalByteSize = origSize

        if origData == nil {
            isSplitCompareActive = false
        }

        // Preload immediate left & right neighbors so swiping feels instantaneous like Apple Photos & Dazz Cam.
        await preloadAdjacentPhotos()
        await refreshShareURL(for: photo)
    }

    private func preloadAdjacentPhotos() async {
        let idx = currentIndex
        let neighborIndices = [idx - 1, idx + 1].filter { $0 >= 0 && $0 < photos.count }
        for nIdx in neighborIndices {
            let neighbor = photos[nIdx]
            if processedDataCache[neighbor.id] == nil {
                if let data = await photoVault.loadData(for: neighbor.processedRelativePath) {
                    processedDataCache[neighbor.id] = data
                }
            }
        }
        trimProcessedDataCache()
    }

    private func trimProcessedDataCache() {
        guard processedDataCache.count > 7 else { return }
        let idx = currentIndex
        let keepRange = max(0, idx - 2)...min(max(0, photos.count - 1), idx + 2)
        let keepIDs = Set(photos.enumerated().compactMap { keepRange.contains($0.offset) ? $0.element.id : nil })
        processedDataCache = processedDataCache.filter { keepIDs.contains($0.key) }
    }

    public func toggleFavorite() {
        guard let index = photos.firstIndex(where: { $0.id == currentPhotoID }) else { return }
        let newState = !photos[index].isFavorite
        do {
            try photoStore?.setFavorite(newState, for: photos[index].id)
            photos[index].isFavorite = newState
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func toggleSplitCompare() {
        guard hasOriginalCopy else {
            statusMessage = "Original capture was not saved for this photograph."
            return
        }
        isSplitCompareActive.toggle()
    }

    public func toggleAlbumMembership(_ albumID: UUID) {
        guard let photo = currentPhoto else { return }
        do {
            if memberAlbumIDs.contains(albumID) {
                try photoStore?.removePhoto(photo.id, fromAlbum: albumID)
            } else {
                try photoStore?.addPhoto(photo.id, toAlbum: albumID)
            }
            refreshAlbumState(for: photo.id)
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func createAndAssignAlbum(title: String) {
        guard let photo = currentPhoto else { return }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            let album = try photoStore?.createAlbum(title: trimmed)
            if let album {
                try photoStore?.addPhoto(photo.id, toAlbum: album.id)
            }
            refreshAlbumState(for: photo.id)
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func exportCurrentPhoto(variant: PhotoExportVariant) async {
        guard let photo = currentPhoto else { return }

        if variant == .processedFullResolution && !subscriptionState.isProActive {
            statusMessage = "Full Native Sensor Export (12MP–48MP) requires GRAINY Pro. Use Standard Export (2400px Display P3) on the Free tier."
            return
        }

        let sourcePath: String
        switch variant {
        case .processedStandard, .processedFullResolution:
            sourcePath = photo.processedRelativePath
        case .untouchedOriginal:
            guard let origPath = photo.originalRelativePath else {
                statusMessage = "No untouched original file is stored for this photograph."
                return
            }
            sourcePath = origPath
        }

        isExporting = true
        defer { isExporting = false }

        let fileURL = photoVault.fileURL(for: sourcePath)
        do {
            try await photoExporter.exportPhotoToLibrary(fileURL: fileURL, variant: variant)
            statusMessage = "Saved to Apple Photos (\(variant.displayTitle))."

            let analytics = analyticsService
            let cameraID = photo.cameraID
            let variantName = variant.rawValue
            Task {
                await analytics.track(
                    event: "photo_exported",
                    parameters: ["camera_id": cameraID, "variant": variantName]
                )
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func removeOriginalCopyOnly() async {
        guard let index = photos.firstIndex(where: { $0.id == currentPhotoID }),
              photos[index].originalRelativePath != nil else {
            return
        }

        let photo = photos[index]
        do {
            try photoStore?.clearOriginalPath(for: photo.id)
            await photoVault.deleteOriginalFile(for: photo)

            let updated = CapturedPhoto(
                id: photo.id,
                createdAt: photo.createdAt,
                cameraID: photo.cameraID,
                cameraDisplayName: photo.cameraDisplayName,
                recipeID: photo.recipeID,
                recipeName: photo.recipeName,
                aspectRatio: photo.aspectRatio,
                pixelWidth: photo.pixelWidth,
                pixelHeight: photo.pixelHeight,
                originalRelativePath: nil,
                processedRelativePath: photo.processedRelativePath,
                thumbnailRelativePath: photo.thumbnailRelativePath,
                isFavorite: photo.isFavorite,
                filmRollID: photo.filmRollID,
                frameNumber: photo.frameNumber,
                filmStockID: photo.filmStockID,
                filmStockName: photo.filmStockName,
                simulationName: photo.simulationName,
                exif: photo.exif
            )
            photos[index] = updated
            originalImageData = nil
            originalByteSize = 0
            isSplitCompareActive = false
            statusMessage = "Removed original file. High-resolution simulated render kept."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    /// Deletes the active photo completely from SwiftData, albums, and disk.
    /// Returns `true` when the archive is now empty and the viewer should dismiss.
    public func deleteCurrentPhoto() async -> Bool {
        guard let index = photos.firstIndex(where: { $0.id == currentPhotoID }) else {
            return true
        }
        let target = photos[index]
        do {
            try photoStore?.deletePhoto(id: target.id)
            await photoVault.deleteFiles(for: target)
            photos.remove(at: index)

            if photos.isEmpty {
                return true
            }
            let nextIndex = min(index, photos.count - 1)
            currentPhotoID = photos[nextIndex].id
            await loadCurrentPhotoDetails()
            return false
        } catch {
            statusMessage = error.localizedDescription
            return false
        }
    }

    private func refreshAlbumState(for photoID: UUID) {
        availableAlbums = (try? photoStore?.allAlbums()) ?? []
        memberAlbumIDs = (try? photoStore?.albumIDs(containing: photoID)) ?? []
    }

    private func refreshShareURL(for photo: CapturedPhoto) async {
        let variant: PhotoExportVariant = subscriptionState.isProActive
            ? .processedFullResolution
            : .processedStandard
        let sourceURL = photoVault.fileURL(for: photo.processedRelativePath)
        let suggested = "GRAINY_\(photo.cameraDisplayName.replacingOccurrences(of: " ", with: "_"))_\(photo.id.uuidString.prefix(6))"
        shareFileURL = try? await photoExporter.prepareShareFileURL(
            sourceFileURL: sourceURL,
            variant: variant,
            suggestedFileName: suggested
        )
    }
}
