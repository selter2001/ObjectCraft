# Phase 4: Gallery & Preview - Research

**Researched:** 2026-02-18
**Domain:** SwiftUI LazyVGrid, RealityKit RealityView (iOS 18), QuickLook, FileManager
**Confidence:** HIGH (core findings verified directly from iOS SDK swiftinterface)

## Summary

Phase 4 implements a gallery that lists completed USDZ scans from `Documents/Models/`, a 3D model preview with gestures, and AR Quick Look integration. Three critical API discoveries require updating the prior decisions made in the phase description.

**Critical Finding 1 — Model3D is visionOS-only, NOT available on iOS.** The swiftinterface in `_RealityKit_SwiftUI.framework` explicitly annotates `Model3D` as `@available(visionOS 1.0, *) @available(iOS, unavailable)`. The prior decision to use "Model3D for preview" is technically infeasible. The correct iOS 18 replacement is `RealityView` with `content.camera = .virtual` and `.realityViewCameraControls(.orbit)`.

**Critical Finding 2 — RealityView on iOS 18 uses `RealityViewCameraContent`, not `RealityViewContent`.** The `RealityView` `make:` closure on iOS receives `inout RealityViewCameraContent` (not the visionOS `RealityViewContent`). The `RealityViewCameraContent` has a `camera` property (`.virtual` for non-AR display, `.worldTracking` for AR passthrough, `.spatialTracking` for camera-feed AR). The `.realityViewCameraControls(.orbit)` view modifier provides built-in orbit, dolly, and tilt gestures with no manual gesture code needed.

**Critical Finding 3 — No Scan metadata model exists in the codebase.** The USDZ files are stored as `Documents/Models/{sessionID}.usdz`. There is no database, no persisted names, no capture dates beyond what FileManager attributes provide. The gallery ViewModel must enumerate the `Models/` directory using `FileManager.contentsOfDirectory` and derive display metadata (name, date) from file attributes (`creationDate`). The UUID-based filename is not user-friendly so the gallery should show a formatted date as the scan name.

**Primary recommendation:** Use `RealityView { content in content.camera = .virtual; let entity = try await Entity(contentsOf: url); content.add(entity) }.realityViewCameraControls(.orbit)` for 3D preview. Use `.quickLookPreview($selectedItem)` (iOS 14+, `import QuickLook`) for AR preview. Use `LazyVGrid` + `QLThumbnailGenerator.shared.generateBestRepresentation(for:)` for the gallery grid.

## Standard Stack

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| SwiftUI | iOS 18.0+ | Gallery grid (LazyVGrid), delete confirmation (alert), navigation | Project standard |
| RealityKit (via `import RealityKit`) | iOS 18.0+ | RealityView for 3D model preview with virtual camera + orbit controls | Only Apple-native 3D viewer API available on iOS 18 |
| QuickLook (`import QuickLook`) | iOS 14.0+ | `.quickLookPreview()` modifier for AR Quick Look of USDZ | Native AR Quick Look integration; zero implementation effort |
| QuickLookThumbnailing | iOS 13.0+ | `QLThumbnailGenerator` for USDZ preview thumbnails | System-provided USDZ thumbnailing; no custom rendering needed |
| Foundation / FileManager | All | List `Documents/Models/` directory, read file attributes | Standard iOS file I/O |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| _RealityKit_SwiftUI (via RealityKit) | iOS 18.0+ | RealityViewCameraContent, CameraControls | Automatically re-exported when `import RealityKit` is used |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| RealityView + .orbit | SceneKit SCNView | SceneKit is older, still functional, but RealityKit is the modern path; no USDZ gesture API built-in |
| RealityView + .orbit | Manual DragGesture + Entity rotation | Manual gesture requires InputTargetComponent + CollisionComponent setup, quaternion math; `.realityViewCameraControls(.orbit)` is built-in and simpler |
| .quickLookPreview modifier | UIViewControllerRepresentable + QLPreviewController | UIViewControllerRepresentable wrapping adds boilerplate; the SwiftUI modifier is simpler and available iOS 14+ |
| QLThumbnailGenerator | Load USDZ and render RealityKit snapshot | Async USDZ load + RealityKit render snapshot is complex; QLThumbnailGenerator handles USDZ natively |

**Installation:**
No third-party dependencies — all frameworks are Apple-native.

## Architecture Patterns

### Recommended Project Structure
```
ObjectCraft/
├── Features/
│   ├── Gallery/
│   │   ├── Models/
│   │   │   └── ScanItem.swift           # Sendable value type: id, url, name, date, thumbnailURL
│   │   ├── ViewModels/
│   │   │   └── GalleryViewModel.swift   # @Observable, @MainActor — lists Models/, loads thumbnails
│   │   └── Views/
│   │       └── GalleryView.swift        # LazyVGrid of ScanItem thumbnails
│   └── Preview/
│       ├── ViewModels/
│       │   └── ModelPreviewViewModel.swift  # @Observable, @MainActor — loads Entity from URL
│       └── Views/
│           └── ModelPreviewView.swift       # RealityView with .orbit controls + Quick Look button
└── App/
    └── ContentView.swift                # Modified to add Gallery tab/button in authorizedView
```

### Pattern 1: Gallery Data Model (ScanItem)

**What:** A `Sendable` value-type struct representing one completed scan. Derived entirely from the file system — no database.

**When to use:** Always; the gallery ViewModel returns an array of ScanItem sorted by date descending.

```swift
// Source: FileManager API (standard iOS)
struct ScanItem: Identifiable, Sendable {
    let id: String              // sessionID (UUID string) = filename stem
    let url: URL                // file:///…/Models/{id}.usdz
    let name: String            // Derived: "Scan – Jan 15, 2026" from creationDate
    let captureDate: Date       // From FileManager attribute .creationDate
    var thumbnailURL: URL?      // Nil until generated async by QLThumbnailGenerator
}
```

### Pattern 2: Gallery ViewModel — FileManager enumeration

**What:** Reads `Documents/Models/` directory, creates ScanItem per `.usdz` file, sorts by date descending.

**Critical:** File attributes access must happen on a non-MainActor context for large directories, but the Documents/Models/ directory will typically have fewer than 100 files (USDZ files are large; device storage limits quantity), so synchronous enumeration on MainActor is acceptable for this app's scope.

```swift
// Source: FileManager API (standard iOS)
@MainActor
@Observable
final class GalleryViewModel {
    private(set) var scans: [ScanItem] = []
    private(set) var isLoading = false
    private(set) var scanToDelete: ScanItem? = nil
    private(set) var showDeleteConfirmation = false

    func loadScans() {
        isLoading = true
        let fileManager = FileManager.default
        guard let documentsURL = fileManager.urls(
            for: .documentDirectory, in: .userDomainMask
        ).first else {
            isLoading = false
            return
        }
        let modelsURL = documentsURL.appendingPathComponent("Models", isDirectory: true)

        do {
            let contents = try fileManager.contentsOfDirectory(
                at: modelsURL,
                includingPropertiesForKeys: [.creationDateKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            )
            scans = contents
                .filter { $0.pathExtension.lowercased() == "usdz" }
                .compactMap { url in
                    let attrs = try? url.resourceValues(forKeys: [.creationDateKey])
                    let date = attrs?.creationDate ?? Date.distantPast
                    let sessionID = url.deletingPathExtension().lastPathComponent
                    return ScanItem(
                        id: sessionID,
                        url: url,
                        name: Self.displayName(for: date),
                        captureDate: date,
                        thumbnailURL: nil
                    )
                }
                .sorted { $0.captureDate > $1.captureDate }
        } catch {
            // Models/ directory doesn't exist yet — no scans
            scans = []
        }
        isLoading = false
    }

    func requestDelete(_ scan: ScanItem) {
        scanToDelete = scan
        showDeleteConfirmation = true
    }

    func confirmDelete() {
        guard let scan = scanToDelete else { return }
        try? FileManager.default.removeItem(at: scan.url)
        scans.removeAll { $0.id == scan.id }
        scanToDelete = nil
        showDeleteConfirmation = false
    }

    func cancelDelete() {
        scanToDelete = nil
        showDeleteConfirmation = false
    }

    private static func displayName(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return "Scan – \(formatter.string(from: date))"
    }
}
```

### Pattern 3: USDZ Thumbnail Generation via QLThumbnailGenerator

**What:** `QLThumbnailGenerator.shared.generateBestRepresentation(for:)` generates a USDZ thumbnail asynchronously. Returns a `UIImage` via `QLThumbnailRepresentation.uiImage`. Available iOS 13+.

**Important:** `QLThumbnailGenerator` returns thumbnails via a completion handler (not async/await natively). Use `withCheckedThrowingContinuation` to bridge to async/await in Swift 6.

**When to use:** Called lazily per gallery cell using `task(id: scan.id)` modifier.

```swift
// Source: QLThumbnailGenerator.h (iOS SDK) + QuickLookThumbnailing framework
// Available: iOS 13.0+

func thumbnail(for url: URL, size: CGSize) async throws -> UIImage {
    let request = QLThumbnailGenerator.Request(
        fileAt: url,
        size: size,
        scale: UIScreen.main.scale,
        representationTypes: .thumbnail
    )
    return try await withCheckedThrowingContinuation { continuation in
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { thumbnail, error in
            if let error {
                continuation.resume(throwing: error)
            } else if let image = thumbnail?.uiImage {
                continuation.resume(returning: image)
            } else {
                continuation.resume(throwing: URLError(.cannotDecodeContentData))
            }
        }
    }
}
```

### Pattern 4: RealityView 3D Model Preview on iOS 18

**What:** Load a USDZ entity from a file URL, display it in a `RealityView` with virtual camera, enable built-in orbit controls. `Entity.init(contentsOf: url)` is the modern async API (iOS 18+).

**Critical notes:**
- `import RealityKit` is sufficient — it re-exports `_RealityKit_SwiftUI`
- The `make:` closure receives `inout RealityViewCameraContent` (iOS-specific, not visionOS `RealityViewContent`)
- `content.camera = .virtual` disables AR camera passthrough for a clean 3D viewer
- `.realityViewCameraControls(.orbit)` adds pinch-to-zoom + drag-to-orbit automatically — no manual gesture code needed
- `Entity.init(contentsOf: url) async throws` is `@available(visionOS 1.0, macOS 15.0, iOS 18.0, macCatalyst 18.0, tvOS 26.0, *)` — verified from SDK

```swift
// Source: _RealityKit_SwiftUI.swiftinterface arm64e-apple-ios + RealityFoundation.swiftinterface arm64e-apple-ios
// Available: iOS 18.0+

import RealityKit
import SwiftUI

struct ModelPreviewView: View {
    let modelURL: URL
    @State private var loadError: Error? = nil
    @State private var isQuickLookPresented = false

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            do {
                let entity = try await Entity(contentsOf: modelURL)
                // Scale entity to fit in view
                let bounds = entity.visualBounds(recursive: true, relativeTo: nil, excludeInactive: false)
                let maxDimension = max(bounds.extents.x, bounds.extents.y, bounds.extents.z)
                let scale: Float = maxDimension > 0 ? 0.5 / maxDimension : 1.0
                entity.scale = SIMD3<Float>(repeating: scale)
                content.add(entity)
            } catch {
                await MainActor.run { loadError = error }
            }
        }
        .realityViewCameraControls(.orbit)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("View in AR") {
                    isQuickLookPresented = true
                }
            }
        }
        .quickLookPreview($isQuickLookPresented ? modelURL : nil)
    }
}
```

**Note on quickLookPreview binding:** The `.quickLookPreview(_ item: Binding<URL?>)` modifier (iOS 14+) accepts an optional URL binding. When the URL is non-nil, Quick Look presents. Setting it back to nil dismisses.

### Pattern 5: Gallery Grid with LazyVGrid

**What:** A `ScrollView` + `LazyVGrid` using `.adaptive(minimum: 150)` grid items. Each cell shows a thumbnail image (or placeholder) with the scan name and date overlaid.

```swift
// Source: SwiftUI API (standard iOS 14+)
struct GalleryView: View {
    @State private var viewModel = GalleryViewModel()
    @State private var selectedScan: ScanItem? = nil

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 200))]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(viewModel.scans) { scan in
                        ScanThumbnailCell(scan: scan)
                            .onTapGesture { selectedScan = scan }
                            .contextMenu {
                                Button(role: .destructive) {
                                    viewModel.requestDelete(scan)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                }
                .padding()
            }
            .navigationTitle("My Scans")
            .onAppear { viewModel.loadScans() }
            .alert("Delete Scan?", isPresented: $viewModel.showDeleteConfirmation) {
                Button("Delete", role: .destructive) { viewModel.confirmDelete() }
                Button("Cancel", role: .cancel) { viewModel.cancelDelete() }
            } message: {
                Text("This will permanently delete "\(viewModel.scanToDelete?.name ?? "this scan")". This action cannot be undone.")
            }
            .navigationDestination(item: $selectedScan) { scan in
                ModelPreviewView(modelURL: scan.url)
                    .navigationTitle(scan.name)
            }
        }
    }
}
```

### Pattern 6: Navigation from ContentView to Gallery

**What:** The `ContentView.authorizedView` currently shows only a "Start Scanning" NavigationLink. Phase 4 must add a Gallery button. Options:
1. `TabView` with Capture and Gallery tabs (changes app structure)
2. Add a gallery button to the existing welcome/home screen (minimal change)
3. `NavigationLink` to `GalleryView` from the home screen

Given the project is a portfolio demo, a two-button home screen (Start Scanning + Browse Gallery) is the simplest change and matches the prior `NavigationStack` architecture in `ContentView`. The `TabView` approach would require restructuring `ContentView` significantly.

**Recommended:** Add a "Browse Gallery" secondary `NavigationLink` to the existing `authorizedView` without introducing `TabView`. This minimizes changes to Phase 1 infrastructure.

### Anti-Patterns to Avoid

- **Using `Model3D` on iOS:** `Model3D` and `Model3DPhase` are `@available(iOS, unavailable)` — visionOS-only. Any reference to `Model3D` in iOS code will fail to compile.
- **Loading Entity on MainActor with synchronous API:** `Entity.load(contentsOf:)` is `@available(*, noasync, message: ...)` — it blocks the main thread. Use `await Entity(contentsOf: url)` inside the async `make:` closure.
- **Forgetting `content.camera = .virtual` in RealityView:** Without setting `content.camera`, the default on iOS is `.worldTracking` (AR camera passthrough), which requires camera permission and shows the real-world background behind the model.
- **Hardcoding the RealityView placeholder to always show:** If the `make:` closure throws, the placeholder stays visible. Always handle the error case separately (catch and display error UI outside the RealityView).
- **Using `.quickLookPreview` with a `Binding<Bool>` instead of `Binding<URL?>`:** The SwiftUI modifier takes `Binding<URL?>`, not `Binding<Bool>`. The URL being non-nil IS the "presented" state.
- **Calling `viewModel.loadScans()` every `onAppear` without a guard:** If navigation pushes and pops back, `onAppear` re-fires, causing a redundant directory scan. Add an `isLoaded` flag or use `.task` instead of `onAppear` for one-shot loading.
- **Deleting a USDZ but leaving the orphaned Captures/{sessionID}/ directory:** The raw capture images folder at `Documents/Captures/{sessionID}/` is not deleted when the USDZ is deleted. This is acceptable for Phase 4 scope (note: may be added as cleanup in a future phase).

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| USDZ thumbnail generation | Custom RealityKit renderer + UIGraphicsImageContext | `QLThumbnailGenerator` | System handles 3D rendering for thumbnails, caches results, returns correct perspective render |
| 3D model viewer with orbit | SceneKit SCNView + custom gesture recognizers | RealityView + `.realityViewCameraControls(.orbit)` | Built-in orbit, dolly, tilt with momentum and proper touch handling; ~0 lines of gesture code |
| AR Quick Look for USDZ | ARKit + RealityKit AR scene setup | `.quickLookPreview($url)` | System Quick Look handles AR plane detection, object placement, scaling, sharing, all in one call |
| File-based gallery database | SQLite or CoreData scan registry | FileManager + file attributes | USDZ files ARE the source of truth; reading attributes is sufficient at this scale |

**Key insight:** Apple provides all three heavy features (thumbnail, 3D viewer, AR preview) as framework-level APIs. Hand-rolling any of them would be worse on all dimensions: more code, worse UX, more bugs.

## Common Pitfalls

### Pitfall 1: Assuming Model3D works on iOS
**What goes wrong:** Code compiles in Xcode's simulator preview with macOS SDK selected, but fails with `'Model3D' is unavailable in iOS` when building for device or iOS Simulator.
**Why it happens:** The prior phase decision used "Model3D for preview" — this research found `Model3D` is `@available(visionOS 1.0, *) @available(iOS, unavailable)` in both iOS and macOS SDK swiftinterfaces.
**How to avoid:** Use `RealityView` with `content.camera = .virtual` on iOS. `Model3D` is not an option.
**Warning signs:** Build error: `'Model3D' is unavailable in iOS` on iPhone destination.

### Pitfall 2: RealityView make: closure type mismatch
**What goes wrong:** Attempting to use the visionOS-style `RealityViewContent` (which has a plain `entities` collection and no `camera` property) on iOS — this type doesn't exist in the iOS SDK.
**Why it happens:** iOS `RealityView` only exposes `RealityViewCameraContent` (the init with `make: (inout RealityViewCameraContent) async -> Void`). `RealityViewContent` is a protocol used internally, not the concrete type in the iOS closure.
**How to avoid:** The make closure on iOS always receives `inout RealityViewCameraContent`. Set `content.camera = .virtual`, call `content.add(entity)`. This compiles correctly on iOS 18.
**Warning signs:** `Cannot convert value of type 'RealityViewContent'` type error, or missing `.camera` property.

### Pitfall 3: Entity.init(contentsOf:) outside async make: closure
**What goes wrong:** Attempting to load Entity before mounting the RealityView (e.g., in ViewModel init or `onAppear`), then trying to pass the Entity into the view later via `@State` or Binding.
**Why it happens:** `Entity` is `@MainActor`-isolated. Loading it in a Task and storing in `@State var entity: Entity?` creates actor isolation complexity with Swift 6 strict concurrency.
**How to avoid:** Load the Entity INSIDE the `make:` async closure of `RealityView`. This is the designed pattern and avoids actor isolation issues. The ViewModel only needs to hold the `URL`, not the `Entity`.
**Warning signs:** Swift 6 actor isolation errors when trying to store a loaded Entity in @Observable state.

### Pitfall 4: QLThumbnailGenerator fails silently for missing files
**What goes wrong:** `QLThumbnailGenerator.generateBestRepresentation` calls the completion handler with nil thumbnail and no error when the USDZ file has been deleted but the gallery hasn't refreshed.
**Why it happens:** The generator does not throw an error for missing files in all cases — it may return nil thumbnail with nil error.
**How to avoid:** Always check for `thumbnail == nil && error == nil` and treat it as a failed generation (show placeholder). Call `viewModel.loadScans()` on `.onAppear` to keep the list fresh.
**Warning signs:** Gallery cells remain in loading state permanently after a scan is deleted.

### Pitfall 5: .quickLookPreview doesn't open AR on simulator
**What goes wrong:** Quick Look preview opens but shows a "This content is not supported on this device" message in simulator.
**Why it happens:** AR Quick Look requires a physical device with ARKit support. It always fails in simulator for USDZ AR mode.
**How to avoid:** Expect this on simulator — it's expected behavior. Test AR Quick Look only on device.
**Warning signs:** Quick Look displays a white screen or "not supported" message in simulator.

### Pitfall 6: Gallery doesn't refresh after completing reconstruction
**What goes wrong:** User completes reconstruction, navigates back to gallery, sees an empty gallery or the old list without the newly created USDZ.
**Why it happens:** `GalleryViewModel.loadScans()` is called once on `onAppear`. If the gallery was visible before reconstruction completed (i.e., it was already in the NavigationStack), `onAppear` doesn't fire again.
**How to avoid:** Use `.task` for initial loading but also use `.onAppear` for refresh. Or maintain the gallery as a root tab view where `onAppear` always fires when switching tabs.
**Warning signs:** Newly created USDZ doesn't appear until app restart.

### Pitfall 7: scale() on Entity distorts model center
**What goes wrong:** Scaled entity appears in corner of RealityView instead of centered.
**Why it happens:** When `Entity.init(contentsOf:)` loads a USDZ, the entity's pivot may not be at origin. Scaling multiplies any position offset.
**How to avoid:** After loading, move the entity's position to center it: `entity.position = -bounds.center * scale`. Then scale. Or set the entity's `position = .zero` and rely on the orbit camera's target point.
**Warning signs:** Loaded model appears at edge of RealityView frame instead of center.

## Code Examples

Verified patterns from iOS SDK (arm64e-apple-ios.swiftinterface) and Apple Developer docs:

### Complete RealityView Preview (iOS 18)

```swift
// Source: _RealityKit_SwiftUI.swiftinterface arm64e-apple-ios26.2
// RealityView init: @available(iOS 18.0, macOS 15.0, ...)
// make: receives inout RealityViewCameraContent (NOT RealityViewContent)
// CameraControls: @available(iOS 18.0, macCatalyst 18.0, macOS 15.0, ...)

import RealityKit
import SwiftUI
import QuickLook

struct ModelPreviewView: View {
    let modelURL: URL
    let modelName: String
    @State private var quickLookURL: URL? = nil
    @State private var loadFailed = false

    var body: some View {
        ZStack {
            if loadFailed {
                ContentUnavailableView(
                    "Preview Unavailable",
                    systemImage: "cube.transparent",
                    description: Text("Could not load the 3D model.")
                )
            } else {
                RealityView { content in
                    content.camera = .virtual
                    do {
                        let entity = try await Entity(contentsOf: modelURL)
                        // Center entity at origin
                        let bounds = entity.visualBounds(
                            recursive: true,
                            relativeTo: nil,
                            excludeInactive: false
                        )
                        let maxDim = max(bounds.extents.x, bounds.extents.y, bounds.extents.z)
                        if maxDim > 0 {
                            let scale: Float = 0.5 / maxDim
                            entity.scale = SIMD3<Float>(repeating: scale)
                            entity.position = -bounds.center * scale
                        }
                        content.add(entity)
                    } catch {
                        await MainActor.run { loadFailed = true }
                    }
                } placeholder: {
                    ProgressView("Loading model…")
                }
                .realityViewCameraControls(.orbit)
            }
        }
        .navigationTitle(modelName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("View in AR") {
                    quickLookURL = modelURL
                }
                .disabled(loadFailed)
            }
        }
        .quickLookPreview($quickLookURL)
    }
}
```

### QLThumbnailGenerator async wrapper (Swift 6 compatible)

```swift
// Source: QLThumbnailGenerator.h iOS SDK (iOS 13.0+)
// withCheckedThrowingContinuation bridges callback to async/await

import QuickLookThumbnailing
import UIKit

extension QLThumbnailGenerator {
    func thumbnail(for url: URL, size: CGSize, scale: CGFloat = UIScreen.main.scale) async throws -> UIImage {
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: size,
            scale: scale,
            representationTypes: .thumbnail
        )
        return try await withCheckedThrowingContinuation { continuation in
            self.generateBestRepresentation(for: request) { thumbnail, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let uiImage = thumbnail?.uiImage {
                    continuation.resume(returning: uiImage)
                } else {
                    continuation.resume(throwing: URLError(.cannotDecodeContentData))
                }
            }
        }
    }
}
```

### Gallery Grid Cell with async thumbnail

```swift
// Source: SwiftUI + QuickLookThumbnailing
struct ScanThumbnailCell: View {
    let scan: ScanItem
    @State private var thumbnail: UIImage? = nil
    @State private var loadingThumbnail = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.secondarySystemBackground))
                    .aspectRatio(1, contentMode: .fit)

                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else if loadingThumbnail {
                    ProgressView()
                } else {
                    Image(systemName: "cube.transparent")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                }
            }

            Text(scan.name)
                .font(.caption.weight(.medium))
                .lineLimit(2)

            Text(scan.captureDate, style: .date)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .task(id: scan.id) {
            loadingThumbnail = true
            let size = CGSize(width: 200, height: 200)
            thumbnail = try? await QLThumbnailGenerator.shared.thumbnail(
                for: scan.url,
                size: size
            )
            loadingThumbnail = false
        }
    }
}
```

### ContentView navigation integration (minimal change)

```swift
// Source: Pattern from existing ContentView.swift
// Add gallery button alongside Start Scanning in authorizedView
// No TabView — use NavigationLink to GalleryView

private var authorizedView: some View {
    VStack(spacing: 24) {
        Spacer()
        // ... icon + title (unchanged) ...
        Spacer()
        VStack(spacing: 12) {
            NavigationLink {
                GuidedCaptureView()
            } label: {
                Text("Start Scanning")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }

            NavigationLink {
                GalleryView()
            } label: {
                Text("Browse Gallery")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.secondary.opacity(0.15))
                    .foregroundStyle(.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 48)
    }
}
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| SceneKit SCNView + gesture recognizers | RealityView + .realityViewCameraControls(.orbit) | WWDC24 (iOS 18) | ~0 gesture code; built-in orbit, dolly, tilt |
| Model3D (visionOS-only, never on iOS) | RealityView with .virtual camera | N/A — Model3D was never on iOS | Critical: decision in prior phases was wrong |
| ARSCNView + QLPreviewController (UIKit) | .quickLookPreview SwiftUI modifier | iOS 14 | Native SwiftUI; no UIViewControllerRepresentable needed |
| ObservableObject + @Published | @Observable macro (iOS 17+) | 2023 | Project standard; adopted throughout |
| Entity.loadAsync (deprecated iOS 18) | Entity.init(contentsOf:) async throws | iOS 18 | Modern async/await; loadAsync returns LoadRequest (combine-based, deprecated) |

**Deprecated/outdated:**
- `Entity.loadAsync(contentsOf:)`: Deprecated iOS 18 (renamed to `Entity.init(contentsOf:)`)
- `ModelEntity.loadModel(contentsOf:)`: Deprecated iOS 18 (renamed to `ModelEntity.init(contentsOf:)`)
- `Model3D`: Never available on iOS; wrong prior decision

## Open Questions

1. **Gallery navigation: NavigationLink vs TabView?**
   - What we know: Current ContentView uses NavigationStack with a single "Start Scanning" button. No TabView in the codebase.
   - What's unclear: The phase requirements don't specify app navigation structure. TabView would be cleaner UX but requires restructuring ContentView significantly.
   - Recommendation: Add a second NavigationLink "Browse Gallery" to the `authorizedView` in ContentView — minimal change, keeps the current NavigationStack architecture. Note this as a Phase 5 polish item if needed.

2. **What happens to the Captures/{sessionID}/ directory when a USDZ is deleted from the gallery?**
   - What we know: The raw images are in `Documents/Captures/{sessionID}/`, the USDZ is in `Documents/Models/{sessionID}.usdz`. Gallery deletion only targets the USDZ.
   - What's unclear: Should Phase 4 also clean up the Captures directory? It can consume significant storage.
   - Recommendation: For Phase 4, delete only the USDZ (GAL-03). Log that Captures/ cleanup is deferred. The orphaned directories can be cleaned on a future phase or on next launch.

3. **QLThumbnailGenerator thumbnail quality for USDZ files**
   - What we know: `QLThumbnailGenerator` supports USDZ files (3D content thumbnail via QuickLook). Returns a rendered perspective view of the model.
   - What's unclear: Whether the generated thumbnail always renders correctly for arbitrary USDZ geometries, or whether some complex models return no thumbnail.
   - Recommendation: Always handle nil thumbnail gracefully with a cube placeholder icon. This is covered in the pitfall section.

4. **RealityView placeholder visibility during async Entity load**
   - What we know: The `placeholder:` closure shows while the async `make:` is running. When `make:` throws (load failure), does the placeholder persist or does it disappear?
   - What's unclear: Error handling contract between `make:` throwing and `placeholder:` visibility.
   - Recommendation: Use a separate `@State var loadFailed: Bool` set via `await MainActor.run` inside the catch block, and show a `ContentUnavailableView` OUTSIDE the RealityView (in a ZStack) based on that flag. Don't rely on `placeholder:` for error display.

## Sources

### Primary (HIGH confidence — verified from iOS SDK swiftinterfaces)
- `/Applications/Xcode.app/.../iPhoneOS.sdk/System/Library/Frameworks/_RealityKit_SwiftUI.framework/Modules/_RealityKit_SwiftUI.swiftmodule/arm64e-apple-ios.swiftinterface` — Model3D `@available(iOS, unavailable)` annotation (line 797), RealityView availability `@available(iOS 18.0, ...)` (line 426), RealityViewCameraContent make: init (lines 590-600), CameraControls API, quickLookPreview modifier (lines 16-20 of _QuickLook_SwiftUI.swiftinterface)
- `/Applications/Xcode.app/.../iPhoneOS.sdk/System/Library/Frameworks/RealityFoundation.framework/Modules/RealityFoundation.swiftmodule/arm64e-apple-ios.swiftinterface` — Entity.init(contentsOf:) async availability `@available(iOS 18.0, ...)` (line 13015-13021), CameraControls struct `@available(iOS 18.0, ...)` (line 12444), InputTargetComponent `@available(iOS 18.0, ...)` (line 9449), CollisionComponent `@available(iOS 13.0, ...)` (line 15128), Entity.visualBounds (line 6317), Entity.generateCollisionShapes (line 9318)
- `/Applications/Xcode.app/.../iPhoneOS.sdk/System/Library/Frameworks/QuickLookThumbnailing.framework/Headers/QLThumbnailGenerator.h` — generateBestRepresentation(for:completionHandler:) API, iOS 13.0+
- `/Applications/Xcode.app/.../iPhoneOS.sdk/System/Library/Frameworks/QuickLook.framework/Headers/ARQuickLookPreviewItem.h` — ARQuickLookPreviewItem iOS 13.0+
- `/Applications/Xcode.app/.../iPhoneOS.sdk/System/Library/Frameworks/_QuickLook_SwiftUI.framework/Modules/_QuickLook_SwiftUI.swiftmodule/arm64e-apple-ios.swiftinterface` — .quickLookPreview(_:) modifier iOS 14.0+

### Secondary (MEDIUM confidence — WebSearch cross-verified with SDK)
- [WWDC24 — Discover RealityKit APIs for iOS, macOS, and visionOS](https://developer.apple.com/videos/play/wwdc2024/10103/) — RealityView on iOS 18 confirmed; `.realityViewCameraControls(.orbit)` usage confirmed via Twitter source @AtarayoSD
- [Create with Swift — Displaying 3D objects with RealityView on iOS](https://www.createwithswift.com/displaying-3d-objects-with-realityview-on-ios-ipados-and-macos/) — `content.camera = .virtual` pattern for non-AR preview, iOS 18

### Tertiary (LOW confidence — WebSearch only, not individually verified against SDK)
- Multiple forum posts confirming `.realityViewCameraControls(.orbit)` provides built-in touch gestures
- Community examples of QLThumbnailGenerator with USDZ files returning rendered thumbnails

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH — All API availability verified from iOS SDK swiftinterface files
- Model3D unavailability: HIGH — Explicitly `@available(iOS, unavailable)` in both iOS and macOS SDK
- RealityView CameraContent pattern: HIGH — SDK swiftinterface confirms init signature with `RealityViewCameraContent`
- CameraControls.orbit: HIGH — `@available(iOS 18.0, ...)` confirmed in SDK; WWDC24 session and community sources agree
- QLThumbnailGenerator USDZ support: MEDIUM — iOS SDK confirms API availability (iOS 13+); USDZ format support is documented but not tested for all geometry types
- Gallery metadata approach (FileManager attributes): HIGH — Standard iOS file system API
- Thumbnail quality for arbitrary USDZ: LOW — Unknown without device testing

**Research date:** 2026-02-18
**Valid until:** 2026-03-18 (30 days — stable APIs on iOS 18 SDK; WWDC26 may introduce changes)

**Critical planner notes:**
1. The "Model3D for preview" prior decision is WRONG for iOS. The planner MUST substitute `RealityView` with `.virtual` camera + `.realityViewCameraControls(.orbit)`. This is a non-negotiable correction.
2. The USDZ filename is a UUID (sessionID) — not user-friendly. Display name must be derived from `creationDate` file attribute.
3. The `quickLookPreview` modifier (iOS 14+) works via `import QuickLook` — no UIKit wrapper needed.
4. `Entity.init(contentsOf: url) async throws` requires iOS 18.0. Since the project minimum is iOS 18.0, no availability guards are needed.
5. ContentView must be modified to add Gallery navigation — this is a required cross-feature change.
