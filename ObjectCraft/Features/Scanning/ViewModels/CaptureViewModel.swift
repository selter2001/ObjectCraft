//
//  CaptureViewModel.swift
//  ObjectCraft
//

import Foundation
import SwiftUI
import RealityKit
import ARKit

/// Manages ObjectCaptureSession lifecycle and state.
/// Object Mode flow: .ready → startDetecting() → .detecting → startCapturing() → .capturing
@MainActor
@Observable
final class CaptureViewModel {

    // MARK: - Session Management

    #if !targetEnvironment(simulator)
    @ObservationIgnored
    var objectCaptureSession: ObjectCaptureSession?
    #endif

    // MARK: - Published State

    private(set) var captureState: CaptureState = .idle
    private(set) var isLiDARAvailable: Bool = false
    private(set) var lidarErrorMessage: String?
    private(set) var captureError: CaptureError?
    private(set) var numberOfImages: Int = 0
    private(set) var userCompletedScanPass: Bool = false
    private(set) var hasActiveSession: Bool = false

    // MARK: - Private Properties

    private var captureFolder: CaptureFolderManager?
    private var pollingTask: Task<Void, Never>?
    private var didStartUp = false
    private var didCallStartDetecting = false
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

    func startUp() {
        guard !didStartUp else { return }
        didStartUp = true

        print("[OC] startUp called")
        lidarService.checkCapability()
        isLiDARAvailable = lidarService.isLiDARAvailable
        lidarErrorMessage = lidarService.errorMessage
        print("[OC] LiDAR available: \(isLiDARAvailable)")

        guard isLiDARAvailable else { return }
        createSession()
    }

    func startCapturing() {
        #if !targetEnvironment(simulator)
        guard let session = objectCaptureSession else {
            print("[OC] startCapturing: no session")
            return
        }
        print("[OC] startCapturing called, session.state = \(session.state)")
        session.startCapturing()
        #else
        captureState = .capturing
        #endif
    }

    func beginNewScanPassAfterFlip() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.beginNewScanPassAfterFlip()
        userCompletedScanPass = false
        #endif
    }

    func finishCapture() {
        captureState = .finishing
        #if !targetEnvironment(simulator)
        objectCaptureSession?.finish()
        #else
        captureState = .completed
        #endif
    }

    func cancelCapture() {
        print("[OC] cancelCapture")
        stopPolling()
        #if !targetEnvironment(simulator)
        objectCaptureSession?.cancel()
        objectCaptureSession = nil
        #endif
        if let folder = captureFolder { try? folder.cleanup() }
        hasActiveSession = false
        captureState = .idle
        captureError = nil
        numberOfImages = 0
        userCompletedScanPass = false
        captureFolder = nil
        didCallStartDetecting = false
    }

    func resetSession() {
        print("[OC] resetSession")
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
        didStartUp = false
        didCallStartDetecting = false
    }

    func retry() {
        print("[OC] retry")
        stopPolling()
        #if !targetEnvironment(simulator)
        objectCaptureSession?.cancel()
        objectCaptureSession = nil
        #endif
        if let oldFolder = captureFolder { try? oldFolder.cleanup() }
        captureFolder = nil
        captureError = nil
        hasActiveSession = false
        numberOfImages = 0
        userCompletedScanPass = false
        didCallStartDetecting = false
        captureState = .idle
        createSession()
    }

    // MARK: - Private Methods

    private func createSession() {
        print("[OC] createSession")
        do {
            let folder = try CaptureFolderManager()
            captureFolder = folder

            #if !targetEnvironment(simulator)
            let session = ObjectCaptureSession()
            var configuration = ObjectCaptureSession.Configuration()
            configuration.checkpointDirectory = folder.snapshotsURL
            configuration.isOverCaptureEnabled = true

            objectCaptureSession = session
            hasActiveSession = true
            didCallStartDetecting = false
            print("[OC] calling session.start(), state: \(session.state)")
            session.start(imagesDirectory: folder.imagesURL, configuration: configuration)
            print("[OC] session.start() returned, state: \(session.state)")

            startPolling()
            #else
            captureState = .detecting
            hasActiveSession = true
            #endif

        } catch {
            print("[OC] createSession ERROR: \(error)")
            captureError = error as? CaptureError ?? .directoryCreationFailed
            captureState = .failed
        }
    }

    private func startPolling() {
        pollingTask?.cancel()
        pollingTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.pollSessionState()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    private func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    #if !targetEnvironment(simulator)
    private func pollSessionState() {
        guard let session = objectCaptureSession else { return }

        let sessionState = session.state
        let oldState = captureState

        switch sessionState {
        case .initializing:
            captureState = .initializing

        case .ready:
            captureState = .ready
            // Object Mode: call startDetecting() once to show bounding box
            if !didCallStartDetecting {
                didCallStartDetecting = true
                print("[OC] calling startDetecting()")
                let result = session.startDetecting()
                print("[OC] startDetecting() returned \(result), state: \(session.state)")
            }

        case .detecting:
            captureState = .detecting

        case .capturing:
            captureState = .capturing
            if let folder = captureFolder {
                numberOfImages = folder.getCapturedImageCount()
            }
            userCompletedScanPass = session.userCompletedScanPass

        case .finishing:
            captureState = .finishing

        case .completed:
            captureState = .completed
            stopPolling()
            if let folder = captureFolder {
                numberOfImages = folder.getCapturedImageCount()
            }

        case .failed(let error):
            captureError = .sessionFailed(error.localizedDescription)
            captureState = .failed
            stopPolling()

        @unknown default:
            break
        }

        if oldState != captureState {
            print("[OC] state: \(oldState) -> \(captureState)")
        }
    }
    #endif
}
