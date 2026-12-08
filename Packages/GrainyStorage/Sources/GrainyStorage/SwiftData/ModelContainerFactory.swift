import Foundation
import GrainyCore
import OSLog
import SwiftData

/// Creates persistent or in-memory SwiftData ModelContainers configured with GrainySchemaV1.
public enum ModelContainerFactory {
    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: GrainySchemaV1.self)
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory
        )
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            AppLogger.storage.error("Failed to create SwiftData ModelContainer: \(error.localizedDescription)")
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }
}
