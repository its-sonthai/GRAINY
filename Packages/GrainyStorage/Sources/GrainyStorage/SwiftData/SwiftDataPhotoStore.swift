import Foundation
import GrainyCore
import SwiftData

/// MainActor SwiftData metadata repository ensuring instant live @Query updates across Gallery,
/// Albums, and the Camera filmstrip.
@MainActor
public final class SwiftDataPhotoStore: PhotoRecordStoring {
    private let modelContainer: ModelContainer

    public init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
    }

    // MARK: - Photos

    public func insert(_ photo: CapturedPhoto) throws {
        let context = modelContainer.mainContext
        let entity = CapturedPhotoEntity(from: photo)
        context.insert(entity)
        try saveContext(context)
    }

    public func latestPhoto() throws -> CapturedPhoto? {
        var descriptor = FetchDescriptor<CapturedPhotoEntity>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        do {
            return try modelContainer.mainContext.fetch(descriptor).first?.toDomain()
        } catch {
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }

    public func photo(id: UUID) throws -> CapturedPhoto? {
        try fetchPhotoEntity(id: id)?.toDomain()
    }

    public func setFavorite(_ isFavorite: Bool, for photoID: UUID) throws {
        guard let entity = try fetchPhotoEntity(id: photoID) else { return }
        entity.isFavorite = isFavorite
        try saveContext(modelContainer.mainContext)
    }

    public func clearOriginalPath(for photoID: UUID) throws {
        guard let entity = try fetchPhotoEntity(id: photoID) else { return }
        entity.originalRelativePath = nil
        try saveContext(modelContainer.mainContext)
    }

    public func updateRenderedRecipe(
        for photoID: UUID,
        cameraID: String,
        cameraDisplayName: String,
        recipeID: UUID?,
        recipeName: String?,
        pixelWidth: Int,
        pixelHeight: Int
    ) throws {
        guard let entity = try fetchPhotoEntity(id: photoID) else { return }
        entity.cameraID = cameraID
        entity.cameraDisplayName = cameraDisplayName
        entity.recipeID = recipeID
        entity.recipeName = recipeName
        entity.pixelWidth = pixelWidth
        entity.pixelHeight = pixelHeight
        try saveContext(modelContainer.mainContext)
    }

    public func deletePhoto(id: UUID) throws {
        let context = modelContainer.mainContext

        // Remove references from all albums so no orphaned IDs remain.
        let albums = try context.fetch(FetchDescriptor<AlbumEntity>())
        for album in albums where album.photoIDs.contains(id) {
            album.photoIDs.removeAll { $0 == id }
        }

        if let entity = try fetchPhotoEntity(id: id) {
            context.delete(entity)
        }
        try saveContext(context)
    }

    // MARK: - Albums

    public func allAlbums() throws -> [PhotoAlbum] {
        let descriptor = FetchDescriptor<AlbumEntity>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        do {
            return try modelContainer.mainContext.fetch(descriptor).map { $0.toDomain() }
        } catch {
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }

    public func createAlbum(title: String) throws -> PhotoAlbum {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw GrainyError.storageOperationFailed(reason: "Album title cannot be empty.")
        }
        let context = modelContainer.mainContext
        let entity = AlbumEntity(title: trimmed)
        context.insert(entity)
        try saveContext(context)
        return entity.toDomain()
    }

    public func renameAlbum(id: UUID, newTitle: String) throws {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw GrainyError.storageOperationFailed(reason: "Album title cannot be empty.")
        }
        guard let entity = try fetchAlbumEntity(id: id) else { return }
        entity.title = trimmed
        try saveContext(modelContainer.mainContext)
    }

    public func deleteAlbum(id: UUID) throws {
        guard let entity = try fetchAlbumEntity(id: id) else { return }
        let context = modelContainer.mainContext
        context.delete(entity)
        try saveContext(context)
    }

    public func addPhoto(_ photoID: UUID, toAlbum albumID: UUID) throws {
        guard let album = try fetchAlbumEntity(id: albumID) else { return }
        if !album.photoIDs.contains(photoID) {
            album.photoIDs.append(photoID)
            try saveContext(modelContainer.mainContext)
        }
    }

    public func removePhoto(_ photoID: UUID, fromAlbum albumID: UUID) throws {
        guard let album = try fetchAlbumEntity(id: albumID) else { return }
        album.photoIDs.removeAll { $0 == photoID }
        try saveContext(modelContainer.mainContext)
    }

    public func photoIDs(inAlbum albumID: UUID) throws -> [UUID] {
        try fetchAlbumEntity(id: albumID)?.photoIDs ?? []
    }

    public func albumIDs(containing photoID: UUID) throws -> Set<UUID> {
        let albums = try modelContainer.mainContext.fetch(FetchDescriptor<AlbumEntity>())
        return Set(albums.filter { $0.photoIDs.contains(photoID) }.map(\.id))
    }

    // MARK: - Helpers

    private func fetchPhotoEntity(id: UUID) throws -> CapturedPhotoEntity? {
        let targetID = id
        var descriptor = FetchDescriptor<CapturedPhotoEntity>(
            predicate: #Predicate { $0.id == targetID }
        )
        descriptor.fetchLimit = 1
        do {
            return try modelContainer.mainContext.fetch(descriptor).first
        } catch {
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }

    private func fetchAlbumEntity(id: UUID) throws -> AlbumEntity? {
        let targetID = id
        var descriptor = FetchDescriptor<AlbumEntity>(
            predicate: #Predicate { $0.id == targetID }
        )
        descriptor.fetchLimit = 1
        do {
            return try modelContainer.mainContext.fetch(descriptor).first
        } catch {
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }

    private func saveContext(_ context: ModelContext) throws {
        do {
            try context.save()
        } catch {
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }
}
