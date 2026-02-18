//
//  CaptureViewModel.swift
//  ObjectCraft
//

import Foundation
import SwiftUI
import RealityKit
import ARKit

/// Manages ObjectCaptureSession lifecycle with direct state polling.
///
/// Uses polling of `session.state` instead of `stateUpdates` AsyncSequence
/// because stateUpdates proved unreliable (missed state transitions on device).
@MainActor
@Observable
final class CaptureViewModel {

    // MARK: - Session (not observed — use hasActiveSession for view reactivity)

    #if !targetEnvironment(simulator)
    @ObservationIgnored
    var objectCaptureSession: ObjectCaptureSession?
    #endif

    // MARK: - Observable State

    private(set) var captureState: CaptureState = .idle
    private(set) var hasActiveSession: Bool = false
    private(set) var isLiDARAvailable: Bool = false
    private(set) var lidarErrorMessage: String?
    private(set) var captureError: CaptureError?
    private(set) var numberOfImages: Int = 0
    private(set) var userCompletedScanPass: Bool = false

    // MARK: - Private Properties

    private(set) var captureFolder: CaptureFolderManager?
    private var pollingTask: Task<Void, Never>?
    private let lidarService = LiDARDetectionService()
    private var hasCalledStartDetecting = false

    // MARK: - Nested Types

    enum CaptureState: Equatable {
        case idle
        case ready
        case detecting
        case capturing
        case finishing
        case completed
        case failed
    }

    // MARK: - Public Methods

    /// Check device LiDAR capability using the detection service
    func checkLiDARSupport() {
        lidarService.checkCapability()
        isLiDARAvailable = lidarService.isLiDARAvailable
        lidarErrorMessage = lidarService.errorMessage
    }

    /// Create and start a new ObjectCaptureSession with folder structure.
    ///
    /// Mounts ObjectCaptureView immediately — the AR pipeline must be running
    /// before `startDetecting()` can be called (via user button tap).
    func createSession() {
        do {
            let folder = try CaptureFolderManager()
            captureFolder = folder

            #if !targetEnvironment(simulator)
            let session = ObjectCaptureSession()

            var configuration = ObjectCaptureSession.Configuration()
            configuration.checkpointDirectory = folder.snapshotsURL
            configuration.isOverCaptureEnabled = true

            session.start(imagesDirectory: folder.imagesURL, configuration: configuration)

            // Mount ObjectCaptureView immediately — it needs to run the AR pipeline
            // before startDetecting() can work.
            objectCaptureSession = session
            hasActiveSession = true
            hasCalledStartDetecting = false

            startStatePolling()
            #else
            hasActiveSession = true
            captureState = .detecting
            #endif

        } catch {
            captureError = error as? CaptureError ?? .directoryCreationFailed
            captureState = .failed
        }
    }

    /// Begin object detection (called after user taps "Continue").
    /// Must be called AFTER ObjectCaptureView is mounted and AR pipeline is running.
    func startDetecting() {
        #if !targetEnvironment(simulator)
        guard let session = objectCaptureSession else { return }
        hasCalledStartDetecting = true
        _ = session.startDetecting()
        #else
        captureState = .detecting
        #endif
    }

    /// Begin capturing images (called after user taps "Start Capture")
    func startCapturing() {
        #if !targetEnvironment(simulator)
        guard let session = objectCaptureSession else { return }
        session.startCapturing()
        #else
        captureState = .capturing
        #endif
    }

    /// Finish the capture session (called after user taps "Finish")
    func finishCapture() {
        captureState = .finishing
        #if !targetEnvironment(simulator)
        objectCaptureSession?.finish()
        #else
        captureState = .completed
        #endif
    }

    /// Begin a new scan pass after flipping the object.
    /// The session must be paused before calling beginNewScanPassAfterFlip().
    /// pause() is async internally, so we poll until the session leaves .capturing.
    func beginNewScanPassAfterFlip() {
        #if !targetEnvironment(simulator)
        guard let session = objectCaptureSession else { return }
        session.pause()
        Task {
            // Wait for pause to take effect (session must leave .capturing state)
            var attempts = 0
            while session.state == .capturing && attempts < 30 {
                try? await Task.sleep(for: .milliseconds(100))
                attempts += 1
            }
            session.beginNewScanPassAfterFlip()
            userCompletedScanPass = false
        }
        #endif
    }

    /// Cancel the current capture session and clean up resources
    func cancelCapture() {
        stopPolling()

        #if !targetEnvironment(simulator)
        objectCaptureSession?.cancel()
        objectCaptureSession = nil
        #endif

        if let folder = captureFolder {
            try? folder.cleanup()
        }

        hasActiveSession = false
        captureState = .idle
        captureError = nil
        numberOfImages = 0
        userCompletedScanPass = false
        captureFolder = nil
        hasCalledStartDetecting = false
    }

    /// Resume session if needed after returning from background
    func resumeIfNeeded() {
        // ObjectCaptureSession handles background/foreground transitions automatically.
        // Restart polling in case it was stopped.
        #if !targetEnvironment(simulator)
        if objectCaptureSession != nil && pollingTask == nil {
            startStatePolling()
        }
        #endif
    }

    /// Reset the entire session state for a fresh start
    func resetSession() {
        stopPolling()

        #if !targetEnvironment(simulator)
        objectCaptureSession = nil
        #endif

        hasActiveSession = false
        captureState = .idle
        captureError = nil
        numberOfImages = 0
        userCompletedScanPass = false
        captureFolder = nil
        hasCalledStartDetecting = false
    }

    /// Release AR resources and prepare the capture folder for reconstruction handoff.
    ///
    /// Stops polling, nullifies the ObjectCaptureSession (freeing AR resources),
    /// but preserves the capture folder with images intact. Returns the folder
    /// for use by ReconstructionView. Does NOT reset captureState (stays `.completed`).
    ///
    /// - Returns: The capture folder manager, or nil if no folder exists
    func completeAndPrepareForReconstruction() -> CaptureFolderManager? {
        stopPolling()

        #if !targetEnvironment(simulator)
        objectCaptureSession = nil
        #endif

        hasActiveSession = false
        return captureFolder
    }

    /// Retry after a failure — cancels current session and creates a new one
    func retry() {
        stopPolling()

        #if !targetEnvironment(simulator)
        objectCaptureSession?.cancel()
        objectCaptureSession = nil
        #endif

        if let oldFolder = captureFolder {
            try? oldFolder.cleanup()
        }
        captureFolder = nil
        captureError = nil
        hasActiveSession = false
        numberOfImages = 0
        userCompletedScanPass = false
        captureState = .idle
        hasCalledStartDetecting = false

        createSession()
    }

    // MARK: - Private: State Polling

    #if !targetEnvironment(simulator)
    /// Poll session.state directly every 500ms — more reliable than stateUpdates AsyncSequence
    private func startStatePolling() {
        stopPolling()
        pollingTask = Task {
            while !Task.isCancelled {
                guard let session = objectCaptureSession else { break }
                syncState(from: session)
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    /// Map ObjectCaptureSession.CaptureState to our CaptureState and trigger actions
    private func syncState(from session: ObjectCaptureSession) {
        switch session.state {
        case .initializing:
            break

        case .ready:
            captureState = .ready

        case .detecting:
            captureState = .detecting

        case .capturing:
            captureState = .capturing
            updateCaptureMetrics(session: session)

        case .finishing:
            captureState = .finishing

        case .completed:
            captureState = .completed
            updateImageCount()
            stopPolling()

        case .failed(let error):
            captureError = .sessionFailed(error.localizedDescription)
            captureState = .failed
            stopPolling()

        @unknown default:
            break
        }
    }

    /// Update image count and scan pass status during capture
    private func updateCaptureMetrics(session: ObjectCaptureSession) {
        updateImageCount()
        userCompletedScanPass = session.userCompletedScanPass
    }
    #endif

    /// Stop state polling
    private func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    /// Update the image count from the capture folder
    private func updateImageCount() {
        if let folder = captureFolder {
            numberOfImages = folder.getCapturedImageCount()
        }
    }
}
