---
phase: 02-guided-capture
plan: 02
subsystem: guided-capture-ui
tags: [object-capture, viewmodel, swiftui, lidar, session-management]
requires:
  - 02-01 (CaptureError, LiDARDetectionService, CaptureFolderManager)
provides:
  - CaptureViewModel with ObjectCaptureSession lifecycle
  - GuidedCaptureView wrapping ObjectCaptureView with 4-state controls
  - ContentView navigation to guided capture flow
affects:
  - 03-xx (reconstruction will consume completed capture sessions)
tech_stack:
  added:
    - ObjectCaptureView (RealityKit/SwiftUI)
    - ObjectCaptureSession state polling pattern
  patterns:
    - "@Observable with @ObservationIgnored for session property"
    - "State polling (500ms) instead of stateUpdates AsyncSequence"
    - "User-triggered startDetecting() after ObjectCaptureView mount"
key_files:
  created:
    - ObjectCraft/Features/Scanning/ViewModels/CaptureViewModel.swift
    - ObjectCraft/Features/Scanning/Views/GuidedCaptureView.swift
  modified:
    - ObjectCraft/App/ContentView.swift
decisions:
  - "State polling (500ms) instead of stateUpdates AsyncSequence for on-device reliability"
  - "User-triggered startDetecting() matching Apple's GuidedCapture sample pattern"
  - "@ObservationIgnored on objectCaptureSession — separate hasActiveSession Bool for view reactivity"
  - "completedView checked at top-level body, not gated by hasActiveSession"
  - "onDisappear guards against cancelCapture() when session is completed"
metrics:
  completed: 2026-02-18
---

# Phase 02 Plan 02: CaptureViewModel, GuidedCaptureView, and ContentView Integration Summary

## One-liner

ObjectCaptureSession lifecycle with 500ms state polling, 4-state capture UI overlay on ObjectCaptureView, and NavigationStack entry from ContentView.

## What Was Built

Complete guided capture flow from app launch to scan completion:

1. **CaptureViewModel** — Manages ObjectCaptureSession lifecycle with direct state polling (500ms). Handles session creation, startDetecting(), startCapturing(), finish, cancel, flip object, and resume from background. Uses @Observable with @ObservationIgnored on session property to decouple session assignment from SwiftUI reactivity.

2. **GuidedCaptureView** — Wraps Apple's ObjectCaptureView with state-driven control overlay:
   - `.ready` state: "Center the dot on your object" guidance + "Continue" button (triggers startDetecting)
   - `.detecting` state: Bounding box visible + "Start Capture" button
   - `.capturing` state: Image count pill, "Slowly move around" guidance, "Flip Object" (when scan pass complete), "Finish" button (disabled until first image)
   - `.completed` state: "Scan Complete" screen with image count and "Done" button
   - `.failed` state: Error display with "Try Again" and "Cancel" buttons
   - LiDAR unavailable: Orange warning icon, clear error message from LiDARDetectionService, "Back" button

3. **ContentView** — NavigationStack with three permission states (notDetermined, authorized, denied). Authorized state shows "Start Scanning" NavigationLink to GuidedCaptureView.

## Key Decisions

| Decision | Rationale |
|----------|-----------|
| State polling instead of stateUpdates | stateUpdates AsyncSequence proved unreliable on device — missed state transitions; 500ms polling catches all transitions |
| User-triggered startDetecting() | ObjectCaptureView's AR pipeline must be running before startDetecting() works; auto-calling on session creation causes invalidState("running") |
| @ObservationIgnored on session | ObjectCaptureSession assignment doesn't trigger SwiftUI updates; separate hasActiveSession Bool property drives view switching |
| completedView at top-level body | Must not be gated by hasActiveSession — session cleanup on dismiss would hide completion screen before user sees it |
| onDisappear guards .completed | Prevents cancelCapture() from resetting state when completion screen is showing after "Done" tapped |
| Finish button disabled at 0 images | Prevents finishing before SLAM initializes and any images are captured |

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 1 - Bug] Replaced stateUpdates AsyncSequence with 500ms polling**
- **Found during:** On-device testing of all tasks
- **Issue:** stateUpdates AsyncSequence missed state transitions on physical device — session would transition to .detecting or .capturing but the listener never fired
- **Fix:** Replaced AsyncSequence listener with a polling Task that reads session.state every 500ms
- **Files modified:** CaptureViewModel.swift
- **Commit:** 88fc7bc

**2. [Rule 1 - Bug] Added startDetecting() as explicit user-triggered step**
- **Found during:** Task testing on device
- **Issue:** Auto-calling startDetecting() after session creation caused invalidState("running") crash — AR pipeline not yet running at that point
- **Fix:** startDetecting() is now called only when user taps "Continue" button, after ObjectCaptureView has mounted and initialized the AR pipeline
- **Files modified:** CaptureViewModel.swift, GuidedCaptureView.swift
- **Commit:** da7f169

**3. [Rule 1 - Bug] Removed async/await from session.start() and finish()**
- **Found during:** Compilation
- **Issue:** Plan assumed session.start() and finish() were async/throwing; iOS 26 SDK has them as synchronous, non-throwing
- **Fix:** Removed async/await wrappers; session.start() called directly with imagesDirectory and configuration parameters
- **Files modified:** CaptureViewModel.swift

**4. [Rule 1 - Bug] Fixed completedView gating**
- **Found during:** On-device completion flow testing
- **Issue:** completedView was gated behind hasActiveSession check; resetSession() cleared hasActiveSession before dismiss completed, causing completion screen to flash off
- **Fix:** completedView elevated to top-level ZStack check, evaluated before hasActiveSession branching
- **Files modified:** GuidedCaptureView.swift
- **Commit:** 846ab67

**5. [Rule 2 - Missing] Added onDisappear guard for completed sessions**
- **Found during:** Navigation testing after scan completion
- **Issue:** Navigating back from GuidedCaptureView always called cancelCapture(), which reset captureState and wiped the completion screen
- **Fix:** onDisappear checks captureState != .completed before calling cancelCapture()
- **Files modified:** GuidedCaptureView.swift

## Self-Check: PASSED

### Files Verified Present

- [x] ObjectCraft/Features/Scanning/ViewModels/CaptureViewModel.swift — contains @Observable, @ObservationIgnored, startStatePolling(), syncState(), 500ms polling
- [x] ObjectCraft/Features/Scanning/Views/GuidedCaptureView.swift — contains ObjectCaptureView, 4-state captureControls, completedView at top-level body, onDisappear guard
- [x] ObjectCraft/App/ContentView.swift — contains NavigationStack, NavigationLink to GuidedCaptureView

### Must-haves

- [x] User can start capture session and see ObjectCaptureView with bounding box and orientation feedback
- [x] App detects non-LiDAR devices and shows clear error message instead of capture UI
- [x] User sees real-time capture feedback via ObjectCaptureView (coverage dial, lighting warnings)
- [x] Capture session preserves state when interrupted and allows resume when app returns to foreground
- [x] Captured images with depth data saved to disk in Documents/Captures/{sessionID}/Images/

### Key Links

- [x] CaptureViewModel → ObjectCaptureSession (session.start with CaptureFolderManager URLs)
- [x] CaptureViewModel → LiDARDetectionService (checkCapability called before session creation)
- [x] CaptureViewModel → CaptureFolderManager (session directory setup)
- [x] GuidedCaptureView → CaptureViewModel (@State private var viewModel)
- [x] GuidedCaptureView → scenePhase (@Environment for interruption handling)
- [x] ContentView → GuidedCaptureView (NavigationLink from authorized state)

### User Verification

Verified on physical device by user: "wszystko dziala ladnie" (everything works nicely) — 2026-02-18.

### Issues

None — all issues from on-device debugging resolved.
