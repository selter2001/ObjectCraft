# Requirements: ObjectCraft

**Defined:** 2026-02-13
**Core Value:** Users can turn any physical object into a high-quality 3D model (.usdz/.obj) through a guided, error-proof scanning workflow

## v1 Requirements

Requirements for initial release. Each maps to roadmap phases.

### Capture

- [ ] **CAPT-01**: User can start guided object capture with bounding box and orientation feedback
- [ ] **CAPT-02**: App detects LiDAR availability and shows clear message on unsupported devices
- [ ] **CAPT-03**: User sees real-time capture feedback (coverage dial, image quality, lighting warnings)
- [ ] **CAPT-04**: Capture session preserves state on interruption (phone call, notification) and allows resume

### Reconstruction

- [ ] **RECON-01**: App reconstructs 3D model on-device using PhotogrammetrySession
- [ ] **RECON-02**: User sees reconstruction progress in percentage with estimated time remaining
- [ ] **RECON-03**: App displays clear error messages when reconstruction fails (too few images, insufficient overlap, etc.)
- [ ] **RECON-04**: User can choose reconstruction quality level (.preview / .reduced)

### Gallery

- [ ] **GAL-01**: User sees grid of completed scans with thumbnails, names, and dates
- [ ] **GAL-02**: User can view 3D model with rotation and zoom gestures (Model3D)
- [ ] **GAL-03**: User can delete scans from gallery (with confirmation)
- [ ] **GAL-04**: User can preview model in AR via Quick Look

### Export

- [ ] **EXP-01**: User can export model as .usdz via ShareSheet
- [ ] **EXP-02**: User can export model as .obj via ShareSheet
- [ ] **EXP-03**: User can export raw capture photos (zip) for Mac-based reconstruction
- [ ] **EXP-04**: User can batch export to multiple formats simultaneously

### Infrastructure

- [ ] **INFRA-01**: Professional Xcode project structure with MVVM architecture
- [ ] **INFRA-02**: Bilingual README (English + Polish) with setup instructions and screenshots
- [ ] **INFRA-03**: MIT LICENSE file and proper .gitignore
- [ ] **INFRA-04**: App requests camera permissions with clear usage description

## v2 Requirements

Deferred to future release. Tracked but not in current roadmap.

### Enhanced Capture

- **ECAPT-01**: Educational tooltips during scanning (e.g., "move slower", "more angles needed")
- **ECAPT-02**: Scan quality prediction before processing (analyze coverage, overlap, blur)
- **ECAPT-03**: Custom texture resolution selection

### Enhanced Gallery

- **EGAL-01**: Search and filter scans by name/date
- **EGAL-02**: Scan comparison (side-by-side view of two models)

### Enhanced Export

- **EEXP-01**: Measurement tools (bounding box dimensions, scale reference)
- **EEXP-02**: Basic mesh cleanup (crop bounding box)

## Out of Scope

Explicitly excluded. Documented to prevent scope creep.

| Feature | Reason |
|---------|--------|
| Cloud backup/sync | Adds complexity, privacy concerns, backend costs — local-only storage |
| Social sharing/community maps | Scope creep, moderation burden — focus on individual workflow |
| Room/space/floor plan scanning | Different use case, different UX — stay focused on object scanning |
| 360 panorama mode | Unrelated to 3D object capture |
| In-app 3D editing tools | Duplicates Blender/Maya — export to professional tools |
| Subscription/freemium model | Portfolio project — free with no paywalls |
| User accounts/authentication | Single-user local app |
| Video-based capture | Photo-based Object Capture only |
| Real-time mesh preview during capture | Rely on Object Capture's built-in guidance |

## Traceability

Which phases cover which requirements. Updated during roadmap creation.

| Requirement | Phase | Status |
|-------------|-------|--------|
| INFRA-01 | Phase 1 | Pending |
| INFRA-02 | Phase 1 | Pending |
| INFRA-03 | Phase 1 | Pending |
| INFRA-04 | Phase 1 | Pending |
| CAPT-01 | Phase 2 | Pending |
| CAPT-02 | Phase 2 | Pending |
| CAPT-03 | Phase 2 | Pending |
| CAPT-04 | Phase 2 | Pending |
| RECON-01 | Phase 3 | Pending |
| RECON-02 | Phase 3 | Pending |
| RECON-03 | Phase 3 | Pending |
| RECON-04 | Phase 3 | Pending |
| GAL-01 | Phase 4 | Pending |
| GAL-02 | Phase 4 | Pending |
| GAL-03 | Phase 4 | Pending |
| GAL-04 | Phase 4 | Pending |
| EXP-01 | Phase 5 | Pending |
| EXP-02 | Phase 5 | Pending |
| EXP-03 | Phase 5 | Pending |
| EXP-04 | Phase 5 | Pending |

**Coverage:**
- v1 requirements: 20 total
- Mapped to phases: 20
- Unmapped: 0

---
*Requirements defined: 2026-02-13*
*Last updated: 2026-02-13 after roadmap creation*
