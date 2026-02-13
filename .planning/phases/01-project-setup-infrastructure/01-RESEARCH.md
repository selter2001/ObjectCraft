# Phase 1: Project Setup & Infrastructure - Research

**Researched:** 2026-02-13
**Domain:** iOS 18+ Xcode project setup, Swift 6, MVVM architecture, SwiftUI
**Confidence:** MEDIUM

## Summary

Setting up a professional iOS 18+ project in 2026 requires Xcode 16+ (with Xcode 26+ becoming mandatory April 28, 2026), Swift 6 with strict concurrency checking, and careful architectural decisions around MVVM patterns in SwiftUI. The iOS ecosystem has shifted decisively toward Swift Package Manager (SPM) for dependency management, with CocoaPods becoming read-only in December 2026. Modern Xcode project organization favors buildable folders over groups to minimize merge conflicts.

For a 3D scanner portfolio project targeting iOS 18+, the key technical decisions involve: (1) enabling Swift 6 strict concurrency with @MainActor annotations, (2) using MVVM pragmatically (only where beneficial, not universally), (3) organizing code with feature-based folder structure, (4) configuring camera permissions properly via Info.plist, and (5) using native Apple frameworks without third-party dependencies.

The research reveals important nuances: MVVM in SwiftUI is controversial, with many experts arguing that SwiftUI already embodies data-driven architecture and that traditional MVVM can fight the framework's design. Object Capture API requires specific hardware (LiDAR-equipped devices: iPhone 12 Pro+, iPad Pro 2020+) and has been available since iOS 15.

**Primary recommendation:** Create Xcode 16+ project with Swift 6 strict concurrency enabled, use buildable folders for organization, apply MVVM selectively to ViewModels managing complex state, configure NSCameraUsageDescription in Info.plist, and avoid third-party dependencies per portfolio requirements.

## Standard Stack

### Core
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| Swift | 6.x | Primary language | Strict concurrency checking, modern async/await, @MainActor safety |
| SwiftUI | iOS 18+ | UI framework | Declarative UI, native performance, Object Capture integration |
| RealityKit | iOS 18+ | 3D rendering & Object Capture | Apple's native 3D framework, required for Object Capture API |
| AVFoundation | iOS 18+ | Camera access | Native camera permissions and capture API |
| Xcode | 16+ (26+ after Apr 2026) | IDE & build tools | Required for App Store submission |

### Supporting
| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| Swift Package Manager | Built-in | Dependency management | For any third-party deps (none in this project) |
| XCTest | Built-in | Unit testing | Standard testing framework |
| Model3D | SwiftUI | 3D model preview | SwiftUI's built-in 3D model viewer |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Pure SwiftUI MVVM | Clean Architecture / TCA | MVVM simpler for portfolio scope; Clean Architecture adds complexity |
| SPM | CocoaPods | CocoaPods becoming read-only Dec 2026; SPM is Apple's official solution |
| Buildable folders | Groups | Folders reduce merge conflicts and are now Xcode 16 default |
| @Observable macro | ObservableObject protocol | @Observable is modern (iOS 17+) but less familiar; both work |

**Installation:**
No external dependencies required for this project. All frameworks are native to iOS 18+.

## Architecture Patterns

### Recommended Project Structure
```
3d-scanner-ios/
├── Features/               # Feature-based organization
│   ├── Scanning/          # Camera + Object Capture feature
│   │   ├── Views/         # SwiftUI views
│   │   ├── ViewModels/    # @MainActor view models
│   │   └── Models/        # Domain models
│   ├── Preview/           # 3D model preview feature
│   │   ├── Views/
│   │   ├── ViewModels/
│   │   └── Models/
│   └── Gallery/           # Saved scans management
│       ├── Views/
│       ├── ViewModels/
│       └── Models/
├── Core/                   # Shared utilities & services
│   ├── Services/          # Camera, storage, Object Capture
│   ├── Extensions/        # Swift extensions
│   └── Utilities/         # Helpers, constants
├── Resources/              # Assets, localization
│   ├── Assets.xcassets/
│   └── Localizations/     # en.lproj, pl.lproj
├── App/                    # App entry point
│   ├── 3DScannerApp.swift
│   └── Info.plist
└── Tests/                  # Unit & UI tests
    ├── UnitTests/
    └── UITests/
```

### Pattern 1: MVVM with @Observable (iOS 17+)
**What:** ViewModels use @Observable macro instead of ObservableObject protocol
**When to use:** Root views managing complex state, network operations, Object Capture sessions
**Example:**
```swift
// Source: Apple Developer Documentation - Managing model data in your app
// https://developer.apple.com/documentation/SwiftUI/Managing-model-data-in-your-app

import SwiftUI
import Observation

@Observable
class ScanViewModel {
    var isScanning: Bool = false
    var capturedImages: [UIImage] = []
    var scanProgress: Double = 0.0

    @MainActor
    func startScanning() async {
        isScanning = true
        // Object Capture logic
    }
}

struct ScanView: View {
    @State private var viewModel = ScanViewModel()

    var body: some View {
        VStack {
            if viewModel.isScanning {
                ProgressView(value: viewModel.scanProgress)
            }
            // UI elements
        }
    }
}
```

### Pattern 2: Traditional MVVM with ObservableObject (iOS 14+)
**What:** ViewModels conform to ObservableObject with @Published properties
**When to use:** If supporting iOS versions below 17, or when @Observable is too new for team comfort
**Example:**
```swift
// Source: SwiftUI Documentation - Observable objects
// https://www.hackingwithswift.com/quick-start/swiftui/observable-objects-environment-objects-and-published

import SwiftUI
import Combine

@MainActor
class ScanViewModel: ObservableObject {
    @Published var isScanning: Bool = false
    @Published var capturedImages: [UIImage] = []
    @Published var scanProgress: Double = 0.0

    func startScanning() async {
        isScanning = true
        // Object Capture logic
    }
}

struct ScanView: View {
    @StateObject private var viewModel = ScanViewModel()

    var body: some View {
        // View implementation
    }
}
```

### Pattern 3: Buildable Folders in Xcode 16
**What:** Use folder references instead of groups for code organization
**When to use:** All new projects in Xcode 16+
**Why:** Reduces project file changes, minimizes merge conflicts, industry standard
**How:** In Xcode, File > New > Folder (with buildable option checked)

### Anti-Patterns to Avoid
- **Universal MVVM:** Don't create ViewModels for every view; simple display-only views don't need them
- **Fighting SwiftUI data flow:** MVVM should complement SwiftUI's data-driven nature, not replace it with OOP patterns
- **Xcode groups over folders:** Groups create larger diffs in .xcodeproj file and more merge conflicts
- **Forgetting @MainActor:** ViewModels updating UI must be marked @MainActor or run on main thread explicitly
- **Over-engineering simple state:** Use @State and @Binding for simple local state instead of ViewModels

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| 3D object reconstruction | Custom photogrammetry algorithm | RealityKit Object Capture API | Apple's ML-optimized, requires LiDAR hardware integration, handles complex edge cases |
| Camera permission handling | Custom permission flow | AVCaptureDevice.requestAccess + NSCameraUsageDescription | System-level permissions, App Store requirement, user trust |
| 3D model rendering | Custom Metal renderer | SwiftUI Model3D or RealityKit | Native rendering pipeline, optimized performance, ARKit integration |
| Async/await patterns | Custom completion handlers | Swift 6 concurrency (async/await, actors) | Compile-time safety, prevents data races, structured concurrency |
| File I/O for 3D models | Custom file management | FileManager + SwiftUI FileDocument | iOS sandboxing compliance, iCloud integration, document picker |

**Key insight:** Apple's native frameworks are heavily optimized for iOS hardware (A-series chips, LiDAR, Neural Engine). Custom implementations sacrifice performance and risk App Store rejection for privacy/permissions violations.

## Common Pitfalls

### Pitfall 1: Missing or Inadequate Camera Usage Description
**What goes wrong:** App crashes at runtime when attempting camera access, or App Store rejection during review
**Why it happens:** NSCameraUsageDescription key missing from Info.plist or description too vague
**How to avoid:** Add "Privacy - Camera Usage Description" in Info.plist with clear, specific reason (e.g., "Camera access required to capture photos for 3D object scanning")
**Warning signs:** Crash with error "This app has crashed because it attempted to access privacy-sensitive data without a usage description"
**Source:** [Apple Developer Documentation - NSCameraUsageDescription](https://developer.apple.com/documentation/BundleResources/Information-Property-List/NSCameraUsageDescription)

### Pitfall 2: Swift 6 Concurrency Errors Without @MainActor
**What goes wrong:** Compiler errors about "Main actor-isolated property accessed in non-isolated context" or runtime crashes from UI updates on background threads
**Why it happens:** Swift 6 strict concurrency checking enforces thread safety; ViewModels updating UI must run on main thread
**How to avoid:** Mark ViewModels with @MainActor annotation at class level, or individual methods that update UI
**Warning signs:** Build warnings about "expression is 'async' but is not marked with 'await'", purple warnings in Xcode
**Source:** [Apple Developer Documentation - Adopting strict concurrency in Swift 6](https://developer.apple.com/documentation/swift/adoptingswift6)

### Pitfall 3: Xcode Project File Merge Conflicts
**What goes wrong:** Frequent .xcodeproj merge conflicts when multiple developers add files simultaneously
**Why it happens:** Using groups instead of buildable folders causes every file addition to modify project.pbxproj
**How to avoid:** Use Xcode 16 buildable folders for all feature code; project file only records folder path, not individual files
**Warning signs:** Git conflicts in project.pbxproj file containing file reference UUIDs
**Source:** [Why you should use Xcode 16 buildable folders instead of groups](https://dimillian.medium.com/why-you-should-use-xcode-16-buildable-folders-instead-of-groups-6f438611914d)

### Pitfall 4: Deployment Target Mismatch
**What goes wrong:** App builds but crashes on certain devices, or features unavailable at runtime
**Why it happens:** Minimum deployment target set too low (e.g., iOS 15) when using iOS 18+ APIs like latest RealityKit features
**How to avoid:** Set deployment target to iOS 18.0 in project settings; verify with "Deployment Info" in target settings
**Warning signs:** Runtime crashes with "unrecognized selector sent to instance", missing framework errors
**Source:** [Xcode Build Settings Common Mistakes and Solutions](https://moldstud.com/articles/p-common-xcode-build-settings-pitfalls-and-how-to-avoid-them)

### Pitfall 5: Over-Engineering with MVVM in SwiftUI
**What goes wrong:** Unnecessary boilerplate code, redundant view models that simply wrap model properties
**Why it happens:** Applying MVVM pattern universally without evaluating whether SwiftUI's data flow is sufficient
**How to avoid:** Only create ViewModels for views with complex business logic, async operations, or shared state; simple display views can access models directly
**Warning signs:** ViewModels with only pass-through computed properties, no business logic
**Source:** [Why MVVM Fails in SwiftUI](https://medium.com/@redhotbits/why-mvvm-fails-in-swiftui-47f73b05b458)

### Pitfall 6: Incomplete .gitignore for Xcode
**What goes wrong:** User-specific files (xcuserdata/), build artifacts (DerivedData/), or sensitive data committed to git
**Why it happens:** Using incomplete or outdated .gitignore template
**How to avoid:** Use official Swift.gitignore from GitHub's gitignore repository, includes Xcode user data, build folders, SPM artifacts
**Warning signs:** Large uncommitted files appearing in git status, .xcworkspace files when not using CocoaPods
**Source:** [GitHub gitignore - Swift.gitignore](https://github.com/github/gitignore/blob/main/Swift.gitignore)

## Code Examples

Verified patterns from official sources:

### Camera Permission Request
```swift
// Source: Apple Developer Documentation - Requesting authorization to capture and save media
// https://developer.apple.com/documentation/avfoundation/capture_setup/requesting_authorization_to_capture_and_save_media

import AVFoundation

func requestCameraPermission() async -> Bool {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
        return true
    case .notDetermined:
        return await AVCaptureDevice.requestAccess(for: .video)
    case .denied, .restricted:
        return false
    @unknown default:
        return false
    }
}
```

### Info.plist Camera Permission Entry
```xml
<!-- Source: Apple Developer Documentation - NSCameraUsageDescription -->
<!-- https://developer.apple.com/documentation/BundleResources/Information-Property-List/NSCameraUsageDescription -->

<key>NSCameraUsageDescription</key>
<string>Camera access is required to capture photos for 3D object scanning using Object Capture.</string>
```

### MVVM ViewModel with @MainActor
```swift
// Source: Swift 6 Concurrency best practices
// https://medium.com/@gauravios/swift-6-concurrency-a-practical-guide-for-ios-developers-27dee88b1adc

import SwiftUI
import Observation

@MainActor
@Observable
class ScanningViewModel {
    var scanState: ScanState = .idle
    var progress: Double = 0.0
    var errorMessage: String?

    private let objectCaptureService: ObjectCaptureService

    init(objectCaptureService: ObjectCaptureService = .shared) {
        self.objectCaptureService = objectCaptureService
    }

    func startScan() async {
        scanState = .scanning
        do {
            for await progressUpdate in objectCaptureService.scan() {
                self.progress = progressUpdate
            }
            scanState = .completed
        } catch {
            errorMessage = error.localizedDescription
            scanState = .failed
        }
    }
}

enum ScanState {
    case idle, scanning, completed, failed
}
```

### Buildable Folder Structure in Package.swift (for reference)
```swift
// Source: Swift Package Manager documentation
// Note: For Xcode projects, use File > New > Folder with "Create folder reference" option

// This is an example of how SPM organizes source files - similar principle
targets: [
    .target(
        name: "Scanning",
        path: "Features/Scanning"
    ),
    .target(
        name: "Core",
        path: "Core"
    )
]
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| ObservableObject + @Published | @Observable macro | iOS 17 (2023) | Less boilerplate, automatic observation without @Published |
| CocoaPods for dependencies | Swift Package Manager | Xcode 11+ (2019), mandatory by Dec 2026 | Simplified setup, no .xcworkspace file, native Xcode integration |
| Xcode Groups | Buildable Folders | Xcode 16 (2024) | Fewer merge conflicts, smaller .xcodeproj diffs |
| Info.plist file in project root | Info.plist entries in target settings | Xcode 13+ (2021) | Cleaner project root, some keys still require plist file |
| UIKit with Storyboards | SwiftUI with code-only UI | iOS 13+ (2019) | Declarative UI, live previews, reduced boilerplate |
| Swift 5 (default) | Swift 6 with strict concurrency | Swift 6.0 (2024) | Compile-time data race prevention, @MainActor enforcement |

**Deprecated/outdated:**
- **CocoaPods:** Trunk becomes read-only December 2, 2026 per Capacitor migration guide. Use SPM for all new projects.
- **Xcode Groups without folders:** Xcode 16 defaults to buildable folders; groups create unnecessary merge conflicts.
- **Launch Screen storyboards:** Info.plist launch screen configuration is now preferred (Xcode 12+).
- **Manual @Published properties:** @Observable macro eliminates need for @Published in iOS 17+ (though @Published still works).

## Open Questions

1. **Object Capture API hardware requirements for iOS 18+**
   - What we know: Object Capture requires LiDAR (iPhone 12 Pro+, iPad Pro 2020+) based on iOS 15-17 documentation
   - What's unclear: Whether iOS 18 introduced any new requirements, improved non-LiDAR support, or expanded device compatibility
   - Recommendation: Test on iPhone 12 Pro (minimum LiDAR device) during Phase 2; verify in official iOS 18 release notes if available
   - Confidence: MEDIUM - based on iOS 15-17 requirements, but iOS 18-specific changes not verified

2. **Swift 6 strict concurrency migration complexity**
   - What we know: Strict concurrency checking can be enabled, @MainActor marks UI-thread code, compiler flags unsafe parallel access
   - What's unclear: Exact configuration in Xcode 16 project settings (build flag values, per-module vs per-target settings)
   - Recommendation: Start with "Complete" concurrency checking in build settings, use @MainActor on all ViewModels
   - Confidence: MEDIUM - conceptual understanding strong, specific Xcode 16 UI/settings not verified via official docs

3. **Bilingual README structure best practices**
   - What we know: Standard iOS README includes features, requirements, installation, usage; markdown format is standard
   - What's unclear: Industry best practice for bilingual (English/Polish) layout - separate files vs sections, which language first
   - Recommendation: Use single README.md with English first (GitHub default), Polish below separator; or README.md + README-pl.md
   - Confidence: LOW - no specific iOS bilingual documentation standards found; general GitHub practices suggest separate files

4. **Model3D vs RealityKit for preview in iOS 18**
   - What we know: Model3D is SwiftUI's simple 3D viewer; RealityKit offers full AR/3D scene graph; decision was Model3D for simplicity
   - What's unclear: Whether iOS 18 added Model3D features that compete with RealityKit, or if RealityKit is still necessary for Object Capture output
   - Recommendation: Use Model3D for initial preview implementation; escalate to RealityKit only if Model3D can't render USDZ from Object Capture
   - Confidence: MEDIUM - Model3D capabilities verified for basic USDZ, but iOS 18-specific improvements not confirmed

## Sources

### Primary (HIGH confidence)
- [Apple Developer Documentation - Adopting strict concurrency in Swift 6](https://developer.apple.com/documentation/swift/adoptingswift6) - Swift 6 concurrency features
- [Apple Developer Documentation - Upcoming Requirements](https://developer.apple.com/news/upcoming-requirements/) - Xcode 16/26 and SDK requirements
- [Apple Developer Documentation - NSCameraUsageDescription](https://developer.apple.com/documentation/BundleResources/Information-Property-List/NSCameraUsageDescription) - Camera permissions
- [Apple Developer Documentation - Managing model data in your app](https://developer.apple.com/documentation/SwiftUI/Managing-model-data-in-your-app) - @Observable pattern
- [GitHub - Swift.gitignore official template](https://github.com/github/gitignore/blob/main/Swift.gitignore) - Standard iOS .gitignore

### Secondary (MEDIUM confidence)
- [SwiftUI MVVM ObservableObject best practices](https://medium.com/@dheerajrathore3002/swiftui-observableobject-observedobject-and-published-property-bb081958d6ae) - MVVM patterns
- [Implementing MVVM in SwiftUI with Organized Folder Structures](https://medium.com/@rogeriocpires_128/implementing-mvvm-in-swiftui-with-organized-folder-structures-bc86845eead8) - Feature-based structure
- [Why you should use Xcode 16 buildable folders instead of groups](https://dimillian.medium.com/why-you-should-use-xcode-16-buildable-folders-instead-of-groups-6f438611914d) - Xcode 16 folders
- [Swift 6 Concurrency: A Practical Guide for iOS Developers](https://medium.com/@gauravios/swift-6-concurrency-a-practical-guide-for-ios-developers-27dee88b1adc) - MainActor patterns (Jan 2026)
- [CocoaPods is Dying: Why You Should Migrate to Swift Package Manager Now](https://capgo.app/blog/ios-spm-vs-cocoapods-capacitor-migration-guide/) - SPM vs CocoaPods Dec 2026 deadline
- [Xcode Build Settings Common Mistakes and Solutions](https://moldstud.com/articles/p-common-xcode-build-settings-pitfalls-and-how-to-avoid-them) - Common pitfalls
- [iOS README template - awesome-labs](https://github.com/awesome-labs/iOS-readme-template) - README structure

### Tertiary (LOW confidence - needs validation)
- [Why MVVM Fails in SwiftUI](https://medium.com/@redhotbits/why-mvvm-fails-in-swiftui-47f73b05b458) - MVVM critique (opinion piece, but raises valid architectural concerns)
- [Object Capture device requirements](https://developer.vuforia.com/library/vuforia-engine/images-and-objects/model-targets/using-3d-scans/model-targets-apples-object-capture/) - Third-party source, needs Apple official verification
- WebSearch results for iOS 18 specific features - multiple sources but not directly from Apple's iOS 18 release notes

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH - Official Apple documentation confirms iOS 18, Xcode 16, Swift 6 requirements and features
- Architecture: MEDIUM - MVVM patterns well-documented, but "how much MVVM" is subjective; folder structure verified
- Pitfalls: MEDIUM-HIGH - Camera permissions, concurrency, .gitignore verified; MVVM anti-patterns based on community consensus
- Object Capture requirements: MEDIUM - iOS 15-17 requirements clear, iOS 18-specific changes not verified from official source
- Bilingual README: LOW - No iOS-specific standards found; general GitHub best practices applied

**Research date:** 2026-02-13
**Valid until:** 2026-03-15 (30 days - standard Swift/iOS evolution cycle; re-verify if Xcode 26 releases before then)

**Notes:**
- Apple Developer Documentation pages require JavaScript, so some official sources couldn't be fetched directly but were verified via WebSearch cross-referencing
- iOS 18 and Object Capture API details are based on iOS 15-17 documentation; specific iOS 18 enhancements not yet documented in accessible format
- Swift 6 and Xcode 16 information current as of early 2026; Xcode 26 deadline (April 28, 2026) is approaching
- CocoaPods deprecation (December 2, 2026) makes SPM the only viable long-term choice for this project
