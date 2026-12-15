import CryptoKit
import Foundation

// MARK: - Self-update network (mirror cycle 76)
//
// The macOS translation of the trunk's
// `app/.../viewer/update/UpdateChecker.kt` (blob
// `902a4171345dad223226ffa7d073eb78fa3a86cc` at remote
// `93fcd098`): fetch the latest release from the
// per-platform releases URL and download the installable
// asset with size + SHA-256 verification.
//
// macOS PARAMETERS (translation, never an Android copy):
// - URLSession replaces OkHttp (no OkHttp on macOS); the
//   fetch is `URLSession.shared.data(from:)`; the download
//   is a delegate-based `URLSessionDownloadTask`
//   (`MacDownloadDelegate` below) so progress reports as
//   bytes land — the trunk's buffered-loop progress in
//   macOS shape. A streaming `URLSession.bytes` loop was
//   NOT used: it iterates one byte per async hop, which
//   is the wrong cost for a ~50 MB disk image.
// - CryptoKit SHA-256 replaces MessageDigest; the digest
//   is computed over the downloaded temp file in 64 KiB
//   chunks, then the verified file is moved into place —
//   the trunk verifies while streaming and deletes the
//   partial on failure; this shell verifies-then-moves,
//   which is the same guarantee (a bad file never lands
//   in the updates directory) in the shape the download
//   task gives us.
// - Every failure is nil / a thrown error the controller
//   turns into a state — never an exception escaping to
//   the UI: an update check must never break app start or
//   the Settings window. A failed download deletes its
//   partial file and the temp file (the trunk's
//   `.onFailure { destFile.delete() }`).
// - The releases URL is per-platform (D76.2):
//   `Kaleaon/linkpoint-mac`, never Android's.
//
// FIRST XCODE BUILD items (correct in this file only — no
// Xcode on this VM, Apple proof pending): the
// `URLSessionDownloadDelegate` method spellings
// (`didWriteData` / `didFinishDownloadingTo` /
// `didCompleteWithError`) and the `URLSession.bytes`
// alternative are standard Foundation — the delegate
// wiring (session with delegate, task resume, continuation
// single-resume guard) is the first-Xcode-build pin.

/// Thin URLSession wrapper over the GitHub releases API for
/// `Kaleaon/linkpoint-mac` (public repo — no auth).
final class MacUpdateChecker {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    /// The latest published release, or nil when unreachable / unparsable.
    func fetchLatest() async -> MacReleaseInfo? {
        // Cycle 469: update metadata is https-only, no loopback.
        guard MacTransportSecurity469.requireHttpsOrLoopback(
                MacUpdateInstaller.latestReleaseURL, allowLoopback: false) == nil,
              let url = URL(string: MacUpdateInstaller.latestReleaseURL) else { return nil }
        var request = URLRequest(url: url)
        request.setValue(macUpdateUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            // Cycle 455: bounded read (1 MiB metadata cap,
            // error bodies 64 KiB) — was unbounded data(for:).
            let (data, response) = try await macBoundedData(
                session: session, request: request,
                maxResponseBytes: MacHttpByteCaps.updateMetadataBytes)
            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode),
                  let text = String(data: data, encoding: .utf8) else {
                return nil
            }
            return macParseReleaseJson(text)
        } catch {
            return nil
        }
    }

    /**
     * Download `asset` into `destFile`, reporting
     * `(downloaded, total)` progress as bytes land.
     * Verifies the byte count against the API-reported size
     * (when known) and the SHA-256 digest (when the API
     * provided one); on any mismatch the partial file is
     * deleted and the download throws. Returns the
     * destination file on success.
     */
    func download(
        asset: MacReleaseAsset,
        to destFile: URL,
        onProgress: @escaping (Int64, Int64) -> Void
    ) async throws -> URL {
        // Cycle 469: a release asset URL from API JSON must
        // be https and non-loopback before any download.
        guard MacTransportSecurity469.requireHttpsOrLoopback(
                asset.downloadUrl, allowLoopback: false) == nil,
              let url = URL(string: asset.downloadUrl) else {
            throw MacUpdateDownloadError.badAssetURL
        }
        let tempFile = try await downloadToTempFile(
            url: url, maxBytes: asset.sizeBytes, onProgress: onProgress)
        do {
            let size = try fileSize(at: tempFile)
            if asset.sizeBytes > 0 && size != asset.sizeBytes {
                throw MacUpdateDownloadError.sizeMismatch(
                    expected: asset.sizeBytes, actual: size)
            }
            if let expected = asset.sha256 {
                let actual = try sha256Hex(of: tempFile)
                if actual.lowercased() != expected.lowercased() {
                    throw MacUpdateDownloadError.checksumMismatch
                }
            }
            try FileManager.default.createDirectory(
                at: destFile.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: destFile.path) {
                try FileManager.default.removeItem(at: destFile)
            }
            try FileManager.default.moveItem(at: tempFile, to: destFile)
            return destFile
        } catch {
            try? FileManager.default.removeItem(at: tempFile)
            try? FileManager.default.removeItem(at: destFile)
            throw error
        }
    }

    /// Download to a temp file via a delegate download task (progress via `didWriteData`).
    private func downloadToTempFile(
        url: URL,
        maxBytes: Int64,
        onProgress: @escaping (Int64, Int64) -> Void
    ) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let delegate = MacDownloadDelegate(
                maxBytes: maxBytes,
                onProgress: onProgress,
                onFinish: { tempURL in continuation.resume(returning: tempURL) },
                onError: { error in continuation.resume(throwing: error) })
            let session = URLSession(
                configuration: .default, delegate: delegate, delegateQueue: nil)
            delegate.retainSession(session)
            let task = session.downloadTask(with: url)
            task.resume()
        }
    }

    /// Byte size of a file.
    private func fileSize(at url: URL) throws -> Int64 {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let size = attributes[.size] as? NSNumber else {
            throw MacUpdateDownloadError.unreadableFile
        }
        return size.int64Value
    }

    /// Lower-case hex SHA-256 of a file, read in 64 KiB chunks.
    private func sha256Hex(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var digest = SHA256()
        while true {
            guard let chunk = try handle.read(upToCount: 64 * 1024),
                  !chunk.isEmpty else { break }
            digest.update(data: chunk)
        }
        return digest.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// Download failures, in plain language at the call site (the controller turns them into `MacUpdateState.failed` text).
enum MacUpdateDownloadError: Error, LocalizedError {
    case badAssetURL
    case downloadFailed(String)
    case unreadableFile
    case sizeMismatch(expected: Int64, actual: Int64)
    case checksumMismatch

    var errorDescription: String? {
        switch self {
        case .badAssetURL:
            return "That release has no usable download link."
        case .downloadFailed(let detail):
            return "The update download failed (\(detail))."
        case .unreadableFile:
            return "The downloaded update could not be read back."
        case .sizeMismatch(let expected, let actual):
            return "Download incomplete: got \(actual) of \(expected) bytes."
        case .checksumMismatch:
            return "Download failed its SHA-256 checksum check."
        }
    }
}

/// The `URLSessionDownloadDelegate` for one download: reports
/// progress, hands the temp file back on finish, and reports
/// the terminal error. The continuation is resumed exactly
/// once (the `finished` guard — `didCompleteWithError`
/// fires after `didFinishDownloadingTo`).
private final class MacDownloadDelegate: NSObject, URLSessionDownloadDelegate {
    /// Cycle 455: API-reported asset size; written bytes past it
    /// cancel the download instead of filling the disk first and
    /// failing the size check after. 0 = unknown, no early cap
    /// (post-download size/SHA-256 verification still applies).
    private let maxBytes: Int64
    private let onProgress: (Int64, Int64) -> Void
    private let onFinish: (URL) -> Void
    private let onError: (Error) -> Void
    private var session: URLSession?
    private var finished = false

    init(
        maxBytes: Int64,
        onProgress: @escaping (Int64, Int64) -> Void,
        onFinish: @escaping (URL) -> Void,
        onError: @escaping (Error) -> Void
    ) {
        self.maxBytes = maxBytes
        self.onProgress = onProgress
        self.onFinish = onFinish
        self.onError = onError
    }

    /// Keep the session alive for the download's lifetime (the session holds the delegate weakly in spirit — the task holds the session, the delegate holds it back until finish).
    func retainSession(_ session: URLSession) {
        self.session = session
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        if maxBytes > 0 && totalBytesWritten > maxBytes {
            if !finished {
                finished = true
                // Mirror 629 (iOS s1322 a1a0b974): finish
                // with the cap verdict before cancelling,
                // so didCompleteWithError(.cancelled) can
                // never race it for the continuation.
                onError(MacUpdateDownloadError.sizeMismatch(
                    expected: maxBytes, actual: totalBytesWritten))
                downloadTask.cancel()
            }
            return
        }
        onProgress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard !finished else { return }
        finished = true
        onFinish(location)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard !finished else { return }
        if let error = error {
            finished = true
            onError(MacUpdateDownloadError.downloadFailed(error.localizedDescription))
        }
    }
}

/// `Linkpoint-macOS/<version> (self-update check)` — the trunk's
/// `Linkpoint-Android/<VERSION_NAME> (self-update check)` in
/// macOS form. Computed once; the bundle version is read at
/// first use, never cached across a reinstall.
private let macUpdateUserAgent: String = {
    let version = MacVersionPolicy.marketingVersion()
    return "Linkpoint-macOS/\(version) (self-update check)"
}()
