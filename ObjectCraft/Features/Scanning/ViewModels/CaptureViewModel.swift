//
//  CaptureViewModel.swift
//  ObjectCraft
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

    /// Tracked separately because objectCaptureSession is @ObservationIgnored.
    /// SwiftUI views observe this to know when a session becomes available.
    private(set) var hasActiveSession: Bool = false

    // MARK: - Private Properties

    private var captureFolder: CaptureFolderManager?
    private var stateTask: Task<Void, Never>?
    private var imageCountTask: Task<Void, Never>?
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
    func createSession() {
        // Clean up any previous session before starting a new one
        #if !targetEnvironment(simulator)
        if objectCaptureSession != nil {
            objectCaptureSession?.cancel()
            objectCaptureSession = nil
            hasActiveSession = false
        }
        #endif
        if let oldFolder = captureFolder {
            try? oldFolder.cleanup()
        }
        captureFolder = nil
        captureError = nil
        numberOfImages = 0
        userCompletedScanPass = false

        do {
            let folder = try CaptureFolderManager()
            captureFolder = folder

            #if !targetEnvironment(simulator)
            let session = ObjectCaptureSession()

            var configuration = ObjectCaptureSession.Configuration()
            configuration.checkpointDirectory = folder.snapshotsURL

            session.start(imagesDirectory: folder.imagesURL, configuration: configuration)
            objectCaptureSession = session
            // Force view update — objectCaptureSession is @ObservationIgnored
            // so we must set observed properties to trigger re-render
            hasActiveSession = true
            captureState = .ready
            #else
            captureState = .ready
            #endif

        } catch {
            captureError = error as? CaptureError ?? .directoryCreationFailed
            captureState = .failed
        }
    }

    /// Start detecting objects (transitions from .ready to .detecting)
    func startDetecting() {
        #if !targetEnvironment(simulator)
        _ = objectCaptureSession?.startDetecting()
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

    /// Signal that user has flipped the object and is starting a new scan pass
    func beginNewScanPassAfterFlip() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.beginNewScanPassAfterFlip()
        userCompletedScanPass = false
        #endif
    }

    /// Finish capture and complete session
    func finishCapture() {
        captureState = .finishing

        #if !targetEnvironment(simulator)
        objectCaptureSession?.finish()
        // State will transition to .completed or .failed via stateUpdates listener
        #else
        captureState = .completed
        numberOfImages = 0
        #endif
    }

    /// Cancel current capture and clean up
    func cancelCapture() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.cancel()
        #endif

        if let folder = captureFolder {
            try? folder.cleanup()
        }

        reset()
    }

    /// Reset UI state after completion (keeps captured files for reconstruction)
    func resetSession() {
        #if !targetEnvironment(simulator)
        objectCaptureSession = nil
        #endif
        stopImageCountPolling()
        hasActiveSession = false
        captureState = .idle
        captureError = nil
        numberOfImages = 0
        userCompletedScanPass = false
        captureFolder = nil
    }

    /// Resume capture if needed after app interruption
    func resumeIfNeeded() {
        #if !targetEnvironment(simulator)
        guard objectCaptureSession != nil else { return }
        #endif
    }

    // MARK: - Private Methods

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

    private func detachListeners() {
        stateTask?.cancel()
        stateTask = nil
    }

    private func startImageCountPolling() {
        imageCountTask?.cancel()
        imageCountTask = Task { @MainActor in
            while !Task.isCancelled {
                if let folder = captureFolder {
                    numberOfImages = folder.getCapturedImageCount()
                }
                #if !targetEnvironment(simulator)
                if let session = objectCaptureSession {
                    userCompletedScanPass = session.userCompletedScanPass
                }
                #endif
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func stopImageCountPolling() {
        imageCountTask?.cancel()
        imageCountTask = nil
    }

    #if !targetEnvironment(simulator)
    private func handleStateUpdate(_ newState: ObjectCaptureSession.CaptureState) {
        switch newState {
        case .initializing:
            captureState = .idle

        case .ready:
            captureState = .ready
            // Auto-start detection so ObjectCaptureView shows active bounding box.
            // If startDetecting() fails, user can trigger it via the UI button.
            _ = objectCaptureSession?.startDetecting()

        case .detecting:
            captureState = .detecting

        case .capturing:
            captureState = .capturing
            startImageCountPolling()

        case .finishing:
            stopImageCountPolling()
            captureState = .finishing

        case .completed:
            captureState = .completed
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

    private func reset() {
        #if !targetEnvironment(simulator)
        objectCaptureSession = nil
        #endif
        stopImageCountPolling()
        hasActiveSession = false
        captureState = .idle
        captureError = nil
        numberOfImages = 0
        userCompletedScanPass = false
        captureFolder = nil
    }
}
