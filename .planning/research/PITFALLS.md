# Pitfalls Research

**Domain:** iOS 3D Object Scanning with Object Capture
**Researched:** 2026-02-13
**Confidence:** MEDIUM

## Critical Pitfalls

### Pitfall 1: ObjectCaptureSession Image Quality Degradation

**What goes wrong:**
Using ObjectCaptureSession produces lower quality images compared to direct AVFoundation capture, resulting in worse 3D reconstruction quality despite Apple's promoted benefits.

**Why it happens:**
ObjectCaptureSession abstracts camera control for convenience but applies automatic settings that reduce image quality compared to manual AVFoundation control. Developers assume the specialized API produces better results for 3D capture.

**How to avoid:**
- Compare ObjectCaptureSession results with custom AVFoundation implementation during prototyping
- If quality is critical, consider using AVFoundation directly with manual camera control
- Ensure depth data and metadata are properly preserved when using AVFoundation
- Test reconstruction quality with both approaches before committing to architecture

**Warning signs:**
- Blurry or low-contrast images in capture session
- Poor reconstruction quality despite following capture guidelines
- Loss of detail in textured areas
- Community reports consistently favor AVFoundation implementations

**Phase to address:**
Phase 1 (Core Capture) - Architecture decision must be made early as switching later requires significant refactoring.

**Confidence:** MEDIUM - Based on Apple Developer Forums discussion and community reports

---

### Pitfall 2: Depth Data Loss with Custom Image Capture

**What goes wrong:**
When saving images from CMSampleBuffer (AVFoundation), depth data and LiDAR point cloud information are not automatically preserved, causing PhotogrammetrySession to fail with "Sample X missing LiDAR point cloud!" errors and incorrect scaling.

**Why it happens:**
Developers assume saving a .heic file from AVFoundation automatically includes depth data. The depth information exists in the CMSampleBuffer but must be explicitly extracted and embedded using auxiliary depth data APIs.

**How to avoid:**
- Use AVDepthData and AVCameraCalibrationData APIs to extract depth information
- Save depth as auxiliary image metadata in .heic files using CGImageDestination
- Verify depth data presence before passing images to PhotogrammetrySession
- Test with LiDAR-less devices to ensure graceful degradation
- Consider using ObjectCaptureSession's built-in capture if depth preservation is complex

**Warning signs:**
- "Sample X missing LiDAR point cloud!" errors in PhotogrammetrySession
- Reconstructed models at incorrect scale (much smaller than real-world size)
- Reconstruction fails entirely despite good image quality
- Models missing scale reference even with LiDAR device

**Phase to address:**
Phase 1 (Core Capture) - Must be implemented correctly from the start. Fixing later requires re-capturing all test data.

**Confidence:** HIGH - Verified in Apple Developer Forums and technical documentation

---

### Pitfall 3: PhotogrammetrySession Crashes During Processing

**What goes wrong:**
PhotogrammetrySession crashes at ~1% progress after completing all scan passes, particularly on newer devices (iPhone 15 Pro Max). Internal framework crashes with assert failures in line 204 or runtime errors.

**Why it happens:**
Framework bugs in RealityKit dependencies, memory pressure from processing high-resolution images on-device, or improper session lifecycle management causing premature deallocation.

**How to avoid:**
- Keep PhotogrammetrySession as persistent state in the data model (reference type), not as local variable
- Store Combine sink subscriptions using `.store(in:)` to prevent ARC deallocation
- Monitor memory usage and consider preview/reduced quality for on-device reconstruction
- Implement proper error handling and recovery for internal framework errors
- Stay updated with iOS versions as Apple addresses framework bugs in new releases
- Consider offloading .detail reconstruction to Mac if crashes persist

**Warning signs:**
- Crashes consistently at same progress percentage (often ~1%)
- Assert failures or internal errors in crash logs mentioning PhotogrammetrySession
- Memory warnings before crash
- Crashes only on specific device models or iOS versions

**Phase to address:**
Phase 1 (Core Capture) - Session management architecture.
Phase 2 (Reconstruction) - Error handling and recovery strategies.

**Confidence:** HIGH - Multiple verified reports in Apple Developer Forums with specific device and iOS version details

---

### Pitfall 4: LiDAR-Only API Limitations

**What goes wrong:**
App fails completely on non-LiDAR devices (iPhone 12 and earlier, standard/mini models) because critical Object Capture APIs are unavailable or produce incorrect results without depth data.

**Why it happens:**
Developers test only on Pro/Pro Max devices with LiDAR during development. Object Capture documentation emphasizes LiDAR for best results, leading to assumptions that it's required. Feature detection checks are missing or incomplete.

**How to avoid:**
- Implement capability detection before ObjectCaptureSession initialization
- Test thoroughly on non-LiDAR devices (iPhone 12, iPhone SE, standard models)
- Provide alternative capture flow without depth data
- Communicate clearly to users when LiDAR is missing (expected limitations)
- Fall back to image-only reconstruction with scale disclaimer
- Consider requiring LiDAR in App Store capabilities if non-negotiable

**Warning signs:**
- App crashes on launch on non-LiDAR devices
- API availability checks are missing
- No user-facing messaging about device requirements
- App Store rejection for unexpected device incompatibility
- User reviews complaining about crashes on older devices

**Phase to address:**
Phase 1 (Core Capture) - Device capability detection and graceful degradation.

**Confidence:** HIGH - Verified limitation stated in Apple documentation and forums

---

### Pitfall 5: Real-World Scaling Failures

**What goes wrong:**
Reconstructed models are at incorrect scale (often much smaller than actual size), making them unusable for AR applications requiring accurate dimensions. Scaling errors accumulate with larger objects.

**Why it happens:**
Missing or incorrect depth data during capture. Uniform scaling algorithms don't account for localized distortions from device movement. PhotogrammetrySession command line tools have known scaling bugs. iPhone LiDAR absolute accuracy is ±1cm for objects >10cm but degrades to ±10cm for large scenes (>100m).

**How to avoid:**
- Always capture with LiDAR depth data for accurate scaling
- Validate depth data presence before reconstruction
- Provide manual scale calibration UI with reference object measurement
- Implement scale verification step after reconstruction
- Document expected accuracy based on object size (±1cm for small objects, ±10cm for large areas)
- Consider placing a known-size reference object in scene
- Test scaling accuracy with objects of varying sizes

**Warning signs:**
- Models consistently at wrong scale when placed in AR
- Scale varies unpredictably between captures of same object
- Large objects (>1m) show significant scaling errors
- Users report needing to manually resize every model
- Models with depth data still at incorrect scale

**Phase to address:**
Phase 2 (Reconstruction) - Scale validation and correction.
Phase 3 (Gallery/Export) - Scale metadata preservation.

**Confidence:** HIGH - Verified in peer-reviewed research and Apple Developer Forums

---

### Pitfall 6: Mesh Artifacts and Watertight Generation Problems

**What goes wrong:**
Generated meshes have large oversized polygons closing holes, melted/distorted geometry in complex areas (hair overlapping face), and artifacts that make models unusable without extensive cleanup.

**Why it happens:**
Object Capture generates watertight meshes by closing boundaries with large polygons. Complex geometry with occlusions creates ambiguity during reconstruction. Photogrammetry algorithms struggle with hair, transparent materials, and symmetrical objects.

**How to avoid:**
- Guide users to avoid problematic object types (highly symmetrical, transparent, highly reflective)
- Capture from multiple heights and angles to reduce occlusions
- Ensure 70%+ overlap between adjacent images
- Use diffuse lighting with no harsh shadows (cloudy days, fully shaded areas)
- Implement mesh analysis to detect oversized polygons
- Provide export warnings when mesh quality is poor
- Document object types that won't scan well (transparent, reflective, featureless)
- Consider post-processing pipeline with automatic hole repair (Liepa algorithm)

**Warning signs:**
- Giant triangles visible in mesh preview
- "Melted" features in complex areas
- Holes in expected geometry
- Reconstruction succeeds but model is clearly distorted
- Users report needing Blender cleanup for every model

**Phase to address:**
Phase 2 (Reconstruction) - Quality validation and user guidance.
Phase 4 (Polish) - Optional automated mesh cleanup.

**Confidence:** MEDIUM - Based on community reports and photogrammetry best practices

---

### Pitfall 7: Session Interruption Without Recovery

**What goes wrong:**
Capture session is interrupted (phone call, notification, app backgrounding, system alerts) causing complete loss of scan progress. Users must restart entire capture process.

**Why it happens:**
AVCaptureSession posts interruption notifications but app doesn't handle them. No guarantee of interruption-end notification. Scan state not persisted during interruption. Developers assume sessions will complete uninterrupted.

**How to avoid:**
- Observe AVCaptureSessionWasInterruptedNotification and AVCaptureSessionInterruptionEndedNotification
- Persist scan state (captured images, metadata, session configuration) to disk regularly
- Implement resume capability from last checkpoint
- Show clear UI when interrupted with recovery options
- Handle case where interruption-end notification never arrives
- Auto-save image buffer during capture
- Test with simulated interruptions (phone calls, control center, notifications)

**Warning signs:**
- Users complain about losing progress from interruptions
- No handling of AVCaptureSession interruption notifications
- Scan state only in memory, not persisted
- No UI feedback during interruption
- Test plan doesn't include interruption scenarios

**Phase to address:**
Phase 1 (Core Capture) - Session management and state persistence.

**Confidence:** MEDIUM - Based on AVFoundation best practices and user experience expectations

---

### Pitfall 8: USDZ Export Texture Problems

**What goes wrong:**
Exported USDZ files are missing textures, show flat white materials, or textures appear in Xcode but not in iOS AR viewers. USD NodeGraph compatibility issues with iOS ARKit spec.

**Why it happens:**
Recent USD uses USD Shade NodeGraphs which aren't well-supported in iOS viewers. iOS supports only "arkit" spec subset of USD features. Texture baking failures during export. UDIM textures can't be included in USDZ archives (USD library limitation).

**How to avoid:**
- Test exported USDZ files in actual iOS AR Quick Look, not just Xcode preview
- Enable "Bake Textures" option if using external tools (Blender, etc.)
- Verify texture files are bundled in USDZ archive (it's a zip container)
- Use standard PBR texture maps (baseColor, normal, roughness, metallic)
- Avoid UDIM textures until USD library limitation is resolved
- Provide OBJ export alternative for users needing external tools
- Document texture limitations in export UI

**Warning signs:**
- Textures visible in Xcode but white in AR Quick Look
- USDZ file size suspiciously small (textures might be missing)
- User reports of missing materials
- Export succeeds but model appears flat white
- Textures work on macOS but not iOS

**Phase to address:**
Phase 3 (Export) - USDZ generation and validation.

**Confidence:** MEDIUM - Based on community reports and USD format limitations

---

## Technical Debt Patterns

Shortcuts that seem reasonable but create long-term problems.

| Shortcut | Immediate Benefit | Long-term Cost | When Acceptable |
|----------|-------------------|----------------|-----------------|
| Skip LiDAR capability detection | Faster development, simpler code | App crashes on non-LiDAR devices, App Store rejection, bad reviews | Never - always detect capabilities |
| Memory-only session state | Simple architecture, less code | Lost progress on interruptions, poor UX, negative reviews | Never - persistence is table stakes |
| Using only ObjectCaptureSession | Faster implementation, less camera code | Lower image quality, harder to optimize later | Only for MVP if switching to AVFoundation is roadmapped |
| Skip depth data validation | Faster capture flow | Silent failures, incorrect scaling, frustrated users | Never - validation is critical |
| Process at .detail quality on-device | Best quality experience | Frequent crashes, memory issues, bad UX on older devices | Only if .reduced/.medium tested and inadequate |
| USDZ-only export | Simpler export logic | Users can't use models in Blender/Unity, limits audience | MVP acceptable, add OBJ export in phase 2 |
| No mesh quality validation | Faster reconstruction pipeline | Users discover bad meshes after waiting, wasted time | Never - validate before long processing |
| Skip manual scale calibration UI | Simpler UX, one less feature | Unusable models for size-critical applications | Only if LiDAR present and small objects (<50cm) |

## Integration Gotchas

Common mistakes when connecting to external services.

| Integration | Common Mistake | Correct Approach |
|-------------|----------------|------------------|
| AVFoundation Depth | Assuming .heic saves depth automatically | Extract AVDepthData and save as auxiliary image metadata using CGImageDestination |
| PhotogrammetrySession | Creating session as local variable | Store session as reference type in persistent data model, keep Combine subscriptions alive with .store(in:) |
| LiDAR Detection | Checking device model strings | Use AVCaptureDevice.DiscoverySession to detect LiDAR availability |
| ARKit Quick Look | Testing only in Xcode preview | Always test USDZ in actual iOS AR Quick Look - different rendering pipeline |
| File Export | Writing directly to user directories | Use FileManager with proper document directory handling, implement file coordinator for iCloud |
| Background Processing | Not observing capture interruptions | Implement AVCaptureSessionInterruptionNotification handlers with state recovery |

## Performance Traps

Patterns that work at small scale but fail as usage grows.

| Trap | Symptoms | Prevention | When It Breaks |
|------|----------|------------|----------------|
| Processing .detail quality on-device | Memory warnings, crashes, thermal throttling | Use .reduced or .preview quality; offload .detail to Mac | >80 images at 12MP with LiDAR depth on iPhone 13/14 |
| No image compression in gallery | Gallery slow to load, storage fills quickly | Implement thumbnail cache, progressive JPEG loading | >50 scans at .detail quality (~500MB each) |
| Synchronous file operations | UI freezes during save/load | Use async file I/O on background queue | Saving/loading .detail USDZ files (200MB+) |
| Keeping all images in memory | Memory pressure, crashes | Stream images from disk during reconstruction | >100 images at full resolution (36MB each uncompressed) |
| No reconstruction progress feedback | User assumes app froze, force quits | Implement PhotogrammetrySession.Output.ProgressInfo with estimated time | Any .detail reconstruction (2-10+ minutes) |
| Full re-scan on minor failures | Wasted time, user frustration | Implement incremental capture with gap filling | Any scan with >50 images (10+ minutes of work) |

## Security Mistakes

Domain-specific security issues beyond general web security.

| Mistake | Risk | Prevention |
|---------|------|------------|
| Not requesting camera/LiDAR permissions clearly | App Store rejection, user confusion, bad reviews | Implement NSCameraUsageDescription with clear explanation of 3D scanning use |
| Storing unencrypted depth data | Privacy violation if depth reveals environment details | Use FileProtection.complete for captured images and depth data |
| No user consent for LiDAR scanning | Privacy concerns, potential legal issues | Explain LiDAR usage in onboarding, provide opt-out for depth data |
| Exporting with embedded location metadata | Privacy leak if scans shared publicly | Strip EXIF location data from exported models unless user opts in |
| Keeping failed reconstruction attempts | Fills storage with user data without consent | Implement automatic cleanup of failed/incomplete scans |
| No file size warnings before iCloud sync | User bandwidth/storage consumed without warning | Check file size, warn before syncing large USDZ files (>100MB) |

## UX Pitfalls

Common user experience mistakes in this domain.

| Pitfall | User Impact | Better Approach |
|---------|-------------|-----------------|
| No capture guidance | Poor quality scans, frustration, wasted time | Implement real-time feedback (coverage dial, image quality indicators, overlap warnings) |
| Long reconstruction with no progress indication | User assumes crash, force quits app, loses work | Show PhotogrammetrySession progress with estimated time remaining and current stage |
| No object suitability check | Users scan transparent/reflective objects, get poor results | Pre-scan checklist: object is opaque, textured, not reflective, not perfectly symmetrical |
| Silent failures | User waits, nothing happens, no explanation | Clear error messages: "Not enough image overlap," "Images too blurry," "Missing depth data" |
| No scale reference in AR preview | Model appears wrong size, user doesn't know if accurate | Show scale indicator (grid, ruler, known-size reference object) in AR view |
| Difficult recovery from interruptions | Lost progress, must restart, frustration | Auto-save progress, clear "Resume" UI after interruption |
| Export without quality warnings | User shares low-quality model, reflects poorly on app | Pre-export quality report: mesh statistics, texture resolution, known artifacts |
| No lighting guidance | Harsh shadows, overexposure, poor reconstruction | Real-time lighting quality indicator: "Too bright," "Harsh shadows detected," "Move to shade" |

## "Looks Done But Isn't" Checklist

Things that appear complete but are missing critical pieces.

- [ ] **Capture Flow:** Often missing LiDAR capability detection — verify app handles non-LiDAR devices gracefully
- [ ] **Image Saving:** Often missing depth data preservation — verify .heic files contain AVDepthData auxiliary metadata
- [ ] **PhotogrammetrySession:** Often missing session lifecycle management — verify session and subscriptions stored in persistent state
- [ ] **Reconstruction Progress:** Often missing progress UI — verify PhotogrammetrySession.Output.ProgressInfo displayed with time estimate
- [ ] **Session Interruption:** Often missing interruption handlers — verify AVCaptureSessionInterruptionNotification observed and handled
- [ ] **Scale Validation:** Often missing scale verification — verify reconstructed models at correct real-world size before export
- [ ] **USDZ Export:** Often missing texture validation — verify textures visible in iOS AR Quick Look, not just Xcode
- [ ] **Error Handling:** Often missing specific error messages — verify users see actionable errors ("Need 70% overlap") not generic failures
- [ ] **Gallery Management:** Often missing thumbnail generation — verify gallery doesn't load full-res USDZ for previews
- [ ] **Memory Management:** Often missing image streaming — verify reconstruction doesn't load all images in memory simultaneously
- [ ] **Quality Guidance:** Often missing pre-scan checks — verify users see warnings about reflective/transparent/symmetrical objects
- [ ] **Mesh Quality:** Often missing artifact detection — verify oversized polygons and major distortions flagged before export

## Recovery Strategies

When pitfalls occur despite prevention, how to recover.

| Pitfall | Recovery Cost | Recovery Steps |
|---------|---------------|----------------|
| Depth data missing after capture | HIGH | Re-scan required. No way to add depth data retroactively. Implement detection before reconstruction to catch early. |
| PhotogrammetrySession crash | MEDIUM | Images preserved. Retry with .reduced quality or fewer images. Consider Mac-based reconstruction for .detail. |
| Scale incorrect | LOW | Implement manual scale calibration UI. User provides known dimension. Apply uniform scaling transform to USDZ. |
| Mesh artifacts | MEDIUM-HIGH | Export raw mesh for manual cleanup in Blender. Implement automated hole repair with Liepa algorithm. Re-scan if artifacts severe. |
| USDZ textures missing | LOW-MEDIUM | Re-export with texture baking enabled. Verify texture files in USDZ archive. Use OBJ export as alternative format. |
| Session interrupted | LOW | Resume from last auto-save checkpoint. User confirms or retakes recent images. Continue capture without full restart. |
| Poor image quality | HIGH | Detection during capture prevents this. If caught late, re-scan required. Implement real-time sharpness/exposure checks. |
| LiDAR unavailable | HIGH | Graceful degradation: image-only capture with scale disclaimer. Consider requiring LiDAR if core to app value. |

## Pitfall-to-Phase Mapping

How roadmap phases should address these pitfalls.

| Pitfall | Prevention Phase | Verification |
|---------|------------------|--------------|
| ObjectCaptureSession image quality | Phase 1 (Core Capture) | A/B test with AVFoundation, measure reconstruction quality metrics |
| Depth data loss | Phase 1 (Core Capture) | Unit test depth data preservation, verify LiDAR point cloud in saved .heic |
| PhotogrammetrySession crashes | Phase 1-2 (Capture & Reconstruction) | Stress test with 100+ images, memory profiling, crash reporting integration |
| LiDAR-only limitations | Phase 1 (Core Capture) | Test matrix on iPhone 12, iPhone SE, iPhone 13 Pro, verify graceful degradation |
| Scaling failures | Phase 2 (Reconstruction) | Test with known-size objects, measure accuracy against ground truth, calibration UI |
| Mesh artifacts | Phase 2 (Reconstruction) | Visual inspection, automated mesh analysis (polygon size distribution), quality score |
| Session interruption | Phase 1 (Core Capture) | QA test plan with simulated interruptions, verify state persistence and resume |
| USDZ texture issues | Phase 3 (Export) | Test in iOS AR Quick Look on physical device, verify texture files in USDZ archive |
| Long processing without feedback | Phase 2 (Reconstruction) | Verify progress UI updates, time estimates accurate within 20%, stage transitions clear |
| No object suitability guidance | Phase 1 (Core Capture) | User testing with novices, verify pre-scan checklist prevents common failures |

## Sources

### Official Apple Documentation
- [Scanning objects using Object Capture | Apple Developer](https://developer.apple.com/documentation/realitykit/scanning-objects-using-object-capture)
- [Capturing photographs for RealityKit Object Capture | Apple Developer](https://developer.apple.com/documentation/realitykit/capturing-photographs-for-realitykit-object-capture)
- [ObjectCaptureSession | Apple Developer](https://developer.apple.com/documentation/realitykit/objectcapturesession)
- [PhotogrammetrySession | Apple Developer](https://developer.apple.com/documentation/realitykit/photogrammetrysession)
- [PhotogrammetrySession.Request.Detail | Apple Developer](https://developer.apple.com/documentation/realitykit/photogrammetrysession/request/detail)
- [AVCaptureSession.InterruptionReason | Apple Developer](https://developer.apple.com/documentation/avfoundation/avcapturesession/interruptionreason)

### WWDC Sessions
- [Meet Object Capture for iOS - WWDC23](https://developer.apple.com/videos/play/wwdc2023/10191/)
- [Create 3D models with Object Capture - WWDC21](https://developer.apple.com/videos/play/wwdc2021/10076/)
- [Discover area mode for Object Capture - WWDC24](https://developer.apple.com/videos/play/wwdc2024/10107/)

### Apple Developer Forums
- [Assert in line 204: PhotoGrammetrySession crashes](https://developer.apple.com/forums/thread/735017)
- [PhotogrammetrySession crashes on iPhone 15 Pro Max](https://developer.apple.com/forums/thread/739417)
- [iOS Object Capture Questions](https://developer.apple.com/forums/thread/731148)
- [Does anyone actually notice any improvements in ObjectCaptureSession quality](https://developer.apple.com/forums/thread/734811)
- [Use Object Capture with Combine](https://developer.apple.com/forums/thread/682348)
- [Object Capture: Exporting model as OBJ](https://developer.apple.com/forums/thread/742077)
- [How to export an .obj file instead of .usdz?](https://developer.apple.com/forums/thread/682202)

### Technical Guides and Research
- [3D Reconstruction on iOS: Ultimate Guide with Code Samples - it-jim](https://www.it-jim.com/blog/3d-reconstruction-on-ios/)
- [RealityKit 911 — Photogrammetry | Medium](https://medium.com/geekculture/realitykit-911-photogrammetry-77659381af50)
- [Accuracy Assessment of iPhone LiDAR for Mapping | MDPI](https://www.mdpi.com/1424-8220/25/19/6141)
- [3D Scanning with iPhone: Exciting Potential, But Read This Before You Start – Cloud Four](https://cloudfour.com/thinks/3d-scanning-with-iphone-exciting-potential-but-read-this-before-you-start/)
- [Mappedin | Limitations of Apple Object Capture Technology](https://www.mappedin.com/resources/blog/apple-object-capture-limits/)

### Mesh Processing and Export
- [How to fix 3D Models | MyARStudio](https://www.myarstudio.cloud/learn/documentation/object-capture/how-to-fix-models/)
- [Cleaning up Photogrammetry Meshes in Blender - BlenderNation](https://www.blendernation.com/2017/05/29/cleaning-photogrammetry-meshes-blender/)
- [Apple Introducing Object Capture — Convert USDZ to Other Formats | Medium](https://medium.com/echo3d/apple-introducing-object-capture-create-3d-models-with-your-iphone-and-convert-usdz-to-other-9401fb856de6)

### Community Resources
- [Meet Object Capture for iOS | WWDCNotes](https://wwdcnotes.com/documentation/wwdcnotes/wwdc23-10191-meet-object-capture-for-ios/)
- [Apple Augmented Reality by Tutorials | Kodeco](https://www.kodeco.com/books/apple-augmented-reality-by-tutorials/v2.0/chapters/18-creating-3d-models-with-object-capture)

---
*Pitfalls research for: ObjectCraft - iOS 3D Object Scanner*
*Researched: 2026-02-13*
