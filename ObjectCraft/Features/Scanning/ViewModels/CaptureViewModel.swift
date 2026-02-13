//
//  CaptureViewModel.swift
//  ObjectCraft
//

import Foundation
import SwiftUI
import RealityKit
import ARKit

/// Manages ObjectCaptureSession lifecycle and state.
/// ObjectCaptureView handles all AR visualization, bounding box tracking, and detection
/// internally — we only manage session creation, state observation, and capture controls.
@MainActor
@Observable
final class CaptureViewModel {

    // MARK: - Session Management

    #if !targetEnvironment(simulator)
    @ObservationIgnored
    var objectCaptureSession: ObjectCaptureSession? {
        willSet { detachListeners() }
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
    /// Observed by view to know when session is available (objectCaptureSession is @ObservationIgnored)
    private(set) var hasActiveSession: Bool = false

    // MARK: - Private Properties

    private var captureFolder: CaptureFolderManager?
    private var stateTask: Task<Void, Never>?
    private var imageCountTask: Task<Void, Never>?
    private var didStartUp = false
    private let lidarService = LiDARDetectionService()

    // MARK: - Nested Types

    enum CaptureState: Equatable {
        case idle
        case initializing
        case ready
        case detecting
        case capturing
        case finishing
        case completed
        case failed
    }

    // MARK: - Public Methods

    /// Called from onAppear — guarded against multiple calls
    func startUp() {
        guard !didStartUp else { return }
        didStartUp = true

        lidarService.checkCapability()
        isLiDARAvailable = lidarService.isLiDARAvailable
        lidarErrorMessage = lidarService.errorMessage

        guard isLiDARAvailable else { return }
        createSession()
    }

    /// Start capture (user taps "Start Capture")
    func startCapturing() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.startCapturing()
        #else
        captureState = .capturing
        #endif
    }

    /// Flip object for new scan pass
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
        #endif
    }

    /// Cancel and clean up files
    func cancelCapture() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.cancel()
        #endif
        if let folder = captureFolder { try? folder.cleanup() }
        reset()
    }

    /// Reset after completion (keeps files for reconstruction)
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
        didStartUp = false
    }

    /// Retry after failure
    func retry() {
        #if !targetEnvironment(simulator)
        if objectCaptureSession != nil {
            objectCaptureSession?.cancel()
            objectCaptureSession = nil
        }
        #endif
        if let oldFolder = captureFolder { try? oldFolder.cleanup() }
        captureFolder = nil
        captureError = nil
        hasActiveSession = false
        numberOfImages = 0
        userCompletedScanPass = false
        captureState = .idle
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

            // Attach listener BEFORE start so we catch all state transitions
            objectCaptureSession = session
            hasActiveSession = true
            session.start(imagesDirectory: folder.imagesURL, configuration: configuration)
            #else
            captureState = .detecting
            hasActiveSession = true
            #endif

        } catch {
            captureError = error as? CaptureError ?? .directoryCreationFailed
            captureState = .failed
        }
    }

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

    private func attachListeners() {
        #if !targetEnvironment(simulator)
        guard let session = objectCaptureSession else { return }

        stateTask = Task { @MainActor in
            for await state in session.stateUpdates {
                self.handleStateUpdate(state)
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
            captureState = .initializing

        case .ready:
            // ObjectCaptureView handles detection automatically — do NOT call startDetecting()
            captureState = .ready

        case .detecting:
            captureState = .detecting

        case .capturing:
            captureState = .capturing
            startImageCountPolling()

        case .finishing:
            stopImageCountPolling()
            captureState = .finishing

        case .completed:
            stopImageCountPolling()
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
