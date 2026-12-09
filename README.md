# GRAINY — Premium Film & Retro Camera App (iOS)

> *Every camera tells a different story.*

GRAINY is a native iOS photography application built with Swift 6, SwiftUI, AVFoundation, Core Image, Metal, and SwiftData. Rather than applying superficial photo filters, each virtual camera models distinct color science, highlight/shadow response, film grain or CCD noise physics, lens optics, flash characteristics, and framing behavior.

## Current Phase Status

- **Phase 1: Project Foundation & UI/UX** — Implemented.
- **Phase 2: Camera Capture & Live Preview** — Implemented.
- **Phase 3: Camera Simulation Engine (`GrainyImaging`)** — Implemented.
- **Phase 4: Initial Camera Collection Calibration & Identity** — Implemented.
- **Phase 5: Gallery & Image Export** — Implemented.
- **Phase 6: Camera Lab & Custom Recipes** — Implemented.
- **Phase 7: Film Roll** — Implemented.
- **Phase 8: Backend, Explore & User Accounts (`GrainyAuth` + `GrainyAnalytics`)** — Implemented (pending macOS/Xcode build, Simulator test pass, and live Supabase/Apple Developer Team testing).
- **Phase 9: Subscription & Monetization (`RevenueCat`)** — Next phase after Phase 8 build & validation.

### Phase 3 Limitations & Dependencies
- Authored on a Windows 11 environment where `xcodebuild`, the iOS SDK, and Metal GPU compilation are unavailable locally. Compilation, `GRAINYTests` (including Metal shader compilation and resolution-invariance tests), and 60fps iPhone thermal/frame-time profiling **must be validated on macOS with Xcode 16.2+ and a physical iPhone**.
- Entitlement checks flow through `EntitlementServicing` (never hardcoded Pro). Live RevenueCat integration arrives in **Phase 9**.

## Building on macOS (Xcode 16.2+ / iOS 17.0+)

```bash
# 1. Install XcodeGen if not already installed
brew install xcodegen

# 2. Generate GRAINY.xcodeproj from project.yml
cd GRAINY
xcodegen generate

# 3. Open in Xcode or build/test via CLI
open GRAINY.xcodeproj

# CLI verification (iOS Simulator — runs all Phase 1, 2, and 3 unit + Metal imaging tests)
xcodebuild test \
  -project GRAINY.xcodeproj \
  -scheme GRAINY \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

## Module Architecture

| Module | Responsibility |
| :--- | :--- |
| `Packages/GrainyCore` | Immutable `Sendable` domain models (`CameraProfile`, `CameraRecipe`, `CapturedPhoto`, `FilmRoll`, `CameraCapabilities`, `CapturedPhotoPayload`), service protocols, errors, and structured `OSLog` loggers. |
| `Packages/GrainyCameraCatalog` | Data-driven camera catalog containing the 5 initial calibrated profiles (*Milk & Cream*, *Golden Summer*, *CCD Flash*, *Soft Portrait*, *Night Snapshot*) and 5-category taxonomy. |
| `Packages/GrainyImaging` | GPU-accelerated **Camera Simulation Engine** (`CameraSimulationEngine`, `GrainyShaders.metal`, `MetalShaderLibrary`, `CIImageProcessorKernel` bridges, Halation/Bloom pyramid, Sharpness, Framing & Date Stamp, Display P3 `FinalPhotoEncoder`). |
| `Packages/GrainyCamera` | Dedicated `AVFoundation` capture engine (`CameraSessionController`, `PhotoCaptureProcessor`, `EXIFMetadataExtractor`, `LiveFrameStore`) and GPU-backed `MetalCameraPreviewView` (`MTKView` + Extended Linear Display P3 `CIContext`) + interactive `CameraViewfinderSurface`. |
| `Packages/GrainyUI` | Editorial analog design system (`GrainyColors`, `GrainyTypography`, `GrainySpacing`, `GrainyHaptics`) and reusable tactile components (`TactileShutterButton`, `MechanicalDialSlider`, `FilmCounterBadge`, `CameraBodyCard`, `EditorialSectionHeader`). |
| `Packages/GrainyStorage` | Versioned `SwiftData` V1 schema (`CapturedPhotoEntity`, `CustomRecipeEntity`, `FilmRollEntity`, `AlbumEntity`), `PhotoFileVault` (untouched originals + processed renders + `ImageIO` thumbnails), `SwiftDataPhotoStore`, `SwiftDataRecipeStore`, `SwiftDataFilmRollStore`, `PhotoLibraryExporter`, and `AppSettingsStore`. |
| `Packages/GrainyAuth` | Sign in with Apple cryptographic nonce generator (`CryptoKit` + `Security`), iOS Keychain session store, Supabase GoTrue Auth + PostgREST last-write-wins custom recipe sync, and offline-cached remote Explore feed (`SupabaseExploreFeedService`). |
| `Packages/GrainyAnalytics` | Privacy-gated `AnalyticsServicing` with conditional `FirebaseAnalytics` forwarding and immediate opt-out compliance. |
| `Packages/GrainyMonetization` | RevenueCat StoreKit 2 entitlement coordinator (`RevenueCatEntitlementService`, `RevenueCatSDKBackend`, `RevenueCatConfiguration`) supporting Monthly/Annual Pro subscriptions, individual Camera Packs, purchase restoration, expiration checks, and Sign in with Apple user ID linking without ever hardcoding Pro access. |
| `Supabase/migrations/` | Production PostgreSQL schema (`001_initial_schema.sql`) with strict Row-Level Security across `profiles`, `custom_recipes`, `editorial_stories`, `curated_recipes`, and `camera_releases`. |
| `App/` | Composition root (`GrainyApp`, `AppContainer`, `SimulationLiveFrameAdapter`), cross-tab `AppRouter`, 4-tab `RootTabView`, and `@Observable` ViewModels strictly separated from SwiftUI Views. |

## Architectural Decisions

- **ADR-001 (Local SPM Modules + XcodeGen):** Compile-time module boundaries prevent `AVFoundation`, `CoreImage`, `Metal`, or monetization SDKs from leaking into SwiftUI views and eliminate `.xcodeproj` merge conflicts.
- **ADR-002 (Multi-Stage Normalized Camera Profiles):** Spatial imaging parameters (`filmGrainSizeNormalized`, `bloomRadiusRatio`, `halationRadiusRatio`, `chromaticAberrationRatio`) are normalized relative to image short edge so live preview and 12MP/48MP captures render consistently.
- **ADR-003 (SwiftData Value Boundary):** `@Model` persistence entities stay confined to `GrainyStorage` and convert to immutable `Sendable` `GrainyCore` structs across module boundaries for Swift 6 strict concurrency safety.
- **ADR-004 (MTKView GPU Viewfinder from Phase 2):** Live preview renders `CVPixelBuffer` frames via `CIContext(mtlCommandQueue:)` in Extended Linear Display P3 (`RGBAh`, `.cacheIntermediates: false`) into `MTKView` instead of `AVCaptureVideoPreviewLayer`, so Phase 3 film simulation shaders plug in without rewriting capture or viewfinder surfaces.
- **ADR-005 (Multi-Cam Wide Baseline Zoom Calibration):** On Triple/Dual-Wide iPhones (`builtInTripleCamera` / `builtInDualWideCamera`), `CameraSessionController` reads `virtualDeviceSwitchOverVideoZoomFactors` when the first constituent lens is ultra-wide so UI `1.0x` maps cleanly to the main wide lens and `0.5x` maps to ultra-wide.
- **ADR-006 (Tile-Aware `CIImageProcessorKernel` + Runtime MSL Compute Pipeline):** Custom imaging kernels compile `GrainyShaders.metal` from `Bundle.module` into cached `MTLComputePipelineState`s and execute inside `CIImageProcessorKernel` on Core Image's `RGBAh` linear Display P3 textures with explicit `fullExtent`/`inputOrigin`/`outputOrigin` uniforms — preventing SwiftPM `-fcikernel` build fragility and eliminating tile seams on 48MP captures.
- **ADR-007 (DAG Composition Bridge for Live Simulation):** `GrainyCamera` and `GrainyImaging` have zero dependency on each other; `App/Services/SimulationLiveFrameAdapter.swift` connects `CameraSimulationEngine` into `LiveFrameStore` at the composition root.
- **ADR-008 (Deterministic Display P3 Calibration Reference Suite):** `CalibrationSceneGenerator` and `CameraPreviewRenderer` render four synthetic lighting targets (`Daylight Portrait`, `Golden Hour`, `Direct Flash`, `Night Neon`) directly through `CameraSimulationEngine` to power live camera switcher swatches, the 5-camera calibration lookbook, and automated sensitometric regression tests without bundling external stock photos.
- **ADR-009 (Lossless `PHAssetCreationRequest` Resource Export):** `PhotoLibraryExporter` exports Display P3 HEIF/JPEG files directly via `PHAssetCreationRequest.addResource(with: .photo, fileURL:)` rather than re-encoding through `UIImage`, guaranteeing preserved EXIF/TIFF metadata and zero double-compression. Free-tier Standard Export caps cleanly at 2400px via `ImageIO` (never exporting 480px preview thumbnails), while Full Native Resolution preserves full 12MP–48MP captures untouched.
- **ADR-010 (Coalesced 720px Lab Proxy & Non-Destructive Original Re-Rendering):** Camera Lab scrubs all 11 parameters over an `ImageIO`-subsampled 720px proxy with 18ms task coalescing for smooth 60fps feedback, while "Apply & Re-Render" always reads the untouched full-resolution Original from `PhotoFileVault` and updates only the processed render and thumbnail.
- **ADR-011 (Memory-Safe 35mm Contact Sheet Composition & Defense-in-Depth Blind Roll Sealing):** `ContactSheetRenderer` subsamples each frame via `ImageIO` (`440px` max cell size inside `autoreleasepool`) onto a 2400px Display P3 proof sheet so 36-exposure rolls stay memory-safe; Blind Rolls enforce concealment simultaneously at the Camera filmstrip, Gallery `filteredPhotos`, and `FilmRollViewModel.photos(for:)` boundaries until completed and developed.
- **ADR-012 (Native URLSession + Keychain Supabase Client & Local-First Privacy):** `GrainyAuth` speaks Supabase's GoTrue Auth and PostgREST APIs directly using native Apple `URLSession`, `CryptoKit`, and iOS Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) with injectable `HTTPTransporting` for offline unit tests and zero external SPM dependency fragility. Captured photographs stay private on-device; only user profiles and custom recipe parameters sync to Supabase under strict RLS.
- **ADR-013 (Zero-Hardcoded RevenueCat Entitlement Architecture & Editorial Paywall):** `GrainyMonetization` isolates all RevenueCat `Purchases` SDK interactions behind `MonetizationBackend` and `RevenueCatEntitlementService`, strictly deriving `SubscriptionState` from verified non-expired entitlements (always defaulting to `.free` when unconfigured). Subscriptions (Monthly/Annual) and individual non-consumable Camera Packs (`pack.vintage_cinema`, `pack.experimental_optics`, `pack.ccd_archive`) are surfaced through a photography-first editorial `PaywallScreen` triggered contextually from locked cameras, Camera Lab recipe quota, Advanced Film Rolls, Full Native Export, and Profile Membership.
- **ADR-014 (Signpost Instrumentation, Thermal-Adaptive Pacing & 24-Camera Expansion Blueprint):** `CameraSimulationEngine` and `MetalCameraPreviewView` emit `OSSignposter` intervals (`FullResPhotoSimulation`, `LivePreviewDraw`) for Instruments profiling while adapting live viewfinder frame rate (60 → 45 → 30 fps) and blur pyramid radius under thermal pressure without ever compromising full-resolution still captures. See `docs/RELEASE_AND_EXPANSION_GUIDE.md` for TestFlight release steps and the 5-category expansion roadmap.
