import Foundation
import GrainyCore
import GrainyStorage
import OSLog
import SwiftData
import SwiftUI

@main
struct GrainyApp: App {
    private let container: AppContainer
    private let modelContainer: ModelContainer

    init() {
        let isRunningUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let resolvedModelContainer: ModelContainer
        do {
            resolvedModelContainer = try ModelContainerFactory.makeContainer(inMemory: isRunningUnitTests)
        } catch {
            AppLogger.storage.error("Falling back to in-memory SwiftData container: \(error.localizedDescription)")
            do {
                resolvedModelContainer = try ModelContainerFactory.makeContainer(inMemory: true)
            } catch {
                preconditionFailure("Unable to initialize fallback in-memory SwiftData container: \(error)")
            }
        }

        self.modelContainer = resolvedModelContainer
        let photoStore = SwiftDataPhotoStore(modelContainer: resolvedModelContainer)
        let recipeStore = SwiftDataRecipeStore(modelContainer: resolvedModelContainer)
        let rollStore = SwiftDataFilmRollStore(modelContainer: resolvedModelContainer)
        self.container = AppContainer(photoStore: photoStore, recipeStore: recipeStore, rollStore: rollStore)
    }

    var body: some Scene {
        WindowGroup {
            RootTabView(container: container)
                .modelContainer(modelContainer)
                .onOpenURL { url in
                    container.handleDeepLink(url)
                }
        }
    }
}
