//
//  ModelPreviewView.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-18.
//

import SwiftUI
import RealityKit
import QuickLook

/// Interactive 3D preview of a scanned USDZ model.
///
/// Uses RealityView with a virtual camera (not AR) so the model renders cleanly
/// without a camera feed. `.realityViewCameraControls(.orbit)` provides built-in
/// rotation and pinch-to-zoom gestures with no extra code required.
///
/// The "View in AR" toolbar button opens Quick Look AR via `.quickLookPreview`,
/// letting users place the model in their real environment.
struct ModelPreviewView: View {

    let modelURL: URL
    let modelName: String

    @State private var quickLookURL: URL? = nil
    @State private var loadFailed: Bool = false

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
        }
        .navigationTitle(modelName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    quickLookURL = modelURL
                } label: {
                    Label("View in AR", systemImage: "arkit")
                }
                .disabled(loadFailed)
            }
        }
        .quickLookPreview($quickLookURL)
    }
}
