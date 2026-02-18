//
//  ScanItem.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-18.
//

import Foundation

/// Represents a completed 3D scan stored as a USDZ file in Documents/Models/.
///
/// ScanItem is a lightweight value type used to populate the gallery grid.
/// The session ID is derived from the filename stem of the .usdz file.
struct ScanItem: Identifiable, Hashable, Sendable {

    // MARK: - Properties

    /// Unique identifier matching the USDZ filename stem (UUID string).
    let id: String

    /// Full file URL to the .usdz file on disk.
    let url: URL

    /// Display name derived from file creation date: "Scan -- {medium date}"
    /// Example: "Scan -- Feb 15, 2026"
    let name: String

    /// Creation date of the USDZ file, used for sorting and display.
    let captureDate: Date
}
