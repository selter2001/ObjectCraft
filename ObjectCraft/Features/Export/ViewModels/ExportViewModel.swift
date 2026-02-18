//
//  ExportViewModel.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-18.
//

import Foundation

/// Orchestrates async OBJ export operations and exposes observable state
/// for the export UI (progress, result URL, errors).
///
/// Heavy work (`ExportService.exportOBJAsZip`) runs in `Task.detached` off
/// MainActor, following the same pattern as `ReconstructionViewModel`.
/// UI state mutations happen via `await MainActor.run`.
@MainActor
@Observable
final class ExportViewModel {

    // MARK: - Observable State

    /// True while an export operation is in progress.
    private(set) var isExporting: Bool = false

    /// Non-nil when OBJ ZIP is ready for sharing via the system share sheet.
    private(set) var exportedOBJZipURL: URL? = nil

    /// Set when the most recent export operation fails.
    private(set) var exportError: ExportError? = nil

    /// Bindable computed property for `.alert(isPresented:)`.
    /// Setting to `false` clears the underlying `exportError`.
    var showExportError: Bool {
        get { exportError != nil }
        set { if !newValue { exportError = nil } }
    }

    // MARK: - Private Properties

    private var exportTask: Task<Result<URL, ExportError>, Never>?

    // MARK: - Public Methods

    /// Start OBJ export for the given model.
    ///
    /// Clears prior export state, sets `isExporting` to `true`, and launches
    /// a detached task that calls `ExportService.exportOBJAsZip`. On completion,
    /// either `exportedOBJZipURL` or `exportError` will be set.
    ///
    /// - Parameters:
    ///   - modelURL: Path to the USDZ model file.
    ///   - sessionID: Unique scan identifier for temp file naming.
    func prepareOBJExport(modelURL: URL, sessionID: String) {
        // Reset state
        exportedOBJZipURL = nil
        exportError = nil
        isExporting = true

        exportTask = Task.detached(priority: .userInitiated) {
            let result: Result<URL, ExportError>
            do {
                let zipURL = try ExportService.exportOBJAsZip(
                    usdzURL: modelURL,
                    sessionID: sessionID
                )
                result = .success(zipURL)
            } catch let error as ExportError {
                result = .failure(error)
            } catch {
                result = .failure(.exportFailed(error.localizedDescription))
            }
            return result
        }

        // Observe the detached task result on MainActor
        Task {
            guard let exportTask else { return }
            let result = await exportTask.value
            switch result {
            case .success(let zipURL):
                exportedOBJZipURL = zipURL
            case .failure(let error):
                exportError = error
            }
            isExporting = false
        }
    }

    /// Clear the exported OBJ ZIP URL (e.g., after sharing completes or on new export).
    func clearExportedOBJ() {
        exportedOBJZipURL = nil
    }
}
