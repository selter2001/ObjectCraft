---
phase: 02-guided-capture
plan: 01
subsystem: capture-foundation
tags: [services, error-handling, file-management, lidar-detection]
requires:
  - 01-01 (Xcode project structure)
provides:
  - CaptureError typed error enum
  - LiDARDetectionService for device capability checking
  - CaptureFolderManager for session directory structure
affects:
  - 02-02 (CaptureViewModel will consume these services)
tech_stack:
  added:
    - ARKit (scene reconstruction check)
    - RealityKit (ObjectCaptureSession support check)
  patterns:
    - "@Observable macro (not ObservableObject)"
    - "Sendable structs for thread safety"
    - "Conditional compilation for simulator support"
    - "LocalizedError for user-facing error descriptions"
key_files:
  created:
    - ObjectCraft/Features/Scanning/Models/CaptureError.swift
    - ObjectCraft/Core/Services/LiDARDetectionService.swift
    - ObjectCraft/Core/Services/CaptureFolderManager.swift
  modified:
    - ObjectCraft.xcodeproj/project.pbxproj
  removed:
    - ObjectCraft/Features/Scanning/Models/.gitkeep
    - ObjectCraft/Core/Services/.gitkeep
key_decisions:
  - decision: "Use @Observable instead of ObservableObject"
    rationale: "iOS 17+ modern pattern, simpler than Combine, aligns with project decisions"
    impact: "LiDARDetectionService is cleaner and future-proof"
  - decision: "Conditional compilation for ObjectCaptureSession in simulator"
    rationale: "RealityKit ObjectCaptureSession only available on physical devices with LiDAR"
    impact: "Project builds in simulator, but LiDAR detection correctly returns false"
  - decision: "CaptureFolderManager as Sendable struct (not class)"
    rationale: "Value type with no mutable state, ensures Swift 6 strict concurrency compliance"
    impact: "Thread-safe by design, can be passed across actor boundaries"
  - decision: "Framework-agnostic error enum"
    rationale: "CaptureError wraps error description strings, not ObjectCaptureSession.Error types"
    impact: "Error enum can be used in contexts without RealityKit imports"
patterns_established:
  - "Dual capability checks (ARKit + RealityKit) for robust LiDAR detection"
  - "Documents/Captures/{sessionID}/Images/ directory structure matching ObjectCaptureSession requirements"
  - "Throwing init pattern for directory creation that can fail"
  - "Computed properties for derived URLs (imagesURL, snapshotsURL)"
duration: "3.5 minutes (207 seconds)"
completed: "2026-02-13T10:53:23Z"
---

# Phase 02 Plan 01: Capture Foundation Services Summary

**One-liner:** LiDAR detection service with dual ARKit+RealityKit checks, Swift 6 compliant typed capture errors with user-facing descriptions, and session folder manager creating ObjectCaptureSession-ready directory structure

## Performance

**Execution time:** 3.5 minutes (207 seconds)
**Tasks completed:** 2/2
**Commits:** 2 (1 per task)
**Build status:** Clean build with zero errors under Swift 6 strict concurrency

## Accomplishments

Created three production-ready foundation services for guided capture feature:

1. **CaptureError enum**: LocalizedError-conforming enum with 5 specific error cases (`lidarNotSupported`, `sessionFailed`, `insufficientStorage`, `directoryCreationFailed`, `sessionInterrupted`). Each case provides user-readable error descriptions. Framework-agnostic design wraps error description strings rather than framework-specific types.

2. **LiDARDetectionService**: @Observable service using @MainActor for UI-bound properties. Performs dual capability check using BOTH `ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)` AND `ObjectCaptureSession.isSupported`. Includes conditional compilation for simulator builds (ObjectCaptureSession device-only limitation). Provides detailed error messages listing required hardware and iOS version.

3. **CaptureFolderManager**: Sendable struct managing file system organization. Creates `Documents/Captures/{UUID}/Images/` and `Documents/Captures/{UUID}/Snapshots/` directories with throwing init. Provides computed properties for imagesURL/snapshotsURL, cleanup() method for directory removal, and getCapturedImageCount() for HEIC file counting. Thread-safe using FileManager.default directly (Swift 6 compliant).

All services follow MVVM structure, compile cleanly under Swift 6 strict concurrency, and are ready for CaptureViewModel consumption in Plan 02.

## Task Commits

| Task | Description | Commit | Files |
|------|-------------|--------|-------|
| 1 | Create CaptureError enum and LiDARDetectionService | 5306337 | CaptureError.swift, LiDARDetectionService.swift |
| 2 | Create CaptureFolderManager for session directories | b524b31 | CaptureFolderManager.swift, removed 2x .gitkeep |

## Files Created

- **ObjectCraft/Features/Scanning/Models/CaptureError.swift** (1114 bytes): Typed error enum with LocalizedError conformance
- **ObjectCraft/Core/Services/LiDARDetectionService.swift** (1342 bytes): @Observable LiDAR detection service with dual capability checks
- **ObjectCraft/Core/Services/CaptureFolderManager.swift** (2811 bytes): Sendable folder manager struct for capture session directories

## Files Modified

- **ObjectCraft.xcodeproj/project.pbxproj**: Added 3 new Swift source files to build phases

## Files Removed

- **ObjectCraft/Features/Scanning/Models/.gitkeep**: Directory now contains CaptureError.swift
- **ObjectCraft/Core/Services/.gitkeep**: Directory now contains LiDARDetectionService.swift and CaptureFolderManager.swift

## Decisions Made

**1. Use @Observable instead of ObservableObject**
- **Context:** iOS 17+ modern SwiftUI observation pattern vs. legacy Combine-based approach
- **Decision:** LiDARDetectionService uses @Observable macro
- **Rationale:** Simpler API, better performance, aligns with project decisions documented in Phase 01
- **Impact:** Cleaner service code, future-proof pattern for remaining ViewModels

**2. Conditional compilation for ObjectCaptureSession in simulator**
- **Context:** RealityKit's ObjectCaptureSession.isSupported crashes in simulator builds
- **Decision:** Wrap check in `#if targetEnvironment(simulator)` with false fallback
- **Rationale:** ObjectCaptureSession requires physical LiDAR hardware, not available in simulators
- **Impact:** Project builds and runs in simulator (essential for testing), correctly reports LiDAR unavailable

**3. CaptureFolderManager as Sendable struct (not class)**
- **Context:** Swift 6 strict concurrency requires explicit Sendable conformance
- **Decision:** Implement as value type struct with no mutable state after init
- **Rationale:** No state mutation after initialization, naturally thread-safe
- **Impact:** Can be safely passed across actor boundaries, cleaner than adding @unchecked Sendable to class

**4. Framework-agnostic error enum**
- **Context:** CaptureError.sessionFailed could wrap ObjectCaptureSession.Error type
- **Decision:** Wrap error description String instead of framework types
- **Rationale:** Avoids RealityKit import requirement in error-handling contexts
- **Impact:** Error enum can be used throughout app without framework coupling

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Added conditional compilation for simulator builds**
- **Found during:** Task 1 verification (xcodebuild failed)
- **Issue:** `ObjectCaptureSession.isSupported` caused "cannot find 'ObjectCaptureSession' in scope" error in simulator builds. RealityKit's ObjectCaptureSession is only available on physical devices with LiDAR hardware.
- **Fix:** Added `#if targetEnvironment(simulator)` preprocessor directive to return `false` for RealityKit support in simulator builds, preserving dual-check logic for device builds
- **Files modified:** LiDARDetectionService.swift
- **Commit:** Included in Task 1 commit (5306337)
- **Rationale:** Rule 1 applies - code didn't work as intended (build failure). This is a correctness fix, not an architectural change. Essential for development workflow since testing in simulator is required throughout development.

## Issues Encountered

None beyond the auto-fixed simulator compatibility issue above.

## User Setup Required

None. All services are self-contained and work without additional configuration. LiDAR detection will correctly report hardware unavailability in simulator or on non-LiDAR devices.

## Next Phase Readiness

**Ready for Plan 02 (CaptureViewModel):** All required foundation services are in place:
- CaptureError provides typed error handling for ViewModel
- LiDARDetectionService provides device capability checking before starting capture
- CaptureFolderManager provides ready-to-use directory URLs for ObjectCaptureSession initialization

**Blockers:** None

**Dependencies satisfied:**
- ✅ Project structure from 01-01
- ✅ MVVM directories created
- ✅ Swift 6 strict concurrency enabled

**Next steps:**
- Plan 02: Create CaptureViewModel consuming these services
- Plan 03: Build SwiftUI capture views using the ViewModel

## Self-Check: PASSED

**Files verified:**
```
FOUND: ObjectCraft/Features/Scanning/Models/CaptureError.swift
FOUND: ObjectCraft/Core/Services/LiDARDetectionService.swift
FOUND: ObjectCraft/Core/Services/CaptureFolderManager.swift
```

**Commits verified:**
```
FOUND: 5306337 (Task 1)
FOUND: b524b31 (Task 2)
```

**Build verification:**
```
BUILD SUCCEEDED (iOS Simulator, iPhone 17 Pro)
Zero errors in ObjectCraft source files
Zero warnings in ObjectCraft source files
```

All claims in this summary are verified and accurate.
