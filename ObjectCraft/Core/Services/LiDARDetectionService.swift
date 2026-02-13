//
//  LiDARDetectionService.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-13.
//

import Foundation
import SwiftUI
import RealityKit
import ARKit

/// Service for detecting LiDAR hardware capability using dual ARKit + RealityKit checks
@MainActor
@Observable
final class LiDARDetectionService {
    var isLiDARAvailable: Bool = false
    var errorMessage: String?

    /// Check device capability for LiDAR-based object capture
    /// Requires BOTH ARKit scene reconstruction support AND RealityKit ObjectCaptureSession support
    func checkCapability() {
        let hasARKitSupport = ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)

        // ObjectCaptureSession is only available on physical devices, not in simulator
        #if targetEnvironment(simulator)
        let hasRealityKitSupport = false
        #else
        let hasRealityKitSupport = ObjectCaptureSession.isSupported
        #endif

        isLiDARAvailable = hasARKitSupport && hasRealityKitSupport

        if !isLiDARAvailable {
            errorMessage = """
            LiDAR scanner not detected. This app requires:
            • Device: iPhone 12 Pro or later, iPad Pro (2020 or later)
            • iOS: 18.0 or later
            • LiDAR Scanner hardware
            """
        } else {
            errorMessage = nil
        }
    }
}
