# ObjectCraft

Professional 3D object scanning app for iOS 18+ using Apple's Object Capture API.

![iOS 18+](https://img.shields.io/badge/iOS-18%2B-blue)
![Swift 6](https://img.shields.io/badge/Swift-6-orange)
![License: MIT](https://img.shields.io/badge/License-MIT-green)

## Features

- **Guided LiDAR-based 3D object capture** -- step-by-step scanning workflow with real-time feedback
- **On-device photogrammetry reconstruction** -- generate 3D models directly on iPhone/iPad
- **3D model preview** with rotation and zoom
- **Export to USDZ, OBJ, and raw photos** -- share models across platforms
- **Scan gallery with history management** -- browse, review, and organize past scans

## Requirements

| Component | Minimum |
|-----------|---------|
| iOS | 18.0 |
| Device | iPhone 12 Pro or later (LiDAR required) / iPad Pro with LiDAR |
| Xcode | 16 |
| Swift | 6 |

## Getting Started

1. Clone the repository:
   ```bash
   git clone https://github.com/wojciecholszak/ObjectCraft.git
   cd ObjectCraft
   ```
2. Generate the Xcode project (requires [XcodeGen](https://github.com/yonaskolb/XcodeGen)):
   ```bash
   xcodegen generate
   ```
3. Open `ObjectCraft.xcodeproj` in Xcode.
4. Select your development team in **Signing & Capabilities**.
5. Build and run on a LiDAR-equipped device (simulator works for UI testing only).

## Architecture

ObjectCraft follows the **MVVM** (Model-View-ViewModel) pattern with a feature-based folder structure:

```
ObjectCraft/
  App/              -- App entry point, root navigation
  Features/
    Scanning/       -- Object capture session (Models, ViewModels, Views)
    Preview/        -- 3D model viewer
    Gallery/        -- Scan history and management
  Core/
    Services/       -- Shared services (file management, reconstruction)
    Extensions/     -- Swift/SwiftUI extensions
    Utilities/      -- Helpers and constants
  Resources/        -- Assets, colors, app icon
```

**No third-party dependencies** -- built entirely with Apple frameworks.

## Tech Stack

SwiftUI, RealityKit, ARKit, AVFoundation, Object Capture API

## License

MIT -- see [LICENSE](LICENSE) file for details.

---

# Polski / Polish

## ObjectCraft

Profesjonalna aplikacja do skanowania obiektow 3D na iOS 18+ z wykorzystaniem Apple Object Capture API.

## Funkcje

- **Asystowane skanowanie 3D z uzyciem LiDAR** -- krok po kroku z podgladem na zywo
- **Rekonstrukcja fotogrametryczna na urzadzeniu** -- generowanie modeli 3D bezposrednio na iPhone/iPad
- **Podglad modelu 3D** z rotacja i zblizeniem
- **Eksport do USDZ, OBJ i surowych zdjec** -- udostepnianie modeli miedzyplatformowo
- **Galeria skanow z zarzadzaniem historia** -- przegladanie, ocena i organizacja zapisanych skanow

## Wymagania

| Komponent | Minimum |
|-----------|---------|
| iOS | 18.0 |
| Urzadzenie | iPhone 12 Pro lub nowszy (wymagany LiDAR) / iPad Pro z LiDAR |
| Xcode | 16 |
| Swift | 6 |

## Pierwsze kroki

1. Sklonuj repozytorium:
   ```bash
   git clone https://github.com/wojciecholszak/ObjectCraft.git
   cd ObjectCraft
   ```
2. Wygeneruj projekt Xcode (wymaga [XcodeGen](https://github.com/yonaskolb/XcodeGen)):
   ```bash
   xcodegen generate
   ```
3. Otworz `ObjectCraft.xcodeproj` w Xcode.
4. Wybierz swoj zespol deweloperski w **Signing & Capabilities**.
5. Zbuduj i uruchom na urzadzeniu z LiDAR (symulator nadaje sie tylko do testowania UI).

## Architektura

ObjectCraft wykorzystuje wzorzec **MVVM** (Model-View-ViewModel) z modulowa struktura katalogow:

```
ObjectCraft/
  App/              -- Punkt wejscia aplikacji, glowna nawigacja
  Features/
    Scanning/       -- Sesja skanowania obiektu (Models, ViewModels, Views)
    Preview/        -- Przegladarka modeli 3D
    Gallery/        -- Historia i zarzadzanie skanami
  Core/
    Services/       -- Wspoldzielone serwisy (zarzadzanie plikami, rekonstrukcja)
    Extensions/     -- Rozszerzenia Swift/SwiftUI
    Utilities/      -- Helpery i stale
  Resources/        -- Zasoby, kolory, ikona aplikacji
```

**Brak zewnetrznych zaleznosci** -- zbudowane wylacznie z frameworkow Apple.

## Stos technologiczny

SwiftUI, RealityKit, ARKit, AVFoundation, Object Capture API

## Licencja

MIT -- szczegoly w pliku [LICENSE](LICENSE).
