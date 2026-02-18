//
//  ExportError.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-18.
//

import Foundation

/// Typed errors for export operations — OBJ conversion, ZIP creation, and sharing.
///
/// Each case provides a user-facing `errorDescription` via `LocalizedError`
/// conformance, keeping error messages consistent across the export UI.
enum ExportError: LocalizedError, Sendable {

    /// MDLAsset.canExportFileExtension("obj") returned false.
    case formatNotSupported

    /// MDLAsset export threw an error during OBJ conversion.
    case conversionFailed(String)

    /// NSFileCoordinator ZIP operation failed.
    case zipFailed(String)

    /// Raw captures directory does not exist (used by texture re-export in Plan 05-02).
    case capturesNotFound

    /// Generic fallback for unexpected export failures.
    case exportFailed(String)

    // MARK: - LocalizedError

    var errorDescription: String? {
        switch self {
        case .formatNotSupported:
            return "OBJ export is not supported on this device."
        case .conversionFailed(let detail):
            return "Model conversion failed: \(detail)"
        case .zipFailed(let detail):
            return "Failed to create ZIP archive: \(detail)"
        case .capturesNotFound:
            return "Capture images could not be found for this scan."
        case .exportFailed(let detail):
            return "Export failed: \(detail)"
        }
    }
}
