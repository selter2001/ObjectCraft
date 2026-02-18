//
//  CaptureViewModel.swift
//  ObjectCraft
//

import Foundation
import SwiftUI
import RealityKit
import ARKit

/// Manages ObjectCaptureSession lifecycle and state observation.
///
/// Key design decisions:
/// - `willSet { detachListeners() }` / `didSet { attachListeners() }` on `objectCaptureSession`
///   provides automatic memory-leak-safe listener lifecycle (CRITICAL pattern).
/// - `@ObservationIgnored` on `objectCaptureSession` because setting it won't trigger
///   SwiftUI view updates. The separate `hasActiveSession` Bool drives reactivity.
/// - NEVER calls `startDetecting()` — ObjectCaptureView manages detection internally.
/// - All ObjectCaptureSession code is inside `#if !targetEnvironment(simulator)` blocks.
/// - Uses `stateUpdates` AsyncSequence instead of polling for state changes.
@MainActor
@Observable
final class CaptureViewModel {

    // MARK: - Session (not observed — use hasActiveSession for view reactivity)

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

    // MARK: - Observable State

    private(set) var captureState: CaptureState = .idle
    private(set) var hasActiveSession: Bool = false
    private(set) var isLiDARAvailable: Bool = false
    private(set) var lidarErrorMessage: String?
    private(set) var captureError: CaptureError?
    private(set) var numberOfImages: Int = 0
    private(set) var userCompletedScanPass: Bool = false

    // MARK: - Private Properties

    private var captureFolder: CaptureFolderManager?
    private var stateTask: Task<Void, Never>?
    private var metricsTask: Task<Void, Never>?
    private let lidarService = LiDARDetectionService()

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

    /// Create and start a new ObjectCaptureSession with folder structure
    func createSession() {
        do {
            let folder = try CaptureFolderManager()
            captureFolder = folder

            #if !targetEnvironment(simulator)
            let session = ObjectCaptureSession()

            var configuration = ObjectCaptureSession.Configuration()
            configuration.checkpointDirectory = folder.snapshotsURL
            configuration.isOverCaptureEnabled = true

            // Start session FIRST — so stateUpdates has content when listeners attach
            session.start(imagesDirectory: folder.imagesURL, configuration: configuration)

            // THEN assign to property — triggers didSet → attachListeners()
            objectCaptureSession = session
            hasActiveSession = true
            #else
            // Simulator fallback: no ObjectCaptureSession available
            hasActiveSession = true
            captureState = .detecting
            #endif

        } catch {
            captureError = error as? CaptureError ?? .directoryCreationFailed
            captureState = .failed
        }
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
        // session.finish() is NOT async/throwing — call synchronously
        objectCaptureSession?.finish()
        #else
        captureState = .completed
        #endif
    }

    /// Begin a new scan pass after flipping the object
    func beginNewScanPassAfterFlip() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.beginNewScanPassAfterFlip()
        userCompletedScanPass = false
        #endif
    }

    /// Cancel the current capture session and clean up resources
    func cancelCapture() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.cancel()
        objectCaptureSession = nil  // triggers willSet (detach) + didSet skips (nil check)
        #else
        detachListeners()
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
    }

    /// Resume session if needed after returning from background.
    /// ObjectCaptureSession auto-resumes, so this is a no-op hook for future use.
    func resumeIfNeeded() {
        // ObjectCaptureSession handles background/foreground transitions automatically.
        // This method exists as a hook for future interruption logic if needed.
    }

    /// Reset the entire session state for a fresh start
    func resetSession() {
        #if !targetEnvironment(simulator)
        objectCaptureSession = nil  // triggers willSet (detach) + didSet skips (nil check)
        #else
        detachListeners()
        #endif

        hasActiveSession = false
        captureState = .idle
        captureError = nil
        numberOfImages = 0
        userCompletedScanPass = false
        captureFolder = nil
    }

    /// Retry after a failure — cancels current session and creates a new one
    func retry() {
        #if !targetEnvironment(simulator)
        objectCaptureSession?.cancel()
        objectCaptureSession = nil  // triggers willSet (detach) + didSet skips (nil check)
        #else
        detachListeners()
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

        createSession()
    }

    // MARK: - Private: State Observation

    /// Attach async listener for ObjectCaptureSession.stateUpdates
    /// Called automatically via objectCaptureSession.didSet
    private func attachListeners() {
        #if !targetEnvironment(simulator)
        guard let session = objectCaptureSession else { return }

        // Cancel any existing listener before attaching
        stateTask?.cancel()
        stateTask = nil

        // Task inherits @MainActor context from the enclosing class
        stateTask = Task {
            for await newState in session.stateUpdates {
                handleStateUpdate(newState)
            }
        }
        #endif
    }

    /// Cancel the state observation task and metrics polling
    /// Called automatically via objectCaptureSession.willSet
    private func detachListeners() {
        stateTask?.cancel()
        stateTask = nil
        metricsTask?.cancel()
        metricsTask = nil
    }

    #if !targetEnvironment(simulator)
    /// Handle ObjectCaptureSession state transitions
    private func handleStateUpdate(_ newState: ObjectCaptureSession.CaptureState) {
        switch newState {
        case .initializing:
            // Session is still initializing camera — don't set .ready yet
            break

        case .ready:
            // Handle backward transitions (e.g. ObjectCaptureView's built-in "Start Over" button
            // can send session from .capturing back to .ready)
            captureState = .ready
            // Auto-start detection — required to transition from .ready to .detecting.
            // Retry with delay if session isn't fully ready yet.
            startDetectingWithRetry()

        case .detecting:
            captureState = .detecting

        case .capturing:
            captureState = .capturing
            updateCaptureMetrics()
            startMetricsPolling()

        case .finishing:
            captureState = .finishing
            stopMetricsPolling()

        case .completed:
            captureState = .completed
            updateImageCount()

        case .failed(let error):
            captureError = .sessionFailed(error.localizedDescription)
            captureState = .failed

        @unknown default:
            break
        }
    }

    /// Update image count and scan pass status during capture
    private func updateCaptureMetrics() {
        updateImageCount()
        if let session = objectCaptureSession {
            userCompletedScanPass = session.userCompletedScanPass
        }
    }
    /// Try to start detecting with retries — startDetecting() returns Bool
    /// and may fail if called too early after session enters .ready
    private func startDetectingWithRetry() {
        guard let session = objectCaptureSession else { return }
        if session.startDetecting() { return }
        // If first attempt fails, retry with delays
        Task {
            for _ in 0..<5 {
                try? await Task.sleep(for: .milliseconds(300))
                guard captureState == .ready else { return }
                if session.startDetecting() { return }
            }
        }
    }

    /// Start periodic polling for image count and scan pass status during capture
    private func startMetricsPolling() {
        stopMetricsPolling()
        metricsTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, captureState == .capturing else { break }
                updateCaptureMetrics()
            }
        }
    }

    /// Stop periodic metrics polling
    private func stopMetricsPolling() {
        metricsTask?.cancel()
        metricsTask = nil
    }
    #endif

    /// Update the image count from the capture folder
    private func updateImageCount() {
        if let folder = captureFolder {
            numberOfImages = folder.getCapturedImageCount()
        }
    }
}
