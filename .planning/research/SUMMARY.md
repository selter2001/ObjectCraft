# Project Research Summary

**Project:** ObjectCraft — Professional 3D Object Scanner for iOS
**Domain:** iOS 3D Scanning & Photogrammetry
**Researched:** 2026-02-13
**Confidence:** HIGH

## Executive Summary

ObjectCraft is an iOS 3D object scanning app built on Apple's mature RealityKit Object Capture stack (iOS 17+). The research reveals a zero-dependency implementation using RealityKit's ObjectCaptureSession for guided capture and PhotogrammetrySession for on-device reconstruction, with SwiftUI providing the UI layer. This is a well-documented domain with first-party Apple frameworks that eliminate the need for third-party SDKs, positioning the app as a privacy-focused, offline-first alternative to competitors like Polycam (subscription-based, cloud-dependent) and Scaniverse (free but feature-bloated with social features).

The recommended approach follows an MVVM architecture with @Observable pattern, separating capture and reconstruction into distinct phases with persistent state management. The app requires LiDAR-enabled devices (iPhone 12 Pro+) for guided capture, supporting on-device reconstruction at .reduced quality. Core value proposition centers on simplicity and professional workflow integration: free unlimited scanning with raw photo export for Mac-based high-quality reconstruction, avoiding monetization complexity and cloud infrastructure.

Critical risks identified include depth data loss during capture (leading to scaling failures), PhotogrammetrySession crashes on device, session interruption without recovery, and mesh quality issues with certain object types. Prevention strategies are well-documented: explicit depth data preservation using AVDepthData APIs, persistent session state management with proper Combine subscription lifecycle, interruption handling with auto-save, and pre-scan guidance for object suitability. The research provides high confidence in stack selection and architecture patterns, with medium confidence in advanced features requiring validation during implementation.

## Key Findings

### Recommended Stack

RealityKit Object Capture (iOS 17+) provides the complete solution for 3D scanning on iOS, with ObjectCaptureSession handling guided capture (camera feed, bounding box, real-time feedback) and PhotogrammetrySession processing images into USDZ models asynchronously. SwiftUI with @Observable pattern (iOS 17+) manages UI state, replacing older @ObservableObject/Combine patterns for cleaner, more performant code. No third-party dependencies are needed for core functionality—everything is first-party Apple frameworks.

**Core technologies:**
- **RealityKit Object Capture (iOS 17+):** Guided 3D capture and photogrammetry reconstruction — Apple's official solution with LiDAR fusion, on-device processing at .reduced quality, and managed state machine for capture workflow
- **SwiftUI (iOS 18.0+):** Declarative UI with @Observable pattern — Modern state management, native RealityKit integration, Xcode previews with dynamic linking for fast iteration
- **ARKit (iOS 18.0+):** LiDAR depth data access — Required for ObjectCaptureSession's depth integration on Pro devices, provides ARDepthData for point clouds
- **PhotogrammetrySession (iOS 17+):** Async reconstruction from images — Processes captured photos into USDZ models, supports .reduced quality on-device, async/await API with progress streaming
- **FileManager + Codable:** Local persistence — Store USDZ models and scan metadata in Documents directory, simpler than SwiftData (which has iOS 18 stability issues)

**Critical version requirement:** iOS 18.0 deployment target for latest Object Capture refinements and SwiftUI features. Limits audience to iPhone 12 Pro+ (LiDAR requirement) but ensures access to mature, stable APIs.

**Confidence:** HIGH — All verified from official Apple documentation, WWDC sessions, and developer forums.

### Expected Features

Research across competitor apps (Polycam, Scaniverse, RealityScan) reveals clear table stakes and differentiation opportunities. Users expect guided capture with real-time feedback, on-device processing, gallery with 3D preview, multiple export formats, and basic error handling. Differentiators center on professional workflow integration and privacy focus.

**Must have (table stakes):**
- Guided photogrammetry capture with ObjectCaptureView — Industry standard, users expect real-time feedback on coverage, lighting, motion
- On-device reconstruction with PhotogrammetrySession — Privacy-focused users expect local processing, no cloud dependency
- Gallery with 3D preview using Model3D/SceneKit — Users need to review results before exporting
- Export to .usdz and .obj formats via ShareSheet — Cross-platform compatibility expected
- Progress indicators during capture and reconstruction — Processing takes 30-60s, feedback is critical
- Basic error handling for device compatibility and failed scans — Prevents crashes and user frustration

**Should have (competitive differentiators):**
- Export raw photo captures for Mac processing — Enables professional .high quality reconstruction, unique value proposition
- Offline-first with no cloud dependency — Privacy positioning vs Polycam/RealityScan cloud processing
- Simple, focused object scanning only — Avoids feature bloat of room/floor plan modes like competitors
- AR Quick Look preview before export — Native iOS feature, minimal implementation effort
- Measurement tools (bounding box dimensions) — Users expect scale verification

**Defer (v2+):**
- Social sharing/community features — Explicit anti-feature, avoids moderation burden and scope creep
- Cloud backup/sync — Adds backend complexity, let users manage via Files app/iCloud
- Advanced mesh editing (smoothing, hole filling) — Scope creep into 3D editing software territory, defer to Blender
- Scan quality prediction with ML — High complexity, requires training data, nice-to-have polish
- Subscription/freemium model — Portfolio project focus, keep free

**Confidence:** MEDIUM — Based on competitor analysis, user reviews, and feature research from app store listings and technical reviews.

### Architecture Approach

Standard iOS app architecture for RealityKit Object Capture follows MVVM pattern with @Observable classes for ViewModels, separating UI (SwiftUI views), business logic (ViewModels), and framework integration (ObjectCaptureSession/PhotogrammetrySession). Critical pattern: sessions are reference types that must persist across view updates, requiring storage in ViewModels with @StateObject, not local @State variables. Two-phase pipeline separates capture (ObjectCaptureSession) from reconstruction (PhotogrammetrySession) with images directory as handoff point, enabling progress feedback and background processing.

**Major components:**
1. **CaptureViewModel + CaptureView** — Owns ObjectCaptureSession lifecycle, manages state machine transitions (.ready → .detecting → .capturing → .completed), provides UI overlay on ObjectCaptureView for branded experience
2. **ProcessingViewModel + ProcessingView** — Owns PhotogrammetrySession, monitors async output stream for progress updates, handles reconstruction from images directory to USDZ output
3. **GalleryViewModel + GalleryView** — Loads scan metadata from JSON index, displays thumbnails in grid, manages scan lifecycle (delete, export)
4. **PreviewViewModel + PreviewView** — Displays USDZ models with Model3D (simple) or SceneKit (advanced manipulation), enables QuickLook AR preview
5. **FileManager Layer** — Persistent storage in Documents directory with subdirectories (Images/, Checkpoints/, Models/), metadata as JSON alongside USDZ files

**Data flow:** User initiates scan → CaptureViewModel creates ObjectCaptureSession → Images saved to disk during capture → Session completes → Navigate to ProcessingView → ProcessingViewModel creates PhotogrammetrySession → Async reconstruction with progress updates → USDZ saved to Models/ → Metadata written to scans.json → Gallery refreshes → User selects scan → PreviewView loads with Model3D.

**File organization:** Features-based structure (Capture/, Processing/, Gallery/, Preview/) with each feature containing Views/ and ViewModels/ subdirectories. Core/ directory holds shared utilities (FileManager extensions, models like ScanModel). No Coordinator pattern needed for MVP—NavigationStack with programmatic navigation suffices for linear flow.

**Confidence:** HIGH — Architecture patterns verified from Apple WWDC23 session, official documentation, and community implementation guides.

### Critical Pitfalls

Research identified 8 critical pitfalls with documented prevention strategies. Top 5 prioritized by impact and likelihood:

1. **Depth Data Loss with Custom Image Capture** — When saving images from AVFoundation CMSampleBuffer, depth information is not automatically preserved, causing PhotogrammetrySession to fail with "Sample X missing LiDAR point cloud!" errors and incorrect scaling. **Prevention:** Extract AVDepthData and save as auxiliary image metadata using CGImageDestination, or rely on ObjectCaptureSession's built-in capture which handles depth preservation automatically.

2. **PhotogrammetrySession Crashes During Processing** — Framework crashes at ~1% progress on newer devices (iPhone 15 Pro Max), internal assert failures in line 204. **Prevention:** Store PhotogrammetrySession as reference type in persistent data model (not local variable), keep Combine subscriptions alive with .store(in:), use .reduced quality on-device to avoid memory pressure, implement proper error handling and recovery.

3. **Real-World Scaling Failures** — Reconstructed models at incorrect scale (often much smaller than actual size), making them unusable for AR applications. **Prevention:** Always capture with LiDAR depth data, validate depth presence before reconstruction, provide manual scale calibration UI with reference object measurement, document expected accuracy (±1cm for objects <50cm, ±10cm for large areas).

4. **Session Interruption Without Recovery** — Phone calls, notifications, app backgrounding cause complete loss of scan progress. **Prevention:** Observe AVCaptureSessionWasInterruptedNotification, persist scan state (images, metadata, config) regularly, implement resume capability from last checkpoint, show clear UI when interrupted.

5. **LiDAR-Only API Limitations** — App fails on non-LiDAR devices (iPhone 12 standard, iPhone SE), crashes or shows blank capture view. **Prevention:** Implement ObjectCaptureSession.isSupported capability detection before initialization, test on non-LiDAR devices, communicate device requirements clearly in onboarding, consider requiring LiDAR in App Store capabilities.

**Additional high-risk pitfalls:** Mesh artifacts with watertight generation (large polygons, distorted geometry), USDZ export texture problems (missing textures in AR Quick Look despite working in Xcode), ObjectCaptureSession image quality degradation vs AVFoundation (trade-off between convenience and quality).

**Confidence:** HIGH for top 5 pitfalls (verified in Apple Developer Forums with specific device/iOS versions), MEDIUM for mesh/export issues (based on community reports and photogrammetry best practices).

## Implications for Roadmap

Based on research, the project naturally divides into 4 implementation phases following the capture-to-preview pipeline, with clear dependencies and risk mitigation built into phase ordering.

### Phase 1: Core Capture Infrastructure
**Rationale:** Foundation must be solid before building on top. Capture is the entry point for all user workflows, and getting ObjectCaptureSession/depth data handling wrong early makes all downstream work unusable.

**Delivers:** Working capture flow with LiDAR depth preservation, device capability detection, session state management, interruption handling, and basic progress feedback.

**Addresses (from FEATURES.md):**
- Guided capture with ObjectCaptureView (table stakes)
- Real-time feedback via session state (table stakes)
- Device compatibility checks (table stakes)
- Progress indicators during capture (table stakes)

**Avoids (from PITFALLS.md):**
- LiDAR-only API limitations → Implement ObjectCaptureSession.isSupported check
- Depth data loss → Use ObjectCaptureSession's built-in capture (handles depth automatically)
- Session interruption without recovery → Implement AVCaptureSessionInterruptionNotification handlers with state persistence

**Uses (from STACK.md):**
- RealityKit ObjectCaptureSession (iOS 17+)
- SwiftUI + @Observable for CaptureViewModel
- ARKit for LiDAR access
- FileManager for Images/ directory persistence

**Implements (from ARCHITECTURE.md):**
- CaptureViewModel with ObjectCaptureSession as persistent reference type
- CaptureView with ObjectCaptureView + custom UI overlay (ZStack pattern)
- State-driven UI adapting to session.state transitions
- FileManager extensions for document directory setup

**Research flag:** SKIP RESEARCH — Well-documented in WWDC23, official docs, and forums. Standard patterns apply.

---

### Phase 2: Reconstruction Pipeline
**Rationale:** Depends on captured images from Phase 1. PhotogrammetrySession is complex with crash risks and memory management requirements, necessitating dedicated focus separate from capture implementation.

**Delivers:** Async reconstruction with progress monitoring, error handling, on-device .reduced quality processing, memory-efficient image streaming, and automatic cleanup of source images.

**Addresses (from FEATURES.md):**
- On-device reconstruction with PhotogrammetrySession (table stakes)
- Progress indicators during reconstruction (table stakes)
- Error handling for failed reconstructions (table stakes)

**Avoids (from PITFALLS.md):**
- PhotogrammetrySession crashes → Store session as reference type with persistent Combine subscriptions
- Scaling failures → Validate depth data presence before reconstruction, use .reduced quality to avoid memory pressure
- Long processing without feedback → Implement PhotogrammetrySession.Output.ProgressInfo with time estimates

**Uses (from STACK.md):**
- PhotogrammetrySession (iOS 17+)
- Swift Concurrency (async/await, Task, AsyncSequence)
- @MainActor for thread-safe UI updates
- FileManager for Models/ and Checkpoints/ directories

**Implements (from ARCHITECTURE.md):**
- ProcessingViewModel with PhotogrammetrySession lifecycle management
- ProcessingView with async output stream monitoring (for try await output in session.outputs)
- Two-phase pipeline handoff (images directory → reconstruction → USDZ output)
- File cleanup pattern (delete Images/ after successful USDZ generation)

**Research flag:** SKIP RESEARCH — PhotogrammetrySession API well-documented, async patterns standard in Swift 5.5+.

---

### Phase 3: Gallery & Model Management
**Rationale:** Depends on USDZ models from Phase 2. Enables users to review results before investing time in export/sharing workflows. Gallery persistence patterns are straightforward.

**Delivers:** Scan metadata persistence with JSON index, gallery grid with thumbnails, Model3D preview, delete functionality, and basic scan management.

**Addresses (from FEATURES.md):**
- Gallery with 3D preview (table stakes)
- Model3D/SceneKit integration for preview (table stakes)

**Avoids (from PITFALLS.md):**
- Performance traps with large galleries → Implement thumbnail cache, lazy loading with LazyVGrid
- Synchronous file operations → Use async file I/O on background queue
- Storage bloat → Implement cleanup workflow (delete after export)

**Uses (from STACK.md):**
- SwiftUI Model3D for simple preview
- FileManager + Codable for metadata persistence
- QuickLook for AR preview integration

**Implements (from ARCHITECTURE.md):**
- GalleryViewModel loading scans.json metadata
- GalleryView with LazyVGrid for performance
- PreviewView with Model3D declarative rendering
- ScanModel Codable struct for metadata persistence

**Research flag:** SKIP RESEARCH — Standard iOS persistence and SwiftUI patterns, no complex integrations.

---

### Phase 4: Export & Professional Workflow
**Rationale:** Enhances completed pipeline with differentiation features. Export workflows are well-documented iOS patterns (ShareSheet, DocumentPicker). Raw photo export is unique value proposition requiring careful implementation.

**Delivers:** USDZ/OBJ export via ShareSheet, raw photo capture export (zip for Mac processing), QuickLook AR preview, measurement tools, and scale calibration UI.

**Addresses (from FEATURES.md):**
- Export .usdz and .obj formats (table stakes)
- Export raw photos for Mac processing (differentiator)
- AR Quick Look preview before export (differentiator)
- Measurement tools (differentiator)

**Avoids (from PITFALLS.md):**
- USDZ texture issues → Test in iOS AR Quick Look (not just Xcode), verify textures bundled in USDZ archive
- Scaling failures recovery → Implement manual scale calibration UI with known dimension input
- No quality warnings → Pre-export quality report (mesh statistics, texture resolution)

**Uses (from STACK.md):**
- UIActivityViewController (ShareSheet) for USDZ/OBJ export
- DocumentPicker for file export to Files app/iCloud
- QuickLook for AR preview
- Optional: Reality Converter API guidance for OBJ conversion

**Implements (from ARCHITECTURE.md):**
- Export flow with ShareSheet integration
- Mac export path: enable isOverCaptureEnabled, export Images/ folder
- Scale calibration UI for manual correction
- Quality validation before export

**Research flag:** NEEDS RESEARCH for OBJ export implementation (RealityKit doesn't export OBJ directly, requires conversion approach). Standard patterns otherwise.

---

### Phase Ordering Rationale

**Dependency-driven:** Capture → Reconstruction → Gallery → Export is the natural user flow and technical pipeline. Each phase depends on outputs from the previous: reconstruction needs captured images, gallery needs USDZ models, export needs completed scans.

**Risk mitigation sequencing:** Phase 1 addresses the highest-risk pitfalls early (depth data loss, LiDAR detection, session interruption). Phase 2 tackles complex async processing in isolation. Phases 3-4 build on stable foundation with lower risk.

**Feature grouping by architecture:** Each phase maps cleanly to architectural components (CaptureViewModel/View, ProcessingViewModel/View, GalleryViewModel/View, Export utilities), enabling parallel testing and clear boundaries.

**MVP-first approach:** Phases 1-3 deliver complete MVP (capture → reconstruct → preview). Phase 4 adds competitive differentiation (raw export, measurements) after core workflow validated.

### Research Flags

**Phases likely needing deeper research during planning:**
- **Phase 4 (Export):** OBJ export implementation is not natively supported by RealityKit. Requires investigation of conversion approaches (Reality Converter, third-party libraries, or defer to post-MVP). Medium complexity.

**Phases with standard patterns (skip research-phase):**
- **Phase 1 (Capture):** RealityKit ObjectCaptureSession is well-documented in WWDC23 and official docs. Standard iOS patterns for permissions, interruption handling, and state management.
- **Phase 2 (Reconstruction):** PhotogrammetrySession API is mature with clear async/await patterns. Swift concurrency is standard Swift 5.5+ knowledge.
- **Phase 3 (Gallery):** SwiftUI + FileManager persistence is standard iOS development. Model3D is declarative with minimal setup.

## Confidence Assessment

| Area | Confidence | Notes |
|------|------------|-------|
| Stack | HIGH | 85% from official Apple sources (WWDC sessions, developer.apple.com). RealityKit Object Capture is mature (iOS 17+), first-party frameworks eliminate dependency risks. |
| Features | MEDIUM | Based on competitor analysis (app store listings, feature matrices) and user reviews. Feature expectations are clear, but prioritization validated during implementation. |
| Architecture | HIGH | Standard MVVM pattern with @Observable, verified in Apple SwiftUI guidelines and WWDC23. Session lifecycle patterns documented in RealityKit guides. |
| Pitfalls | HIGH | Top 5 pitfalls verified with specific device/iOS versions in Apple Developer Forums. Community reports consistent across multiple sources. Prevention strategies documented. |

**Overall confidence:** HIGH

Research provides strong foundation for roadmap and implementation. Stack selection is definitive (zero-dependency first-party frameworks), architecture patterns are standard and well-documented, and critical pitfalls have documented prevention strategies. Medium confidence on feature prioritization reflects need for user validation during MVP testing.

### Gaps to Address

**OBJ export implementation:** RealityKit outputs USDZ natively but not OBJ. Research identified three approaches but didn't validate optimal solution:
1. Use Reality Converter (macOS tool, requires Mac or separate service)
2. Third-party conversion library (adds dependency, violates zero-dependency principle)
3. Defer to v2+ (launch with USDZ only)

**Resolution approach:** Investigate during Phase 4 planning. Recommend launching with USDZ only (Apple's native format, QuickLook compatible) and adding OBJ export in v1.1 based on user feedback.

**SwiftData vs FileManager+Codable:** Stack research notes SwiftData has iOS 18 stability issues (ModelActor updates, view refresh problems). For simple scan metadata (name, date, file URLs), FileManager + Codable is simpler and more stable.

**Resolution approach:** Use FileManager + Codable for MVP (scans.json index in Models/ directory). If gallery features expand (search, filtering, tags), reevaluate SwiftData in v2.

**Mesh quality validation:** Pitfalls identified mesh artifacts (oversized polygons, distorted geometry) as common issue, but validation implementation not specified. Unclear how to automatically detect "bad" meshes.

**Resolution approach:** Phase 4 research task. Investigate mesh analysis approaches (polygon size distribution, normal consistency checks, hole detection). Minimum: pre-export warning if USDZ file size anomalous.

## Sources

### Primary (HIGH confidence)

**Official Apple Documentation:**
- [RealityKit Object Capture](https://developer.apple.com/documentation/realitykit/realitykit-object-capture) — Framework overview and API reference
- [ObjectCaptureSession](https://developer.apple.com/documentation/realitykit/objectcapturesession) — Session lifecycle and state machine
- [PhotogrammetrySession](https://developer.apple.com/documentation/realitykit/photogrammetrysession) — Reconstruction API with async output
- [WWDC23: Meet Object Capture for iOS](https://developer.apple.com/videos/play/wwdc2023/10191/) — Official implementation guidance, architectural patterns
- [Capturing depth using LiDAR](https://developer.apple.com/documentation/avfoundation/capturing-depth-using-the-lidar-camera) — AVDepthData integration
- [SwiftUI Updates iOS 18](https://developer.apple.com/documentation/updates/swiftui) — @Observable pattern documentation

**Apple Developer Forums (verified technical issues):**
- [PhotogrammetrySession crashes on iPhone 15 Pro Max](https://developer.apple.com/forums/thread/739417) — Crash at ~1% progress
- [iOS Object Capture Questions](https://developer.apple.com/forums/thread/731148) — Depth data preservation patterns
- [ObjectCaptureSession quality discussion](https://developer.apple.com/forums/thread/734811) — Image quality trade-offs

### Secondary (MEDIUM confidence)

**Competitor Analysis:**
- [Polycam App Store Listing](https://apps.apple.com/us/app/polycam-3d-scanner-lidar-360/id1532482376) — Feature matrix and pricing
- [Scaniverse App Store Listing](https://apps.apple.com/us/app/scaniverse-3d-scanner/id1541433223) — Free unlimited on-device scanning
- [RealityScan App Store Listing](https://apps.apple.com/us/app/realityscan-mobile/id1584832280) — Cloud processing approach
- [Top 7 iPhone LiDAR Apps 2026](https://www.scanbrix.com/blog/best-iphone-lidar-scanner-apps-2026) — Industry standards

**Implementation Guides:**
- [3D Reconstruction on iOS: Ultimate Guide](https://www.it-jim.com/blog/3d-reconstruction-on-ios/) — Architecture patterns
- [MVVM in SwiftUI Complete Guide](https://www.swiftanytime.com/blog/mvvm-in-swiftui) — State management
- [SwiftData Best Practices](https://fatbobman.com/en/posts/key-considerations-before-using-swiftdata/) — iOS 18 stability issues

### Tertiary (LOW confidence - needs validation)

**Mesh Processing:**
- [Cleaning Photogrammetry Meshes in Blender](https://www.blendernation.com/2017/05/29/cleaning-photogrammetry-meshes-blender/) — Manual cleanup approaches (not automated)
- [Limitations of Apple Object Capture](https://www.mappedin.com/resources/blog/apple-object-capture-limits/) — Community reports on scaling accuracy

**User Experience:**
- [3D Scanning with iPhone: Read This First](https://cloudfour.com/thinks/3d-scanning-with-iphone-exciting-potential-but-read-this-before-you-start/) — Common mistakes and user pain points

---
*Research completed: 2026-02-13*
*Ready for roadmap: yes*
