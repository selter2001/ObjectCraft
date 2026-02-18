//
//  ModelPreviewView.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-18.
//

import SwiftUI
import RealityKit
import QuickLook

/// Interactive 3D preview of a scanned USDZ model with export capabilities.
///
/// Uses RealityView with a virtual camera (not AR) so the model renders cleanly
/// without a camera feed. `.realityViewCameraControls(.orbit)` provides built-in
/// rotation and pinch-to-zoom gestures with no extra code required.
///
/// Toolbar provides three actions:
/// - **Share USDZ**: Direct ShareLink for the existing USDZ file
/// - **Export OBJ**: Converts to OBJ via MDLAsset, ZIPs, then presents ShareLink
/// - **View in AR**: Opens Quick Look AR to place the model in the real environment
struct ModelPreviewView: View {

    let modelURL: URL
    let modelName: String
    let scanID: String

    @State private var quickLookURL: URL? = nil
    @State private var loadFailed: Bool = false
    @State private var exportViewModel = ExportViewModel()

    // MARK: - Body

    var body: some View {
        ZStack {
            if loadFailed {
                ContentUnavailableView(
                    "Preview Unavailable",
                    systemImage: "cube.transparent",
                    description: Text("Could not load the 3D model.")
                )
            } else {
                RealityView { content in
                    // Use virtual camera so we get clean 3D rendering without camera feed
                    content.camera = .virtual
                    do {
                        let entity = try await Entity(contentsOf: modelURL)

                        // Center and scale entity to fit in a 0.5-unit cube
                        let bounds = entity.visualBounds(
                            recursive: true,
                            relativeTo: nil,
                            excludeInactive: false
                        )
                        let extents = bounds.extents
                        let maxDimension = max(extents.x, extents.y, extents.z)
                        if maxDimension > 0 {
                            let scale = Float(0.5) / maxDimension
                            entity.scale = SIMD3<Float>(repeating: scale)
                            entity.position = -bounds.center * scale
                        }

                        content.add(entity)
                    } catch {
                        await MainActor.run {
                            loadFailed = true
                        }
                    }
                } placeholder: {
                    ProgressView("Loading model...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .realityViewCameraControls(.orbit)
            }

            // Export progress overlay
            if exportViewModel.isExporting {
                ProgressView("Preparing OBJ...")
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .navigationTitle(modelName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                // USDZ Share — always available, shares existing file directly
                ShareLink(item: modelURL) {
                    Label("Share USDZ", systemImage: "square.and.arrow.up")
                }
                .disabled(loadFailed)

                // OBJ Export — converts then shows ShareLink, or trigger conversion
                objExportButton

                // View in AR via Quick Look
                Button {
                    quickLookURL = modelURL
                } label: {
                    Label("View in AR", systemImage: "arkit")
                }
                .disabled(loadFailed)
            }
        }
        .quickLookPreview($quickLookURL)
        .alert("Export Failed", isPresented: $exportViewModel.showExportError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(exportViewModel.exportError?.errorDescription ?? "An unknown error occurred.")
        }
    }

    // MARK: - OBJ Export Button

    @ViewBuilder
    private var objExportButton: some View {
        if let zipURL = exportViewModel.exportedOBJZipURL {
            ShareLink(item: zipURL) {
                Label("Share OBJ", systemImage: "doc.zipper")
            }
        } else {
            Button {
                exportViewModel.prepareOBJExport(modelURL: modelURL, sessionID: scanID)
            } label: {
                Label("Export OBJ", systemImage: "doc.zipper")
            }
            .disabled(loadFailed || exportViewModel.isExporting)
        }
    }
}
