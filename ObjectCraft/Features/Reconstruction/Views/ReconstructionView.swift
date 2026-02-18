//
//  ReconstructionView.swift
//  ObjectCraft
//

import SwiftUI

/// Full reconstruction UI displaying progress, error, and completion states.
///
/// Takes a `CaptureFolderManager` from the capture flow and manages its own
/// `ReconstructionViewModel` to drive on-device photogrammetry with real-time
/// progress feedback.
struct ReconstructionView: View {
    let captureFolderManager: CaptureFolderManager
    @State private var viewModel = ReconstructionViewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            switch viewModel.state {
            case .idle:
                idleView
            case .running:
                runningView
            case .completed:
                completedView
            case .failed:
                failedView
            }
        }
        .navigationBarHidden(true)
        .interactiveDismissDisabled(viewModel.state == .running)
    }

    // MARK: - Idle State

    private var idleView: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "cube.transparent")
                .font(.system(size: 64))
                .foregroundStyle(.blue)

            VStack(spacing: 8) {
                Text("Ready to Reconstruct")
                    .font(.title2)
                    .fontWeight(.semibold)
                Text("Your scan with \(captureFolderManager.getCapturedImageCount()) images is ready for 3D reconstruction. This may take several minutes.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()

            VStack(spacing: 12) {
                Button {
                    viewModel.startReconstruction(captureFolderManager: captureFolderManager)
                } label: {
                    Text("Reconstruct")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(.blue, in: RoundedRectangle(cornerRadius: 14))
                }

                Button {
                    dismiss()
                } label: {
                    Text("Cancel")
                        .font(.headline)
                        .foregroundStyle(.blue)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
        }
    }

    // MARK: - Running State

    private var runningView: some View {
        VStack(spacing: 16) {
            Spacer()

            if let stage = viewModel.processingStage {
                Text(stage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            ProgressView(value: viewModel.progress)
                .progressViewStyle(.linear)
                .padding(.horizontal, 24)

            HStack {
                Text("\(Int(viewModel.progress * 100))%")
                    .font(.title3.monospacedDigit())

                Spacer()

                if let remaining = viewModel.estimatedTimeRemaining {
                    Text(
                        Duration.seconds(remaining),
                        format: .units(allowed: [.minutes, .seconds])
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 24)

            if viewModel.invalidSampleCount > 0 || viewModel.skippedSampleCount > 0 {
                let totalSkipped = viewModel.invalidSampleCount + viewModel.skippedSampleCount
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("\(totalSkipped) images were skipped")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 24)
            }

            Spacer()

            Button {
                viewModel.cancel()
            } label: {
                Text("Cancel")
                    .font(.headline)
                    .foregroundStyle(.blue)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(.blue, lineWidth: 1)
                    )
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
        }
    }

    // MARK: - Completed State

    private var completedView: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)

            VStack(spacing: 8) {
                Text("Reconstruction Complete")
                    .font(.title2)
                    .fontWeight(.semibold)

                if viewModel.stitchingIncomplete {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text("Some areas couldn't be fully reconstructed. Try scanning from more angles next time.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 32)
                }

                if viewModel.skippedSampleCount > 0 {
                    let totalImages = captureFolderManager.getCapturedImageCount()
                    let usedImages = totalImages - viewModel.skippedSampleCount - viewModel.invalidSampleCount
                    Text("\(usedImages) of \(totalImages) images were used")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Text("Done")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(.blue, in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
        }
    }

    // MARK: - Failed State

    private var failedView: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.red)

            VStack(spacing: 8) {
                Text("Reconstruction Failed")
                    .font(.title2)
                    .fontWeight(.semibold)

                if let error = viewModel.error {
                    Text(error.localizedDescription)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            }

            Spacer()

            VStack(spacing: 12) {
                Button {
                    viewModel.startReconstruction(captureFolderManager: captureFolderManager)
                } label: {
                    Text("Try Again")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(.blue, in: RoundedRectangle(cornerRadius: 14))
                }

                Button {
                    dismiss()
                } label: {
                    Text("Cancel")
                        .font(.headline)
                        .foregroundStyle(.blue)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)
        }
    }
}
