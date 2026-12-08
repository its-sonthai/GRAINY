import Foundation
import GrainyCore
import SwiftData

/// MainActor SwiftData store managing virtual 12/24/36-exposure Film Rolls,
/// exposure counting, Blind/Darkroom sealing, and roll development state.
@MainActor
public final class SwiftDataFilmRollStore: FilmRollRecordStoring {
    private let modelContainer: ModelContainer

    public init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
    }

    public func allRolls() throws -> [FilmRoll] {
        let descriptor = FetchDescriptor<FilmRollEntity>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        do {
            return try modelContainer.mainContext.fetch(descriptor).map { $0.toDomain() }
        } catch {
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }

    public func activeRoll() throws -> FilmRoll? {
        let activeRaw = FilmRollState.active.rawValue
        var descriptor = FetchDescriptor<FilmRollEntity>(
            predicate: #Predicate { $0.stateRaw == activeRaw },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        do {
            return try modelContainer.mainContext.fetch(descriptor).first?.toDomain()
        } catch {
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }

    public func roll(id: UUID) throws -> FilmRoll? {
        try fetchRollEntity(id: id)?.toDomain()
    }

    public func createRoll(_ roll: FilmRoll) throws {
        let trimmed = roll.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw GrainyError.storageOperationFailed(reason: "Film roll title cannot be empty.")
        }
        var sanitized = roll
        sanitized.title = trimmed
        let context = modelContainer.mainContext
        context.insert(FilmRollEntity(from: sanitized))
        try saveContext(context)
    }

    public func recordExposure(for rollID: UUID) throws -> FilmRoll? {
        guard let entity = try fetchRollEntity(id: rollID) else { return nil }
        entity.capturedCount = min(entity.capacityRaw, entity.capturedCount + 1)
        if entity.capturedCount >= entity.capacityRaw && entity.stateRaw == FilmRollState.active.rawValue {
            entity.stateRaw = FilmRollState.readyToDevelop.rawValue
        }
        try saveContext(modelContainer.mainContext)
        return entity.toDomain()
    }

    public func markDeveloped(rollID: UUID, developedAt: Date = Date()) throws -> FilmRoll? {
        guard let entity = try fetchRollEntity(id: rollID) else { return nil }
        entity.stateRaw = FilmRollState.developed.rawValue
        entity.developedAt = developedAt
        try saveContext(modelContainer.mainContext)
        return entity.toDomain()
    }

    public func deleteRoll(id: UUID) throws {
        guard let entity = try fetchRollEntity(id: id) else { return }
        let context = modelContainer.mainContext
        context.delete(entity)
        try saveContext(context)
    }

    public func photos(inRoll rollID: UUID) throws -> [CapturedPhoto] {
        let targetID: UUID? = rollID
        let descriptor = FetchDescriptor<CapturedPhotoEntity>(
            predicate: #Predicate { $0.filmRollID == targetID },
            sortBy: [SortDescriptor(\.createdAt, order: .forward)]
        )
        do {
            let domain = try modelContainer.mainContext.fetch(descriptor).map { $0.toDomain() }
            return domain.sorted { ($0.frameNumber ?? Int.max) < ($1.frameNumber ?? Int.max) }
        } catch {
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }

    public func sealedBlindRollIDs() throws -> Set<UUID> {
        let developedRaw = FilmRollState.developed.rawValue
        let descriptor = FetchDescriptor<FilmRollEntity>(
            predicate: #Predicate { $0.isBlindMode == true && $0.stateRaw != developedRaw }
        )
        do {
            let entities = try modelContainer.mainContext.fetch(descriptor)
            return Set(entities.map(\.id))
        } catch {
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }

    // MARK: - Helpers

    private func fetchRollEntity(id: UUID) throws -> FilmRollEntity? {
        let targetID = id
        var descriptor = FetchDescriptor<FilmRollEntity>(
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
