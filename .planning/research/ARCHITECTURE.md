# Architecture Research

**Domain:** iOS 3D Object Scanning with Object Capture
**Researched:** 2026-02-13
**Confidence:** HIGH

## Standard Architecture

### System Overview

```
┌─────────────────────────────────────────────────────────────────┐
│                          UI Layer                               │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐          │
│  │   Capture    │  │   Gallery    │  │   Preview    │          │
│  │     View     │  │     View     │  │     View     │          │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘          │
│         │                 │                 │                   │
├─────────┼─────────────────┼─────────────────┼───────────────────┤
│                       ViewModel Layer                           │
│  ┌──────┴───────┐  ┌──────┴───────┐  ┌──────┴───────┐          │
│  │   Capture    │  │   Gallery    │  │   Preview    │          │
│  │  ViewModel   │  │  ViewModel   │  │  ViewModel   │          │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘          │
│         │                 │                 │                   │
├─────────┼─────────────────┼─────────────────┼───────────────────┤
│                       Session Layer                             │
│  ┌──────┴────────────────────┐  ┌───────────┴──────────────┐   │
│  │  ObjectCaptureSession     │  │ PhotogrammetrySession     │   │
│  │  (State Machine)          │  │ (Async Processing)        │   │
│  └──────────┬────────────────┘  └───────────┬───────────────┘   │
│             │                               │                   │
├─────────────┼───────────────────────────────┼───────────────────┤
│                      Data/Storage Layer                         │
│  ┌──────────┴───────────────────────────────┴──────────────┐   │
│  │                  FileManager                             │   │
│  │  - Images Directory                                      │   │
│  │  - Checkpoints Directory                                 │   │
│  │  - Models Directory (USDZ files)                         │   │
│  └──────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────┘
```

### Component Responsibilities

| Component | Responsibility | Typical Implementation |
|-----------|----------------|------------------------|
| **Capture View** | Display camera feed, object bounding box, UI overlays for state | ObjectCaptureView (Apple) + custom UI layer in ZStack |
| **Capture ViewModel** | Manage ObjectCaptureSession state, control transitions, handle user actions | @StateObject with ObservableObject conformance |
| **ObjectCaptureSession** | State machine for image capture workflow (detecting → capturing → finishing) | RealityKit framework session, stored as persistent state |
| **PhotogrammetrySession** | Process captured images into 3D model, async output stream | RealityKit async session, runs in Task |
| **Gallery ViewModel** | Load, display, delete scanned models from storage | @StateObject managing array of ScanModel |
| **Preview View** | Display 3D USDZ model with Model3D or SceneKit | Model3D for simple preview, SceneKit for advanced manipulation |
| **FileManager Layer** | Persist images, checkpoints, USDZ files to Documents directory | Singleton with dedicated subdirectories |

## Recommended Project Structure

```
ObjectCraft/
├── App/
│   └── ObjectCraftApp.swift          # App entry point
├── Core/
│   ├── Managers/
│   │   └── FileManager+Extensions.swift  # Document directory helpers
│   └── Models/
│       ├── ScanModel.swift               # Codable model for saved scans
│       └── CaptureState.swift            # Enum wrapping session states
├── Features/
│   ├── Capture/
│   │   ├── Views/
│   │   │   ├── CaptureView.swift         # Main capture screen
│   │   │   └── CaptureOverlayView.swift  # Custom UI over ObjectCaptureView
│   │   └── ViewModels/
│   │       └── CaptureViewModel.swift    # Owns ObjectCaptureSession
│   ├── Processing/
│   │   ├── Views/
│   │   │   └── ProcessingView.swift      # Reconstruction progress UI
│   │   └── ViewModels/
│   │       └── ProcessingViewModel.swift # Owns PhotogrammetrySession
│   ├── Gallery/
│   │   ├── Views/
│   │   │   ├── GalleryView.swift         # Grid of scanned models
│   │   │   └── ScanCardView.swift        # Individual scan thumbnail
│   │   └── ViewModels/
│   │       └── GalleryViewModel.swift    # Loads scans from storage
│   └── Preview/
│       ├── Views/
│       │   └── PreviewView.swift         # 3D model viewer
│       └── ViewModels/
│           └── PreviewViewModel.swift    # Manages Model3D state
└── Resources/
    └── Assets.xcassets
```

### Structure Rationale

- **Features-based organization**: Each major feature (Capture, Processing, Gallery, Preview) is self-contained with its own views and view models, enabling parallel development and clear component boundaries.
- **Core layer separation**: Shared utilities (file management, models) live in Core, preventing circular dependencies and promoting reusability.
- **ViewModel per feature**: Each screen owns its state through a dedicated ViewModel, following MVVM pattern for testability and separation of concerns.
- **No Coordinator needed initially**: For a simple linear flow (Capture → Processing → Gallery → Preview), NavigationStack with programmatic navigation is sufficient. Coordinator pattern adds value when multi-path flows emerge.

## Architectural Patterns

### Pattern 1: Session as Persistent State

**What:** ObjectCaptureSession and PhotogrammetrySession are reference types that must survive view recomposition. Store them in ViewModels using @StateObject, not as local @State variables.

**When to use:** Always when working with RealityKit capture/reconstruction sessions.

**Trade-offs:**
- **Pro:** Preserves session state across view updates, prevents loss of capture progress
- **Pro:** Enables proper cleanup when view disappears
- **Con:** Requires careful lifecycle management in ViewModel

**Example:**
```swift
@MainActor
class CaptureViewModel: ObservableObject {
    @Published var session: ObjectCaptureSession
    @Published var captureState: CaptureState = .initializing

    private let imagesDirectory: URL
    private let checkpointDirectory: URL

    init() {
        // Setup directories
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.imagesDirectory = documentsURL.appendingPathComponent("Images", isDirectory: true)
        self.checkpointDirectory = documentsURL.appendingPathComponent("Checkpoints", isDirectory: true)

        // Create session once, persists for ViewModel lifecycle
        self.session = ObjectCaptureSession()

        Task {
            await startSession()
        }
    }

    private func startSession() async {
        var config = ObjectCaptureSession.Configuration()
        config.checkpointDirectory = checkpointDirectory

        do {
            try await session.start(imagesDirectory: imagesDirectory, configuration: config)
            captureState = .ready
        } catch {
            captureState = .failed(error)
        }
    }
}
```

### Pattern 2: State-Driven UI Overlay

**What:** ObjectCaptureView handles camera feed and bounding box visualization. Custom UI adapts to session.state using ZStack overlay pattern.

**When to use:** When you need branded UI/UX while leveraging Apple's capture guidance system.

**Trade-offs:**
- **Pro:** Full control over button placement, text, branding
- **Pro:** ObjectCaptureView handles complex CV tasks (object detection, feedback)
- **Con:** Must manually map session states to UI elements

**Example:**
```swift
struct CaptureView: View {
    @StateObject private var viewModel = CaptureViewModel()

    var body: some View {
        ZStack {
            // Apple's camera feed + bounding box
            ObjectCaptureView(session: viewModel.session)
                .ignoresSafeArea()

            // Custom UI layer
            VStack {
                Spacer()

                // State-driven button
                switch viewModel.session.state {
                case .ready:
                    CaptureButton(title: "Start Detection") {
                        viewModel.session.startDetecting()
                    }
                case .detecting:
                    CaptureButton(title: "Begin Capture") {
                        viewModel.session.startCapturing()
                    }
                case .capturing:
                    CaptureButton(title: "Finish") {
                        viewModel.session.finish()
                    }
                case .completed:
                    NavigationLink("Process Model", destination: ProcessingView())
                default:
                    EmptyView()
                }
            }
            .padding()
        }
    }
}
```

### Pattern 3: Two-Phase Pipeline (Capture → Reconstruction)

**What:** Separate ViewModels and screens for ObjectCaptureSession (capture) and PhotogrammetrySession (reconstruction). Images directory is the handoff point.

**When to use:** Always with Object Capture. Reconstruction is async and long-running (10s-60s), requiring dedicated UI.

**Trade-offs:**
- **Pro:** Clear separation of concerns, user can monitor progress
- **Pro:** Reconstruction runs in background Task, doesn't block UI
- **Con:** Requires navigation between screens and data passing

**Example:**
```swift
@MainActor
class ProcessingViewModel: ObservableObject {
    @Published var progress: Double = 0.0
    @Published var status: String = "Starting reconstruction..."
    @Published var outputURL: URL?

    private let imagesDirectory: URL
    private let checkpointDirectory: URL
    private let outputDirectory: URL

    init(imagesDirectory: URL, checkpointDirectory: URL) {
        self.imagesDirectory = imagesDirectory
        self.checkpointDirectory = checkpointDirectory

        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.outputDirectory = docs.appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
    }

    func startReconstruction() async {
        do {
            var config = PhotogrammetrySession.Configuration()
            config.checkpointDirectory = checkpointDirectory

            let session = try PhotogrammetrySession(
                input: imagesDirectory,
                configuration: config
            )

            let outputFile = outputDirectory.appendingPathComponent("model_\(UUID().uuidString).usdz")

            try session.process(requests: [
                .modelFile(url: outputFile, detail: .reduced)
            ])

            // Monitor async output stream
            for try await output in session.outputs {
                switch output {
                case .requestProgress(let request, let fraction):
                    progress = fraction
                    status = "Processing... \(Int(fraction * 100))%"

                case .processingComplete:
                    status = "Complete!"
                    outputURL = outputFile

                case .requestError(let request, let error):
                    status = "Error: \(error.localizedDescription)"

                default:
                    break
                }
            }
        } catch {
            status = "Failed: \(error.localizedDescription)"
        }
    }
}
```

### Pattern 4: Model Metadata Persistence

**What:** Store scan metadata (name, date, thumbnail, file path) in Codable struct, persist as JSON alongside USDZ files.

**When to use:** For gallery functionality where you need to display thumbnails and metadata without loading full 3D models.

**Trade-offs:**
- **Pro:** Fast gallery loading, no need to parse USDZ files
- **Pro:** Enables search, sorting, filtering by metadata
- **Con:** Requires keeping JSON and USDZ in sync (delete both)

**Example:**
```swift
struct ScanModel: Codable, Identifiable {
    let id: UUID
    let name: String
    let createdAt: Date
    let modelURL: URL
    let thumbnailURL: URL?

    static func load(from directory: URL) -> [ScanModel] {
        let metadataURL = directory.appendingPathComponent("scans.json")
        guard let data = try? Data(contentsOf: metadataURL) else { return [] }
        return (try? JSONDecoder().decode([ScanModel].self, from: data)) ?? []
    }

    static func save(_ scans: [ScanModel], to directory: URL) {
        let metadataURL = directory.appendingPathComponent("scans.json")
        let data = try? JSONEncoder().encode(scans)
        try? data?.write(to: metadataURL)
    }
}
```

## Data Flow

### Capture to Reconstruction Flow

```
User Opens App
    ↓
[GalleryView] ← Load scans.json
    ↓
User taps "New Scan"
    ↓
[CaptureView] → CaptureViewModel creates ObjectCaptureSession
    ↓
session.start(imagesDirectory: .../Images/)
    ↓
[ObjectCaptureView displays camera feed]
    ↓
User: session.startDetecting() → Object detected → session.startCapturing()
    ↓
Images saved to .../Images/ (CMSampleBuffer → HEIC with metadata)
    ↓
User: session.finish() → Navigate to ProcessingView
    ↓
[ProcessingView] → ProcessingViewModel creates PhotogrammetrySession
    ↓
session.process(requests: [.modelFile(url: .../Models/scan.usdz)])
    ↓
Async loop: for await output in session.outputs { update progress }
    ↓
.processingComplete → Save to scans.json → Navigate to GalleryView
    ↓
[GalleryView refreshes] → User taps scan → [PreviewView with Model3D]
```

### State Management Flow

```
[CaptureViewModel]
    ├─ ObjectCaptureSession (reference type, persists)
    ├─ @Published captureState: CaptureState
    └─ Observes session.state changes
            ↓
    [CaptureView subscribes via @StateObject]
            ↓
    SwiftUI re-renders when @Published properties change
            ↓
    User actions (button taps) → ViewModel methods → session.startCapturing()
            ↓
    session.state changes → ViewModel updates @Published properties
            ↓
    View re-renders with new UI
```

### File Storage Organization

```
Documents/
├── Images/                    # Temporary, deleted after reconstruction
│   ├── IMG_0001.HEIC
│   ├── IMG_0001_metadata.json
│   └── IMG_0002.HEIC
├── Checkpoints/               # Reusable across scans for faster processing
│   └── checkpoint_data/
├── Models/                    # Persistent storage
│   ├── scans.json            # Metadata index
│   ├── scan_uuid1.usdz       # USDZ model
│   ├── scan_uuid1_thumb.png  # Thumbnail
│   ├── scan_uuid2.usdz
│   └── scan_uuid2_thumb.png
└── Exports/                   # Optional: staging for Mac export
    └── scan_uuid1/
```

## Scaling Considerations

| Concern | Single Scan | 10 Scans | 100+ Scans |
|---------|------------|----------|------------|
| **Storage** | ~100-300MB per scan (images + USDZ) | 1-3GB, acceptable | 10GB+, implement cleanup, offer export/delete |
| **Gallery load time** | Instant (JSON parse) | Instant | May need pagination or lazy loading |
| **Memory** | Single Model3D in preview | Fine | Consider releasing 3D assets when views disappear |
| **Reconstruction** | On-device (30-60s) | Batch processing possible | Consider Mac export path for high quality |

### Scaling Priorities

1. **First bottleneck: Storage (3-5 scans)** - Each scan includes images (deleted after processing) and USDZ model (100-300MB). Implement cleanup: delete source images immediately after reconstruction, offer "Export and Delete" workflow.

2. **Second bottleneck: Reconstruction time** - On-device is limited to `.reduced` detail level. For users needing high quality, implement Mac export path: enable `isOverCaptureEnabled` in config, capture extra images, export images folder to Mac via AirDrop/iCloud, reconstruct with PhotogrammetrySession on Mac with `.high` detail.

3. **Third bottleneck: Gallery performance** - With 50+ scans, JSON parsing remains fast but thumbnail rendering may slow down. Solution: implement lazy loading with List or LazyVGrid, only load Model3D when item appears on screen.

## Anti-Patterns

### Anti-Pattern 1: Storing Session in @State

**What people do:**
```swift
struct CaptureView: View {
    @State private var session = ObjectCaptureSession()  // WRONG
}
```

**Why it's wrong:** SwiftUI may recreate the view and @State, destroying the session mid-capture. Session is a reference type with cleanup requirements.

**Do this instead:** Store in ViewModel with @StateObject
```swift
class CaptureViewModel: ObservableObject {
    let session = ObjectCaptureSession()  // Lives for ViewModel lifecycle
}

struct CaptureView: View {
    @StateObject private var viewModel = CaptureViewModel()
}
```

### Anti-Pattern 2: Blocking UI During Reconstruction

**What people do:** Call PhotogrammetrySession synchronously, freezing the UI for 30-60 seconds.

**Why it's wrong:** Poor user experience, app appears frozen, no progress feedback, user may force-quit.

**Do this instead:** Use async/await in a Task, monitor session.outputs stream
```swift
func startReconstruction() {
    Task {
        for try await output in session.outputs {
            // Update @Published progress property
            // SwiftUI re-renders progress bar automatically
        }
    }
}
```

### Anti-Pattern 3: Not Cleaning Up Source Images

**What people do:** Keep captured images indefinitely in Documents/Images/, consuming gigabytes.

**Why it's wrong:** Each scan captures 50-150 images at ~5MB each (250-750MB). After reconstruction, images are no longer needed.

**Do this instead:** Delete images directory after successful USDZ generation
```swift
func cleanup() async throws {
    // After PhotogrammetrySession completes
    try FileManager.default.removeItem(at: imagesDirectory)
    // Keep checkpoint directory for faster future reconstructions
}
```

### Anti-Pattern 4: Using SceneKit When Model3D Suffices

**What people do:** Implement custom SceneKit SCNView wrapper for simple model preview.

**Why it's wrong:** Model3D (SwiftUI native) handles USDZ rendering with 10 lines of code. SceneKit requires UIViewRepresentable boilerplate, manual gesture handling, camera setup.

**Do this instead:** Use Model3D for simple preview, only use SceneKit for advanced features (custom lighting, animations, node manipulation)
```swift
// Simple preview - use Model3D
Model3D(url: scanURL) { model in
    model.resizable()
} placeholder: {
    ProgressView()
}

// Advanced manipulation - use SceneKit
struct SceneKitView: UIViewRepresentable {
    // Only when you need custom cameras, lighting, animations
}
```

### Anti-Pattern 5: Not Handling Device Capability Check

**What people do:** Assume all iOS 18 devices support Object Capture.

**Why it's wrong:** Object Capture requires LiDAR scanner (iPhone 12 Pro and later, iPad Pro 2020 and later). Crashes or shows blank capture view on unsupported devices.

**Do this instead:** Check device capability before showing capture feature
```swift
// Use RealityKit's capability check
if ObjectCaptureSession.isSupported {
    // Show capture flow
} else {
    // Show "Device not supported" message
}
```

## Integration Points

### External Services

| Service | Integration Pattern | Notes |
|---------|---------------------|-------|
| **RealityKit** | Framework import, session-based API | Requires iOS 17+ for ObjectCaptureSession, macOS 12+ for PhotogrammetrySession |
| **iCloud Drive** | FileManager + ubiquityContainerURL | Optional: sync Models/ directory for cross-device access |
| **AirDrop** | UIActivityViewController with USDZ URL | Built-in iOS sharing for exporting models |
| **QuickLook AR** | QLPreviewController with USDZ | Instant AR preview without custom ARKit code |

### Internal Boundaries

| Boundary | Communication | Notes |
|----------|---------------|-------|
| **CaptureViewModel ↔ ProcessingViewModel** | Pass imagesDirectory and checkpointDirectory URLs via navigation | Directories are the contract; ProcessingViewModel doesn't depend on CaptureViewModel |
| **GalleryViewModel ↔ FileManager** | Direct file I/O, JSON encoding/decoding | GalleryViewModel owns business logic, FileManager is utility |
| **PreviewView ↔ Model3D** | URL binding | Model3D is declarative, handles loading internally |
| **ViewModel ↔ Session** | ViewModel owns session, observes state via Combine or async/await | Session is ground truth, ViewModel adapts for SwiftUI |

## Build Order Recommendations

Based on dependencies, recommended implementation sequence:

### Phase 1: Core Infrastructure
1. **FileManager extensions** - Document directory helpers, create subdirectories
2. **ScanModel** - Codable struct for metadata
3. **Basic app structure** - NavigationStack, tab/list placeholder views

**Why first:** Foundational utilities needed by all features, no dependencies.

### Phase 2: Capture Flow
1. **CaptureViewModel** - ObjectCaptureSession lifecycle management
2. **CaptureView** - ObjectCaptureView + state-driven overlay UI
3. **Session state handling** - Map ObjectCaptureSession.State to custom UI

**Why second:** Core value proposition, enables testing end-to-end capture workflow.

### Phase 3: Reconstruction
1. **ProcessingViewModel** - PhotogrammetrySession with async output monitoring
2. **ProcessingView** - Progress UI, error handling
3. **File cleanup** - Delete source images after successful reconstruction

**Why third:** Depends on captured images from Phase 2, completes the scan-to-model pipeline.

### Phase 4: Gallery & Preview
1. **GalleryViewModel** - Load scans.json, manage model list
2. **GalleryView** - Grid display with thumbnails
3. **PreviewView** - Model3D integration for 3D preview

**Why fourth:** Depends on saved USDZ files from Phase 3, enables user to revisit scans.

### Phase 5: Export & Polish
1. **Export flow** - Share sheet, AirDrop, QuickLook AR preview
2. **Delete functionality** - Remove scans from gallery
3. **Mac export path** - Enable isOverCaptureEnabled, export images folder for Mac reconstruction

**Why last:** Enhances existing features, not critical for MVP.

## Sources

- [Meet Object Capture for iOS - WWDC23](https://developer.apple.com/videos/play/wwdc2023/10191/) - Official architectural guidance from Apple
- [ObjectCaptureSession - Apple Developer Documentation](https://developer.apple.com/documentation/realitykit/objectcapturesession) - Session API reference
- [PhotogrammetrySession - Apple Developer Documentation](https://developer.apple.com/documentation/realitykit/photogrammetrysession) - Reconstruction API reference
- [3D Reconstruction on iOS: Ultimate Guide - it-jim](https://www.it-jim.com/blog/3d-reconstruction-on-ios/) - Implementation patterns
- [MVVM in SwiftUI - Complete Guide](https://www.swiftanytime.com/blog/mvvm-in-swiftui) - State management patterns
- [Coordinator Pattern in SwiftUI](https://jorgemrht.dev/2025/09/10/coordinator-Pattern-in-SwiftUI-Best-Practice-Navigation) - Navigation architecture
- [FileManager in Swift - Swifty Place](https://www.swiftyplace.com/blog/file-manager-in-swift-reading-writing-and-deleting-files-and-directories) - File storage patterns

---
*Architecture research for: iOS 3D Object Scanning with Object Capture*
*Researched: 2026-02-13*
