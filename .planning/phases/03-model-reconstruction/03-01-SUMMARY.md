---
phase: 03-model-reconstruction
plan: 01
subsystem: reconstruction
tags: [photogrammetry, realitykit, usdz, task-detached, swift-concurrency]

# Dependency graph
requires:
  - phase: 02-guided-capture
    provides: "CaptureFolderManager with imagesURL/snapshotsURL for PhotogrammetrySession input"
provides:
  - "ReconstructionError enum mapping PhotogrammetrySession.Error to user-facing strings"
  - "ReconstructionViewModel driving reconstruction lifecycle off MainActor"
  - "USDZ output saved to Documents/Models/{sessionID}.usdz"
affects: [03-02-PLAN, preview, export]

# Tech tracking
tech-stack:
  added: [PhotogrammetrySession, RealityKit photogrammetry]
  patterns: [nonisolated-off-mainactor, task-detached-for-heavy-computation, mainactor-run-for-ui-updates]

key-files:
  created:
    - ObjectCraft/Features/Reconstruction/Models/ReconstructionError.swift
    - ObjectCraft/Features/Reconstruction/ViewModels/ReconstructionViewModel.swift
  modified:
    - ObjectCraft.xcodeproj/project.pbxproj

key-decisions:
  - "nonisolated runPhotogrammetry method for genuine off-MainActor execution"
  - "MainActor.run for all property updates from background thread"
  - "Task.detached(priority: .userInitiated) for PhotogrammetrySession"
  - ".reduced detail level (only option on iOS)"
  - "Simulator stub with progress simulation for development builds"

patterns-established:
  - "nonisolated + MainActor.run: Heavy computation in nonisolated methods called from Task.detached, UI updates via await MainActor.run {}"
  - "ProcessingStage display names: Switch mapping PhotogrammetrySession.Output.ProcessingStage to user-facing strings"
  - "Output path convention: Documents/Models/{sessionID}.usdz"

# Metrics
duration: 4min
completed: 2026-02-18
---

# Phase 3 Plan 1: Reconstruction ViewModel Summary

**ReconstructionViewModel with nonisolated PhotogrammetrySession execution, full output case handling, and ReconstructionError domain mapping**

## Performance

- **Duration:** 4 min
- **Started:** 2026-02-18T14:34:24Z
- **Completed:** 2026-02-18T14:38:44Z
- **Tasks:** 1
- **Files modified:** 3

## Accomplishments
- ReconstructionError enum mapping all 3 PhotogrammetrySession.Error cases (invalidImages, invalidOutput, insufficientStorage) to user-facing LocalizedError descriptions
- ReconstructionViewModel with @MainActor @Observable driving full reconstruction lifecycle (idle -> running -> completed/failed)
- Nonisolated runPhotogrammetry runs genuinely off MainActor via Task.detached, all UI updates through MainActor.run
- Full PhotogrammetrySession.Output handling: progress, progressInfo (ETA + stage), requestComplete, requestError, processingComplete, processingCancelled, invalidSample, skippedSample, stitchingIncomplete, automaticDownsampling, inputComplete
- USDZ output to Documents/Models/{sessionID}.usdz with directory auto-creation
- Cancellation support via task cancellation
- Simulator stub simulating progress 0-100% in 3 seconds

## Task Commits

Each task was committed atomically:

1. **Task 1: Create ReconstructionError enum and ReconstructionViewModel** - `974c52e` (feat)

**Plan metadata:** (pending)

## Files Created/Modified
- `ObjectCraft/Features/Reconstruction/Models/ReconstructionError.swift` - Typed error enum with init(from: PhotogrammetrySession.Error) mapping and LocalizedError conformance
- `ObjectCraft/Features/Reconstruction/ViewModels/ReconstructionViewModel.swift` - Observable ViewModel with Task.detached photogrammetry, progress/ETA/stage publishing, cancellation
- `ObjectCraft.xcodeproj/project.pbxproj` - Updated by xcodegen to include new files

## Decisions Made
- Used `nonisolated private func runPhotogrammetry` instead of regular MainActor-isolated method to ensure PhotogrammetrySession genuinely runs off MainActor thread
- Chose `await MainActor.run {}` for all property mutations from nonisolated context (required by Swift 6 strict concurrency)
- `ProcessingStage` is at `PhotogrammetrySession.Output.ProcessingStage` (not nested under ProgressInfo) per actual iOS SDK
- `invalidImages(URL)` and `invalidOutput(URL)` pattern-matched with wildcard `_` since URL detail not needed for error mapping
- Static `displayName(for:)` helper marked nonisolated to be callable from nonisolated context without MainActor hop
- Handled `inputComplete` output case (present in SDK but not mentioned in plan) with no-op break

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Fixed ProcessingStage type path**
- **Found during:** Task 1 (initial build)
- **Issue:** Plan specified `PhotogrammetrySession.Output.ProgressInfo.ProcessingStage` but SDK has it at `PhotogrammetrySession.Output.ProcessingStage`
- **Fix:** Corrected the type path in displayName helper
- **Files modified:** ReconstructionViewModel.swift
- **Verification:** Build succeeds
- **Committed in:** 974c52e

**2. [Rule 1 - Bug] Fixed PhotogrammetrySession.Error pattern matching**
- **Found during:** Task 1 (initial build)
- **Issue:** `invalidImages` and `invalidOutput` have associated URL values in the SDK; plan didn't account for this
- **Fix:** Used wildcard pattern matching `case .invalidImages(_):` and `case .invalidOutput(_):`
- **Files modified:** ReconstructionError.swift
- **Verification:** Build succeeds
- **Committed in:** 974c52e

**3. [Rule 1 - Bug] Added missing inputComplete output case**
- **Found during:** Task 1 (reviewing SDK Output enum)
- **Issue:** SDK includes `.inputComplete` case not mentioned in plan; `@unknown default` would catch it but explicit handling is cleaner
- **Fix:** Added explicit `case .inputComplete: break`
- **Files modified:** ReconstructionViewModel.swift
- **Verification:** Build succeeds with no warnings
- **Committed in:** 974c52e

---

**Total deviations:** 3 auto-fixed (3 bug fixes)
**Impact on plan:** All fixes necessary for compilation. No scope creep.

## Issues Encountered
- Initial build failed due to incorrect ProcessingStage type path from plan -- resolved by checking actual SDK swiftinterface

## User Setup Required
None - no external service configuration required.

## Next Phase Readiness
- ReconstructionViewModel ready for UI integration in Plan 02 (ReconstructionView)
- CaptureFolderManager provides imagesURL/snapshotsURL consumed by startReconstruction()
- Output model URL (Documents/Models/{sessionID}.usdz) ready for preview/export phases

## Self-Check: PASSED

- FOUND: ObjectCraft/Features/Reconstruction/Models/ReconstructionError.swift
- FOUND: ObjectCraft/Features/Reconstruction/ViewModels/ReconstructionViewModel.swift
- FOUND: .planning/phases/03-model-reconstruction/03-01-SUMMARY.md
- FOUND: commit 974c52e

---
*Phase: 03-model-reconstruction*
*Completed: 2026-02-18*
