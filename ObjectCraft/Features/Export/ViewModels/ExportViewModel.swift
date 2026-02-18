//
//  ExportViewModel.swift
//  ObjectCraft
//
//  Created by Claude Code on 2026-02-18.
//

import Foundation

/// Orchestrates async export operations (OBJ, raw captures, batch) and exposes
/// observable state for the export UI (progress, result URLs, errors).
///
/// Heavy work (`ExportService` methods) runs in `Task.detached` off MainActor,
/// following the same pattern as `ReconstructionViewModel`. UI state mutations
/// happen via `await MainActor.run`.
@MainActor
@Observable
final class ExportViewModel {

    // MARK: - Observable State

    /// True while any export operation is in progress.
    private(set) var isExporting: Bool = false

    /// Non-nil when OBJ ZIP is ready for sharing via the system share sheet.
    private(set) var exportedOBJZipURL: URL? = nil

    /// Non-nil when raw captures ZIP is ready for sharing.
    private(set) var exportedRawZipURL: URL? = nil

    /// Non-empty when batch export is ready (contains all successfully generated URLs).
    private(set) var exportedBatchURLs: [URL] = []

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

    // MARK: - OBJ Export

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

    // MARK: - Raw Captures Export

    /// ZIP raw capture images for sharing.
    ///
    /// Launches a detached task that calls `ExportService.zipRawCaptures`.
    /// On success, `exportedRawZipURL` is set. On failure (e.g., captures
    /// directory missing), `exportError` is set for the alert.
    ///
    /// - Parameter sessionID: Unique scan identifier matching the capture folder.
    func prepareRawCapturesExport(sessionID: String) {
        exportedRawZipURL = nil
        exportError = nil
        isExporting = true

        let rawTask = Task.detached(priority: .userInitiated) {
            let result: Result<URL, ExportError>
            do {
                let zipURL = try ExportService.zipRawCaptures(sessionID: sessionID)
                result = .success(zipURL)
            } catch let error as ExportError {
                result = .failure(error)
            } catch {
                result = .failure(.exportFailed(error.localizedDescription))
            }
            return result
        }

        Task {
            let result = await rawTask.value
            switch result {
            case .success(let zipURL):
                exportedRawZipURL = zipURL
            case .failure(let error):
                exportError = error
            }
            isExporting = false
        }
    }

    // MARK: - Batch Export

    /// Export all formats simultaneously: USDZ + OBJ ZIP + Raw Captures ZIP.
    ///
    /// USDZ is always included (the file already exists). OBJ and raw captures
    /// are generated in a detached task. If either fails individually, the
    /// successfully generated URLs are still collected. Only if ALL non-USDZ
    /// exports fail is `exportError` set.
    ///
    /// - Parameters:
    ///   - modelURL: Path to the USDZ model file (always included).
    ///   - sessionID: Unique scan identifier for export naming.
    func prepareBatchExport(modelURL: URL, sessionID: String) {
        // Clear ALL prior export state
        exportedOBJZipURL = nil
        exportedRawZipURL = nil
        exportedBatchURLs = []
        exportError = nil
        isExporting = true

        let batchTask = Task.detached(priority: .userInitiated) {
            let result: Result<[URL], ExportError>

            // USDZ is always available — start with it
            var urls: [URL] = [modelURL]
            var failures: [ExportError] = []

            // OBJ ZIP
            do {
                let objZip = try ExportService.exportOBJAsZip(
                    usdzURL: modelURL,
                    sessionID: sessionID
                )
                urls.append(objZip)
            } catch let error as ExportError {
                failures.append(error)
            } catch {
                failures.append(.exportFailed(error.localizedDescription))
            }

            // Raw Captures ZIP
            do {
                let rawZip = try ExportService.zipRawCaptures(sessionID: sessionID)
                urls.append(rawZip)
            } catch let error as ExportError {
                failures.append(error)
            } catch {
                failures.append(.exportFailed(error.localizedDescription))
            }

            // If both non-USDZ exports failed, report the first error
            if failures.count >= 2 {
                result = .failure(failures[0])
            } else {
                result = .success(urls)
            }

            return result
        }

        Task {
            let result = await batchTask.value
            switch result {
            case .success(let urls):
                exportedBatchURLs = urls
            case .failure(let error):
                exportError = error
            }
            isExporting = false
        }
    }

    // MARK: - Cleanup

    /// Clear all exported file URLs, resetting the export menu to initial state.
    func clearAllExports() {
        exportedOBJZipURL = nil
        exportedRawZipURL = nil
        exportedBatchURLs = []
    }
}
