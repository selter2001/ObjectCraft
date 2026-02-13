//
//  GuidedCaptureView.swift
//  ObjectCraft
//

import SwiftUI
import RealityKit

/// Guided capture interface.
/// ObjectCaptureView manages camera preview, bounding box, detection, and coaching UI.
/// We overlay session control buttons (Start Capture, Finish, etc.)
struct GuidedCaptureView: View {
    @State private var viewModel = CaptureViewModel()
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
            viewModel.startUp()
        }
    }

    // MARK: - Capture View

    @ViewBuilder
    private var captureView: some View {
        #if !targetEnvironment(simulator)
        if viewModel.hasActiveSession, let session = viewModel.objectCaptureSession {
            // Mount ObjectCaptureView immediately — it handles its own initialization,
            // camera startup, coaching UI ("Move iPhone"), and bounding box tracking.
            ZStack {
                ObjectCaptureView(session: session)
                    .ignoresSafeArea()

                VStack {
                    topBar
                    Spacer()
                    captureControls
                }
            }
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
        case .ready, .detecting:
            // "Start Capture" shown in both .ready and .detecting —
            // ObjectCaptureView shows bounding box, user taps when ready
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

    // MARK: - Loading View

    private var loadingView: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack {
                HStack {
                    Button { dismiss() } label: {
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
                ProgressView()
                    .controlSize(.large)
                    .tint(.white)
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
                    .font(.title2).fontWeight(.semibold)
                Text("\(viewModel.numberOfImages) images captured")
                    .font(.body).foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                viewModel.resetSession()
                dismiss()
            } label: {
                Text("Done")
                    .font(.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(.blue, in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 24).padding(.bottom, 40)
        }
    }

    // MARK: - Failed View

    private var failedView: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 64)).foregroundStyle(.red)
            VStack(spacing: 8) {
                Text("Capture Failed")
                    .font(.title2).fontWeight(.semibold)
                if let error = viewModel.captureError {
                    Text(error.localizedDescription)
                        .font(.body).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).padding(.horizontal, 32)
                }
            }
            Spacer()
            VStack(spacing: 12) {
                Button { viewModel.retry() } label: {
                    Text("Try Again")
                        .font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(.blue, in: RoundedRectangle(cornerRadius: 14))
                }
                Button { dismiss() } label: {
                    Text("Cancel").font(.headline).foregroundStyle(.blue)
                }
            }
            .padding(.horizontal, 24).padding(.bottom, 40)
        }
    }

    // MARK: - LiDAR Unavailable

    private var lidarUnavailableView: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 64)).foregroundStyle(.orange)
            VStack(spacing: 8) {
                Text("LiDAR Scanner Required")
                    .font(.title2).fontWeight(.semibold)
                if let msg = viewModel.lidarErrorMessage {
                    Text(msg).font(.body).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).padding(.horizontal, 32)
                }
            }
            Spacer()
            Button { dismiss() } label: {
                Text("Back").font(.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(.blue, in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 24).padding(.bottom, 40)
        }
    }

    // MARK: - Simulator

    private var simulatorPlaceholderView: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "iphone.gen3")
                .font(.system(size: 64)).foregroundStyle(.gray)
            Text("ObjectCaptureView requires a physical device")
                .font(.body).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).padding(.horizontal, 32)
            Spacer()
            Button { dismiss() } label: {
                Text("Back").font(.headline).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(.blue, in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(.horizontal, 24).padding(.bottom, 40)
        }
    }
}

#Preview {
    GuidedCaptureView()
}
