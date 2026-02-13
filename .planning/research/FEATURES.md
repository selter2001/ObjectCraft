# Feature Landscape

**Domain:** iOS 3D Object Scanning
**Researched:** 2026-02-13
**Confidence:** MEDIUM

## Table Stakes

Features users expect. Missing = product feels incomplete.

| Feature | Why Expected | Complexity | Notes |
|---------|--------------|------------|-------|
| Guided capture with real-time feedback | Industry standard (RealityScan AR guidance, Polycam live preview) | Medium | RealityKit ObjectCaptureSession provides this via PhotogrammetrySession delegate |
| Multiple export formats (.usdz, .obj) | All competitors support 2+ formats | Low | iOS native ShareSheet handles this well |
| On-device processing | Privacy-focused users expect it (Scaniverse completely free on-device) | Medium | PhotogrammetrySession on iOS 17+ enables this |
| Gallery with 3D preview | Users need to review scans before exporting | Medium | SceneKit/RealityKit for interactive preview required |
| Basic mesh cleanup (crop/rotate) | Scans always need adjustment | Medium | Manual selection tools expected |
| Error handling for poor captures | Users will scan reflective/small objects incorrectly | Low | Good UX prevents frustration |
| Progress indicators during reconstruction | Processing takes 30s-5min, users need feedback | Low | Critical for user confidence |
| Measurement/scale reference | "Inch-level accuracy" is marketing standard | Medium | Users expect to know object dimensions |

## Differentiators

Features that set product apart. Not expected, but valued.

| Feature | Value Proposition | Complexity | Notes |
|---------|-------------------|------------|-------|
| Export raw photo captures for Mac processing | Professionals want desktop PhotogrammetrySession quality | Low | Zip photos + metadata, huge value for portfolio context |
| Offline-first with no cloud dependency | Privacy + works anywhere | Low | Perfect positioning vs Polycam cloud processing |
| Simple, focused object scanning only | Avoids feature bloat of room/360/floor plans | Low | Clear product positioning |
| Educational scanning guidance | Teach users how to scan better | Medium | In-app tips during capture (e.g., "move slower", "more angles needed") |
| Scan quality prediction before processing | Prevent wasted time on bad captures | High | Analyze photo coverage, overlap, blur before reconstruction |
| Custom texture resolution selection | Power users want control | Low | PhotogrammetrySession supports detail levels |
| Batch export to multiple formats | Save time for power users | Low | Generate .usdz + .obj + .stl simultaneously |
| AR Quick Look preview before export | See model in real-world context | Medium | Native iOS feature, easy integration |

## Anti-Features

Features to explicitly NOT build.

| Anti-Feature | Why Avoid | What to Do Instead |
|--------------|-----------|-------------------|
| Cloud backup/sync | Adds complexity, privacy concerns, backend costs | Local-only storage, let users manage via Files app |
| Social sharing/community maps | Scope creep, moderation burden (Scaniverse complaints) | Focus on individual workflow |
| Room/space/floor plan scanning | Different use case, different UX, feature bloat | Stay focused on object scanning |
| 360° panorama mode | Unrelated to 3D object capture | Recommend dedicated apps |
| In-app 3D editing tools | Complex, duplicates Blender/Maya features | Export to professional tools |
| LiDAR-only mode | Limits audience (only Pro devices), photogrammetry works on all iOS 18+ | Photogrammetry first, LiDAR as enhancement |
| Subscription/freemium model | Portfolio project focus, avoid monetization complexity | Free with no paywalls |
| Web viewer/sharing links | Backend infrastructure for portfolio app | ShareSheet for native sharing |

## Feature Dependencies

```
Guided Capture (PhotogrammetrySession)
    └──requires──> Camera Permissions
    └──requires──> ARKit Session
    └──enables──> Quality Prediction

3D Preview (Gallery)
    └──requires──> Reconstruction Complete
    └──requires──> SceneKit/RealityKit Integration
    └──enables──> AR Quick Look

Export Functionality
    └──requires──> Reconstruction Complete
    └──requires──> File System Access
    └──enables──> Batch Export
    └──enables──> Raw Photo Export

Measurement Tools
    └──requires──> 3D Preview Active
    └──requires──> Mesh Geometry Access
```

### Dependency Notes

- **Guided Capture requires ARKit Session:** PhotogrammetrySession depends on ARKit for camera tracking and real-time feedback
- **3D Preview requires Reconstruction:** Can't preview until PhotogrammetrySession completes processing
- **Batch Export enhances Export:** Once basic export works, adding multiple formats is straightforward
- **Quality Prediction enhances Guided Capture:** Analyzing photo coverage before reconstruction prevents bad scans

## MVP Recommendation

### Launch With (v1)

Minimum viable product — what's needed to validate the concept.

- [x] Guided photogrammetry capture with RealityKit Object Capture — Core value proposition
- [x] On-device reconstruction (PhotogrammetrySession) — Table stakes for privacy
- [x] Gallery with 3D preview (SceneKit/RealityKit) — Users need to review results
- [x] Export .usdz and .obj via ShareSheet — Standard format support
- [x] Basic error handling (device compatibility, failed scans) — Prevents crashes/frustration
- [x] Progress indicators during capture and reconstruction — UX essential

### Add After Validation (v1.1+)

Features to add once core is working and user feedback gathered.

- [ ] Export raw photo captures (zip) for Mac processing — Easy to add, high value for professionals
- [ ] Basic mesh cleanup (crop bounding box) — Improves output quality
- [ ] AR Quick Look preview before export — Native iOS, minimal effort
- [ ] Measurement tools (bounding box dimensions) — User-requested feature
- [ ] Custom reconstruction quality settings — Power user control

### Future Consideration (v2+)

Features to defer until product-market fit is established.

- [ ] Scan quality prediction/recommendations — Requires ML training or complex heuristics
- [ ] Educational tooltips/scanning guidance — Nice UX polish, not essential
- [ ] Batch export to multiple formats simultaneously — Convenience vs core value
- [ ] LiDAR integration for low-texture objects — Only benefits Pro device users
- [ ] Advanced mesh editing (smoothing, hole filling) — Scope creep into 3D editing software territory

## Feature Prioritization Matrix

| Feature | User Value | Implementation Cost | Priority |
|---------|------------|---------------------|----------|
| Guided capture (PhotogrammetrySession) | HIGH | MEDIUM | P1 |
| On-device reconstruction | HIGH | MEDIUM | P1 |
| Gallery with 3D preview | HIGH | MEDIUM | P1 |
| Export .usdz/.obj | HIGH | LOW | P1 |
| Error handling | HIGH | LOW | P1 |
| Progress indicators | HIGH | LOW | P1 |
| Export raw photos | MEDIUM | LOW | P2 |
| Basic mesh cleanup (crop) | MEDIUM | MEDIUM | P2 |
| AR Quick Look preview | MEDIUM | LOW | P2 |
| Measurement tools | MEDIUM | MEDIUM | P2 |
| Custom quality settings | LOW | LOW | P2 |
| Scan quality prediction | MEDIUM | HIGH | P3 |
| Educational guidance | LOW | MEDIUM | P3 |
| Batch format export | LOW | LOW | P3 |
| LiDAR integration | LOW | MEDIUM | P3 |

**Priority key:**
- P1: Must have for launch (table stakes)
- P2: Should have, add when possible (differentiators)
- P3: Nice to have, future consideration

## Competitor Feature Analysis

| Feature | Polycam | Scaniverse | RealityScan | ObjectCraft (Ours) |
|---------|---------|------------|-------------|-------------------|
| **Capture** |
| Photogrammetry | Yes (limited free) | Yes (free unlimited) | Yes (free) | Yes (free unlimited) |
| LiDAR scanning | Yes | Yes (optional) | No | Future consideration |
| AR guidance | Yes | Yes | Yes (3 modes) | Yes (PhotogrammetrySession) |
| Auto-capture | Limited | Yes | Yes | Via PhotogrammetrySession |
| **Processing** |
| On-device | Yes | Yes (free) | No (cloud only) | Yes (iOS 17+) |
| Cloud processing | Yes (Pro tier) | No | Yes (required) | No |
| Quality selection | Yes (Pro) | Basic | Yes (Normal/High) | Yes (detail levels) |
| **Output** |
| Export formats | OBJ, FBX, STL, GLB, USDZ, DXF, PLY | OBJ, FBX, GLB, USDZ, LAS, PLY, SPZ | FBX, Sketchfab | .usdz, .obj (+ raw photos) |
| Batch export | Yes (Pro) | No | No | Planned (P3) |
| Raw photo export | No | No | No | **Yes (P2)** ← Differentiator |
| **Editing** |
| Mesh cleanup | Advanced (Pro) | Basic (crop, simplify) | Yes (lasso, rectangle) | Basic crop (P2) |
| Texture editing | AI texture generation (Pro) | Brightness/contrast | Texture resolution | No (export to pro tools) |
| Measurements | Yes (free ruler) | No | No | Planned (P2) |
| **Sharing** |
| AR Quick Look | Yes | Yes | No | Yes (P2) |
| Social/maps | Yes | Yes (global map) | No | **No** ← Anti-feature |
| Cloud sync | Yes (Pro) | No | Sketchfab only | **No** ← Anti-feature |
| **Pricing** |
| Free tier | Limited | Unlimited | Unlimited | **Unlimited** |
| Subscription | $199.99/year | None | None | **None** |

### Our Competitive Positioning

**Compete with Scaniverse on:** Free, unlimited, on-device, privacy-focused, simple object scanning

**Differentiate from Scaniverse via:**
1. Export raw photo captures for Mac processing (professional workflow)
2. Cleaner UX without social/map features (focus on scanning quality)
3. Better error handling and guidance (educational approach)

**Differentiate from Polycam via:**
1. No paywall or subscription (completely free)
2. No cloud dependency (offline-first)
3. Simpler, object-focused (no room/floor plan/360 bloat)

**Differentiate from RealityScan via:**
1. On-device processing (no internet required)
2. No Sketchfab account required
3. More export format flexibility

## User Personas & Feature Needs

### 1. Hobbyist 3D Artist
**Needs:** Simple capture, good preview, export to Blender
**Must have:** Guided capture, .obj export, 3D preview
**Nice to have:** Measurement tools, AR preview

### 2. Professional Designer/Architect
**Needs:** High-quality models, raw data access, workflow integration
**Must have:** Export raw photos, multiple formats, quality control
**Nice to have:** Custom quality settings, batch export

### 3. Education/Learning
**Needs:** Understand photogrammetry, see results immediately
**Must have:** Real-time feedback, error explanations, good UX
**Nice to have:** Educational guidance, quality prediction

### 4. Portfolio Showcase
**Needs:** Demonstrate iOS development skills, clean code example
**Must have:** MVVM architecture, SwiftUI, error handling, good documentation
**Nice to have:** Advanced features showing technical depth

## Sources

### Competitor Research
- [Polycam App Store Listing](https://apps.apple.com/us/app/polycam-3d-scanner-lidar-360/id1532482376) - Feature set and pricing tiers
- [Scaniverse App Store Listing](https://apps.apple.com/us/app/scaniverse-3d-scanner/id1541433223) - Free unlimited on-device scanning
- [RealityScan App Store Listing](https://apps.apple.com/us/app/realityscan-mobile/id1584832280) - AR guidance modes and cloud processing
- [Polycam 2026 Features - TechShark](https://techshark.io/tools/polycam/) - AI-powered features, Space Mode
- [RealityScan 1.8 Release - CG Channel](https://www.cgchannel.com/2025/11/epic-games-releases-realityscan-mobile-1-8/) - Latest features and modes

### Market Analysis
- [Top 7 iPhone LiDAR Apps 2026 - Scanbrix](https://www.scanbrix.com/blog/best-iphone-lidar-scanner-apps-2026) - Industry standard features and capabilities
- [Best Free 3D Scanning Apps 2026 - KIRI Engine](https://www.kiriengine.app/blog/Top5_Free_3D_Scanning_Apps_2026) - Free tier comparison
- [Top 3D Scanning Apps 2026 - 3DMakerPro](https://store.3dmakerpro.com/blogs/3d-scanner/top-3d-scanning-apps-for-android-and-iphone-in-2026) - Essential features analysis

### User Experience & Pain Points
- [3D Scanning with iPhone - Cloud Four](https://cloudfour.com/thinks/3d-scanning-with-iphone-exciting-potential-but-read-this-before-you-start/) - Common mistakes and limitations
- [Common 3D Scanning Mistakes - Revopoint](https://www.revopoint3d.com/blogs/blog/common-3d-scanning-mistakes) - Scanning technique pitfalls
- [Polycam User Reviews - JustUseApp](https://justuseapp.com/en/app/1532482376/polycam-lidar-3d-scanner/reviews) - User complaints about bugs and pricing
- [Scaniverse User Reviews - JustUseApp](https://justuseapp.com/en/app/1541433223/scaniverse-3d-scanner/reviews) - Feedback on features and UX

### Technical Foundation
- [RealityKit Object Capture - Apple Developer](https://developer.apple.com/documentation/realitykit/realitykit-object-capture) - Official API documentation
- [Scanning Objects with Object Capture - Apple Developer](https://developer.apple.com/documentation/RealityKit/scanning-objects-using-object-capture) - Implementation guidance
- [Meet Object Capture for iOS - WWDC23](https://developer.apple.com/videos/play/wwdc2023/10191/) - iOS 17+ on-device capabilities

---
*Feature research for: ObjectCraft iOS 3D Object Scanner*
*Researched: 2026-02-13*
