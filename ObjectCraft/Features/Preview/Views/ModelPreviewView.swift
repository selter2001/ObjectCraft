//
//  ModelPreviewView.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-18.
//

import SwiftUI
import UIKit
import RealityKit
import QuickLook

/// Interactive 3D preview of a scanned USDZ model with full export capabilities.
///
/// Uses RealityView with a virtual camera and custom gesture handling for
/// rotation (drag) and zoom (pinch) with persistent state — no zoom reset
/// between gestures. Long-press the title to rename the scan.
struct ModelPreviewView: View {

    let modelURL: URL
    let modelName: String
    let scanID: String

    @State private var quickLookURL: URL? = nil
    @State private var loadFailed: Bool = false
    @State private var exportViewModel = ExportViewModel()
    @State private var showShareSheet: Bool = false

    // Rename state
    @State private var displayName: String = ""
    @State private var showRenameAlert: Bool = false
    @State private var renameText: String = ""

    // Gesture state — persistent across gesture sessions
    @State private var yaw: Float = 0
    @State private var pitch: Float = 0
    @State private var magnification: Float = 1.0
    @State private var baseYaw: Float = 0
    @State private var basePitch: Float = 0
    @State private var baseMagnification: Float = 1.0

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
                modelView
            }

            // Full-screen export progress overlay
            if exportViewModel.isExporting {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()

                VStack(spacing: 16) {
                    ProgressView()
                        .controlSize(.large)
                        .tint(.white)
                    Text("Preparing export...")
                        .font(.headline)
                        .foregroundStyle(.white)
                }
                .padding(32)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(displayName)
                    .font(.headline)
                    .lineLimit(1)
                    .onLongPressGesture {
                        renameText = displayName
                        showRenameAlert = true
                    }
            }

            ToolbarItemGroup(placement: .navigationBarTrailing) {
                exportMenu

                Button {
                    quickLookURL = modelURL
                } label: {
                    Label("View in AR", systemImage: "arkit")
                }
                .disabled(loadFailed)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .quickLookPreview($quickLookURL)
        .onChange(of: exportViewModel.pendingShareURLs) { _, urls in
            if urls != nil {
                showShareSheet = true
            }
        }
        .sheet(isPresented: $showShareSheet, onDismiss: {
            exportViewModel.clearPendingShare()
        }) {
            if let urls = exportViewModel.pendingShareURLs {
                ActivitySheet(items: urls)
            }
        }
        .alert("Export Failed", isPresented: $exportViewModel.showExportError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(exportViewModel.exportError?.errorDescription ?? "An unknown error occurred.")
        }
        .alert("Rename Scan", isPresented: $showRenameAlert) {
            TextField("Scan name", text: $renameText)
            Button("Save") { saveRename() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter a new name for this scan.")
        }
        .onAppear {
            if displayName.isEmpty {
                displayName = modelName
            }
        }
    }

    // MARK: - 3D Model View with Custom Gestures

    private var modelView: some View {
        RealityView { content in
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

                // Wrap in a container for gesture transforms
                let container = Entity()
                container.name = "model-container"
                container.addChild(entity)
                content.add(container)
            } catch {
                await MainActor.run {
                    loadFailed = true
                }
            }
        } update: { content in
            guard let container = content.entities.first(where: { $0.name == "model-container" }) else { return }
            let rotationQ = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: pitch, axis: [1, 0, 0])
            container.transform.rotation = rotationQ
            let clampedMag = max(0.2, min(magnification, 5.0))
            container.transform.scale = SIMD3<Float>(repeating: clampedMag)
        } placeholder: {
            ProgressView("Loading model...")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .gesture(
            DragGesture()
                .onChanged { value in
                    yaw = baseYaw + Float(value.translation.width) * 0.008
                    pitch = basePitch + Float(value.translation.height) * 0.008
                }
                .onEnded { _ in
                    baseYaw = yaw
                    basePitch = pitch
                }
        )
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { value in
                    magnification = baseMagnification * Float(value.magnification)
                }
                .onEnded { _ in
                    baseMagnification = magnification
                }
        )
    }

    // MARK: - Rename

    private func saveRename() {
        let newName = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newName.isEmpty else { return }
        displayName = newName

        // Persist to UserDefaults (same key as GalleryViewModel)
        var customNames = UserDefaults.standard.dictionary(forKey: "scan_custom_names") as? [String: String] ?? [:]
        customNames[scanID] = newName
        UserDefaults.standard.set(customNames, forKey: "scan_custom_names")
    }

    // MARK: - Export Menu

    @ViewBuilder
    private var exportMenu: some View {
        Menu {
            ShareLink(item: modelURL) {
                Label("Share USDZ", systemImage: "doc")
            }

            Button {
                exportViewModel.prepareOBJExport(modelURL: modelURL, sessionID: scanID)
            } label: {
                Label("Share OBJ", systemImage: "doc.zipper")
            }
            .disabled(exportViewModel.isExporting)

            Button {
                exportViewModel.prepareRawCapturesExport(sessionID: scanID)
            } label: {
                Label("Share Raw Photos", systemImage: "photo.on.rectangle.angled")
            }
            .disabled(exportViewModel.isExporting)

            Divider()

            Button {
                exportViewModel.prepareBatchExport(modelURL: modelURL, sessionID: scanID)
            } label: {
                Label("Share All Formats", systemImage: "square.and.arrow.up.on.square")
            }
            .disabled(exportViewModel.isExporting)
        } label: {
            Label("Export", systemImage: "square.and.arrow.up")
        }
        .disabled(loadFailed)
    }
}

// MARK: - UIActivityViewController Wrapper

/// Wraps UIActivityViewController for SwiftUI sheet presentation.
private struct ActivitySheet: UIViewControllerRepresentable {
    let items: [URL]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
