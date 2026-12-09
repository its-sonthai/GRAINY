# GRAINY — TestFlight Release, Profiling & Camera Catalog Expansion Guide

This guide covers everything needed to move GRAINY from verified CI builds into **TestFlight / App Store release** and to expand the virtual camera collection beyond the 5 calibrated launch bodies into all **5 camera categories (24+ models)** and future **Android parity**.

---

## 1. Pre-Release & TestFlight Checklist (macOS / Xcode 16)

### 1.1 Secrets & Credentials
1. Copy `Config/Secrets.xcconfig.template` → `Config/Secrets.xcconfig` (gitignored).
2. Populate:
   - `GRAINY_SUPABASE_URL` (escape `//` as `/$()/`)
   - `GRAINY_SUPABASE_ANON_KEY`
   - `GRAINY_REVENUECAT_PUBLIC_KEY` (App Store public SDK key from RevenueCat)
3. Apply `Supabase/migrations/001_initial_schema.sql` to your Supabase project and enable **Sign in with Apple** provider in Supabase Auth.

### 1.2 Signing, Entitlements & SDKs
1. Regenerate project: `xcodegen generate`.
2. In Xcode → Target `GRAINY` → **Signing & Capabilities**:
   - Select your Apple Developer Team and confirm Bundle ID (`com.grainycamera.app`).
   - Add **Sign in with Apple** capability (`com.apple.developer.applesignin` in `App/Grainy.entitlements`).
   - Add **In-App Purchase** capability.
3. Add SPM packages to the `GRAINY` target when activating live external SDKs:
   - `RevenueCat` (`https://github.com/RevenueCat/purchases-ios-spm`) → automatically activates `#if canImport(RevenueCat)` inside `GrainyMonetization`.
   - `FirebaseAnalytics` (optional) → automatically activates `#if canImport(FirebaseAnalytics)` inside `GrainyAnalytics`.
4. Add final 1024×1024 **AppIcon** PNG to `App/Resources/Assets.xcassets/AppIcon.appiconset/` and update `Contents.json`.

### 1.3 App Store Connect & RevenueCat Products
Create the following products in App Store Connect and map them in RevenueCat's `default` offering:

| Product ID | Type | RevenueCat Entitlement |
| :--- | :--- | :--- |
| `com.grainycamera.pro.annual` | Auto-Renewable Subscription (1 Year) | `pro` |
| `com.grainycamera.pro.monthly` | Auto-Renewable Subscription (1 Month) | `pro` |
| `com.grainycamera.pack.vintage_cinema` | Non-Consumable | `pack.vintage_cinema` |
| `com.grainycamera.pack.experimental_optics` | Non-Consumable | `pack.experimental_optics` |
| `com.grainycamera.pack.ccd_archive` | Non-Consumable | `pack.ccd_archive` |

### 1.4 Instruments Profiling Targets (Real iPhone Hardware)
GRAINY emits structured `OSSignposter` intervals under subsystem `com.grainycamera.app`, category `imaging`:
- **`LivePreviewDraw`** (`MetalCameraPreviewView`): Target `< 8 ms` CPU encode time, steady **60 fps** under `.nominal`/`.fair`, adaptive **45 / 30 fps** under `.serious`/`.critical` thermal pressure, zero main-thread drawable stalls.
- **`FullResPhotoSimulation`** (`CameraSimulationEngine`): Target `< 650 ms` for 12MP, `< 1.8 s` for 48MP ProRAW/HEIF, peak memory `< 280 MB` thanks to `FullResolutionRenderGate` + `autoreleasepool` + tile-aware `CIImageProcessorKernel`.
- **36-Exposure Contact Sheet** (`ContactSheetRenderer`): Target `< 1.5 s` total composition, peak memory `< 180 MB` via per-frame `ImageIO` 440px subsampling.

---

## 2. Scalable 24-Camera Expansion Blueprint

All 5 launch cameras (*Milk & Cream*, *Golden Summer*, *CCD Flash*, *Soft Portrait*, *Night Snapshot*) run on the data-driven `CameraProfile` schema without hardcoded per-camera view logic. Expanding to the full catalog requires **zero UI rewrites**:

### Category A — Film Camera (Expand from 3 → 6)
- *35mm Color Film*, *Classic Negative*, *Black & White* (`grainModel: .silverHalideMonochrome`, `saturation: 0.0`, custom RGB channel-mixer 3×3 matrix for red/yellow filter response), *Expired Film* (magenta/green shadow/highlight split tint + elevated `fadeBlackPoint` + organic grain).

### Category B — CCD Digital Camera (Expand from 1 → 5)
- *2000s Digicam*, *Y2K Digital*, *Vintage Compact*, *Early Digital Camera* — distinct Bayer chroma noise ratios, positive micro-contrast sharpness, crisp highlight knee, and quartz/LCD date stamps (`pack.ccd_archive`).

### Category C — Disposable Camera (Expand from 1 → 4)
- *Party Camera*, *Summer Vacation*, *Random Snapshot* — plastic meniscus edge softness, corner CA, strong flash falloff, and fixed focal length overlays.

### Category D — Experimental Camera (0 → 5, `pack.experimental_optics`)
- **Panoramic (`65:24` XPan)** — already supported natively by `AspectRatioPreset.panoramicXPan` and `FramingAndDateStampStage`!
- **Half Frame** — compose two sequential captures side-by-side onto a single 3:2 frame with a 12px film-divider septum using a dedicated `HalfFrameComposer` in `GrainyImaging`.
- **Double Exposure** — blend two `CapturedPhotoPayload` captures in linear light (`CIScreenBlendMode` / weighted additive) inside `CameraSimulationEngine` while preserving both originals.
- **Light Leak** — add a deterministic/seeded procedural warm-orange edge-leak shader pass in `GrainyShaders.metal`.
- **Fisheye** — add a barrel distortion UV warp stage inside `grainy_lens_optics_kernel` (`k1 * r^2 + k2 * r^4`).

### Category E — Video & Cinema (0 → 4, `pack.vintage_cinema`)
- *VHS Camcorder*, *Super 8*, *16mm Film*, *Vintage Cinema*:
  - Reuse the **exact same `CameraSimulationEngine.renderImage(...)` Core Image + Metal graph** inside `AVVideoComposition(asset:applyingCIFiltersWithHandler:)` for offline export and `AVAssetWriter` + `AVAssetWriterInputPixelBufferAdaptor` for live recording.
  - Add a dedicated temporal pass (gate weave offset, 18fps/24fps cadence, optional VHS chroma subsampling & scanlines) in `GrainyImaging` without changing still-photo kernels.

---

## 3. Future Android Parity Path (Shared Core)
When starting **GRAINY Android** (Kotlin + Jetpack Compose + CameraX + OpenGL ES / Vulkan):
- Share **100% of Supabase schema** (`001_initial_schema.sql`), **RevenueCat entitlements/products**, and **CameraProfile JSON definitions** (`Codable` ↔ `kotlinx.serialization`).
- Port `GrainyShaders.metal` directly to GLSL/Vulkan fragment/compute shaders (all 4 kernels are pure resolution-normalized math with zero Apple-only LUTs).
