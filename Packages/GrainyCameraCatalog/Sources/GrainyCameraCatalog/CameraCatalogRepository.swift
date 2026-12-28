import Foundation
import GrainyCore

/// Production repository serving GRAINY's full camera collection (Digital, Analog Film, Special),
/// 19 independent Film Stocks, 10 Fujifilm-inspired Recipes, and curated editorial stories.
public final class CameraCatalogRepository: CameraCatalogServicing {
    private let profiles: [CameraProfile]
    private let filmStocks: [FilmStock]
    private let recipePresets: [BuiltInRecipePreset]
    private let stories: [EditorialStory]

    public init(
        profiles: [CameraProfile] = BuiltInCameraProfiles.fullCollection,
        filmStocks: [FilmStock] = BuiltInFilmStocks.allStocks,
        recipePresets: [BuiltInRecipePreset] = BuiltInRecipeCatalog.presets,
        stories: [EditorialStory] = BuiltInEditorialStories.launchStories
    ) {
        self.profiles = profiles.sorted { $0.sortOrder < $1.sortOrder }
        self.filmStocks = filmStocks
        self.recipePresets = recipePresets
        self.stories = stories
    }

    public func allProfiles() -> [CameraProfile] {
        profiles
    }

    public func profiles(in category: CameraCategory) -> [CameraProfile] {
        profiles.filter { $0.category == category }
    }

    public func profiles(inGroup group: CameraCollectionGroup) -> [CameraProfile] {
        profiles.filter { $0.experience.collectionGroup == group }
    }

    public func profile(for id: String) -> CameraProfile? {
        profiles.first { $0.id == id }
    }

    public func defaultProfile() -> CameraProfile {
        profiles.first ?? BuiltInCameraProfiles.milkAndCream
    }

    public func featuredStories() -> [EditorialStory] {
        stories
    }

    public func allFilmStocks() -> [FilmStock] {
        filmStocks
    }

    public func filmStocks(in category: FilmStockCategory) -> [FilmStock] {
        filmStocks.filter { $0.category == category }
    }

    public func filmStock(for id: String) -> FilmStock? {
        filmStocks.first { $0.id == id }
    }

    public func builtInRecipePresets() -> [BuiltInRecipePreset] {
        recipePresets
    }
}

public enum BuiltInEditorialStories {
    public static let launchStories: [EditorialStory] = [
        EditorialStory(
            id: "story.milk_and_cream_daylight",
            kicker: "LAUNCH STOCK · 01",
            title: "Overexposing for Quiet Morning Light",
            subtitle: "Why creamy highlight compression transforms ordinary sunlit rooms.",
            bodySummary: "Milk & Cream borrows the extended shoulder response of classic daylight portrait negatives—preserving delicate skin warmth while letting bright window light roll softly into alabaster.",
            featuredCameraID: LaunchCameraID.milkAndCream,
            seasonTag: "Everyday Film",
            readMinutes: 3,
            accentHex: "#D8CFC0"
        ),
        EditorialStory(
            id: "story.golden_summer_halation",
            kicker: "LAUNCH STOCK · 02",
            title: "Chasing Halation at 5:30 PM",
            subtitle: "How warm specular glow and ISO 400 grain preserve the memory of heat.",
            bodySummary: "Designed for open air and low sun angles, Golden Summer pairs a golden highlight curve with subtle red-orange film-base halation around backlit edges.",
            featuredCameraID: LaunchCameraID.goldenSummer,
            seasonTag: "Golden Hour",
            readMinutes: 4,
            accentHex: "#C27A33"
        ),
        EditorialStory(
            id: "story.ccd_flash_2004",
            kicker: "LAUNCH STOCK · 03",
            title: "The Unmistakable Pop of Early CCD Flash",
            subtitle: "Crisp micro-contrast, 4:3 framing, and direct xenon flash falloff.",
            bodySummary: "Unlike film, early compact CCD sensors clip highlights quickly and resolve textures with clinical sharpness. CCD Flash pairs forced direct flash with authentic luma/chroma sensor noise.",
            featuredCameraID: LaunchCameraID.ccdFlash,
            seasonTag: "Y2K Digital",
            readMinutes: 3,
            accentHex: "#5B654E"
        ),
        EditorialStory(
            id: "story.soft_portrait_diffusion",
            kicker: "LAUNCH STOCK · 04",
            title: "Velvet Highlights & Natural Skin",
            subtitle: "Medium-format portrait restraint in your pocket.",
            bodySummary: "Soft Portrait lowers global contrast, gently lifts shadows, and applies subtle optical diffusion bloom to keep skin tones faithful under harsh midday sun.",
            featuredCameraID: LaunchCameraID.softPortrait,
            seasonTag: "Portraiture",
            readMinutes: 2,
            accentHex: "#9B7B62"
        ),
        EditorialStory(
            id: "story.night_snapshot_afterhours",
            kicker: "LAUNCH STOCK · 05",
            title: "After Midnight on a Plastic Lens",
            subtitle: "Direct flash, deep shadow contrast, and gritty ISO 800 grain.",
            bodySummary: "Built for dinners, concerts, and street corners after dark. Night Snapshot embraces strong corner vignetting, crisp flash highlights, and streetlamp halation.",
            featuredCameraID: LaunchCameraID.nightSnapshot,
            seasonTag: "Night Flash",
            readMinutes: 3,
            accentHex: "#A63A2E"
        )
    ]

    /// Curated seasonal film recipes built on the 5 calibrated launch cameras.
    public static let curatedRecipes: [CuratedRecipeSpotlight] = [
        CuratedRecipeSpotlight(
            id: "curated.kyoto_morning_milk",
            title: "Kyoto Morning Milk",
            subtitle: "Airy pastel highlights with gentle warm fade for coffee shops and window light.",
            seasonTag: "Everyday Film",
            recipe: {
                var r = CameraRecipe.baseline(from: BuiltInCameraProfiles.milkAndCream, name: "Kyoto Morning Milk")
                r.exposure = 0.30
                r.fade = 0.08
                r.bloom = 0.34
                r.temperature = 5950
                return r
            }()
        ),
        CuratedRecipeSpotlight(
            id: "curated.coastal_golden_400",
            title: "Coastal Golden 400",
            subtitle: "Sun-baked amber warmth with pronounced backlit halation and organic grain.",
            seasonTag: "Golden Hour",
            recipe: {
                var r = CameraRecipe.baseline(from: BuiltInCameraProfiles.goldenSummer, name: "Coastal Golden 400")
                r.temperature = 6550
                r.halation = 0.52
                r.grain = 0.46
                r.vignette = 0.30
                return r
            }()
        ),
        CuratedRecipeSpotlight(
            id: "curated.tokyo_ccd_2004",
            title: "Shibuya Digicam '04",
            subtitle: "Cool xenon flash edge, crisp micro-contrast, and unmistakable Y2K compact color.",
            seasonTag: "Y2K Digital",
            recipe: {
                var r = CameraRecipe.baseline(from: BuiltInCameraProfiles.ccdFlash, name: "Shibuya Digicam '04")
                r.temperature = 5050
                r.tint = 10
                r.sharpness = 0.72
                r.contrast = 1.20
                return r
            }()
        ),
        CuratedRecipeSpotlight(
            id: "curated.midnight_diner_800",
            title: "Midnight Diner 800",
            subtitle: "Crushed shadow blacks, neon halation glow, and gritty high-ISO texture.",
            seasonTag: "Night Flash",
            recipe: {
                var r = CameraRecipe.baseline(from: BuiltInCameraProfiles.nightSnapshot, name: "Midnight Diner 800")
                r.contrast = 1.30
                r.halation = 0.64
                r.grain = 0.68
                r.vignette = 0.54
                return r
            }()
        )
    ]

    /// Editorial launch release highlights for Explore's New Releases shelf.
    public static let cameraReleases: [CameraReleaseHighlight] = [
        CameraReleaseHighlight(
            id: "release.launch_five",
            cameraID: LaunchCameraID.milkAndCream,
            title: "Founding Five Camera Collection",
            subtitle: "Five calibrated film, CCD, and disposable cameras now live in your bag.",
            category: .film,
            badgeLabel: "LAUNCH RELEASE",
            releaseNotes: "Milk & Cream, Golden Summer, CCD Flash, Soft Portrait, and Night Snapshot calibrated in Extended Linear Display P3."
        ),
        CameraReleaseHighlight(
            id: "release.ccd_flash_spotlight",
            cameraID: LaunchCameraID.ccdFlash,
            title: "CCD Flash — 2004 Compact Engine",
            subtitle: "Dedicated Bayer chroma noise and forced xenon falloff optics.",
            category: .ccdDigital,
            badgeLabel: "FEATURED ENGINE",
            releaseNotes: "Authentic 4:3 framing, quartz amber date stamp, and hard small-sensor highlight roll-off."
        ),
        CameraReleaseHighlight(
            id: "release.night_snapshot_spotlight",
            cameraID: LaunchCameraID.nightSnapshot,
            title: "Night Snapshot — ISO 800 Point-and-Shoot",
            subtitle: "Built for direct-flash nights, concerts, and neon street corners.",
            category: .disposable,
            badgeLabel: "AFTER HOURS",
            releaseNotes: "Coarse 2-octave silver-halide grain, streetlamp halation, plastic-lens corner vignette, and red quartz stamp."
        )
    ]
}
