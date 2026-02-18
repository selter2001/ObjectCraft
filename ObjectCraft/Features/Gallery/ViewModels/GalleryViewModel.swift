//
//  GalleryViewModel.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-18.
//

import Foundation
import UIKit
import QuickLookThumbnailing

/// Manages the gallery of completed 3D scans stored in Documents/Models/.
///
/// Enumerates USDZ files from the Models directory, generates thumbnails via
/// QLThumbnailGenerator, and handles deletion with a two-step confirmation flow.
@MainActor
@Observable
final class GalleryViewModel {

    // MARK: - Observable State

    /// Scans currently loaded from Documents/Models/, sorted newest first.
    private(set) var scans: [ScanItem] = []

    /// True while the directory enumeration is in progress.
    private(set) var isLoading: Bool = false

    /// The scan awaiting deletion confirmation. Non-nil triggers the alert.
    private(set) var scanToDelete: ScanItem? = nil

    /// Controls visibility of the delete confirmation alert.
    /// Setting to false also clears scanToDelete.
    var showDeleteConfirmation: Bool = false {
        didSet {
            if !showDeleteConfirmation {
                scanToDelete = nil
            }
        }
    }

    /// Thumbnail images keyed by ScanItem.id for O(1) lookup in the grid.
    private(set) var thumbnails: [String: UIImage] = [:]

    /// The scan currently being renamed. Non-nil triggers the rename alert.
    var scanToRename: ScanItem? = nil

    /// Text field value for the rename alert.
    var renameText: String = ""

    private static let customNamesKey = "scan_custom_names"

    // MARK: - Public Methods

    /// Load all USDZ scans from Documents/Models/, sorted by creation date descending.
    ///
    /// If the Models/ directory does not exist, scans is set to empty (not an error).
    func loadScans() {
        guard let documentsURL = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first else {
            scans = []
            return
        }

        let modelsURL = documentsURL.appendingPathComponent("Models", isDirectory: true)

        // Directory may not exist yet (no scans created). That's normal.
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: modelsURL.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            scans = []
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let contents = try FileManager.default.contentsOfDirectory(
                at: modelsURL,
                includingPropertiesForKeys: [.creationDateKey],
                options: [.skipsHiddenFiles]
            )

            let usdzFiles = contents.filter {
                $0.pathExtension.lowercased() == "usdz"
            }

            let customNames = Self.loadCustomNames()

            let items = usdzFiles.compactMap { url -> ScanItem? in
                let resourceValues = try? url.resourceValues(forKeys: [.creationDateKey])
                let creationDate = resourceValues?.creationDate ?? Date()
                let sessionID = url.deletingPathExtension().lastPathComponent
                let name = customNames[sessionID] ?? Self.displayName(for: creationDate)
                return ScanItem(
                    id: sessionID,
                    url: url,
                    name: name,
                    captureDate: creationDate
                )
            }

            scans = items.sorted { $0.captureDate > $1.captureDate }
        } catch {
            // If enumeration fails for any reason, show empty state.
            scans = []
        }
    }

    /// Load thumbnail for the given scan asynchronously.
    ///
    /// Skips loading if the thumbnail is already cached. On failure, no placeholder
    /// is stored — the cell renders its own fallback icon.
    func loadThumbnail(for scan: ScanItem) async {
        guard thumbnails[scan.id] == nil else { return }

        let request = QLThumbnailGenerator.Request(
            fileAt: scan.url,
            size: CGSize(width: 200, height: 200),
            scale: UIScreen.main.scale,
            representationTypes: .thumbnail
        )

        // Extract UIImage inside the callback before crossing the actor boundary.
        // QLThumbnailRepresentation is not Sendable; UIImage is Sendable in Swift 6.
        do {
            let image = try await withCheckedThrowingContinuation {
                (continuation: CheckedContinuation<UIImage, Error>) in
                QLThumbnailGenerator.shared.generateBestRepresentation(for: request) {
                    thumbnail, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let image = thumbnail?.uiImage {
                        continuation.resume(returning: image)
                    } else {
                        continuation.resume(throwing: URLError(.cannotDecodeContentData))
                    }
                }
            }
            thumbnails[scan.id] = image
        } catch {
            // No cached entry — cell will render the placeholder icon.
        }
    }

    /// Stage a scan for deletion and show the confirmation alert.
    func requestDelete(_ scan: ScanItem) {
        scanToDelete = scan
        showDeleteConfirmation = true
    }

    /// Permanently delete the staged scan after user confirmation.
    ///
    /// Removes the USDZ file from disk, the scan from the array, and its
    /// cached thumbnail. Silently ignores file-system errors.
    func confirmDelete() {
        guard let scan = scanToDelete else { return }
        try? FileManager.default.removeItem(at: scan.url)
        scans.removeAll { $0.id == scan.id }
        thumbnails.removeValue(forKey: scan.id)
        scanToDelete = nil
        showDeleteConfirmation = false
    }

    /// Cancel the pending deletion and dismiss the confirmation alert.
    func cancelDelete() {
        scanToDelete = nil
        showDeleteConfirmation = false
    }

    // MARK: - Rename

    /// Stage a scan for renaming and pre-fill with current name.
    func requestRename(_ scan: ScanItem) {
        scanToRename = scan
        renameText = scan.name
    }

    /// Apply the new name from `renameText` to the staged scan.
    func confirmRename() {
        guard let scan = scanToRename else { return }
        let newName = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newName.isEmpty else { return }

        // Update in-memory
        if let index = scans.firstIndex(where: { $0.id == scan.id }) {
            scans[index].name = newName
        }

        // Persist to UserDefaults
        var customNames = Self.loadCustomNames()
        customNames[scan.id] = newName
        UserDefaults.standard.set(customNames, forKey: Self.customNamesKey)

        scanToRename = nil
        renameText = ""
    }

    /// Cancel the pending rename.
    func cancelRename() {
        scanToRename = nil
        renameText = ""
    }

    // MARK: - Helpers

    /// Build a display name from a date: "Scan -- Feb 15, 2026"
    private static func displayName(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return "Scan -- \(formatter.string(from: date))"
    }

    /// Load custom scan names from UserDefaults.
    private static func loadCustomNames() -> [String: String] {
        UserDefaults.standard.dictionary(forKey: customNamesKey) as? [String: String] ?? [:]
    }
}
