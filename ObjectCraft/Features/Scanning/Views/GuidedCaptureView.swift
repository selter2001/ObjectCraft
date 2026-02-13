//
//  GuidedCaptureView.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-13.
//

import SwiftUI
import RealityKit

/// Guided capture interface wrapping ObjectCaptureView with state-driven controls
struct GuidedCaptureView: View {
    @State private var viewModel = CaptureViewModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss

    private var shouldShowCaptureSession: Bool {
        #if !targetEnvironment(simulator)
        return viewModel.objectCaptureSession != nil
        #else
        return viewModel.captureState != .idle
        #endif
    }

    var body: some View {
        ZStack {
            if !viewModel.isLiDARAvailable && viewModel.lidarErrorMessage != nil {
                // LiDAR unavailable screen
                lidarUnavailableView
            } else if shouldShowCaptureSession {
                // Active capture session
                captureSessionView
            } else {
                // No session yet
                startScanView
            }
        }
        .onAppear {
            viewModel.checkLiDARSupport()
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            if newPhase == .active {
                viewModel.resumeIfNeeded()
            }
        }
        .alert("Capture Error", isPresented: .constant(viewModel.captureError != nil)) {
            Button("OK") {
                viewModel.cancelCapture()
            }
        } message: {
            if let error = viewModel.captureError {
                Text(error.localizedDescription)
            }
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
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 48)
        }
    }

    // MARK: - Start Scan View

    private var startScanView: some View {
        VStack(spacing: 24) {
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
                Task {
                    await viewModel.createSession()
                }
            } label: {
                Text("Start New Scan")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 48)
        }
    }

    // MARK: - Capture Session View

    @ViewBuilder
    private var captureSessionView: some View {
        #if !targetEnvironment(simulator)
        if let session = viewModel.objectCaptureSession {
            ZStack {
                // ObjectCaptureView provides bounding box, coverage dial, and orientation feedback
                ObjectCaptureView(session: session)
                    .ignoresSafeArea()

                // Capture controls overlay
                VStack {
                    Spacer()
                    captureControlsOverlay
                }
            }
        }
        #else
        // Simulator placeholder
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
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.blue)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 48)
        }
        #endif
    }

    // MARK: - Capture Controls Overlay

    @ViewBuilder
    private var captureControlsOverlay: some View {
        VStack(spacing: 16) {
            switch viewModel.captureState {
            case .idle:
                EmptyView()

            case .ready:
                Button {
                    viewModel.startDetecting()
                } label: {
                    Text("Start Detection")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)

            case .detecting:
                Button {
                    viewModel.startCapturing()
                } label: {
                    Text("Start Capture")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                }
                .buttonStyle(.borderedProminent)
                .tint(.blue)

            case .capturing:
                VStack(spacing: 12) {
                    // Flip Object button (shown after first scan pass)
                    if viewModel.userCompletedScanPass {
                        Button {
                            viewModel.beginNewScanPassAfterFlip()
                        } label: {
                            Label("Flip Object", systemImage: "arrow.triangle.2.circlepath")
                                .font(.subheadline)
                        }
                        .buttonStyle(.bordered)
                        .tint(.blue)
                    }

                    // Image count indicator
                    HStack {
                        Image(systemName: "photo.stack.fill")
                            .foregroundStyle(.blue)
                        Text("\(viewModel.numberOfImages) photos")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 16)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())

                    // Finish button
                    Button {
                        Task {
                            await viewModel.finishCapture()
                        }
                    } label: {
                        Text("Finish")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                }

            case .finishing:
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Processing...")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 14))

            case .completed:
                VStack(spacing: 16) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(.green)

                    VStack(spacing: 4) {
                        Text("Scan Complete")
                            .font(.headline)
                        Text("\(viewModel.numberOfImages) images captured")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        dismiss()
                    } label: {
                        Text("Done")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                }
                .padding()
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 14))

            case .failed:
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(.red)

                    if let error = viewModel.captureError {
                        Text(error.localizedDescription)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    Button {
                        Task {
                            await viewModel.createSession()
                        }
                    } label: {
                        Text("Try Again")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                    .buttonStyle(.bordered)
                    .tint(.blue)
                }
                .padding()
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 32)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }
}

#Preview {
    GuidedCaptureView()
}
