# Phase 5: Export Workflows - Research

**Researched:** 2026-02-18
**Domain:** iOS file export, share sheet, format conversion, zip archiving
**Confidence:** HIGH (core stack verified with official docs + cross-referenced sources)

---

## Summary

Phase 5 adds export capability to the existing ModelPreviewView and GalleryView. The codebase already stores USDZ models at `Documents/Models/{sessionID}.usdz` and raw capture images at `Documents/Captures/{sessionID}/Images/`. Both anchor points for UI are in place (ModelPreviewView toolbar, GalleryView context menu).

The standard iOS export stack for this phase is: **SwiftUI `ShareLink`** (iOS 16+) for per-model share sheets, **`ModelIO.MDLAsset`** for USDZ→OBJ conversion, and **`NSFileCoordinator` with `.forUploading`** for native ZIP creation without third-party dependencies. All three are pure Apple framework APIs with no third-party dependencies — matching the project constraint.

The critical technical risk is OBJ export quality: `MDLAsset` can export OBJ from USDZ (canExportFileExtension("obj") returns true on iOS), but textures require special handling — the OBJ export produces separate `.mtl` and texture files alongside the `.obj`, which means the share item must be a folder or a zip, not a single file. This shapes the EXP-02 architecture significantly. All export operations (OBJ conversion, ZIP creation) must run off-MainActor via `Task.detached` or a background task to keep the UI responsive.

**Primary recommendation:** Use `ShareLink(item: url)` for USDZ (single file), use `ShareLink(item: zipURL)` for OBJ (zipped folder with `.obj` + `.mtl` + textures), and use `ShareLink(items: [usdzURL, objZipURL, rawZipURL])` for batch export. All heavy work (OBJ conversion, zip creation) runs in a background `Task` before the share sheet is presented.

---

## Standard Stack

### Core

| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| SwiftUI `ShareLink` | iOS 16+ (project: iOS 18) | Drive share sheet for any `Transferable` item | Built-in SwiftUI, zero glue code, replaces UIActivityViewController wrapper |
| `ModelIO.MDLAsset` | iOS 9+ | USDZ→OBJ conversion | Only Apple-native path for OBJ output from USDZ on-device |
| Foundation `NSFileCoordinator` | iOS 5+ | ZIP a directory without third-party library | Undocumented but well-known behavior: `.forUploading` produces a real ZIP |
| `UniformTypeIdentifiers.UTType` | iOS 14+ | Declare content types for share items | System-wide type safety for share sheet and file export |

### Supporting

| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| `FileManager` | Foundation | Copy/move temp files, create export staging directories | Preparing files before share |
| `SwiftUI.fileExporter` | iOS 14+ | Save-to-Files flow instead of share sheet | Only if explicit "Save to Files" with user-chosen filename is required — not needed for share sheet |
| `QuickLookPreview` | iOS 13+ | Already in use (ModelPreviewView) | Not relevant to export, already handled in Phase 4 |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| `ShareLink` | `UIActivityViewController` wrapped in `UIViewControllerRepresentable` | More control over which activities appear, but significantly more code. ShareLink is sufficient for this phase. |
| `NSFileCoordinator.forUploading` | `ZIPFoundation` (SPM package) | ZIPFoundation is actively maintained (last update Dec 2024), gives more control (no root-dir wrapping). Project constraint forbids third-party dependencies, so NSFileCoordinator is the correct choice. |
| `MDLAsset` OBJ export | `PhotogrammetrySession` with directory URL for OBJ output | PhotogrammetrySession CAN output OBJ directly (when URL is a directory, not a `.usdz` file) but requires a full reconstruction re-run — impractical post-hoc. MDLAsset post-conversion is the right approach. |

**Installation:** No additional packages. All APIs are in Apple system frameworks already linked by the project.

---

## Architecture Patterns

### Recommended Project Structure

```
ObjectCraft/Features/Export/
├── ViewModels/
│   └── ExportViewModel.swift      # @Observable, @MainActor — orchestrates all export ops
├── Services/
│   └── ExportService.swift        # nonisolated — OBJ conversion, ZIP creation (off-MainActor)
└── Views/
    └── ExportActionSheet.swift    # (optional) reusable menu if GalleryView batch export needs its own sheet
```

New files added to existing views (no new views required for EXP-01/02/03):
- `ModelPreviewView.swift` — add export toolbar items (EXP-01, EXP-02)
- `GalleryView.swift` — add batch export entry point (EXP-04)

### Pattern 1: Single-File Share via ShareLink (EXP-01 USDZ)

**What:** `ShareLink(item: url)` where `URL` conforms to `Transferable` out of the box.
**When to use:** Sharing a single pre-existing file from disk.

```swift
// Source: SwiftUI documentation + verified community sources
// URL already conforms to Transferable — no custom type needed
ShareLink(item: scanItem.url) {
    Label("Export USDZ", systemImage: "square.and.arrow.up")
}
```

No async work needed. USDZ file already exists at `scanItem.url`.

### Pattern 2: Generated-File Share via ShareLink (EXP-02 OBJ, EXP-03 ZIP)

**What:** Generate a file async, then present ShareLink.
**When to use:** Output file must be built before sharing (OBJ conversion, ZIP creation).

```swift
// Source: SwiftUI ShareLink + async Task pattern
// In ExportViewModel (MainActor):
@MainActor
@Observable
final class ExportViewModel {
    private(set) var isExporting = false
    private(set) var exportedOBJZipURL: URL? = nil
    private(set) var exportError: ExportError? = nil

    func prepareOBJExport(modelURL: URL, sessionID: String) {
        isExporting = true
        exportedOBJZipURL = nil
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            do {
                let zipURL = try await ExportService.exportOBJ(
                    from: modelURL,
                    sessionID: sessionID
                )
                await MainActor.run {
                    self.exportedOBJZipURL = zipURL
                    self.isExporting = false
                }
            } catch {
                await MainActor.run {
                    self.exportError = ExportError(from: error)
                    self.isExporting = false
                }
            }
        }
    }
}

// In View — show ShareLink only when URL is ready:
if let url = viewModel.exportedOBJZipURL {
    ShareLink(item: url) {
        Label("Share OBJ", systemImage: "square.and.arrow.up")
    }
}
```

### Pattern 3: OBJ Conversion via MDLAsset (EXP-02 Core)

**What:** Load USDZ into `MDLAsset`, export to a temp directory as OBJ.
**When to use:** Converting existing USDZ to OBJ on-device.

```swift
// Source: ModelIO documentation, Apple Developer Forums thread/682202
// Confirmed: MDLAsset.canExportFileExtension("obj") returns true on iOS
import ModelIO

nonisolated static func convertToOBJ(usdzURL: URL, outputDirURL: URL) throws -> URL {
    // Verify OBJ export is supported on this device/iOS version
    guard MDLAsset.canExportFileExtension("obj") else {
        throw ExportError.formatNotSupported
    }

    let asset = MDLAsset(url: usdzURL)
    // loadTextures() ensures texture data is available for export
    asset.loadTextures()

    // Export to .obj file path inside output directory
    let objURL = outputDirURL.appendingPathComponent("model.obj")
    try asset.export(to: objURL)
    // Result: outputDirURL contains model.obj, model.mtl, texture files
    return outputDirURL  // zip the entire dir for sharing
}
```

**Key caveat:** OBJ export via MDLAsset produces a directory of files (`.obj` + `.mtl` + textures), NOT a single file. The share item must be the entire directory zipped. See Pattern 4.

### Pattern 4: ZIP Directory via NSFileCoordinator (EXP-03, and EXP-02 post-OBJ)

**What:** Native ZIP creation using `NSFileCoordinator` + `.forUploading` reading option.
**When to use:** Zipping a directory for sharing — raw HEIC captures or OBJ+textures folder.

```swift
// Source: Apple Developer Forums thread/681770, verified by multiple community sources
// NSFileCoordinator.ReadingOptions.forUploading: if URL is a directory, creates a ZIP snapshot
import Foundation

nonisolated static func zipDirectory(_ directoryURL: URL, to destinationURL: URL) throws {
    var coordinatorError: NSError?
    var zipError: Error?

    let coordinator = NSFileCoordinator()
    coordinator.coordinate(
        readingItemAt: directoryURL,
        options: .forUploading,
        error: &coordinatorError
    ) { zipURL in
        do {
            // zipURL is valid only inside this block — move immediately
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.moveItem(at: zipURL, to: destinationURL)
        } catch {
            zipError = error
        }
    }

    if let error = coordinatorError ?? zipError {
        throw error
    }
}
```

**Key limitation:** The resulting ZIP always contains a root directory with the original folder name (e.g., `Images/` inside the ZIP). This is acceptable for raw capture export (EXP-03) and OBJ export (EXP-02). Source: Apple Dev Forums confirmed "no mechanism to remove the top-level path entry without a third-party library."

### Pattern 5: Batch Export (EXP-04)

**What:** Prepare multiple export files async, then open a single share sheet with all items.
**When to use:** User selects "Export All" from GalleryView or ModelPreviewView.

```swift
// ShareLink supports items: array for batch sharing
// All Transferable items in the array are presented together in one share sheet
let urls: [URL] = [usdzURL, objZipURL, rawCapturesZipURL]
ShareLink(items: urls) {
    Label("Export All", systemImage: "square.and.arrow.up.on.square")
}
```

All three URLs must be prepared before the ShareLink is presented. The ViewModel prepares them async; the View shows a progress indicator while preparation runs, then renders the ShareLink button when ready.

### Anti-Patterns to Avoid

- **Blocking MainActor during OBJ conversion:** MDLAsset export is synchronous CPU-intensive work. It MUST run in `Task.detached` or `nonisolated` context, never on `@MainActor`.
- **Sharing a directory URL directly:** `ShareLink(item: directoryURL)` does not zip and share — it may fail or share an opaque bundle. Always zip first, share the `.zip` URL.
- **Presenting share sheet from a Button action directly with async work inside:** SwiftUI ShareLink is declarative — pre-compute the export URL first, then reveal the ShareLink once ready. Do not attempt to generate files inside a button action and simultaneously open a share sheet (no clean way to do this in SwiftUI).
- **Re-running PhotogrammetrySession for OBJ:** PhotogrammetrySession with a directory URL can output OBJ natively, but re-running the full photogrammetry pipeline just for OBJ format is extremely wasteful. Use MDLAsset post-conversion instead.
- **Ignoring `loadTextures()` call:** Skipping `asset.loadTextures()` before OBJ export results in an OBJ file with missing texture references. Always call it.

---

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| ZIP creation | Custom byte-level ZIP writer | `NSFileCoordinator` with `.forUploading` | Native system behavior, handles file coordination, no edge cases in compression |
| Share sheet UI | Custom UIViewControllerRepresentable wrapping UIActivityViewController | `ShareLink` | iOS 16+ native SwiftUI component, handles all edge cases |
| OBJ export pipeline | Custom 3D mesh serializer | `MDLAsset.export(to:)` | ModelIO handles OBJ/MTL spec details including material file generation |
| File type declarations | String-based UTI literals | `UniformTypeIdentifiers.UTType` | Type-safe, system-aware, respects inheritance hierarchy |
| Progress UI for async export | Custom ProgressView orchestration | Simple `@State var isExporting: Bool` + `.overlay(ProgressView())` | Sufficient for phase 5; export ops are seconds, not minutes |

**Key insight:** iOS has built-in ZIP support via NSFileCoordinator that most developers don't know about because it's documented only under "file coordination" rather than "compression." This eliminates the need for any third-party zip library.

---

## Common Pitfalls

### Pitfall 1: OBJ Export Produces a Folder, Not a Single File

**What goes wrong:** Developer writes `ShareLink(item: objURL)` where `objURL` points to a `.obj` file, missing the companion `.mtl` and texture files that `MDLAsset.export()` writes alongside it. The shared OBJ imports without materials.
**Why it happens:** OBJ is a multi-file format. MDLAsset writes `model.obj`, `model.mtl`, and texture images all into the same directory.
**How to avoid:** Export OBJ into a dedicated temp subdirectory, then ZIP the entire directory. Share the ZIP, not the `.obj` file.
**Warning signs:** Share sheet shows a single `.obj` file; recipient app reports missing textures on import.

### Pitfall 2: NSFileCoordinator ZIP Contains a Root Directory

**What goes wrong:** The resulting ZIP has structure `Images/photo001.heic` instead of `photo001.heic` at root. Some tools expect flat ZIP.
**Why it happens:** `.forUploading` always wraps the directory contents with the source directory name.
**How to avoid:** Document this behavior in the UI (e.g., "photos delivered as `CaptureImages.zip` containing an `Images/` folder"). No workaround without third-party library.
**Warning signs:** User imports ZIP on Mac and finds an extra folder level.

### Pitfall 3: ShareLink Presented Before Export URL is Ready

**What goes wrong:** `ShareLink(item: url)` where `url` is nil/wrong at render time — share sheet opens with empty content.
**Why it happens:** Async export completes after SwiftUI re-render that already evaluated the ShareLink binding.
**How to avoid:** Use `if let exportURL = viewModel.exportedURL { ShareLink(item: exportURL) }` — ShareLink only renders when URL is non-nil. Show a ProgressView as fallback.

### Pitfall 4: Running OBJ Conversion on MainActor

**What goes wrong:** UI freezes for several seconds while `MDLAsset(url:)` and `asset.export(to:)` run synchronously on the main thread.
**Why it happens:** `MDLAsset` operations are synchronous and CPU-intensive.
**How to avoid:** All MDLAsset work must be in `Task.detached` or a `nonisolated` function. The project already follows this pattern in `ReconstructionViewModel.runPhotogrammetry`.
**Warning signs:** SwiftUI animations stutter, share sheet presentation is delayed.

### Pitfall 5: MDLAsset Cannot Export USDZ (Round-trip Issue)

**What goes wrong:** Developer tries `asset.export(to: usdzURL)` — fails silently or returns false.
**Why it happens:** `MDLAsset.canExportFileExtension("usdz")` returns `false` on iOS. MDLAsset can IMPORT USDZ but CANNOT export it back as USDZ.
**How to avoid:** For USDZ sharing, use the original file from `Documents/Models/`. Never round-trip USDZ through ModelIO. Only use MDLAsset for USDZ→OBJ conversion.

### Pitfall 6: Temp Files Not Cleaned Up After Export

**What goes wrong:** Each export creates temp OBJ directories and ZIP files in `tmp/` that accumulate and consume storage.
**Why it happens:** Export generates temp files but export completion is async and there's no obvious cleanup point.
**How to avoid:** ExportService should write exports to a designated `Documents/Exports/{sessionID}/` subdirectory (not `tmp/`), and ExportViewModel should clean up old exports when starting new ones. Alternatively use `FileManager.default.temporaryDirectory` and accept OS cleanup on memory pressure.

---

## Code Examples

Verified patterns from official sources and cross-referenced community sources:

### USDZ Share (EXP-01)

```swift
// Source: SwiftUI documentation - URL conforms to Transferable natively
// In ModelPreviewView toolbar:
ToolbarItem(placement: .navigationBarTrailing) {
    ShareLink(item: modelURL) {
        Label("Export USDZ", systemImage: "square.and.arrow.up")
    }
}
```

### OBJ Export via MDLAsset

```swift
// Source: ModelIO documentation + Apple Dev Forums thread/682202
// Confirmed: canExportFileExtension("obj") = true on iOS
import ModelIO

nonisolated func exportOBJ(from usdzURL: URL, to outputDir: URL) throws {
    try FileManager.default.createDirectory(
        at: outputDir,
        withIntermediateDirectories: true
    )
    let asset = MDLAsset(url: usdzURL)
    asset.loadTextures()
    let objURL = outputDir.appendingPathComponent("model.obj")
    guard MDLAsset.canExportFileExtension("obj") else {
        throw ExportError.formatNotSupported
    }
    try asset.export(to: objURL)
    // outputDir now contains: model.obj, model.mtl, textures/...
}
```

### ZIP a Directory (EXP-03, also needed for EXP-02)

```swift
// Source: NSFileCoordinator.ReadingOptions.forUploading documentation
// Behavior verified in multiple community sources (recoursive.com, github gist algal/2880f79)
import Foundation

nonisolated func zipDirectory(at sourceDir: URL, to destinationZip: URL) throws {
    var coordinatorError: NSError?
    var moveError: Error?

    let coordinator = NSFileCoordinator()
    coordinator.coordinate(
        readingItemAt: sourceDir,
        options: .forUploading,
        error: &coordinatorError
    ) { zipURL in
        do {
            if FileManager.default.fileExists(atPath: destinationZip.path) {
                try FileManager.default.removeItem(at: destinationZip)
            }
            try FileManager.default.moveItem(at: zipURL, to: destinationZip)
        } catch {
            moveError = error
        }
    }

    if let err = coordinatorError { throw err }
    if let err = moveError { throw err }
}
```

### Batch Share (EXP-04)

```swift
// Source: SwiftUI ShareLink(items:) initializer - confirmed in community docs
// All URLs share via a single share sheet presentation
ShareLink(items: [usdzURL, objZipURL, rawCapturesZipURL]) {
    Label("Export All Formats", systemImage: "square.and.arrow.up.on.square")
}
```

### UTType Identifiers

```swift
// Source: UniformTypeIdentifiers documentation
import UniformTypeIdentifiers

// USDZ: built-in type
let usdzType = UTType.usdz           // "com.pixar.universal-scene-description-package"

// OBJ: no built-in UTType constant for "obj" in UniformTypeIdentifiers
// Use extension-based lookup:
let objType = UTType(filenameExtension: "obj")  // resolves to public.geometry-definition-format

// ZIP: built-in type
let zipType = UTType.zip             // "public.zip-archive"
```

---

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| `UIActivityViewController` + `UIViewControllerRepresentable` wrapper | `ShareLink` (SwiftUI native) | iOS 16 / WWDC22 | No UIKit glue code needed |
| `SSZipArchive` / `ZipArchive` (CocoaPods) for zip | `NSFileCoordinator` + `.forUploading` | Available since iOS 9, widely known since ~2019 | No third-party dependency needed |
| `UIDocumentInteractionController` for file export | `fileExporter` modifier | iOS 14 | Better SwiftUI integration — but ShareSheet is more user-friendly than "save to files" for this use case |

**Deprecated/outdated:**
- `UIActivityViewController` direct UIKit usage in SwiftUI: Replaced by `ShareLink` — still works but is the old pattern.
- `SSZipArchive`/`ZipArchive`: Third-party; project constraint forbids. NSFileCoordinator is the zero-dependency alternative.

---

## Open Questions

1. **OBJ texture quality after MDLAsset round-trip**
   - What we know: `MDLAsset.canExportFileExtension("obj")` returns `true` on iOS. Export writes `.obj` + `.mtl` + textures.
   - What's unclear: Whether PhotogrammetrySession's USDZ output (with PBR materials) survives MDLAsset round-trip with acceptable texture fidelity. PBR materials may not map cleanly to OBJ's Phong material model.
   - Recommendation: Plan EXP-02 with a note that OBJ quality is "best effort" — match what other apps do. If quality is truly poor, the share item can include a README note. This is a known limitation of the OBJ format itself vs. USDZ.

2. **ScanItem model — does it store imagesFolderURL?**
   - What we know: `ScanItem` currently only has `id`, `url` (USDZ), `name`, `captureDate`. It does NOT store `imagesFolderURL`.
   - What's unclear: Can the raw captures folder be reliably located from the session ID?
   - Recommendation: `CaptureFolderManager` constructs the path as `Documents/Captures/{sessionID}/Images/`. Since `ScanItem.id == sessionID`, we can reconstruct the images URL as `Documents/Captures/{id}/Images/` at export time. If the folder doesn't exist (captures were cleaned up after reconstruction), show an appropriate error.

3. **Batch export UX location**
   - What we know: Both `ModelPreviewView` (single scan, toolbar) and `GalleryView` (multi-scan, context menu) are anchor points.
   - What's unclear: Whether EXP-04 means "export one scan in multiple formats" or "export multiple scans".
   - Recommendation: Reading the success criteria ("from single scan"), EXP-04 means one scan exported simultaneously to USDZ + OBJ + raw ZIP. Anchor in `ModelPreviewView` toolbar as an "Export..." menu. GalleryView context menu can offer the same.

---

## Sources

### Primary (HIGH confidence)

- Apple Developer Documentation: `MDLAsset.canExportFileExtension(_:)` — https://developer.apple.com/documentation/modelio/mdlasset/1391708-canexportfileextension
- Apple Developer Documentation: `NSFileCoordinator.ReadingOptions.forUploading` — https://developer.apple.com/documentation/foundation/nsfilecoordinator/readingoptions/1407589-foruploading
- Apple Developer Documentation: `UTType.usdz` — https://developer.apple.com/documentation/uniformtypeidentifiers/uttype-swift.struct/usdz
- Apple Developer Documentation: `PhotogrammetrySession.Request.modelFile(url:detail:geometry:)` — https://developer.apple.com/documentation/realitykit/photogrammetrysession/request/modelfile(url:detail:geometry:)

### Secondary (MEDIUM confidence)

- Recoursive.com: "Create a zip file on iOS using Swift without 3rd party dependencies" (2021) — NSFileCoordinator pattern verified by Apple Dev Forums and multiple community sources: https://recoursive.com/2021/02/25/create_zip_archive_using_only_foundation/
- GitHub Gist (algal): "Zip files on iOS without external libraries" — practical implementation of NSFileCoordinator zip: https://gist.github.com/algal/2880f79061197cc54d918631f252cd75
- Apple Developer Forums thread/682202: "How to export an .obj file instead of .usdz?" — discusses MDLAsset OBJ export on iOS: https://developer.apple.com/forums/thread/682202
- CreateWithSwift.com: "Using the share sheet to share content in a SwiftUI app" — ShareLink + Transferable patterns: https://www.createwithswift.com/using-the-share-sheet-to-share-content-in-a-swiftui-app/

### Tertiary (LOW confidence — flag for validation)

- Community reports that `MDLAsset.canExportFileExtension("obj")` returns `true` on iOS (multiple forum posts, not officially documented in a single authoritative location). **Validate on device before finalizing EXP-02.**
- OBJ texture fidelity after MDLAsset round-trip from PhotogrammetrySession USDZ — no authoritative source found. Assume "best effort" quality. **Validate on device.**

---

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH — all APIs are official Apple frameworks, confirmed available on iOS 18
- Architecture: HIGH — ShareLink and MDLAsset patterns well-documented; NSFileCoordinator zip pattern verified by multiple sources
- OBJ export quality: LOW — behavior confirmed available, quality outcome unverified without device test
- Pitfalls: HIGH — derived from documented API behavior and project-specific architecture analysis

**Research date:** 2026-02-18
**Valid until:** 2026-04-18 (stable Apple framework APIs, no fast-moving ecosystem)
