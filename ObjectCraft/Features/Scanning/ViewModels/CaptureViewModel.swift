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

    private(set) var captureState: CaptureState = .initializing
    private(set) var isLiDARAvailable: Bool = false
    private(set) var lidarErrorMessage: String?
    private(set) var captureError: CaptureError?
    private(set) var numberOfImages: Int = 0
    private(set) var userCompletedScanPass: Bool = false
    private(set) var hasActiveSession: Bool = false

    // MARK: - Private Properties

    private var captureFolder: CaptureFolderManager?
    private var stateTask: Task<Void, Never>?
    private var imageCountTask: Task<Void, Never>?
    private var didStartUp = false
    private let lidarService = LiDARDetectionService()

    // MARK: - Nested Types

    enum CaptureState {
        case initializing
        case detecting
        case capturing
        case finishing
        case completed
        case failed
    }

    // MARK: - Public Methods

    /// Called once from onAppear — checks LiDAR and immediately creates session.
    /// Guarded against multiple calls (onAppear can fire more than once).
    func startUp() {
        guard !didStartUp else { return }
        didStartUp = true

        lidarService.checkCapability()
        isLiDARAvailable = lidarService.isLiDARAvailable
        lidarErrorMessage = lidarService.errorMessage

        guard isLiDARAvailable else { return }
        createSession()
    }

    /// Start capture phase (user taps "Start Capture")
    func startCapturing() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.startCapturing()
        #else
        captureState = .capturing
        #endif
    }

    /// Signal that user has flipped the object for a new scan pass
    func beginNewScanPassAfterFlip() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.beginNewScanPassAfterFlip()
        userCompletedScanPass = false
        #endif
    }

    /// Finish capture
    func finishCapture() {
        captureState = .finishing

        #if !targetEnvironment(simulator)
        objectCaptureSession?.finish()
        #else
        captureState = .completed
        numberOfImages = 0
        #endif
    }

    /// Cancel current capture, clean up files, and dismiss
    func cancelCapture() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.cancel()
        #endif

        if let folder = captureFolder {
            try? folder.cleanup()
        }

        tearDown()
    }

    /// Reset after completion (keeps captured files) and prepare for dismiss
    func resetSession() {
        #if !targetEnvironment(simulator)
        objectCaptureSession = nil
        #endif
        stopImageCountPolling()
        hasActiveSession = false
        captureState = .initializing
        captureError = nil
        numberOfImages = 0
        userCompletedScanPass = false
        captureFolder = nil
    }

    /// Retry after failure — clean up old session and create fresh one
    func retry() {
        #if !targetEnvironment(simulator)
        if objectCaptureSession != nil {
            objectCaptureSession?.cancel()
            objectCaptureSession = nil
        }
        #endif
        if let oldFolder = captureFolder {
            try? oldFolder.cleanup()
        }
        captureFolder = nil
        captureError = nil
        hasActiveSession = false
        numberOfImages = 0
        userCompletedScanPass = false
        captureState = .initializing

        createSession()
    }

    // MARK: - Private Methods

    private func createSession() {
        do {
            let folder = try CaptureFolderManager()
            captureFolder = folder

            #if !targetEnvironment(simulator)
            let session = ObjectCaptureSession()

            var configuration = ObjectCaptureSession.Configuration()
            configuration.checkpointDirectory = folder.snapshotsURL

            // CRITICAL: attach listener BEFORE start() so we don't miss
            // the .ready state transition. Setting objectCaptureSession
            // triggers didSet → attachListeners().
            objectCaptureSession = session
            session.start(imagesDirectory: folder.imagesURL, configuration: configuration)
            #else
            captureState = .detecting
            #endif

        } catch {
            captureError = error as? CaptureError ?? .directoryCreationFailed
            captureState = .failed
        }
    }

    private func tearDown() {
        #if !targetEnvironment(simulator)
        objectCaptureSession = nil
        #endif
        stopImageCountPolling()
        hasActiveSession = false
        captureState = .initializing
        captureError = nil
        numberOfImages = 0
        userCompletedScanPass = false
        captureFolder = nil
    }

    private func attachListeners() {
        #if !targetEnvironment(simulator)
        guard let session = objectCaptureSession else { return }

        stateTask = Task { @MainActor in
            for await state in session.stateUpdates {
                handleStateUpdate(state)
            }
        }

        // Fallback: if the session already advanced past .initializing before
        // the async for-await loop started, handle the current state directly.
        // This prevents getting stuck on the loading spinner forever.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard captureState == .initializing else { return }
            // Session progressed but we missed the update — handle current state
            handleStateUpdate(session.state)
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
            stopImageCountPolling()
            captureState = .initializing

        case .ready:
            // Handles both initial startup and "Start Over" from ObjectCaptureView.
            stopImageCountPolling()
            numberOfImages = 0
            userCompletedScanPass = false
            // Session is ready — safe to mount ObjectCaptureView now
            hasActiveSession = true
            captureState = .detecting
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
            stopImageCountPolling()
            captureError = .sessionFailed(error.localizedDescription)
            captureState = .failed

        @unknown default:
            break
        }
    }
    #endif
}
