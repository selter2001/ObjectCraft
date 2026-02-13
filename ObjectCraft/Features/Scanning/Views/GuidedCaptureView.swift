//
//  GuidedCaptureView.swift
//  ObjectCraft
//

import SwiftUI
import RealityKit

/// Guided capture interface — ObjectCaptureView handles detection, bounding box,
/// coverage dial, and capture controls natively. We only add completion/error screens.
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
        .navigationBarBackButtonHidden(viewModel.captureState != .idle)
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
        if let session = viewModel.objectCaptureSession {
            // ObjectCaptureView provides: camera preview, bounding box, coverage dial,
            // orientation guidance, start capture button — all built-in
            ObjectCaptureView(session: session)
                .ignoresSafeArea()
                .overlay(alignment: .topLeading) {
                    Button {
                        viewModel.cancelCapture()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .white.opacity(0.3))
                    }
                    .padding(.leading, 16)
                    .padding(.top, 16)
                }
        } else {
            startScanView
        }
        #else
        simulatorPlaceholderView
        #endif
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
                Task { await viewModel.createSession() }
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
                dismiss()
            } label: {
                Text("Done")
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
                    Task { await viewModel.createSession() }
                } label: {
                    Text("Try Again")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.blue)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }

                Button {
                    dismiss()
                } label: {
                    Text("Cancel")
                        .font(.headline)
                        .foregroundStyle(.blue)
                }
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 48)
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
}

#Preview {
    GuidedCaptureView()
}
