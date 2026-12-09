import Foundation
import GrainyCore
import OSLog
import SwiftData

/// Creates persistent or in-memory SwiftData ModelContainers configured with GrainySchemaV1.
public enum ModelContainerFactory {
    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: GrainySchemaV1.self)
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: true
            )
        } else {
            let fileManager = FileManager.default
            if let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
                try? fileManager.createDirectory(at: appSupport, withIntermediateDirectories: true)
                let storeURL = appSupport.appendingPathComponent("Grainy.store")
                configuration = ModelConfiguration(
                    schema: schema,
                    url: storeURL
                )
            } else {
                configuration = ModelConfiguration(
                    schema: schema,
                    isStoredInMemoryOnly: false
                )
            }
        }
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            AppLogger.storage.error("Failed to create SwiftData ModelContainer: \(error.localizedDescription)")
            throw GrainyError.storageOperationFailed(reason: error.localizedDescription)
        }
    }
}
