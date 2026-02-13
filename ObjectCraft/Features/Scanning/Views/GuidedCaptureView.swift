//
//  GuidedCaptureView.swift
//  ObjectCraft
//

import SwiftUI
import RealityKit

/// Guided capture interface — ObjectCaptureView provides camera preview, bounding box,
/// and coverage visualization. We provide session control buttons and state screens.
struct GuidedCaptureView: View {
    @State private var viewModel = CaptureViewModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            if !viewModel.isLiDARAvailable && viewModel.lidarErrorMessage != nil {
                lidarUnavailableView
            } else {
                switch viewModel.captureState {
                case .completed:
                    completedView
                case .failed:
                    failedView
                default:
                    captureView
                }
            }
        }
        .navigationBarHidden(true)
        .onAppear {
            viewModel.checkLiDARSupport()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                viewModel.resumeIfNeeded()
            }
        }
    }

    // MARK: - Capture View

    @ViewBuilder
    private var captureView: some View {
        #if !targetEnvironment(simulator)
        if viewModel.hasActiveSession, let session = viewModel.objectCaptureSession {
            ZStack {
                ObjectCaptureView(session: session)
                    .ignoresSafeArea()

                // Control buttons overlay — positioned to not block bounding box interaction
                VStack {
                    // Top bar: cancel button
                    HStack {
                        Button {
                            viewModel.cancelCapture()
                            dismiss()
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title)
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .black.opacity(0.5))
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)

                    Spacer()

                    // Bottom bar: state-dependent controls
                    captureControls
                }
            }
        } else {
            startScanView
        }
        #else
        simulatorPlaceholderView
        #endif
    }

    // MARK: - Capture Controls

    @ViewBuilder
    private var captureControls: some View {
        switch viewModel.captureState {
        case .ready:
            Button {
                viewModel.startDetecting()
            } label: {
                Text("Start Detection")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(.blue, in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)

        case .detecting:
            Button {
                viewModel.startCapturing()
            } label: {
                Text("Start Capture")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(.blue, in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)

        case .capturing:
            VStack(spacing: 12) {
                // Photo count badge
                HStack(spacing: 6) {
                    Image(systemName: "photo.fill")
                        .foregroundStyle(.white)
                    Text("\(viewModel.numberOfImages) photos")
                        .foregroundStyle(.white)
                        .font(.subheadline.weight(.medium))
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 16)
                .background(.black.opacity(0.5), in: Capsule())

                // Scan pass complete indicator
                if viewModel.userCompletedScanPass {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text("Scan pass complete")
                            .foregroundStyle(.white)
                            .font(.subheadline.weight(.medium))
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 16)
                    .background(.black.opacity(0.5), in: Capsule())
                }

                HStack(spacing: 12) {
                    // Flip button (when scan pass completed)
                    if viewModel.userCompletedScanPass {
                        Button {
                            viewModel.beginNewScanPassAfterFlip()
                        } label: {
                            Label("Flip Object", systemImage: "arrow.triangle.2.circlepath")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.white)
                                .padding(.vertical, 12)
                                .padding(.horizontal, 20)
                                .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
                        }
                    }

                    // Finish button
                    Button {
                        viewModel.finishCapture()
                    } label: {
                        Text("Finish")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(.blue, in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)

        case .finishing:
            VStack(spacing: 8) {
                ProgressView()
                    .tint(.white)
                Text("Processing...")
                    .font(.subheadline)
                    .foregroundStyle(.white)
            }
            .padding(20)
            .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
            .padding(.bottom, 40)

        default:
            EmptyView()
        }
    }

    // MARK: - Start Scan View

    private var startScanView: some View {
        VStack(spacing: 24) {
            // Top bar matches capture view
            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.secondary, .quaternary)
                }
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            Spacer()

            Image(systemName: "viewfinder.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.blue)

            VStack(spacing: 8) {
                Text("Ready to Scan")
                    .font(.title2)
                    .fontWeight(.semibold)

                Text("Position your object and start scanning")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                viewModel.createSession()
            } label: {
                Text("Start New Scan")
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

    // MARK: - Completed View

    private var completedView: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)

            VStack(spacing: 8) {
                Text("Scan Complete")
                    .font(.title2)
                    .fontWeight(.semibold)

                Text("\(viewModel.numberOfImages) images captured")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                viewModel.resetSession()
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

    // MARK: - Failed View

    private var failedView: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.red)

            VStack(spacing: 8) {
                Text("Capture Failed")
                    .font(.title2)
                    .fontWeight(.semibold)

                if let error = viewModel.captureError {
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
                    viewModel.createSession()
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

    // MARK: - LiDAR Unavailable View

    private var lidarUnavailableView: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.orange)

            VStack(spacing: 8) {
                Text("LiDAR Scanner Required")
                    .font(.title2)
                    .fontWeight(.semibold)

                if let errorMessage = viewModel.lidarErrorMessage {
                    Text(errorMessage)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Text("Back")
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

    // MARK: - Simulator Placeholder

    private var simulatorPlaceholderView: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "iphone.gen3")
                .font(.system(size: 64))
                .foregroundStyle(.gray)

            Text("ObjectCaptureView requires a physical device")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Spacer()

            Button {
                dismiss()
            } label: {
                Text("Back")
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
}

#Preview {
    GuidedCaptureView()
}
