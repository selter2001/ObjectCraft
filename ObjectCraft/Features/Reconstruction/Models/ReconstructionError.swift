//
//  ReconstructionError.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-18.
//

import Foundation
import RealityKit

/// Typed error cases for reconstruction failures with user-facing descriptions.
/// Maps PhotogrammetrySession.Error cases to domain-specific messages.
enum ReconstructionError: LocalizedError, Sendable {
    case notSupported
    case invalidImageDirectory
    case invalidOutputPath
    case insufficientStorage(requiredMB: Int)
    case reconstructionFailed(String)
    case cancelled

    /// Map PhotogrammetrySession.Error to ReconstructionError
    init(from sessionError: PhotogrammetrySession.Error) {
        switch sessionError {
        case .invalidImages(_):
            self = .invalidImageDirectory
        case .invalidOutput(_):
            self = .invalidOutputPath
        case .insufficientStorage(let requiredBytes):
            self = .insufficientStorage(requiredMB: Int(requiredBytes) / 1_048_576)
        @unknown default:
            self = .reconstructionFailed(sessionError.localizedDescription)
        }
    }

    var errorDescription: String? {
        switch self {
        case .notSupported:
            return "3D reconstruction is not supported on this device."
        case .invalidImageDirectory:
            return "Could not find the captured images. Please try capturing again."
        case .invalidOutputPath:
            return "Could not save the 3D model. Please check available storage."
        case .insufficientStorage(let mb):
            return "Not enough storage space. Reconstruction needs approximately \(mb)MB free."
        case .reconstructionFailed(let description):
            return "Reconstruction failed: \(description)"
        case .cancelled:
            return "Reconstruction was cancelled."
        }
    }
}
