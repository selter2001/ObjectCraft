//
//  CaptureViewModel.swift
//  ObjectCraft
//

import Foundation
import SwiftUI
import RealityKit
import ARKit

/// Manages ObjectCaptureSession lifecycle and state.
/// ObjectCaptureView handles AR visualization, bounding box, and detection internally.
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

        lidarService.checkCapability()
        isLiDARAvailable = lidarService.isLiDARAvailable
        lidarErrorMessage = lidarService.errorMessage

        guard isLiDARAvailable else { return }
        createSession()
    }

    func startCapturing() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.startCapturing()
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
    }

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
        didStartUp = false
    }

    func retry() {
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

            objectCaptureSession = session
            hasActiveSession = true
            session.start(imagesDirectory: folder.imagesURL, configuration: configuration)

            // Poll session.state every 500ms — reliable, no race conditions.
            // stateUpdates async stream misses events when Task starts after state transitions.
            startPolling()
            #else
            captureState = .detecting
            hasActiveSession = true
            #endif

        } catch {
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
                try? await Task.sleep(for: .milliseconds(500))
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

        switch sessionState {
        case .initializing:
            captureState = .initializing

        case .ready:
            captureState = .ready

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
    }
    #endif
}
