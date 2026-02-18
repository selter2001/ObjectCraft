# Roadmap: ObjectCraft

## Overview

ObjectCraft delivers professional 3D object scanning in five phases: establish Xcode project infrastructure with MVVM architecture, implement guided LiDAR-based capture with real-time feedback, build on-device photogrammetry reconstruction pipeline, create scan gallery with 3D preview, and add export workflows for USDZ/OBJ/raw photos. Each phase completes a coherent capability following the natural capture-to-preview pipeline.

## Phases

**Phase Numbering:**
- Integer phases (1, 2, 3): Planned milestone work
- Decimal phases (2.1, 2.2): Urgent insertions (marked with INSERTED)

Decimal phases appear between their surrounding integers in numeric order.

- [x] **Phase 1: Project Setup & Infrastructure** - Xcode project, MVVM architecture, repository structure ✓
- [x] **Phase 2: Guided Capture** - LiDAR-based object capture with real-time feedback ✓
- [x] **Phase 3: Model Reconstruction** - On-device photogrammetry processing ✓
- [x] **Phase 4: Gallery & Preview** - Scan management with 3D model preview ✓
- [x] **Phase 5: Export Workflows** - Multi-format export and professional integration ✓

## Phase Details

### Phase 1: Project Setup & Infrastructure
**Goal**: Professional Xcode project with MVVM architecture, camera permissions, and bilingual documentation ready for feature development
**Depends on**: Nothing (first phase)
**Requirements**: INFRA-01, INFRA-02, INFRA-03, INFRA-04
**Success Criteria** (what must be TRUE):
  1. Xcode project builds without warnings on iOS 18+ target
  2. App launches and requests camera permissions with clear usage description
  3. MVVM folder structure exists (Features/, Core/, Views/, ViewModels/)
  4. Repository has bilingual README (English/Polish) with setup instructions
  5. MIT LICENSE file and proper .gitignore present
**Plans**: 2 plans

Plans:
- [x] 01-01-PLAN.md — Xcode project with MVVM structure and camera permission flow
- [x] 01-02-PLAN.md — Bilingual README, MIT LICENSE, and .gitignore

### Phase 2: Guided Capture
**Goal**: Users can capture objects using LiDAR-guided workflow with real-time feedback on coverage, lighting, and session state
**Depends on**: Phase 1
**Requirements**: CAPT-01, CAPT-02, CAPT-03, CAPT-04
**Success Criteria** (what must be TRUE):
  1. User can start capture session and see bounding box with orientation feedback
  2. App detects non-LiDAR devices and displays clear error message at launch
  3. User sees real-time capture feedback (coverage dial, image count, lighting warnings)
  4. Capture session preserves state when interrupted (phone call, notification) and allows resume
  5. Captured images with depth data saved to disk in Images/ directory
**Plans**: 2 plans

Plans:
- [x] 02-01-PLAN.md — Foundation services: LiDAR detection, capture folder management, error types
- [x] 02-02-PLAN.md — CaptureViewModel, GuidedCaptureView, and ContentView integration

### Phase 3: Model Reconstruction
**Goal**: Users can reconstruct 3D models on-device from captured photos with progress monitoring and quality selection
**Depends on**: Phase 2
**Requirements**: RECON-01, RECON-02, RECON-03, RECON-04
**Success Criteria** (what must be TRUE):
  1. User can initiate reconstruction from completed capture session
  2. User sees reconstruction progress percentage with estimated time remaining
  3. App uses .reduced quality (the only quality level available on iOS) for reconstruction
  4. App displays specific error messages when reconstruction fails (too few images, insufficient overlap)
  5. USDZ model saved to Models/ directory upon successful reconstruction
**Plans**: 2 plans

Plans:
- [x] 03-01-PLAN.md -- ReconstructionViewModel + ReconstructionError (PhotogrammetrySession lifecycle)
- [x] 03-02-PLAN.md -- ReconstructionView UI + capture-to-reconstruction navigation integration

### Phase 4: Gallery & Preview
**Goal**: Users can browse completed scans, preview 3D models with gestures, and manage scan library
**Depends on**: Phase 3
**Requirements**: GAL-01, GAL-02, GAL-03, GAL-04
**Success Criteria** (what must be TRUE):
  1. User sees grid of completed scans with thumbnails, names, and capture dates
  2. User can tap scan to view 3D model with rotation and zoom gestures using RealityView
  3. User can delete scans from gallery with confirmation dialog
  4. User can preview model in AR via Quick Look
**Plans**: 2 plans

Plans:
- [x] 04-01-PLAN.md -- ScanItem model, GalleryViewModel, GalleryView with LazyVGrid thumbnails and delete
- [x] 04-02-PLAN.md -- ModelPreviewView (RealityView + orbit + Quick Look AR) and ContentView gallery navigation

### Phase 5: Export Workflows
**Goal**: Users can export models in multiple formats and share raw captures for Mac-based processing
**Depends on**: Phase 4
**Requirements**: EXP-01, EXP-02, EXP-03, EXP-04
**Success Criteria** (what must be TRUE):
  1. User can export USDZ model via ShareSheet to Files/AirDrop/Messages
  2. User can export OBJ model via ShareSheet
  3. User can export raw capture photos as zip file for Mac-based reconstruction
  4. User can batch export to multiple formats simultaneously from single scan
**Plans**: 2 plans

Plans:
- [x] 05-01-PLAN.md -- ExportService (OBJ conversion + ZIP) and USDZ/OBJ export in ModelPreviewView
- [x] 05-02-PLAN.md -- Raw captures ZIP export and batch multi-format export

## Progress

**Execution Order:**
Phases execute in numeric order: 1 → 2 → 3 → 4 → 5

| Phase | Plans Complete | Status | Completed |
|-------|----------------|--------|-----------|
| 1. Project Setup & Infrastructure | 2/2 | ✓ Complete | 2026-02-13 |
| 2. Guided Capture | 2/2 | ✓ Complete | 2026-02-18 |
| 3. Model Reconstruction | 2/2 | ✓ Complete | 2026-02-18 |
| 4. Gallery & Preview | 2/2 | ✓ Complete | 2026-02-18 |
| 5. Export Workflows | 2/2 | ✓ Complete | 2026-02-18 |
