import Foundation
import GrainyCore
import Observation

/// Manages 12/24/36-exposure virtual film rolls, Darkroom Lock (Blind Roll) sealing,
/// roll development reveal, 35mm contact sheet rendering, and complete roll batch export.
@Observable
@MainActor
public final class FilmRollViewModel {
    private let rollStore: (any FilmRollRecordStoring)?
    private let catalogService: any CameraCatalogServicing
    private let recipeStore: (any RecipeRecordStoring)?
    private let photoVault: any PhotoVaultServicing
    private let photoExporter: any PhotoLibraryExporting
    private let contactSheetRenderer: any ContactSheetRendering
    private let entitlementService: any EntitlementServicing
    private let analyticsService: any AnalyticsServicing

    public private(set) var rolls: [FilmRoll] = []
    public private(set) var activeRoll: FilmRoll? = nil
    public private(set) var availableCameras: [CameraProfile]
    public private(set) var availableFilmStocks: [FilmStock]
    public private(set) var savedRecipes: [CameraRecipe] = []
    public private(set) var subscriptionState: SubscriptionState = .free

    // Load New Roll form state
    public var newRollTitle: String = ""
    public var selectedCapacity: FilmRollCapacity = .twelve
    public var selectedCamera: CameraProfile
    public var selectedFilmStock: FilmStock? = nil
    public var selectedRecipe: CameraRecipe? = nil
    public var isBlindModeEnabled: Bool = false

    // Contact sheet & batch export state
    public private(set) var contactSheetDataByRollID: [UUID: Data] = [:]
    public private(set) var contactSheetShareURLByRollID: [UUID: URL] = [:]
    public private(set) var isGeneratingContactSheet: Bool = false
    public private(set) var isExportingRoll: Bool = false
    public private(set) var batchExportCompleted: Int = 0
    public private(set) var batchExportTotal: Int = 0
    public var statusMessage: String? = nil

    public init(
        rollStore: (any FilmRollRecordStoring)?,
        catalogService: any CameraCatalogServicing,
        recipeStore: (any RecipeRecordStoring)?,
        photoVault: any PhotoVaultServicing,
        photoExporter: any PhotoLibraryExporting,
        contactSheetRenderer: any ContactSheetRendering,
        entitlementService: any EntitlementServicing,
        analyticsService: any AnalyticsServicing
    ) {
        self.rollStore = rollStore
        self.catalogService = catalogService
        self.recipeStore = recipeStore
        self.photoVault = photoVault
        self.photoExporter = photoExporter
        self.contactSheetRenderer = contactSheetRenderer
        self.entitlementService = entitlementService
        self.analyticsService = analyticsService

        self.availableCameras = catalogService.allProfiles()
        self.availableFilmStocks = catalogService.allFilmStocks()
        self.selectedCamera = catalogService.defaultProfile()
    }

    public func refresh() async {
        subscriptionState = await entitlementService.currentState()
        savedRecipes = (try? recipeStore?.allRecipes()) ?? []
        reloadRolls()
    }

    public func reloadRolls() {
        rolls = (try? rollStore?.allRolls()) ?? []
        activeRoll = try? rollStore?.activeRoll()
    }

    public func canSelectCapacity(_ capacity: FilmRollCapacity) -> Bool {
        subscriptionState.canUseFilmRollCapacity(capacity)
    }

    public var canEnableBlindMode: Bool {
        subscriptionState.canUseBlindFilmRoll
    }

    // MARK: - Load & Develop Rolls

    @discardableResult
    public func createAndLoadRoll() -> FilmRoll? {
        guard subscriptionState.canUseFilmRollCapacity(selectedCapacity) else {
            statusMessage = "\(selectedCapacity.displayLabel) film rolls require GRAINY Pro. 12-exposure rolls are included in the Free tier."
            return nil
        }

        if isBlindModeEnabled && !subscriptionState.canUseBlindFilmRoll {
            statusMessage = "Darkroom Lock (Blind Roll) mode is an Advanced Film Roll feature included with GRAINY Pro."
            return nil
        }

        guard subscriptionState.canAccess(selectedCamera.accessTier) else {
            statusMessage = "\(selectedCamera.displayName) requires GRAINY Pro or its Camera Pack."
            return nil
        }

        if let stock = selectedFilmStock, !subscriptionState.canAccessFilmStock(stock) {
            statusMessage = "\(stock.name) requires GRAINY Pro."
            return nil
        }

        let stockName = selectedFilmStock?.name
        let defaultTitle = stockName.map { "\($0) Roll #\(rolls.count + 1)" }
            ?? "\(selectedCamera.displayName) Roll #\(rolls.count + 1)"
        let title = newRollTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = title.isEmpty ? defaultTitle : title

        let roll = FilmRoll(
            title: resolvedTitle,
            cameraID: selectedCamera.id,
            cameraDisplayName: selectedCamera.displayName,
            recipeID: selectedRecipe?.id,
            filmStockID: selectedFilmStock?.id,
            filmStockName: selectedFilmStock?.name,
            capacity: selectedCapacity,
            capturedCount: 0,
            isBlindMode: isBlindModeEnabled,
            state: .active
        )

        do {
            try rollStore?.createRoll(roll)
            newRollTitle = ""
            reloadRolls()
            statusMessage = nil

            let analytics = analyticsService
            let capLabel = selectedCapacity.displayLabel
            let blindStr = String(isBlindModeEnabled)
            Task {
                await analytics.track(
                    event: "film_roll_loaded",
                    parameters: ["capacity": capLabel, "blind_mode": blindStr]
                )
            }
            return roll
        } catch {
            statusMessage = error.localizedDescription
            return nil
        }
    }

    @discardableResult
    public func developRoll(_ roll: FilmRoll) -> FilmRoll? {
        if roll.isBlindMode && !roll.isComplete {
            statusMessage = "Blind Roll stays sealed until all \(roll.capacity.rawValue) exposures are completed (\(roll.remainingExposures) remaining)."
            return nil
        }

        do {
            let developed = try rollStore?.markDeveloped(rollID: roll.id, developedAt: Date())
            reloadRolls()
            statusMessage = "Roll \"\(roll.title)\" developed."

            let analytics = analyticsService
            let cameraID = roll.cameraID
            Task {
                await analytics.track(event: "film_roll_developed", parameters: ["camera_id": cameraID])
            }
            return developed
        } catch {
            statusMessage = error.localizedDescription
            return nil
        }
    }

    public func deleteRoll(_ roll: FilmRoll) {
        do {
            try rollStore?.deleteRoll(id: roll.id)
            contactSheetDataByRollID.removeValue(forKey: roll.id)
            contactSheetShareURLByRollID.removeValue(forKey: roll.id)
            reloadRolls()
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func photos(for roll: FilmRoll) -> [CapturedPhoto] {
        guard roll.canPreviewPhotos else { return [] }
        return (try? rollStore?.photos(inRoll: roll.id)) ?? []
    }

    // MARK: - 35mm Contact Sheet & Batch Roll Export

    @discardableResult
    public func generateContactSheet(for roll: FilmRoll) async -> Data? {
        guard roll.canPreviewPhotos else {
            statusMessage = "Complete and develop this Blind Roll before generating a contact sheet."
            return nil
        }

        let rollPhotos = photos(for: roll)
        guard !rollPhotos.isEmpty else {
            statusMessage = "Expose at least one frame before generating a contact sheet."
            return nil
        }

        isGeneratingContactSheet = true
        defer { isGeneratingContactSheet = false }

        let frames = rollPhotos.enumerated().map { idx, photo in
            ContactSheetFrameInput(
                frameNumber: photo.frameNumber ?? (idx + 1),
                fileURL: photoVault.fileURL(for: photo.processedRelativePath)
            )
        }
        let stockCode = catalogService.profile(for: roll.cameraID)?.experience.filmStockCode ?? "35MM"

        do {
            let data = try await contactSheetRenderer.renderContactSheet(
                roll: roll,
                frames: frames,
                stockCode: stockCode
            )
            contactSheetDataByRollID[roll.id] = data
            let suggested = "GRAINY_CONTACT_SHEET_\(roll.title.replacingOccurrences(of: " ", with: "_"))"
            contactSheetShareURLByRollID[roll.id] = try? await photoExporter.prepareShareDataURL(
                data,
                suggestedFileName: suggested,
                fileExtension: "jpg"
            )
            return data
        } catch {
            statusMessage = error.localizedDescription
            return nil
        }
    }

    public func exportContactSheetToPhotos(for roll: FilmRoll) async {
        let data: Data?
        if let existing = contactSheetDataByRollID[roll.id] {
            data = existing
        } else {
            data = await generateContactSheet(for: roll)
        }
        guard let sheetData = data else { return }

        do {
            try await photoExporter.exportImageDataToLibrary(sheetData, fileExtension: "jpg")
            statusMessage = "Saved 35mm Contact Sheet to Apple Photos."
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    public func exportCompleteRollToPhotos(_ roll: FilmRoll, includeContactSheet: Bool = true) async {
        guard roll.canPreviewPhotos else {
            statusMessage = "Develop this Blind Roll before exporting."
            return
        }

        let rollPhotos = photos(for: roll)
        guard !rollPhotos.isEmpty else {
            statusMessage = "No frames in this roll to export."
            return
        }

        isExportingRoll = true
        batchExportCompleted = 0
        batchExportTotal = rollPhotos.count + (includeContactSheet ? 1 : 0)
        defer { isExportingRoll = false }

        let variant: PhotoExportVariant = subscriptionState.isProActive
            ? .processedFullResolution
            : .processedStandard

        do {
            for photo in rollPhotos {
                let url = photoVault.fileURL(for: photo.processedRelativePath)
                try await photoExporter.exportPhotoToLibrary(fileURL: url, variant: variant)
                batchExportCompleted += 1
            }

            if includeContactSheet {
                let sheetData: Data?
                if let cached = contactSheetDataByRollID[roll.id] {
                    sheetData = cached
                } else {
                    sheetData = await generateContactSheet(for: roll)
                }
                if let sheetData {
                    try await photoExporter.exportImageDataToLibrary(sheetData, fileExtension: "jpg")
                    batchExportCompleted += 1
                }
            }

            statusMessage = "Exported \(rollPhotos.count) frames\(includeContactSheet ? " + 35mm contact sheet" : "") to Apple Photos."

            let analytics = analyticsService
            let countStr = "\(rollPhotos.count)"
            Task {
                await analytics.track(event: "film_roll_exported", parameters: ["frame_count": countStr])
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}
