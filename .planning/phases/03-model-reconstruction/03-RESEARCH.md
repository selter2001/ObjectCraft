# Phase 3: Model Reconstruction - Research

**Researched:** 2026-02-18
**Domain:** iOS PhotogrammetrySession, RealityKit, Swift 6 concurrency
**Confidence:** HIGH (SDK interface verified directly from Xcode iOS SDK)

## Summary

Phase 3 implements on-device 3D model reconstruction from the captured image folder produced by Phase 2. The core API is `PhotogrammetrySession` (from `RealityFoundation`, imported via `import RealityKit`), which is available on iOS 17+ and works identically on iOS and macOS with one critical platform difference: **on iOS, only `.reduced` detail level is available**. The `.preview`, `.medium`, `.full`, `.raw`, and `.custom` detail levels are all marked `@available(iOS, unavailable)` in the SDK.

This has a direct impact on the Phase 3 requirements (RECON-04): the requirement says "`.preview` or `.reduced`" but `.preview` is macOS-only. On iOS the only quality choice is `.reduced`. This means the quality picker UI must be redesigned — the planner needs to decide whether RECON-04 is reconsidered as a single fixed quality or whether an alternative approach to quality variation is offered (e.g., none for now, since there is no iOS alternative to expose).

Progress monitoring is available through two output cases: `requestProgress` (fraction 0.0–1.0) and `requestProgressInfo` (adds `estimatedRemainingTime: TimeInterval?` and `processingStage`). Both are available on iOS 17+. The `PhotogrammetrySession` is a regular class with no actor annotation — it must be created and iterated outside of `@MainActor` context (i.e., using `Task.detached` or a nonisolated async function) since it blocks the calling thread during `process()` and the output async sequence drives reconstruction internally.

**Primary recommendation:** Create a `ReconstructionViewModel` (`@Observable`, `@MainActor`) that launches a `Task.detached` to run `PhotogrammetrySession`, publishes progress/stage updates back to the main actor, saves the USDZ to `Documents/Models/`, and navigates to the completed view on success.

## Standard Stack

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| RealityKit (RealityFoundation) | iOS 17+ | PhotogrammetrySession — on-device 3D reconstruction | Apple's only public API for on-device photogrammetry on iOS |
| SwiftUI | iOS 17+ | Progress views, quality picker, result display | Project standard; no third-party UI |
| Foundation / FileManager | iOS 17+ | Reading Images/ folder, writing Models/ folder | Standard file I/O |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| Model3D (RealityKit) | iOS 18+ | Preview reconstructed USDZ in-app | Post-reconstruction preview (decided in prior decisions) |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| PhotogrammetrySession (on-device) | Cloud photogrammetry service | Cloud adds network dependency, cost, user data concerns; project aims for pure Apple framework |
| `Task.detached` for reconstruction | `Task { }` from `@MainActor` | Regular `Task { }` inherits MainActor isolation in a `@MainActor` class, which blocks the main thread; `Task.detached` runs on cooperative thread pool |

**Installation:**
No third-party dependencies — all frameworks are Apple-native.

## Architecture Patterns

### Recommended Project Structure
```
ObjectCraft/
├── Features/
│   ├── Scanning/            # Phase 2 (existing)
│   └── Reconstruction/      # Phase 3 (new)
│       ├── ViewModels/
│       │   └── ReconstructionViewModel.swift   # @Observable, @MainActor
│       ├── Views/
│       │   └── ReconstructionView.swift         # Progress + result UI
│       └── Models/
│           └── ReconstructionError.swift        # Typed error enum
├── Core/
│   └── Services/
│       └── CaptureFolderManager.swift           # Already has imagesURL (existing)
```

The `Models/` output directory for USDZ files should live at `Documents/Models/` (separate from `Captures/{id}/` which is for raw images).

### Pattern 1: PhotogrammetrySession Lifecycle

**What:** PhotogrammetrySession is initialized with the `imagesURL` folder from `CaptureFolderManager`, then `process(requests:)` triggers reconstruction. The output `AsyncSequence` drives all progress and completion events.

**Critical:** `PhotogrammetrySession` is NOT actor-isolated. It must be constructed and iterated on a background thread. In a `@MainActor` ViewModel, wrap reconstruction in `Task.detached { }` and post results back via `await MainActor.run { }`.

**Example:**
```swift
// Source: iOS SDK arm64e-apple-ios.swiftinterface (verified)
// PhotogrammetrySession has no actor annotation — runs on background thread

@MainActor
@Observable
final class ReconstructionViewModel {
    private(set) var progress: Double = 0.0
    private(set) var estimatedTimeRemaining: TimeInterval? = nil
    private(set) var processingStage: String? = nil
    private(set) var state: ReconstructionState = .idle
    private(set) var outputModelURL: URL? = nil
    private(set) var error: ReconstructionError? = nil

    private var reconstructionTask: Task<Void, Never>?

    func startReconstruction(imagesURL: URL, outputURL: URL) {
        state = .running
        reconstructionTask = Task.detached(priority: .userInitiated) { [weak self] in
            await self?.runPhotogrammetry(imagesURL: imagesURL, outputURL: outputURL)
        }
    }

    func cancel() {
        reconstructionTask?.cancel()
        state = .idle
    }

    private func runPhotogrammetry(imagesURL: URL, outputURL: URL) async {
        do {
            var config = PhotogrammetrySession.Configuration()
            config.checkpointDirectory = imagesURL
                .deletingLastPathComponent()
                .appendingPathComponent("Snapshots")
            config.sampleOrdering = .sequential   // Images/ captured in order

            let session = try PhotogrammetrySession(
                input: imagesURL,
                configuration: config
            )

            try session.process(requests: [
                .modelFile(url: outputURL, detail: .reduced)
            ])

            for try await output in session.outputs {
                guard !Task.isCancelled else { break }
                switch output {
                case .requestProgress(_, fractionComplete: let fraction):
                    await MainActor.run { self.progress = fraction }

                case .requestProgressInfo(_, let info):
                    await MainActor.run {
                        self.estimatedTimeRemaining = info.estimatedRemainingTime
                        self.processingStage = info.processingStage.map { String(describing: $0) }
                    }

                case .requestComplete(_, let result):
                    if case .modelFile(let url) = result {
                        await MainActor.run {
                            self.outputModelURL = url
                        }
                    }

                case .processingComplete:
                    await MainActor.run { self.state = .completed }

                case .requestError(_, let error):
                    await MainActor.run {
                        self.error = .reconstructionFailed(error.localizedDescription)
                        self.state = .failed
                    }

                case .invalidSample(_, let reason):
                    // Log diagnostic — session may still succeed
                    print("[Reconstruction] Invalid sample: \(reason)")

                case .skippedSample(let id):
                    print("[Reconstruction] Skipped sample: \(id)")

                case .stitchingIncomplete:
                    // Warning: final model may have coverage gaps
                    print("[Reconstruction] Stitching incomplete — fewer images or poor overlap")

                case .processingCancelled:
                    await MainActor.run { self.state = .idle }

                default:
                    break
                }
            }
        } catch let e as PhotogrammetrySession.Error {
            await MainActor.run {
                self.error = ReconstructionError(from: e)
                self.state = .failed
            }
        } catch {
            await MainActor.run {
                self.error = .reconstructionFailed(error.localizedDescription)
                self.state = .failed
            }
        }
    }
}
```

### Pattern 2: Device Capability Check

**What:** Check `PhotogrammetrySession.isSupported` before presenting reconstruction UI. This is separate from `ObjectCaptureSession.isSupported`.

**Note on device scope:** `PhotogrammetrySession.isSupported` (iOS 17+) is broader than `ObjectCaptureSession.isSupported`. Reconstruction may be supported on non-LiDAR devices (A14+), even though capture requires LiDAR. Since this app always captures with `ObjectCaptureSession`, reconstruction will always have LiDAR-captured images as input. Still, check `PhotogrammetrySession.isSupported` defensively.

```swift
// Source: iOS SDK arm64e-apple-ios.swiftinterface line 14072
// @available(iOS 17.0, macOS 13.0, macCatalyst 16.0, *)
guard PhotogrammetrySession.isSupported else {
    // Should not happen in practice since app already required LiDAR for capture
    throw ReconstructionError.notSupported
}
```

### Pattern 3: Output File Location

**What:** Save USDZ to `Documents/Models/` using a unique filename derived from the capture session ID.

```swift
// Source: FileManager pattern (standard iOS file management)
func outputURL(for sessionID: String) throws -> URL {
    let documentsDir = FileManager.default.urls(
        for: .documentDirectory, in: .userDomainMask
    )[0]
    let modelsDir = documentsDir.appendingPathComponent("Models", isDirectory: true)
    try FileManager.default.createDirectory(
        at: modelsDir,
        withIntermediateDirectories: true
    )
    return modelsDir.appendingPathComponent("\(sessionID).usdz")
}
```

### Pattern 4: ProcessingStage Display

**What:** The `requestProgressInfo` case provides a `processingStage` enum for displaying human-readable progress to the user (beyond just a percentage).

```swift
// Source: iOS SDK (verified). ProcessingStage cases available on iOS 17+:
// .preProcessing, .imageAlignment, .pointCloudGeneration,
// .meshGeneration, .textureMapping, .optimization
extension PhotogrammetrySession.Output.ProcessingStage {
    var displayName: String {
        switch self {
        case .preProcessing:        return "Pre-processing images..."
        case .imageAlignment:       return "Aligning images..."
        case .pointCloudGeneration: return "Generating point cloud..."
        case .meshGeneration:       return "Building mesh..."
        case .textureMapping:       return "Applying textures..."
        case .optimization:         return "Optimizing model..."
        @unknown default:           return "Processing..."
        }
    }
}
```

### Anti-Patterns to Avoid

- **Running PhotogrammetrySession on @MainActor:** The session's output iteration blocks the calling context. Creating it in a `Task { }` from a `@MainActor` function will starve the main thread.
- **Calling `process()` from background then iterating on MainActor:** The sequence must be iterated on the same context that called `process()`.
- **Offering `.preview` quality to users:** `.preview` is `@available(iOS, unavailable)` — this will crash or fail to compile with strict concurrency.
- **Assuming reconstruction succeeds silently:** Always handle `requestError` AND top-level `catch` — reconstruction can fail both ways.
- **Forgetting to create Models/ directory before passing URL:** `process()` throws if the parent directory does not exist.
- **Not checking `PhotogrammetrySession.isSupported`:** Session initializer will throw if unsupported device.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| 3D mesh generation from images | Custom photogrammetry pipeline | PhotogrammetrySession | Multi-GPU algorithm, 100k+ lines of Apple-internal ML code |
| Progress estimation | Manual image count / elapsed time heuristic | `requestProgressInfo.estimatedRemainingTime` | Session has internal cost model per processing stage |
| Processing stage display | Timer-based guesses | `requestProgressInfo.processingStage` | API provides 6 distinct stages with accurate reporting |
| USDZ format writing | Custom USD serialization | `modelFile(url:detail:)` request | USD serialization is complex; Apple handles texture packing, LODs |

**Key insight:** PhotogrammetrySession is heavily ML-accelerated internally. There is no public API to tweak mesh density, texture resolution, or image count thresholds on iOS. The only control is `Configuration` (sampleOrdering, featureSensitivity, isObjectMaskingEnabled, checkpointDirectory).

## Common Pitfalls

### Pitfall 1: Offering `.preview` Quality on iOS
**What goes wrong:** Code compiles if you only check with Xcode's macOS SDK, but fails at runtime on device or during iOS-targeted compilation because `Detail.preview` is `@available(iOS, unavailable)`.
**Why it happens:** The macOS SDK exposes `.preview`, `.medium`, `.full`, `.raw`, `.custom`. The iOS SDK only exposes `.reduced`. The Phase 3 requirements (RECON-04) incorrectly list `.preview` as a valid iOS option.
**How to avoid:** Only offer `.reduced` for iOS reconstruction. If the requirement must offer a quality choice, the UI could label it "Standard Quality" without exposing the enum value, reserving higher quality for a future Mac Catalyst or handoff flow.
**Warning signs:** `'preview' is unavailable in iOS` compile error when targeting iPhone device.

### Pitfall 2: Running Reconstruction on MainActor
**What goes wrong:** UI freezes during reconstruction. With Swift 6 strict concurrency, you also get actor isolation warnings.
**Why it happens:** `PhotogrammetrySession` has no actor annotation (it's a plain class). In a `@MainActor`-annotated ViewModel, using `Task { }` inherits MainActor isolation. The output async sequence iteration then runs on the main thread.
**How to avoid:** Use `Task.detached(priority: .userInitiated)` for the reconstruction task. Post UI updates back via `await MainActor.run { }`.
**Warning signs:** UI is unresponsive for the entire reconstruction duration (5–15 minutes on device).

### Pitfall 3: Missing `requestError` vs Session-Level `catch` Distinction
**What goes wrong:** App shows "success" even though model was not produced, because `processingComplete` fires even when requests errored.
**Why it happens:** `processingComplete` means the session finished processing all inputs — it does NOT mean all requests succeeded. A request that fails emits `requestError` then `processingComplete`.
**How to avoid:** Track a `requestSucceeded: Bool` flag. Only transition to `.completed` state when both `requestComplete` was received AND `processingComplete` fired.
**Warning signs:** `outputModelURL` is nil but app still navigates to success screen.

### Pitfall 4: `invalidSample` and `skippedSample` Not Tracked
**What goes wrong:** Reconstruction fails with no clear reason, or produces a degraded model without informing the user.
**Why it happens:** Images that fail feature detection are silently skipped (emitting `invalidSample`/`skippedSample`). If too many are skipped, reconstruction may produce poor results or fail.
**How to avoid:** Count `invalidSample` and `skippedSample` outputs. If the ratio of skipped/total exceeds ~20%, warn the user that some images were unusable and suggest re-capturing.
**Warning signs:** `stitchingIncomplete` output, or model has missing geometry on some sides.

### Pitfall 5: `checkpointDirectory` Reuse Across Sessions
**What goes wrong:** Second reconstruction picks up stale checkpoint data from a previous run, causing `invalidImages` error or garbled output.
**Why it happens:** `configuration.checkpointDirectory` is used for resume checkpointing. If the same `Snapshots/` folder is reused from a different capture session, its checkpoint data is incompatible.
**How to avoid:** Always use the Snapshots/ directory co-located with the current session's Images/ folder (unique per session UUID from `CaptureFolderManager`). Never share checkpoint directories across sessions.
**Warning signs:** `PhotogrammetrySession.Error.invalidImages` thrown immediately on `process()` call.

### Pitfall 6: Not Handling `PhotogrammetrySession.Error.insufficientStorage`
**What goes wrong:** App crashes or hangs when device storage is nearly full during reconstruction.
**Why it happens:** Reconstruction writes intermediate files (point cloud, mesh, textures) before the final USDZ. On a 64GB device with many captures, this can exhaust storage.
**How to avoid:** Catch `PhotogrammetrySession.Error.insufficientStorage(requiredBytes:)` explicitly and show a user-friendly message including how many MB/GB are needed.
**Warning signs:** `PhotogrammetrySession.Error.insufficientStorage(requiredBytes: 3221225472)` (example: 3GB).

### Pitfall 7: `sampleOrdering` Mismatch
**What goes wrong:** Reconstruction is slower or produces lower quality than expected.
**Why it happens:** `ObjectCaptureSession` captures images sequentially (each frame is adjacent to the previous). Using `.unordered` ordering makes the session work harder to correlate images.
**How to avoid:** Set `configuration.sampleOrdering = .sequential` when the input images came from `ObjectCaptureSession` (which captures in order).
**Warning signs:** Reconstruction takes significantly longer than expected, or point cloud shows misalignment artifacts.

## Code Examples

Verified patterns from the iOS SDK and official sources:

### Full PhotogrammetrySession Output Enum (iOS SDK verified)

```swift
// Source: RealityFoundation.swiftinterface arm64e-apple-ios
// All Output cases available on iOS:
switch output {
case .inputComplete:
    // All input images loaded — processing begins
case .requestProgress(let request, fractionComplete: let fraction):
    // fraction: Double 0.0 ... 1.0
case .requestProgressInfo(let request, let info):
    // info.estimatedRemainingTime: TimeInterval? (seconds, may be nil early)
    // info.processingStage: ProcessingStage? (.preProcessing, .imageAlignment,
    //   .pointCloudGeneration, .meshGeneration, .textureMapping, .optimization)
case .requestComplete(let request, let result):
    // result: .modelFile(URL) or .modelEntity(ModelEntity) or .bounds(BoundingBox)
case .requestError(let request, let error):
    // error: any Swift.Error — cast to PhotogrammetrySession.Error for known cases
case .processingComplete:
    // All requests finished (may have errored individually)
case .processingCancelled:
    // session.cancel() was called
case .invalidSample(id: let id, reason: let reason):
    // Image at index `id` could not be used; reason is a human-readable String
case .skippedSample(id: let id):
    // Image at index `id` was intentionally skipped (duplicate, low quality)
case .automaticDownsampling:
    // Session reduced image resolution to fit memory limits
case .stitchingIncomplete:
    // Coverage gaps detected — model may have missing patches
@unknown default:
    break
}
```

### PhotogrammetrySession.Error Enum (iOS SDK verified)

```swift
// Source: RealityFoundation.swiftinterface arm64e-apple-ios
// Only these three cases exist on iOS:
catch let e as PhotogrammetrySession.Error {
    switch e {
    case .invalidImages(let url):
        // Input directory is missing, empty, or contains incompatible checkpoints
        // url: the images directory URL
    case .invalidOutput(let url):
        // Output URL is invalid or parent directory doesn't exist
        // url: the requested output URL
    case .insufficientStorage(requiredBytes: let bytes):
        // Not enough disk space; bytes is Int64 (bytes needed)
    }
}
```

### ReconstructionError (typed error for app layer)

```swift
// Pattern: typed error mapping PhotogrammetrySession.Error to user-facing strings
enum ReconstructionError: LocalizedError, Sendable {
    case notSupported
    case invalidImageDirectory
    case invalidOutputPath
    case insufficientStorage(requiredMB: Int)
    case reconstructionFailed(String)
    case cancelled

    init(from sessionError: PhotogrammetrySession.Error) {
        switch sessionError {
        case .invalidImages:
            self = .invalidImageDirectory
        case .invalidOutput:
            self = .invalidOutputPath
        case .insufficientStorage(requiredBytes: let bytes):
            self = .insufficientStorage(requiredMB: Int(bytes / 1_048_576))
        }
    }

    var errorDescription: String? {
        switch self {
        case .notSupported:
            return "3D reconstruction is not supported on this device."
        case .invalidImageDirectory:
            return "Could not find the captured images. Please try capturing again."
        case .invalidOutputPath:
            return "Could not save the 3D model. Please check available storage."
        case .insufficientStorage(let mb):
            return "Not enough storage space. Reconstruction needs approximately \(mb)MB free."
        case .reconstructionFailed(let details):
            return "Reconstruction failed: \(details)"
        case .cancelled:
            return "Reconstruction was cancelled."
        }
    }
}
```

### Configuration for iOS Capture Input

```swift
// Source: WWDC23 10191 + iOS SDK verification
var config = PhotogrammetrySession.Configuration()
// Sequential because ObjectCaptureSession captures frames in order
config.sampleOrdering = .sequential
// Normal sensitivity is sufficient for LiDAR-captured images
config.featureSensitivity = .normal
// Reuse the Snapshots/ directory from the capture session for checkpointing
config.checkpointDirectory = captureFolderManager.snapshotsURL
// Object masking uses the session's bounding box data to exclude background
config.isObjectMaskingEnabled = true

let session = try PhotogrammetrySession(
    input: captureFolderManager.imagesURL,
    configuration: config
)
try session.process(requests: [
    .modelFile(url: outputURL, detail: .reduced)  // .reduced is the ONLY option on iOS
])
```

### Progress View Pattern (SwiftUI)

```swift
// Pattern: display stage + percentage + ETA
struct ReconstructionProgressView: View {
    @State var viewModel: ReconstructionViewModel

    var body: some View {
        VStack(spacing: 16) {
            if let stage = viewModel.processingStage {
                Text(stage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: viewModel.progress)
                .progressViewStyle(.linear)

            HStack {
                Text("\(Int(viewModel.progress * 100))%")
                    .font(.title3.monospacedDigit())
                Spacer()
                if let remaining = viewModel.estimatedTimeRemaining {
                    Text(Duration.seconds(remaining), format: .units(allowed: [.minutes, .seconds]))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Button("Cancel") {
                viewModel.cancel()
            }
            .buttonStyle(.bordered)
        }
        .padding()
    }
}
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Mac-only reconstruction | iOS on-device reconstruction (`.reduced`) | iOS 17 / WWDC23 | Enables fully on-device workflow without Mac |
| Manual progress polling | `requestProgressInfo` with ETA + stage | iOS 17 / WWDC23 | Built-in time estimate; no custom math needed |
| Callback-based completion | Async output sequence (`for try await`) | iOS 17 | Clean Swift concurrency integration |
| ObservableObject + @Published | @Observable macro (iOS 17 / Swift 5.9) | 2023 | Cleaner, automatic observation, less boilerplate |

**Deprecated/outdated:**
- Running PhotogrammetrySession synchronously: Always async via `outputs` sequence since iOS 17
- Manual image stitching code: PhotogrammetrySession handles everything internally; no public hook into algorithm
- Checking `ARWorldTrackingConfiguration.supportsSceneReconstruction` for reconstruction support: Use `PhotogrammetrySession.isSupported` directly

## Open Questions

1. **RECON-04 quality picker: what does the planner offer since `.preview` is iOS-unavailable?**
   - What we know: iOS SDK exposes only `.reduced` in the `Detail` enum. `.preview` is `@available(iOS, unavailable)`.
   - What's unclear: Do the requirements need updating, or should the picker be removed/scoped to future Mac Catalyst build?
   - Recommendation: Mark RECON-04 as "implemented as fixed `.reduced` quality on iOS" — the requirement text is wrong. The UI should not show a picker with non-functional options. If a picker is still desired, label it "Standard" (only option) with a note "Higher quality available on Mac."

2. **Reconstruction duration on current iOS hardware**
   - What we know: WWDC23 demo showed "a few minutes" for a typical object. Depends heavily on image count and device chip.
   - What's unclear: Exact time for A16/A17 chips with typical 100-200 image captures.
   - Recommendation: Always show a cancellable progress view. Never assume < 1 minute. Test on physical device with actual capture data.

3. **`stitchingIncomplete` — threshold for user warning**
   - What we know: The output case indicates the model has coverage gaps.
   - What's unclear: Is it always delivered before `processingComplete`? Does it prevent `requestComplete`?
   - Recommendation: When `stitchingIncomplete` fires, show a non-blocking warning: "Some areas couldn't be reconstructed. Try scanning from more angles next time."

4. **Handoff from CaptureViewModel to ReconstructionViewModel**
   - What we know: Phase 2's `GuidedCaptureView` calls `viewModel.resetSession()` on "Done" and dismisses.
   - What's unclear: How does the capture folder URL (`captureFolderManager.imagesURL`) get passed to the reconstruction screen?
   - Recommendation: After capture completion, pass the `CaptureFolderManager` (already `Sendable`) to `ReconstructionViewModel` before navigating. Or store `captureFolder` in a shared app-level state (e.g., a `@Observable AppState`).

## Sources

### Primary (HIGH confidence — verified from iOS SDK swiftinterface)
- `/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk/System/Library/Frameworks/RealityFoundation.framework/Modules/RealityFoundation.swiftmodule/arm64e-apple-ios.swiftinterface` — PhotogrammetrySession full class definition, Error enum, Output enum, Detail enum, Configuration struct
- `/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/System/Library/Frameworks/RealityFoundation.framework/Versions/A/Modules/RealityFoundation.swiftmodule/arm64e-apple-macos.swiftinterface` — macOS Detail enum showing `@available(iOS, unavailable)` on preview/medium/full/raw/custom

### Secondary (MEDIUM confidence — Apple official video/doc content)
- [WWDC23-10191: Meet Object Capture for iOS](https://developer.apple.com/videos/play/wwdc2023/10191/) — iOS PhotogrammetrySession workflow, checkpointDirectory usage, USDZ output
- [WWDC24-10107: Discover area mode for Object Capture](https://developer.apple.com/videos/play/wwdc2024/10107/) — New 2024 features (area mode, custom detail on Mac, data loading API); iOS changes minimal
- [Apple Developer: PhotogrammetrySession.Output.ProgressInfo](https://developer.apple.com/documentation/realitykit/photogrammetrysession/output/progressinfo) — estimatedRemainingTime, processingStage confirmed

### Tertiary (MEDIUM confidence — cross-verified with SDK)
- [it-jim.com: 3D Reconstruction on iOS](https://www.it-jim.com/blog/3d-reconstruction-on-ios/) — Configuration properties, request types
- [swiftrocks.com: Creating 3D models with RealityKit](https://swiftrocks.com/creating-3d-models-out-of-anything-with-realitykit-in-swift) — basic session pattern

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH — Verified directly from iOS SDK swiftinterface
- Architecture (Task.detached pattern): HIGH — PhotogrammetrySession has no actor isolation, Swift 6 strict concurrency requires background execution
- Detail level availability: HIGH — SDK explicitly marks `.preview`/`.medium`/`.full`/`.raw`/`.custom` as `@available(iOS, unavailable)`
- Error enum cases: HIGH — Verified from SDK (`invalidImages`, `invalidOutput`, `insufficientStorage` — only 3 cases on iOS)
- Output cases: HIGH — All 10 output cases verified from SDK
- Pitfalls: MEDIUM — Most derived from SDK analysis; runtime behavior on device not personally tested for all edge cases

**Research date:** 2026-02-18
**Valid until:** 2026-03-18 (30 days — stable APIs, but WWDC26 may introduce changes)

**Critical planner note:**
- RECON-04 as written ("`.preview` or `.reduced`") is technically incorrect for iOS. `.preview` is iOS-unavailable. The planner must resolve this before creating tasks: either drop the quality picker entirely (simplest), or scope it to future Mac Catalyst with a "Standard Quality" single option for iOS.
- The `checkpointDirectory` in `PhotogrammetrySession.Configuration` should point to the existing `Snapshots/` folder from `CaptureFolderManager` — the same one used during capture with `ObjectCaptureSession.Configuration.checkpointDirectory`. This enables faster reconstruction if the session is interrupted.
