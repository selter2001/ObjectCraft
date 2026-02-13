# ObjectCraft

## What This Is

A professional 3D object scanning app for iOS 18+ that leverages Apple's RealityKit Object Capture API to create high-fidelity 3D models from photographs. Users capture objects by photographing them from multiple angles, then reconstruct detailed 3D models on-device or export raw captures for Mac-based processing. Built as a portfolio-grade showcase of modern Swift/SwiftUI development.

## Core Value

Users can turn any physical object into a high-quality 3D model (.usdz/.obj) through a guided, error-proof scanning workflow — from capture to export in one session.

## Requirements

### Validated

(None yet — ship to validate)

### Active

- [ ] Guided object capture with bounding box and orientation points
- [ ] On-device reconstruction at highest quality (.detail) on Apple Silicon devices
- [ ] Export raw capture data for Mac-based reconstruction
- [ ] Export finished models as .usdz or .obj via ShareSheet
- [ ] Scan gallery with history of all completed scans
- [ ] 3D model preview with rotation and zoom gestures
- [ ] Progress indicator (percentage) during reconstruction
- [ ] Full error handling (no LiDAR, low light, session interruption, unsupported device)
- [ ] Modern, minimalist SwiftUI interface
- [ ] Professional repository structure (README EN/PL, LICENSE, proper project files)

### Out of Scope

- AR placement of scanned models — complexity not justified for v1, simple preview sufficient
- Cloud-based reconstruction — no server infrastructure needed for portfolio project
- User accounts / authentication — single-user local app
- Video-based capture — photo-based Object Capture only
- Real-time mesh preview during capture — rely on Object Capture's built-in guidance

## Context

- **Platform:** iOS 18+, targeting iPhone/iPad with LiDAR (iPhone 12 Pro+, iPad Pro)
- **Frameworks:** RealityKit (Object Capture), ARKit, Combine, SwiftUI
- **Architecture:** MVVM with clear separation of DataModel, ViewModels, and Views
- **Object Capture API:** Uses `ObjectCaptureSession` for guided capture and `PhotogrammetrySession` for reconstruction
- **On-device reconstruction:** Available on devices with Apple Silicon (A14+ for basic, M-series for full quality)
- **Build target:** Xcode 15+, Swift 5.9+, zero warnings
- **Repository:** Public GitHub repo, MIT license
- **Documentation:** Bilingual README (English + Polish), LICENSE file, proper .gitignore

## Constraints

- **Tech stack:** Swift/SwiftUI only — no UIKit wrappers, no third-party dependencies for core functionality
- **iOS version:** iOS 18+ minimum — leverages latest RealityKit Object Capture APIs
- **Hardware:** LiDAR sensor required for guided capture; graceful degradation message for non-LiDAR devices
- **Reconstruction quality:** `.detail` level (highest) — accept longer processing time for best results
- **Storage:** Local-only persistence for scan gallery (no cloud sync)

## Key Decisions

| Decision | Rationale | Outcome |
|----------|-----------|---------|
| iOS 18+ minimum | Access to latest Object Capture APIs and RealityKit improvements | — Pending |
| On-device + Mac dual reconstruction | Broader usability — not all devices can reconstruct locally | — Pending |
| Model3D for preview (not AR) | Simpler, sufficient for portfolio scope, avoids AR session complexity | — Pending |
| No third-party dependencies | Showcase pure Apple framework proficiency | — Pending |
| MIT license | Standard for portfolio/open-source projects | — Pending |

---
*Last updated: 2026-02-13 after initialization*
