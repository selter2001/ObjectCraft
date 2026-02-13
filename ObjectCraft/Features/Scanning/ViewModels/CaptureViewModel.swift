//
//  CaptureViewModel.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-13.
//

import Foundation
import SwiftUI
import RealityKit
import ARKit

/// Manages ObjectCaptureSession lifecycle, state observation, and capture controls
@MainActor
@Observable
final class CaptureViewModel {

    // MARK: - Session Management

    #if !targetEnvironment(simulator)
    /// Active capture session. willSet/didSet pattern prevents memory leaks by managing listener lifecycle
    @ObservationIgnored
    var objectCaptureSession: ObjectCaptureSession? {
        willSet {
            detachListeners()
        }
        didSet {
            guard objectCaptureSession != nil else { return }
            attachListeners()
        }
    }
    #endif

    // MARK: - Published State

    private(set) var captureState: CaptureState = .idle
    private(set) var isLiDARAvailable: Bool = false
    private(set) var lidarErrorMessage: String?
    private(set) var captureError: CaptureError?
    private(set) var numberOfImages: Int = 0
    private(set) var userCompletedScanPass: Bool = false

    // MARK: - Private Properties

    private var captureFolder: CaptureFolderManager?
    private var stateTask: Task<Void, Never>?
    private let lidarService = LiDARDetectionService()

    // MARK: - Nested Types

    /// UI-friendly capture state enum wrapping ObjectCaptureSession states
    enum CaptureState {
        case idle
        case ready
        case detecting
        case capturing
        case finishing
        case completed
        case failed
    }

    // MARK: - Public Methods

    /// Check device LiDAR capability
    func checkLiDARSupport() {
        lidarService.checkCapability()
        isLiDARAvailable = lidarService.isLiDARAvailable
        lidarErrorMessage = lidarService.errorMessage
    }

    /// Create and start a new capture session
    func createSession() async {
        do {
            // Create capture directories
            let folder = try CaptureFolderManager()
            captureFolder = folder

            #if !targetEnvironment(simulator)
            // Create ObjectCaptureSession with configuration
            let session = ObjectCaptureSession()

            var configuration = ObjectCaptureSession.Configuration()
            configuration.checkpointDirectory = folder.snapshotsURL

            do {
                try session.start(imagesDirectory: folder.imagesURL, configuration: configuration)

                // Assign to property (triggers didSet -> attachListeners)
                objectCaptureSession = session
            } catch {
                captureError = .sessionFailed(error.localizedDescription)
                captureState = .failed
            }
            #else
            // Simulator stub: set ready state without actual session
            captureState = .ready
            #endif

        } catch {
            captureError = error as? CaptureError ?? .directoryCreationFailed
            captureState = .failed
        }
    }

    /// Start object detection phase (transitions from .ready to .detecting)
    func startDetecting() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.startDetecting()
        #else
        captureState = .detecting
        #endif
    }

    /// Start capture phase (transitions from .detecting to .capturing)
    func startCapturing() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.startCapturing()
        #else
        captureState = .capturing
        #endif
    }

    /// Finish capture and complete session
    func finishCapture() async {
        captureState = .finishing

        #if !targetEnvironment(simulator)
        do {
            try await objectCaptureSession?.finish()
            captureState = .completed

            // Store final image count
            if let folder = captureFolder {
                numberOfImages = folder.getCapturedImageCount()
            }
        } catch {
            captureError = .sessionFailed(error.localizedDescription)
            captureState = .failed
        }
        #else
        // Simulator stub
        captureState = .completed
        numberOfImages = 0
        #endif
    }

    /// Signal that user has flipped the object and is starting a new scan pass
    func beginNewScanPassAfterFlip() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.beginNewScanPassAfterFlip()
        userCompletedScanPass = false
        #endif
    }

    /// Cancel current capture and clean up
    func cancelCapture() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.cancel()
        #endif

        // Clean up folder
        if let folder = captureFolder {
            try? folder.cleanup()
        }

        reset()
    }

    /// Resume capture if needed after app interruption
    func resumeIfNeeded() {
        // ObjectCaptureSession automatically preserves state across app lifecycle transitions
        // Only verify session exists and is in capturing state
        #if !targetEnvironment(simulator)
        guard objectCaptureSession != nil else { return }
        // Session auto-resumes, no explicit call needed
        #endif
    }

    // MARK: - Private Methods

    /// Attach state update listener to active session
    private func attachListeners() {
        #if !targetEnvironment(simulator)
        guard let session = objectCaptureSession else { return }

        stateTask = Task { @MainActor in
            for await state in session.stateUpdates {
                handleStateUpdate(state)
            }
        }
        #endif
    }

    /// Detach state update listener
    private func detachListeners() {
        stateTask?.cancel()
        stateTask = nil
    }

    #if !targetEnvironment(simulator)
    /// Handle ObjectCaptureSession state changes
    private func handleStateUpdate(_ newState: ObjectCaptureSession.CaptureState) {
        switch newState {
        case .initializing:
            captureState = .idle

        case .ready:
            captureState = .ready

        case .detecting:
            captureState = .detecting

        case .capturing:
            captureState = .capturing

            // Update image count
            if let folder = captureFolder {
                numberOfImages = folder.getCapturedImageCount()
            }

            // Track scan pass completion
            if let session = objectCaptureSession {
                userCompletedScanPass = session.userCompletedScanPass
            }

        case .finishing:
            captureState = .finishing

        case .completed:
            captureState = .completed

            // Store final image count
            if let folder = captureFolder {
                numberOfImages = folder.getCapturedImageCount()
            }

        case .failed(let error):
            captureError = .sessionFailed(error.localizedDescription)
            captureState = .failed

        @unknown default:
            break
        }
    }
    #endif

    /// Reset view model to initial state
    private func reset() {
        // Setting to nil triggers willSet (detach listeners)
        #if !targetEnvironment(simulator)
        objectCaptureSession = nil
        #endif
        captureState = .idle
        captureError = nil
        numberOfImages = 0
        userCompletedScanPass = false
        captureFolder = nil
    }
}
