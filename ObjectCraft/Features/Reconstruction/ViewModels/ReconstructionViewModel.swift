//
//  ReconstructionViewModel.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-18.
//

import Foundation
import RealityKit

/// Drives on-device 3D model reconstruction using PhotogrammetrySession.
///
/// Manages the full reconstruction lifecycle: start, progress monitoring,
/// completion, error handling, and cancellation. The PhotogrammetrySession
/// runs off MainActor via Task.detached with a nonisolated method to keep
/// the UI responsive.
@MainActor
@Observable
final class ReconstructionViewModel {

    // MARK: - Nested Types

    enum ReconstructionState: Equatable, Sendable {
        case idle
        case running
        case completed
        case failed
    }

    // MARK: - Observable State

    private(set) var state: ReconstructionState = .idle
    private(set) var progress: Double = 0.0
    private(set) var estimatedTimeRemaining: TimeInterval?
    private(set) var processingStage: String?
    private(set) var outputModelURL: URL?
    private(set) var error: ReconstructionError?
    private(set) var skippedSampleCount: Int = 0
    private(set) var invalidSampleCount: Int = 0
    private(set) var stitchingIncomplete: Bool = false

    // MARK: - Private Properties

    private var reconstructionTask: Task<Void, Never>?

    // MARK: - Public Methods

    /// Start reconstruction from captured images.
    ///
    /// Creates a PhotogrammetrySession on a background thread via Task.detached,
    /// publishes progress/stage/ETA updates to observed properties, and saves
    /// the resulting USDZ to Documents/Models/{sessionID}.usdz.
    ///
    /// - Parameter captureFolderManager: The folder manager containing captured images
    func startReconstruction(captureFolderManager: CaptureFolderManager) {
        #if !targetEnvironment(simulator)
        guard PhotogrammetrySession.isSupported else {
            error = .notSupported
            state = .failed
            return
        }
        #endif

        // Resolve output URL: Documents/Models/{sessionID}.usdz
        guard let documentsURL = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first else {
            error = .invalidOutputPath
            state = .failed
            return
        }

        let modelsDirectory = documentsURL.appendingPathComponent("Models", isDirectory: true)

        // Create Models/ directory if missing
        do {
            try FileManager.default.createDirectory(
                at: modelsDirectory,
                withIntermediateDirectories: true,
                attributes: nil
            )
        } catch {
            self.error = .invalidOutputPath
            state = .failed
            return
        }

        let outputURL = modelsDirectory.appendingPathComponent(
            "\(captureFolderManager.sessionID).usdz"
        )

        // Reset all state
        progress = 0.0
        estimatedTimeRemaining = nil
        processingStage = nil
        outputModelURL = nil
        error = nil
        skippedSampleCount = 0
        invalidSampleCount = 0
        stitchingIncomplete = false
        state = .running

        let imagesURL = captureFolderManager.imagesURL
        let snapshotsURL = captureFolderManager.snapshotsURL

        // Launch photogrammetry on a background thread.
        // runPhotogrammetry is nonisolated, so it genuinely runs off MainActor.
        reconstructionTask = Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            await self.runPhotogrammetry(
                imagesURL: imagesURL,
                snapshotsURL: snapshotsURL,
                outputURL: outputURL
            )
        }
    }

    /// Cancel the in-progress reconstruction.
    ///
    /// Cancels the detached task and resets state to idle.
    func cancel() {
        reconstructionTask?.cancel()
        reconstructionTask = nil
        state = .idle
        progress = 0.0
        estimatedTimeRemaining = nil
        processingStage = nil
    }

    // MARK: - Private Reconstruction

    /// Run photogrammetry session off-MainActor and publish progress updates.
    ///
    /// This method is `nonisolated` so it genuinely executes on the calling
    /// Task.detached thread rather than hopping to MainActor. All property
    /// mutations go through `await MainActor.run { }`.
    nonisolated private func runPhotogrammetry(
        imagesURL: URL,
        snapshotsURL: URL,
        outputURL: URL
    ) async {
        #if !targetEnvironment(simulator)
        do {
            var config = PhotogrammetrySession.Configuration()
            config.sampleOrdering = .sequential
            config.featureSensitivity = .normal
            config.isObjectMaskingEnabled = true
            config.checkpointDirectory = snapshotsURL

            let session = try PhotogrammetrySession(
                input: imagesURL,
                configuration: config
            )

            try session.process(requests: [
                .modelFile(url: outputURL, detail: .reduced)
            ])

            var requestSucceeded = false

            for try await output in session.outputs {
                if Task.isCancelled { break }

                switch output {
                case .requestProgress(_, let fraction):
                    await MainActor.run { self.progress = fraction }

                case .requestProgressInfo(_, let progressInfo):
                    let eta = progressInfo.estimatedRemainingTime
                    let stageName: String? = if let stage = progressInfo.processingStage {
                        Self.displayName(for: stage)
                    } else {
                        nil
                    }
                    await MainActor.run {
                        self.estimatedTimeRemaining = eta
                        self.processingStage = stageName
                    }

                case .requestComplete(_, let result):
                    let modelURL: URL = switch result {
                    case .modelFile(let url):
                        url
                    default:
                        outputURL
                    }
                    await MainActor.run {
                        self.outputModelURL = modelURL
                    }
                    requestSucceeded = true

                case .requestError(_, let requestError):
                    let mappedError = ReconstructionError.reconstructionFailed(
                        requestError.localizedDescription
                    )
                    await MainActor.run {
                        self.error = mappedError
                        self.state = .failed
                    }

                case .processingComplete:
                    if requestSucceeded {
                        await MainActor.run {
                            self.state = .completed
                            self.progress = 1.0
                        }
                    } else {
                        await MainActor.run {
                            self.state = .failed
                            if self.error == nil {
                                self.error = .reconstructionFailed(
                                    "Processing completed without producing a model."
                                )
                            }
                        }
                    }

                case .processingCancelled:
                    await MainActor.run { self.state = .idle }

                case .invalidSample(_, _):
                    await MainActor.run { self.invalidSampleCount += 1 }

                case .skippedSample(_):
                    await MainActor.run { self.skippedSampleCount += 1 }

                case .stitchingIncomplete:
                    await MainActor.run { self.stitchingIncomplete = true }

                case .automaticDownsampling:
                    break

                case .inputComplete:
                    break

                @unknown default:
                    break
                }
            }
        } catch let sessionError as PhotogrammetrySession.Error {
            let mappedError = ReconstructionError(from: sessionError)
            await MainActor.run {
                self.error = mappedError
                self.state = .failed
            }
        } catch {
            if !Task.isCancelled {
                let mappedError = ReconstructionError.reconstructionFailed(
                    error.localizedDescription
                )
                await MainActor.run {
                    self.error = mappedError
                    self.state = .failed
                }
            }
        }

        #else
        // Simulator stub: simulate reconstruction progress
        for step in 0...10 {
            if Task.isCancelled { break }
            let fraction = Double(step) / 10.0
            let stageName = step < 3 ? "Pre-processing images..."
                : step < 5 ? "Aligning images..."
                : step < 7 ? "Generating point cloud..."
                : step < 9 ? "Building mesh..."
                : "Applying textures..."
            await MainActor.run {
                self.progress = fraction
                self.processingStage = stageName
            }
            try? await Task.sleep(for: .milliseconds(300))
        }

        if !Task.isCancelled {
            await MainActor.run {
                self.state = .completed
                self.progress = 1.0
                self.processingStage = nil
            }
        }
        #endif
    }

    // MARK: - Helpers

    /// Map PhotogrammetrySession.Output.ProcessingStage to a human-readable string
    nonisolated private static func displayName(
        for stage: PhotogrammetrySession.Output.ProcessingStage
    ) -> String {
        switch stage {
        case .preProcessing:
            return "Pre-processing images..."
        case .imageAlignment:
            return "Aligning images..."
        case .pointCloudGeneration:
            return "Generating point cloud..."
        case .meshGeneration:
            return "Building mesh..."
        case .textureMapping:
            return "Applying textures..."
        case .optimization:
            return "Optimizing model..."
        @unknown default:
            return "Processing..."
        }
    }
}
