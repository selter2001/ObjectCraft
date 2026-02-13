//
//  CaptureError.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-13.
//

import Foundation

/// Typed error cases for capture session failures with user-facing descriptions
enum CaptureError: LocalizedError, Sendable {
    case lidarNotSupported
    case sessionFailed(String)
    case insufficientStorage
    case directoryCreationFailed
    case sessionInterrupted

    var errorDescription: String? {
        switch self {
        case .lidarNotSupported:
            return "LiDAR scanner not available. Requires iPhone 12 Pro or later, or iPad Pro (2020 or later) with LiDAR Scanner."
        case .sessionFailed(let details):
            return "Capture session failed: \(details)"
        case .insufficientStorage:
            return "Not enough storage space available. Please free up space and try again."
        case .directoryCreationFailed:
            return "Failed to create capture directories. Please check storage permissions and try again."
        case .sessionInterrupted:
            return "Capture session was interrupted. Please start a new capture."
        }
    }
}
