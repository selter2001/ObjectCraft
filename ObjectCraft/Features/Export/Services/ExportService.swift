//
//  ExportService.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-18.
//

import Foundation
import ModelIO

/// Stateless utility for converting USDZ models to OBJ and creating ZIP archives.
///
/// All methods are `nonisolated static` so they can run freely off MainActor
/// inside `Task.detached`. Follows the `CaptureFolderManager` pattern of being
/// a `Sendable` struct with no stored state.
struct ExportService: Sendable {

    // MARK: - OBJ Conversion

    /// Convert a USDZ file to OBJ format (with textures) in a temporary directory.
    ///
    /// Creates a temp directory at `tmp/Export-{sessionID}-OBJ/`, loads the USDZ
    /// via `MDLAsset`, calls `loadTextures()` to include materials, and exports
    /// as `model.obj`. The output directory will contain `.obj`, `.mtl`, and
    /// texture image files.
    ///
    /// - Parameters:
    ///   - usdzURL: Path to the source USDZ file.
    ///   - sessionID: Unique session identifier for temp directory naming.
    /// - Returns: URL of the directory containing the exported OBJ files.
    /// - Throws: `ExportError.formatNotSupported` or `ExportError.conversionFailed`.
    nonisolated static func convertToOBJ(usdzURL: URL, sessionID: String) throws -> URL {
        let tempDir = FileManager.default.temporaryDirectory
        let outputDir = tempDir.appendingPathComponent("Export-\(sessionID)-OBJ", isDirectory: true)

        // Clean up any prior export for this session
        if FileManager.default.fileExists(atPath: outputDir.path) {
            try? FileManager.default.removeItem(at: outputDir)
        }

        try FileManager.default.createDirectory(
            at: outputDir,
            withIntermediateDirectories: true,
            attributes: nil
        )

        let asset = MDLAsset(url: usdzURL)
        asset.loadTextures()

        guard MDLAsset.canExportFileExtension("obj") else {
            throw ExportError.formatNotSupported
        }

        let objURL = outputDir.appendingPathComponent("model.obj")

        do {
            try asset.export(to: objURL)
        } catch {
            throw ExportError.conversionFailed(error.localizedDescription)
        }

        return outputDir
    }

    // MARK: - ZIP Creation

    /// Create a ZIP archive of a directory using NSFileCoordinator.
    ///
    /// Uses the `.forUploading` reading option which automatically creates a
    /// temporary ZIP. The ZIP URL is only valid inside the coordinator callback,
    /// so the file is moved to `destinationURL` immediately.
    ///
    /// - Parameters:
    ///   - sourceURL: Directory to compress.
    ///   - destinationURL: Where to place the resulting ZIP file.
    /// - Throws: `ExportError.zipFailed` if coordination or file operations fail.
    nonisolated static func zipDirectory(at sourceURL: URL, to destinationURL: URL) throws {
        var coordinatorError: NSError?
        var zipError: Error?

        let coordinator = NSFileCoordinator()
        coordinator.coordinate(
            readingItemAt: sourceURL,
            options: .forUploading,
            error: &coordinatorError
        ) { zipURL in
            do {
                // Remove existing destination if present
                if FileManager.default.fileExists(atPath: destinationURL.path) {
                    try FileManager.default.removeItem(at: destinationURL)
                }
                // zipURL is only valid inside this block — move immediately
                try FileManager.default.moveItem(at: zipURL, to: destinationURL)
            } catch {
                zipError = error
            }
        }

        if let coordinatorError {
            throw ExportError.zipFailed(coordinatorError.localizedDescription)
        }
        if let zipError {
            throw ExportError.zipFailed(zipError.localizedDescription)
        }
    }

    // MARK: - Combined Export

    /// Convert a USDZ model to OBJ, then ZIP the result for sharing.
    ///
    /// Combines `convertToOBJ` and `zipDirectory` into a single convenience
    /// method. Cleans up the intermediate OBJ directory after zipping.
    ///
    /// - Parameters:
    ///   - usdzURL: Path to the source USDZ file.
    ///   - sessionID: Unique session identifier for temp file naming.
    /// - Returns: URL of the ZIP file ready for sharing.
    /// - Throws: `ExportError` from conversion or ZIP stages.
    nonisolated static func exportOBJAsZip(usdzURL: URL, sessionID: String) throws -> URL {
        let objDir = try convertToOBJ(usdzURL: usdzURL, sessionID: sessionID)

        let zipURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(sessionID)-OBJ.zip")

        try zipDirectory(at: objDir, to: zipURL)

        // Clean up unzipped OBJ directory
        try? FileManager.default.removeItem(at: objDir)

        return zipURL
    }

    // MARK: - Raw Captures Export

    /// ZIP the raw HEIC capture images for a scan session.
    ///
    /// Reconstructs the capture images path using the same convention as
    /// `CaptureFolderManager`: `Documents/Captures/{sessionID}/Images/`.
    /// If the directory doesn't exist (e.g., captures were cleaned up),
    /// throws `ExportError.capturesNotFound` so the UI can show an
    /// appropriate message instead of crashing.
    ///
    /// - Parameter sessionID: Unique scan identifier matching the capture folder.
    /// - Returns: URL of the ZIP file containing all raw capture images.
    /// - Throws: `ExportError.capturesNotFound` or `ExportError.zipFailed`.
    nonisolated static func zipRawCaptures(sessionID: String) throws -> URL {
        // Reconstruct path: Documents/Captures/{sessionID}/Images/
        let documentsURL = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first!

        let imagesURL = documentsURL
            .appendingPathComponent("Captures", isDirectory: true)
            .appendingPathComponent(sessionID, isDirectory: true)
            .appendingPathComponent("Images", isDirectory: true)

        // Guard that raw captures directory exists
        guard FileManager.default.fileExists(atPath: imagesURL.path) else {
            throw ExportError.capturesNotFound
        }

        let zipURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(sessionID)-RawCaptures.zip")

        try zipDirectory(at: imagesURL, to: zipURL)

        return zipURL
    }
}
