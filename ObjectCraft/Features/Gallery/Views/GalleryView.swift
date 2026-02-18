//
//  GalleryView.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-18.
//

import SwiftUI

/// Displays a grid of completed USDZ scans from Documents/Models/.
///
/// Uses LazyVGrid for performance with adaptive columns so cells look good on
/// all device sizes. Thumbnails load asynchronously via QLThumbnailGenerator.
/// Delete is a two-step flow: context menu triggers confirmation alert.
/// Tapping a cell navigates to ModelPreviewView for 3D orbit preview and AR Quick Look.
struct GalleryView: View {

    @State private var viewModel = GalleryViewModel()
    @State private var selectedScan: ScanItem? = nil

    // MARK: - Body

    var body: some View {
        content
            .navigationTitle("My Scans")
            .task { viewModel.loadScans() }
            .onAppear { viewModel.loadScans() }
            .alert("Delete Scan?", isPresented: $viewModel.showDeleteConfirmation) {
                Button("Delete", role: .destructive) { viewModel.confirmDelete() }
                Button("Cancel", role: .cancel) { viewModel.cancelDelete() }
            } message: {
                Text(
                    "This will permanently delete \"\(viewModel.scanToDelete?.name ?? "this scan")\". This action cannot be undone."
                )
            }
            .alert("Rename Scan", isPresented: Binding(
                get: { viewModel.scanToRename != nil },
                set: { if !$0 { viewModel.cancelRename() } }
            )) {
                TextField("Scan name", text: $viewModel.renameText)
                Button("Save") { viewModel.confirmRename() }
                Button("Cancel", role: .cancel) { viewModel.cancelRename() }
            } message: {
                Text("Enter a new name for this scan.")
            }
            .navigationDestination(item: $selectedScan) { scan in
                ModelPreviewView(modelURL: scan.url, modelName: scan.name, scanID: scan.id)
            }
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if viewModel.isLoading {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if viewModel.scans.isEmpty {
            ContentUnavailableView(
                "No Scans Yet",
                systemImage: "cube.transparent",
                description: Text("Completed scans will appear here.")
            )
        } else {
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 150, maximum: 200))],
                    spacing: 12
                ) {
                    ForEach(viewModel.scans) { scan in
                        ScanThumbnailCell(scan: scan, viewModel: viewModel)
                            .onTapGesture { selectedScan = scan }
                            .contextMenu {
                                Button {
                                    viewModel.requestRename(scan)
                                } label: {
                                    Label("Rename", systemImage: "pencil")
                                }

                                Button(role: .destructive) {
                                    viewModel.requestDelete(scan)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                }
                .padding(12)
            }
        }
    }
}

// MARK: - ScanThumbnailCell

/// A single grid cell showing a scan's thumbnail, name, and capture date.
private struct ScanThumbnailCell: View {

    let scan: ScanItem
    let viewModel: GalleryViewModel

    @State private var isLoadingThumbnail = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            thumbnailImage
                .frame(maxWidth: .infinity)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            Text(scan.name)
                .font(.caption)
                .fontWeight(.medium)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(scan.captureDate, style: .date)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: scan.id) {
            isLoadingThumbnail = true
            await viewModel.loadThumbnail(for: scan)
            isLoadingThumbnail = false
        }
    }

    @ViewBuilder
    private var thumbnailImage: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(.secondarySystemBackground))

            if let image = viewModel.thumbnails[scan.id] {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if isLoadingThumbnail {
                ProgressView()
            } else {
                Image(systemName: "cube.transparent")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
