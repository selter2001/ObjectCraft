//
//  ModelPreviewView.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-18.
//

import SwiftUI
import RealityKit
import QuickLook

/// Interactive 3D preview of a scanned USDZ model with full export capabilities.
///
/// Uses RealityView with a virtual camera (not AR) so the model renders cleanly
/// without a camera feed. `.realityViewCameraControls(.orbit)` provides built-in
/// rotation and pinch-to-zoom gestures with no extra code required.
///
/// Toolbar provides two items:
/// - **Export Menu**: Unified menu with Share USDZ, Export as OBJ, Export Raw
///   Photos, and Export All Formats. Each export option transitions to a ShareLink
///   once the export completes.
/// - **View in AR**: Opens Quick Look AR to place the model in the real environment.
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
                ProgressView("Exporting...")
                    .padding()
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .navigationTitle(modelName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                // Unified export menu with all four options
                exportMenu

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

    // MARK: - Export Menu

    @ViewBuilder
    private var exportMenu: some View {
        Menu {
            // USDZ — always available as direct ShareLink
            ShareLink(item: modelURL) {
                Label("Share USDZ", systemImage: "doc")
            }

            // OBJ — show ShareLink if ready, otherwise show export button
            if let objURL = exportViewModel.exportedOBJZipURL {
                ShareLink(item: objURL) {
                    Label("Share OBJ ZIP", systemImage: "doc.zipper")
                }
            } else {
                Button {
                    exportViewModel.prepareOBJExport(modelURL: modelURL, sessionID: scanID)
                } label: {
                    Label("Export as OBJ", systemImage: "doc.zipper")
                }
                .disabled(exportViewModel.isExporting)
            }

            // Raw captures — show ShareLink if ready, otherwise show export button
            if let rawURL = exportViewModel.exportedRawZipURL {
                ShareLink(item: rawURL) {
                    Label("Share Raw Photos ZIP", systemImage: "photo.on.rectangle.angled")
                }
            } else {
                Button {
                    exportViewModel.prepareRawCapturesExport(sessionID: scanID)
                } label: {
                    Label("Export Raw Photos", systemImage: "photo.on.rectangle.angled")
                }
                .disabled(exportViewModel.isExporting)
            }

            Divider()

            // Batch export — all formats at once
            if !exportViewModel.exportedBatchURLs.isEmpty {
                ShareLink(items: exportViewModel.exportedBatchURLs) {
                    Label("Share All Formats", systemImage: "square.and.arrow.up.on.square")
                }
            } else {
                Button {
                    exportViewModel.prepareBatchExport(modelURL: modelURL, sessionID: scanID)
                } label: {
                    Label("Export All Formats", systemImage: "square.and.arrow.up.on.square")
                }
                .disabled(exportViewModel.isExporting)
            }

            // Clear exports if any are ready
            if exportViewModel.exportedOBJZipURL != nil
                || exportViewModel.exportedRawZipURL != nil
                || !exportViewModel.exportedBatchURLs.isEmpty
            {
                Divider()
                Button(role: .destructive) {
                    exportViewModel.clearAllExports()
                } label: {
                    Label("Clear Exports", systemImage: "xmark.circle")
                }
            }
        } label: {
            Label("Export", systemImage: "square.and.arrow.up")
        }
        .disabled(loadFailed)
    }
}
