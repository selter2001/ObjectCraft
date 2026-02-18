//
//  GuidedCaptureView.swift
//  ObjectCraft
//

import SwiftUI
import RealityKit

/// Guided capture interface wrapping Apple's ObjectCaptureView with state-driven controls.
///
/// ObjectCaptureView manages camera preview, bounding box, detection, and coaching UI internally.
/// This view overlays session control buttons (Start Capture, Flip Object, Finish) and handles
/// LiDAR unavailability, interruptions via scenePhase, and error/completion states.
struct GuidedCaptureView: View {
    @State private var viewModel = CaptureViewModel()
    @State private var reconstructionFolder: CaptureFolderManager?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            if viewModel.captureState == .completed {
                completedView
            } else if !viewModel.isLiDARAvailable && viewModel.lidarErrorMessage != nil {
                lidarUnavailableView
            } else if viewModel.hasActiveSession {
                captureSessionView
            } else {
                loadingView
            }
        }
        .navigationBarHidden(true)
        .fullScreenCover(item: $reconstructionFolder) { folder in
            NavigationStack {
                ReconstructionView(captureFolderManager: folder)
            }
        }
        .onAppear {
            viewModel.checkLiDARSupport()
            if viewModel.isLiDARAvailable {
                viewModel.createSession()
            }
        }
        .onDisappear {
            // Only cancel if session hasn't completed — otherwise we'd wipe
            // the completion state before completedView can display.
            if viewModel.captureState != .completed {
                viewModel.cancelCapture()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                viewModel.resumeIfNeeded()
            }
        }
    }

    // MARK: - Capture Session View

    @ViewBuilder
    private var captureSessionView: some View {
        switch viewModel.captureState {
        case .failed:
            failedView
        default:
            captureView
        }
    }

    // MARK: - Capture View (ObjectCaptureView + Controls)

    @ViewBuilder
    private var captureView: some View {
        #if !targetEnvironment(simulator)
        if let session = viewModel.objectCaptureSession {
            ZStack {
                ObjectCaptureView(session: session)
                    .ignoresSafeArea()

                VStack {
                    topBar
                    Spacer()
                    captureControls
                }

                // Overlay that covers the black screen while AR camera initializes.
                // ObjectCaptureView must be mounted for the pipeline to start,
                // so we show this on top until the session reaches .ready state.
                if viewModel.captureState == .idle {
                    scannerLoadingOverlay
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.4), value: viewModel.captureState)
        } else {
            loadingView
        }
        #else
        simulatorPlaceholderView
        #endif
    }

    // MARK: - Top Bar

    private var topBar: some View {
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
    }

    // MARK: - Capture Controls

    @ViewBuilder
    private var captureControls: some View {
        switch viewModel.captureState {
        case .capturing:
            VStack(spacing: 12) {
                if viewModel.numberOfImages == 0 {
                    // SLAM initializing — guide the user
                    Text("Slowly move around the object…")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 16)
                        .background(.black.opacity(0.5), in: Capsule())
                } else {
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
                }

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

                    Button {
                        viewModel.finishCapture()
                    } label: {
                        Text("Finish")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(
                                viewModel.numberOfImages > 0 ? .blue : .gray,
                                in: RoundedRectangle(cornerRadius: 14)
                            )
                    }
                    .disabled(viewModel.numberOfImages == 0)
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

        case .ready:
            // ObjectCaptureView is running AR pipeline. User positions object,
            // then taps Continue to start detection (shows bounding box).
            VStack(spacing: 12) {
                Text("Center the dot on your object")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 16)
                    .background(.black.opacity(0.5), in: Capsule())

                Button {
                    viewModel.startDetecting()
                } label: {
                    Text("Continue")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(.blue, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 40)

        case .detecting:
            // Bounding box is visible — user can start capturing.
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

        default:
            // .idle — waiting for session
            EmptyView()
        }
    }

    // MARK: - Scanner Loading Overlay

    /// Animated overlay shown on top of ObjectCaptureView while the AR camera
    /// initializes. Fades out when the session reaches .ready state.
    private var scannerLoadingOverlay: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 20) {
                Image(systemName: "viewfinder")
                    .font(.system(size: 56, weight: .thin))
                    .foregroundStyle(.white.opacity(0.8))
                    .symbolEffect(.pulse, options: .repeating)

                Text("Starting scanner...")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.9))

                ProgressView()
                    .tint(.white.opacity(0.6))
            }
        }
        .allowsHitTesting(false)
    }

    // MARK: - Loading View

    private var loadingView: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .white.opacity(0.3))
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)

                Spacer()

                VStack(spacing: 20) {
                    Image(systemName: "viewfinder")
                        .font(.system(size: 56, weight: .thin))
                        .foregroundStyle(.white.opacity(0.8))
                        .symbolEffect(.pulse, options: .repeating)

                    Text("Starting scanner...")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.9))

                    ProgressView()
                        .tint(.white.opacity(0.6))
                }

                Spacer()
            }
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

            VStack(spacing: 12) {
                Button {
                    reconstructionFolder = viewModel.completeAndPrepareForReconstruction()
                } label: {
                    Text("Reconstruct 3D Model")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(.blue, in: RoundedRectangle(cornerRadius: 14))
                }

                Button {
                    viewModel.resetSession()
                    dismiss()
                } label: {
                    Text("Done")
                        .font(.headline)
                        .foregroundStyle(.blue)
                }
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
                    viewModel.retry()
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
                if let message = viewModel.lidarErrorMessage {
                    Text(message)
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
