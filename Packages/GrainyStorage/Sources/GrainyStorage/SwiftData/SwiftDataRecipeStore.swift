import Foundation
import GrainyCore
import SwiftData

/// MainActor SwiftData repository managing Camera Lab custom recipes (create, update, rename, duplicate, favorite, delete).
@MainActor
public final class SwiftDataRecipeStore: RecipeRecordStoring {
    private let modelContainer: ModelContainer

    public init(modelContainer: ModelContainer) {
        self.modelContainer = modelContainer
    }

    public func allRecipes() throws -> [CameraRecipe] {
        let descriptor = FetchDescriptor<CustomRecipeEntity>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        do {
            return try modelContainer.mainContext.fetch(descriptor).map { $0.toDomain() }
        } catch {
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }

    public func favoriteRecipes() throws -> [CameraRecipe] {
        let descriptor = FetchDescriptor<CustomRecipeEntity>(
            predicate: #Predicate { $0.isFavorite == true },
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        do {
            return try modelContainer.mainContext.fetch(descriptor).map { $0.toDomain() }
        } catch {
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }

    public func recipe(id: UUID) throws -> CameraRecipe? {
        try fetchEntity(id: id)?.toDomain()
    }

    public func upsert(_ recipe: CameraRecipe) throws {
        let trimmed = recipe.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw GrainyError.storageOperationFailed(reason: "Recipe name cannot be empty.")
        }

        let context = modelContainer.mainContext
        if let existing = try fetchEntity(id: recipe.id) {
            existing.name = trimmed
            existing.baseCameraID = recipe.baseCameraID
            existing.updatedAt = Date()
            existing.isFavorite = recipe.isFavorite
            existing.exposure = recipe.exposure
            existing.contrast = recipe.contrast
            existing.saturation = recipe.saturation
            existing.temperature = recipe.temperature
            existing.tint = recipe.tint
            existing.fade = recipe.fade
            existing.grain = recipe.grain
            existing.bloom = recipe.bloom
            existing.halation = recipe.halation
            existing.vignette = recipe.vignette
            existing.sharpness = recipe.sharpness
            existing.fujifilmSettingsJSON = CustomRecipeEntity.encodeFuji(recipe.fujifilmSettings)
            existing.authorNote = recipe.authorNote
        } else {
            var sanitized = recipe
            sanitized.name = trimmed
            sanitized.updatedAt = Date()
            context.insert(CustomRecipeEntity(from: sanitized))
        }
        try saveContext(context)
    }

    public func rename(id: UUID, newName: String) throws {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw GrainyError.storageOperationFailed(reason: "Recipe name cannot be empty.")
        }
        guard let entity = try fetchEntity(id: id) else { return }
        entity.name = trimmed
        entity.updatedAt = Date()
        try saveContext(modelContainer.mainContext)
    }

    public func setFavorite(_ isFavorite: Bool, for id: UUID) throws {
        guard let entity = try fetchEntity(id: id) else { return }
        entity.isFavorite = isFavorite
        entity.updatedAt = Date()
        try saveContext(modelContainer.mainContext)
    }

    public func delete(id: UUID) throws {
        guard let entity = try fetchEntity(id: id) else { return }
        let context = modelContainer.mainContext
        context.delete(entity)
        try saveContext(context)
    }

    public func recipeCount() throws -> Int {
        do {
            return try modelContainer.mainContext.fetchCount(FetchDescriptor<CustomRecipeEntity>())
        } catch {
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }

    // MARK: - Private

    private func fetchEntity(id: UUID) throws -> CustomRecipeEntity? {
        let targetID = id
        var descriptor = FetchDescriptor<CustomRecipeEntity>(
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
