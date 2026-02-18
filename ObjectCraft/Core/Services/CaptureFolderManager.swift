//
//  CaptureFolderManager.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-13.
//

import Foundation

/// Manages file system structure for capture sessions
/// Creates and maintains Documents/Captures/{sessionID}/Images/ and Snapshots/ directories
struct CaptureFolderManager: Sendable, Identifiable {
    var id: String { sessionID }
    let sessionID: String
    let baseURL: URL

    /// URL for HEIC image captures (passed to ObjectCaptureSession)
    var imagesURL: URL {
        baseURL.appendingPathComponent("Images", isDirectory: true)
    }

    /// URL for snapshot checkpoint data
    var snapshotsURL: URL {
        baseURL.appendingPathComponent("Snapshots", isDirectory: true)
    }

    /// Initialize with new session UUID and create directory structure
    /// - Throws: If directory creation fails or Documents directory is unavailable
    init() throws {
        // Generate unique session ID
        self.sessionID = UUID().uuidString

        // Resolve Documents directory
        guard let documentsURL = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first else {
            throw CaptureError.directoryCreationFailed
        }

        // Construct base path: Documents/Captures/{sessionID}/
        self.baseURL = documentsURL
            .appendingPathComponent("Captures", isDirectory: true)
            .appendingPathComponent(sessionID, isDirectory: true)

        // Create directory structure
        try createDirectories()
    }

    /// Create Images/ and Snapshots/ subdirectories
    private func createDirectories() throws {
        let fileManager = FileManager.default

        do {
            try fileManager.createDirectory(
                at: imagesURL,
                withIntermediateDirectories: true,
                attributes: nil
            )
            try fileManager.createDirectory(
                at: snapshotsURL,
                withIntermediateDirectories: true,
                attributes: nil
            )
        } catch {
            throw CaptureError.directoryCreationFailed
        }
    }

    /// Remove entire capture session directory tree
    /// - Throws: If removal fails
    func cleanup() throws {
        try FileManager.default.removeItem(at: baseURL)
    }

    /// Count captured HEIC images in Images/ directory
    /// - Returns: Number of .heic files, or 0 if directory is inaccessible
    func getCapturedImageCount() -> Int {
        do {
            let contents = try FileManager.default.contentsOfDirectory(
                at: imagesURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            return contents.filter { $0.pathExtension.lowercased() == "heic" }.count
        } catch {
            return 0
        }
    }
}
