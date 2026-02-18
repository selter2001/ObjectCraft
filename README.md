<div align="center">

# ObjectCraft

### Turn real objects into 3D models — right from your iPhone.

[![iOS 18+](https://img.shields.io/badge/iOS-18%2B-007AFF?style=flat-square&logo=apple&logoColor=white)](https://developer.apple.com/ios/)
[![Swift 6](https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org/)
[![RealityKit](https://img.shields.io/badge/RealityKit-Object_Capture-000000?style=flat-square&logo=apple&logoColor=white)](https://developer.apple.com/augmented-reality/object-capture/)
[![License: MIT](https://img.shields.io/badge/License-MIT-green?style=flat-square)](LICENSE)

<br>

<img src="screenshots/01-home.png" width="200">&nbsp;&nbsp;&nbsp;
<img src="screenshots/04-bounding-box.png" width="200">&nbsp;&nbsp;&nbsp;
<img src="screenshots/06-capturing-3.png" width="200">

</div>

<br>

## What is ObjectCraft?

ObjectCraft is a native iOS app that turns your iPhone into a **professional 3D scanner**. Point your camera at any object, walk around it, and get a photorealistic 3D model — all processed on-device using Apple's Object Capture API.

No cloud. No subscriptions. No third-party dependencies. Just pure Apple frameworks.

## Features

| Feature | Description |
|---------|-------------|
| **Guided LiDAR Scanning** | Step-by-step capture workflow with real-time AR feedback and automatic bounding box detection |
| **On-Device Reconstruction** | Full photogrammetry pipeline runs locally — your data never leaves the device |
| **3D Model Preview** | Interactive orbit viewer with drag-to-rotate and pinch-to-zoom |
| **AR Quick Look** | View reconstructed models in augmented reality, placed in your real environment |
| **Multi-Format Export** | Share as USDZ, OBJ (zipped), raw capture photos, or all formats at once |
| **Scan Gallery** | Browse, rename, and manage your scan history with auto-generated thumbnails |

## Scanning Workflow

```
1. Position     →  2. Detect      →  3. Capture     →  4. Reconstruct
Center the         Bounding box       Walk around        On-device
object on          auto-detected      the object         photogrammetry
screen             via LiDAR          to scan it         builds the model
```

<div align="center">

<img src="screenshots/02-positioning.png" width="160">&nbsp;
<img src="screenshots/03-detection.png" width="160">&nbsp;
<img src="screenshots/04-bounding-box.png" width="160">&nbsp;
<img src="screenshots/05-capturing-1.png" width="160">&nbsp;
<img src="screenshots/07-capturing-6.png" width="160">

</div>

## Requirements

| Component | Minimum |
|-----------|---------|
| iOS | 18.0+ |
| Device | iPhone 12 Pro or later / iPad Pro (LiDAR required) |
| Xcode | 16+ |
| Swift | 6 |

> **Note:** ObjectCraft requires a device with a LiDAR scanner. The simulator can be used for UI development only.

## Getting Started

```bash
# Clone the repository
git clone https://github.com/selter2001/ObjectCraft.git
cd ObjectCraft

# Generate the Xcode project (requires XcodeGen)
brew install xcodegen  # if not already installed
xcodegen generate

# Open in Xcode
open ObjectCraft.xcodeproj
```

Then select your development team in **Signing & Capabilities** and run on a LiDAR-equipped device.

## Architecture

ObjectCraft follows **MVVM** with a feature-based folder structure:

```
ObjectCraft/
├── App/                  App entry point, root navigation
├── Features/
│   ├── Scanning/         Object capture session (guided workflow)
│   ├── Reconstruction/   Photogrammetry pipeline UI
│   ├── Preview/          3D model viewer with gesture controls
│   ├── Gallery/          Scan history grid with thumbnails
│   └── Export/           USDZ/OBJ/batch export logic
└── Core/
    ├── Services/         CaptureFolderManager, ExportService
    ├── Extensions/       Swift/SwiftUI helpers
    └── Utilities/        Constants and shared helpers
```

**Zero third-party dependencies** — built entirely with SwiftUI, RealityKit, ARKit, and AVFoundation.

## Tech Stack

- **SwiftUI** — declarative UI with `@Observable` macro (no Combine)
- **RealityKit** — `ObjectCaptureSession`, `ObjectCaptureView`, `RealityView`, `PhotogrammetrySession`
- **ARKit** — LiDAR-powered depth sensing and object detection
- **QuickLook** — AR preview of reconstructed models
- **Swift 6** — strict concurrency with `Sendable` compliance

## License

MIT — see [LICENSE](LICENSE) for details.

---

<div align="center">

**Built with Apple Object Capture API**

</div>
