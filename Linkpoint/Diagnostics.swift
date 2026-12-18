import Foundation
import Observation
import os
import SwiftUI

// MARK: - Automated bug / log reporting — macOS shell side (Joe's order, Dec 1, 2026)
//
// The diagnostics core package LANDED in linkpoint-base remote main
// `f251ca87` (blob-SHA verified against the staged copy, cycle 64; spec:
// Android-goal `hidden_files/bug-reporting-spec.md`). This file is
// the Swift mirror of that core surface, translated to macOS
// parameters — never an iOS copy, never the Kotlin form:
//
//   * The macOS shell does NOT link the base framework yet
//     (`Frameworks/` holds only a README — no LinkpointBase
//     xcframework is wired in, and `ViewerSession.connect` is the
//     session cycle's work), so the shell must HOLD the surface
//     itself in Swift until the framework lands: the log buffer,
//     the BugReport schema v1, the redactor, and the reporter.
//     When the framework lands, the shell pieces delegate to the
//     core (`app.linkpoint.core.diagnostics`) and these files
//     shrink to the macOS-only seams (crash handler, store,
//     settings pane) — D-DIAG-1.
//   * The core pins are quoted file:line throughout so the first
//     Xcode build (and the later framework delegation) can check
//     them: `LogBuffer.kt`, `BugReport.kt`, `ReportRedactor.kt`,
//     `DiagnosticsReporter.kt` at
//     `src/commonMain/kotlin/app/linkpoint/core/diagnostics/`
//     at base `f251ca87` (cycle 34 quoted `1acf07fd` / `9ab9dd4`
//     for the same content — re-anchored cycle 64).
//
// Transport (updated Dec 18, 2026): the default endpoint is the
// live collector Worker Android ships against
// (bug-report-endpoint.kalaeon.workers.dev/report); the old Vercel
// ingest URL is dead. The collector requires a Bearer app key,
// injected at build time via the BUG_REPORT_KEY build setting ->
// Info.plist (never hardcoded/committed); it is sent only to the
// default endpoint, never to a user-overridden one. A build with
// no key injected queues reports on-device (collector 401s) and
// flush retries at launch/login. Nothing here fakes a delivery.

// MARK: - Diagnostics summary (G-D1, mirror cycle 137)
//
// The Diagnostics surface's lines (PC `diagnosticsSummaryLines`,
// modernization 2026-12-04, closes bridge gap G-D1 at the surface
// level): everything shown is a real value read from the running
// app, and the one surface the base does not have yet — simulator
// statistics — is named NOT CONNECTED rather than estimated (the
// honest-state rule; base B3.13 owns the decoder). Pure, so the
// vectors pin the wording without a window. macOS translations:
// the log line names the in-memory ring (macOS keeps no on-disk
// log file — the ring holds the last 300 lines); the renderer
// line names Filament on Metal AND that the world view is not
// built yet, so no frame is drawn.

enum MacDiagnosticsSummary {
    static func lines(
        version: String,
        gridKey: String,
        regionName: String,
        pendingReports: Int,
        pendingCrashes: Int,
        cacheLimitMb: Int,
        logLines: Int,
        // The 3D render backend status (mirror cycle 177,
        // Android 24c0ee3 backend selector): nil keeps the old
        // static renderer line for callers that do not hold the
        // store; the session screen passes the store's live
        // status so the sheet shows the probed Metal device and
        // the degraded-mode state.
        renderBackendStatus: MacRenderBackendStatus? = nil,
        // Render-pipeline telemetry (mirror cycle 369,
        // Android 853f4c00): nil keeps the old sheet for
        // callers that do not hold a frame's telemetry; the
        // world view passes its resolved telemetry so the
        // sheet shows the live post-process / bloom / fog /
        // dynamic-resolution state. No caller passes one yet
        // — the world view is not built (O369-1).
        pipelineTelemetry: MacRenderPipelineTelemetry? = nil
    ) -> [String] {
        var result = [
            "Linkpoint macOS v\(version) — Diagnostics · 5020",
            "Grid: \(gridKey)",
            "Region: \(regionName.isEmpty ? "not connected" : regionName)",
            "Queued bug reports: \(pendingReports) (crash reports: \(pendingCrashes))",
            "Asset cache limit: \(cacheLimitMb) MB",
            "Log: \(logLines) lines in the in-memory ring (no on-disk log file on macOS — the ring holds the last 300 lines)",
            "Simulator statistics (ping / packet loss / frame time): NOT CONNECTED — the shared core has no SimStats surface yet, so nothing here is estimated.",
            renderBackendStatus?.statusLine
                ?? "3D renderer: Filament on Metal (native shell) — the world view is not built yet, so no frame is drawn.",
        ]
        if let telemetry = pipelineTelemetry {
            result.append("")
            result.append(contentsOf: MacRenderPipelineTelemetryFormatter.markdownLines(telemetry))
        }
        return result
    }
}

/// The G-D1 diagnostics dialog surface (mirror cycle 137): a
/// sheet listing the summary lines, opened from the session
/// window's Diagnostics button in BOTH window shapes (the
/// scaffold's button row and the docked root's header). The lines
/// are computed by the host on open — live values only, refreshed
/// on every open.
struct MacDiagnosticsSheetView: View {
    var lines: [String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Diagnostics")
                .font(.headline)
            ForEach(lines, id: \.self) { line in
                Text(line)
                    .font(.body.monospaced())
                    .textSelection(.enabled)
            }
            HStack {
                Spacer()
                Button("Close") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(minWidth: 480, idealWidth: 560)
    }
}

// MARK: - Log buffer + facade (core `LogBuffer.kt:21` / `LpLog`, :52)
//
// The core's ring: capacity 300 lines (`LogBuffer.kt:42`), tail
// 200 (`:43`), one atomicfu lock (the core's seam-#8 pattern).
// The Swift mirror uses one NSLock (the same shape: the lock is
// never held across a suspension or an allocation-heavy copy —
// `tail` copies under the lock and returns). Line format is the
// core's exact `"I/<tag>: <message>"` (`LogBuffer.kt:55-58`) so a
// report's logTail reads identically whichever shell wrote it.
//
// The facade IS the route: every shell log line goes through
// `MacLog` from here on, and each line is ALSO mirrored to the
// platform log (`os.Logger`, subsystem `com.linkpoint.mac`) so the
// buffer is the report's source, not a replacement for the
// on-disk/platform log (the core's own rule, `LogBuffer.kt`
// header). Cycle 34 claimed "no log call sites yet" — that was
// wrong: 23 `NSLog` error/warning sites existed (settings-save
// failures, dropped remap entries, haptics failures) and never
// reached the buffer. Cycle 64 routed all 23 through `MacLog`
// (D-DIAG-11); zero `NSLog(` / `print(` remain in this tree.

final class MacLogBuffer {
    static let capacity = 300
    static let tailLines = 200

    private let lock = NSLock()
    private var lines: [String] = []

    func add(_ line: String) {
        lock.lock()
        defer { lock.unlock() }
        lines.append(line)
        while lines.count > capacity { lines.removeFirst() }
    }

    /// The last `n` lines, oldest first — the report's log tail.
    func tail(_ n: Int = MacLogBuffer.tailLines) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        if lines.count <= n { return lines }
        return Array(lines.dropFirst(lines.count - n))
    }

    var size: Int {
        lock.lock()
        defer { lock.unlock() }
        return lines.count
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        lines.removeAll()
    }
}

/// The one log facade the macOS shell writes through.
enum MacLog {
    static let buffer = MacLogBuffer()

    static func i(_ tag: String, _ message: String) {
        log(level: "I", tag: tag, message: message)
    }

    static func w(_ tag: String, _ message: String) {
        log(level: "W", tag: tag, message: message)
    }

    static func e(_ tag: String, _ message: String) {
        log(level: "E", tag: tag, message: message)
    }

    static func e(_ tag: String, _ message: String, error: Error) {
        log(level: "E", tag: tag, message: "\(message)\n\(error)")
    }

    private static func log(level: String, tag: String, message: String) {
        let line = "\(level)/\(tag): \(message)"
        buffer.add(line)
        // Mirror to the platform log (unified logging): the buffer
        // is the report's source, the platform log is the live one.
        Logger(subsystem: "com.linkpoint.mac", category: tag)
            .log(level: level == "E" ? .error : level == "W" ? .default : .info, "\(message, privacy: .public)")
    }
}

// MARK: - BugReport schema v1 (core `BugReport.kt:21-36`)
//
// Field-for-field with the core: `schema` (1), `id`, `epochMs`,
// `platform` ("macos" — never "ios", never the Android form),
// `appVersion`, `kind` (CRASH / ERROR / MANUAL), `title`,
// `detail` (message + stack trace, redacted), `logTail` (last
// 200 buffer lines, redacted, oldest first), `context` (small
// string map: grid, region, avatar name — NEVER credentials).
// JSON keys are the core's exact field names, so a report the
// macOS shell writes decodes as a core `BugReport` byte-for-byte
// in shape (the collector validates schema 1 the same way).

enum MacBugReportKind: String, Codable {
    case crash = "CRASH"
    case error = "ERROR"
    case manual = "MANUAL"
}

struct MacBugReport: Codable, Equatable {
    static let schemaVersion = 1

    var schema: Int = MacBugReport.schemaVersion
    var id: String
    var epochMs: Int64
    var platform: String
    var appVersion: String
    var kind: MacBugReportKind
    var title: String
    var detail: String = ""
    var logTail: [String] = []
    var context: [String: String] = [:]
}

enum MacBugReportJson {
    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        // Sorted keys: one report file diffs cleanly against
        // another; the collector parses by key, not order.
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    static func encode(_ report: MacBugReport) throws -> String {
        String(decoding: try encoder.encode(report), as: UTF8.self)
    }

    static func decode(_ text: String) throws -> MacBugReport {
        try JSONDecoder().decode(MacBugReport.self, from: Data(text.utf8))
    }
}

// MARK: - Report redactor (core `ReportRedactor.kt:18-44`)
//
// The core's rules, mirrored verbatim — the two regexes are the
// core's exact patterns (`ReportRedactor.kt:21-27`), including the
// Dec 1 fix: the quoted-value form `api_key "…"` IS stripped (the
// separator alternative `\s+["']` covers it). Applied to EVERY
// text field before a report is queued. Deliberately narrow: only
// key-shaped assignments and auth headers are rewritten, so
// ordinary log text and stack traces survive untouched. Chat/IM
// content is excluded by never putting it in the log buffer, not
// by this redactor (the core's rule, `ReportRedactor.kt` header).

enum MacReportRedactor {
    static let redacted = "REDACTED"

    // password=hunter2 / token: abc / session-id = xyz / api_key "…"
    // — the core's exact assignment pattern (ReportRedactor.kt:21-26).
    private static let assignmentPattern =
        #"(?i)(password|passwd|pwd|token|secret|api[-_ ]?key|session[-_ ]?id|secure[-_ ]?session[-_ ]?id)(\s*["']?\s*[:=]\s*["']?|\s+["'])([^\s"'&,\]]+)"#
    // Authorization: Bearer abc.def / Authorization: Basic …
    // — the core's exact auth-header pattern (ReportRedactor.kt:27).
    private static let authHeaderPattern =
        #"(?i)(authorization\s*:\s*)(\S+(\s+\S+)?)"#

    private static let assignmentRegex = try! NSRegularExpression(pattern: assignmentPattern)
    private static let authHeaderRegex = try! NSRegularExpression(pattern: authHeaderPattern)

    static func redact(_ text: String) -> String {
        let range = NSRange(text.startIndex..., in: text)
        var out = assignmentRegex.stringByReplacingMatches(
            in: text, range: range, withTemplate: "$1$2\(redacted)")
        let outRange = NSRange(out.startIndex..., in: out)
        out = authHeaderRegex.stringByReplacingMatches(
            in: out, range: outRange, withTemplate: "$1\(redacted)")
        return out
    }

    static func redactLines(_ lines: [String]) -> [String] {
        lines.map { redact($0) }
    }

    /// The key-aware form the reporter calls: a secret-shaped KEY
    /// redacts the whole value (`ReportRedactor.kt:37-38`).
    static func redactMap(_ map: [String: String]) -> [String: String] {
        var out: [String: String] = [:]
        for (key, value) in map {
            out[key] = isSecretKey(key) ? redacted : redact(value)
        }
        return out
    }

    private static func isSecretKey(_ key: String) -> Bool {
        let k = key.lowercased()
        return k.contains("password") || k.contains("token")
            || k.contains("secret") || k.contains("session")
            || k.contains("api_key") || k.contains("apikey")
    }
}

// MARK: - Report transport seam
//
// The core's `Http` seam (`DiagnosticsReporter.kt:111-116` posts
// through `createHttp()`). The Swift mirror is a one-method
// protocol so the flush shape is testable without a network:
// the production transport is URLSession; the vectors script
// drives the same POST shape against a loopback stub.

protocol MacReportTransport {
    /// POST `body` to `url` as `application/json`, with a Bearer
    /// `authKey` header when non-empty; returns the HTTP status
    /// code. Throws on a transport failure.
    func post(url: URL, body: Data, authKey: String) async throws -> Int
}

struct MacURLSessionTransport: MacReportTransport {
    func post(url: URL, body: Data, authKey: String) async throws -> Int {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !authKey.isEmpty {
            request.setValue("Bearer \(authKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = body
        request.timeoutInterval = TimeInterval(MacDiagnosticsReporter.flushTimeoutMs) / 1000.0
        // Cycle 455: bounded read (1 MiB cap, error bodies
        // 64 KiB); body discarded after, as before — was an
        // unbounded data(for:) download.
        let (_, response) = try await macBoundedData(
            session: URLSession.shared, request: request,
            maxResponseBytes: MacHttpByteCaps.diagnosticsResponseBytes)
        return (response as? HTTPURLResponse)?.statusCode ?? 0
    }
}

// MARK: - Diagnostics reporter (core `DiagnosticsReporter.kt`)
//
// The split that makes crash reporting work (core header):
// `capture` is SYNCHRONOUS and never suspends, so an uncaught-
// exception handler can call it on a dying thread — it builds
// the report from the log buffer, redacts it, and appends its
// JSON to the pending queue. The shell then persists the queue
// (its `bug-reports/` files) before the process goes down.
// `flush` is the suspending send: it POSTs each queued report
// and drops it from the queue only on a 2xx; failures stay
// queued for the next flush. The queue lives in memory here;
// persistence is the shell's job via `pendingJson()` /
// `restorePending(_:)` (the core's serialise-back pattern).

final class MacDiagnosticsReporter {
    /// The live collector Worker (same one Android ships
    /// against). Requires the Bearer app key below; secrets live
    /// server-side / in build config, never in this tree.
    static let defaultEndpoint = "https://bug-report-endpoint.kalaeon.workers.dev/report"

    /// Collector app key from Info.plist (`BUG_REPORT_KEY` build
    /// setting, injected at build time like Android's
    /// BuildConfig key). Empty/unexpanded when not configured.
    static var buildConfiguredAuthKey: String {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "BUG_REPORT_KEY") as? String else {
            return ""
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || (trimmed.hasPrefix("$(") && trimmed.hasSuffix(")")) {
            return ""
        }
        return trimmed
    }
    static let titleMax = 300
    static let detailMax = 24_000
    static let flushTimeoutMs = 10_000

    let endpoint: String
    private let appKey: String
    private let platform: String
    private let appVersion: String
    private let logBuffer: MacLogBuffer
    private let transport: MacReportTransport

    private let lock = NSLock()
    private var pending: [String] = []
    private var context: [String: String] = [:]
    private var counter: Int64 = 0

    init(
        endpoint: String = MacDiagnosticsReporter.defaultEndpoint,
        appKey: String = MacDiagnosticsReporter.buildConfiguredAuthKey,
        platform: String = "macos",
        appVersion: String,
        logBuffer: MacLogBuffer = MacLog.buffer,
        transport: MacReportTransport = MacURLSessionTransport()
    ) {
        self.endpoint = endpoint
        self.appKey = appKey
        self.platform = platform
        self.appVersion = appVersion
        self.logBuffer = logBuffer
        self.transport = transport
    }

    /// Shell/session-supplied context (grid, region, avatar
    /// name). Redacted at capture. — core `:44-46`.
    func setContext(key: String, value: String) {
        lock.lock()
        defer { lock.unlock() }
        context[key] = value
    }

    func clearContext() {
        lock.lock()
        defer { lock.unlock() }
        context.removeAll()
    }

    /// Capture a report NOW and queue it for sending. Safe to
    /// call from an uncaught-exception handler. Returns the
    /// report id. — core `DiagnosticsReporter.kt:56-88`.
    /// Synchronous and non-suspending by design: it never
    /// awaits, never touches the network, never touches the
    /// disk — the caller persists the queue (see
    /// `MacDiagnosticsCenter.captureSync`).
    func capture(
        kind: MacBugReportKind,
        title: String,
        detail: String? = nil,
        error: Error? = nil
    ) -> String {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        let id: String = {
            lock.lock()
            defer { lock.unlock() }
            counter += 1
            let hex = String(format: "%06x", Int.random(in: 0..<0x1000000))
            return "\(nowMs)-\(platform)-\(counter)-\(hex)"
        }()
        let trace: String
        if let error {
            trace = "\(error)"
        } else if let detail {
            trace = detail
        } else {
            trace = ""
        }
        let ctx: [String: String] = {
            lock.lock()
            defer { lock.unlock() }
            return context
        }()
        let report = MacBugReport(
            id: id,
            epochMs: nowMs,
            platform: platform,
            appVersion: appVersion,
            kind: kind,
            title: String(MacReportRedactor.redact(title).prefix(MacDiagnosticsReporter.titleMax)),
            detail: String(MacReportRedactor.redact(trace).prefix(MacDiagnosticsReporter.detailMax)),
            logTail: MacReportRedactor.redactLines(logBuffer.tail()),
            context: MacReportRedactor.redactMap(ctx)
        )
        guard let text = try? MacBugReportJson.encode(report) else {
            // Encoding a struct of strings cannot fail in
            // practice; if it ever did, the report is lost
            // rather than half-queued — the caller still gets
            // the id, and the loss is visible (no file).
            return id
        }
        lock.lock()
        defer { lock.unlock() }
        pending.append(text)
        return id
    }

    var pendingCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return pending.count
    }

    /// How many queued reports are crashes — the diagnostics
    /// dialog's crash count (G-D1, mirror cycle 137). Decodes
    /// the queued JSON; an undecodable entry counts as neither
    /// (it stays queued, never miscounted as a crash).
    var pendingCrashCount: Int {
        pendingJson().compactMap { try? MacBugReportJson.decode($0) }
            .filter { $0.kind == .crash }.count
    }

    /// The queued reports as JSON texts — the shell persists
    /// these, one file each. — core `:92`.
    func pendingJson() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return pending
    }

    /// The queued reports' ids, oldest first — the store's
    /// reconcile key (a report leaves the queue only on 2xx).
    func pendingIds() -> [String] {
        pendingJson().compactMap { try? MacBugReportJson.decode($0).id }
    }

    /// Restore a queue the shell persisted earlier (at launch).
    /// Duplicates by id are skipped. — core `:95-108`.
    func restorePending(_ jsonTexts: [String]) {
        lock.lock()
        defer { lock.unlock() }
        var have = Set(pending.compactMap { try? MacBugReportJson.decode($0).id })
        for text in jsonTexts {
            guard let id = try? MacBugReportJson.decode(text).id else { continue }
            if have.insert(id).inserted { pending.append(text) }
        }
    }

    /// Send every queued report, oldest first. A report leaves
    /// the queue only when the collector answers 2xx; any
    /// failure (network, 5xx) keeps it queued for the next
    /// flush. Returns how many were sent. — core `:111-129`.
    func flush() async -> Int {
        var sent = 0
        while true {
            let next: String? = {
                lock.lock()
                defer { lock.unlock() }
                return pending.first
            }()
            guard let next else { break }
            guard let url = URL(string: endpoint) else { break }
            let ok: Bool
            do {
                // Key only ever goes to the default collector,
                // never to a user-overridden endpoint.
                let key = endpoint == Self.defaultEndpoint ? appKey : ""
                let status = try await transport.post(url: url, body: Data(next.utf8), authKey: key)
                ok = (200..<300).contains(status)
            } catch {
                ok = false
            }
            if !ok { break }
            lock.lock()
            if let index = pending.firstIndex(of: next) { pending.remove(at: index) }
            lock.unlock()
            sent += 1
        }
        return sent
    }
}

// MARK: - Pending-queue store (spec §Shell duties 2)
//
// One `<id>.json` per report in a `bug-reports/` folder in the
// app's per-user data dir — macOS parameters: Application
// Support (`~/Library/Application Support/Linkpoint/bug-reports/`).
// Write happens on capture (crash-safe) and the folder is
// reloaded at launch. App Sandbox note (honest, no widening):
// the container's Application Support is allowed WITHOUT an
// entitlement, and the endpoint POST is covered by the existing
// `com.apple.security.network.client` — `Linkpoint.entitlements`
// is UNCHANGED by this cycle; no entitlement was added, none
// was needed.

final class MacBugReportStore {
    static let folderName = "bug-reports"

    /// The unacknowledged-crash-id file (mirror cycle 84,
    /// PR #20): one line, the base-v1 id of the latest
    /// unacknowledged crash report. The trunk keeps the same
    /// value in `SharedPreferences`
    /// (`bug_unacknowledged_crash_id`, `commit = true` so it
    /// flushes before the OS terminates the crashing
    /// process). macOS has no synchronous `UserDefaults`
    /// flush a dying process can rely on, so the id lives in
    /// a file next to the report it names, written atomically
    /// in the same call that persists the report — the same
    /// durability class as the report file itself. Its
    /// presence IS the review state: the login screen's
    /// post-crash popup appears exactly when this file names
    /// a crash report still on disk.
    static let unacknowledgedCrashIdFileName = "unacknowledged-crash-id"

    let directory: URL

    init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.directory = base
                .appendingPathComponent("Linkpoint", isDirectory: true)
                .appendingPathComponent(MacBugReportStore.folderName, isDirectory: true)
        }
    }

    /// Sanitize a raw token into a safe file-name token — the
    /// trunk core's `BugReportSanitizer.sanitizeFileToken`
    /// (`BugReportModels.kt`, private). Mirror cycle 151
    /// (Android `b5d51ec9`, tree `28677c2c`): the chain is the
    /// trunk's verbatim — backslash and `/` to `_`, `..` to
    /// `_`, anything outside `[A-Za-z0-9._-]` to `_`, runs of
    /// `_` collapsed to one (the b5d51ec9 line — a token built
    /// from a title with spaces and slashes no longer comes
    /// out as `a___b`), leading/trailing `.`/`_` trimmed,
    /// capped at 120, nil when blank. After sanitization only
    /// ASCII remains, so Swift's `prefix(120)` (grapheme
    /// clusters) and Kotlin's `take(120)` (UTF-16 units)
    /// agree. Pure, so the vectors pin it with goldens.
    static func sanitizeFileToken(_ raw: String) -> String? {
        var out = raw
        out = out.replacingOccurrences(of: "\\", with: "_")
        out = out.replacingOccurrences(of: "/", with: "_")
        out = out.replacingOccurrences(of: "..", with: "_")
        let fullRange = NSRange(out.startIndex..., in: out)
        out = Self.disallowedFileTokenRegex.stringByReplacingMatches(
            in: out, range: fullRange, withTemplate: "_")
        let collapsedRange = NSRange(out.startIndex..., in: out)
        out = Self.underscoreRunRegex.stringByReplacingMatches(
            in: out, range: collapsedRange, withTemplate: "_")
        let trimmed = out.trimmingCharacters(
            in: CharacterSet(charactersIn: "._"))
        let taken = String(trimmed.prefix(120))
        return taken.isEmpty ? nil : taken
    }

    private static let disallowedFileTokenRegex =
        try! NSRegularExpression(pattern: "[^A-Za-z0-9._-]")
    private static let underscoreRunRegex =
        try! NSRegularExpression(pattern: "_+")

    /// The file for one report id. The id is sanitised by
    /// `sanitizeFileToken` (mirror cycle 151) so a hostile or
    /// malformed id can never escape the folder (a `../` in
    /// an id becomes `_`). A blank-after-sanitization id
    /// (never a real id — real ids are
    /// `<epochMs>-macos-<counter>-<hex>`) falls back to
    /// `report`, so this never returns a bare `.json`.
    func fileURL(forId id: String) -> URL {
        let safe = Self.sanitizeFileToken(id) ?? "report"
        return directory.appendingPathComponent(safe + ".json")
    }

    /// Write one queued report to its file (crash-safe: atomic
    /// write, called synchronously on capture). Returns false
    /// only when the write itself failed.
    @discardableResult
    func persist(id: String, json: String) -> Bool {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(json.utf8).write(to: fileURL(forId: id), options: [.atomic])
            return true
        } catch {
            return false
        }
    }

    /// Reload every persisted report at launch, oldest first
    /// (file-name order — ids start with epoch ms, so lexical
    /// order is chronological). Unreadable files are skipped,
    /// never fatal.
    func load() -> [String] {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else {
            return []
        }
        return names
            .filter { $0.hasSuffix(".json") }
            .sorted()
            .compactMap { try? String(contentsOf: directory.appendingPathComponent($0), encoding: .utf8) }
    }

    /// After a flush, delete the files whose reports left the
    /// queue (sent on 2xx). Files for still-queued reports stay
    /// — a failed flush keeps its evidence on disk.
    func reconcile(pendingIds: Set<String>) {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directory.path) else {
            return
        }
        for name in names where name.hasSuffix(".json") {
            let id = String(name.dropLast(".json".count))
            if !pendingIds.contains(id) {
                try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
            }
        }
    }

    var pendingFileCount: Int {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path))?.filter { $0.hasSuffix(".json") }.count ?? 0
    }

    /// Persist the unacknowledged crash id (or clear it when
    /// `nil`). Atomic write, synchronous — the crash path
    /// calls this before chaining to the previous handler, so
    /// the id is on disk before the process dies. A `nil`
    /// removes the file; a missing file is not an error.
    func persistUnacknowledgedCrashId(_ id: String?) {
        let url = directory.appendingPathComponent(Self.unacknowledgedCrashIdFileName)
        do {
            if let id {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try Data(id.utf8).write(to: url, options: [.atomic])
            } else {
                try? FileManager.default.removeItem(at: url)
            }
        } catch {
            // The report file itself is the evidence; a lost
            // id file only loses the popup, never the report.
            // Logged through the buffer so it shows in the
            // next report's log tail.
            MacLog.w("diagnostics", "Could not persist unacknowledged crash id: \(error)")
        }
    }

    /// The persisted unacknowledged crash id, if any. The
    /// file holds one id and nothing else; anything
    /// unparseable (a torn write can never happen — the write
    /// is atomic — but a foreign file could) reads as nil.
    func loadUnacknowledgedCrashId() -> String? {
        let url = directory.appendingPathComponent(Self.unacknowledgedCrashIdFileName)
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return id.isEmpty ? nil : id
    }
}

// MARK: - Diagnostics center (app-level coordinator)
//
// Owns the reporter + the store + the settings, so the app
// wires ONE object: `MacDiagnosticsCenter.shared` at the app
// level (the crash handler needs a stable reference before any
// SwiftUI view exists — see `MacDiagnosticsCrashHandler`).
// The center is the seam the session cycle attaches to: once a
// live session exists it calls `setContext` (grid / region /
// avatar name) and the flush-after-login hook fires from the
// login's `onChange` in `LinkpointApp`.
//
// Deliberately NOT @MainActor: the crash handler must call
// `captureSync` synchronously from whatever thread dies, and a
// @MainActor center would make that a compile-time isolation
// error. The reporter + store are already lock-guarded /
// synchronous, so the center is thread-safe as written; the two
// tracked properties are the only main-thread state, and
// every write to them goes through the main-queue helpers
// below (tracked writes from a background thread are not
// allowed; c639 @Observable batch 20).

@Observable
final class MacDiagnosticsCenter {
    static let shared = MacDiagnosticsCenter()

    @ObservationIgnored let reporter: MacDiagnosticsReporter
    @ObservationIgnored let store: MacBugReportStore
    @ObservationIgnored let settings: DiagnosticsSettingsStore

    private(set) var pendingCount: Int = 0
    private(set) var lastFlushStatus: String = "Not flushed yet — reports queue on-device until the next flush."

    init(
        reporter: MacDiagnosticsReporter? = nil,
        store: MacBugReportStore? = nil,
        settings: DiagnosticsSettingsStore? = nil
    ) {
        self.settings = settings ?? DiagnosticsSettingsStore()
        let appVersion = MacVersionPolicy.marketingVersion()
        self.reporter = reporter ?? MacDiagnosticsReporter(
            endpoint: self.settings.effectiveEndpoint,
            appVersion: appVersion
        )
        self.store = store ?? MacBugReportStore()
        // Reload the crashed run's queue at launch (spec §3):
        // a report captured by a run that then died is still
        // on disk, and goes out first on the next flush.
        self.reporter.restorePending(self.store.load())
        refreshPendingCount()
    }

    /// Synchronous capture + persist, NO flush attempt: the
    /// crash path. Called by the uncaught-exception / signal
    /// handler — the process is dying, so nothing here awaits
    /// and nothing here touches the network. The file write is
    /// the last thing that happens before chaining to the
    /// previous handler / default behaviour.
    ///
    /// For a CRASH capture, the report's id is ALSO written
    /// to the unacknowledged-crash-id file, synchronously, in
    /// the same call (mirror cycle 84, PR #20 — the trunk's
    /// `Prefs.setUnacknowledgedCrashIdSync`, `commit = true`).
    /// That file is what makes the login screen's post-crash
    /// popup appear on the next launch.
    @discardableResult
    func captureSync(kind: MacBugReportKind, title: String, detail: String? = nil) -> String {
        let id = reporter.capture(kind: kind, title: title, detail: detail)
        if let json = reporter.pendingJson().last(where: { (try? MacBugReportJson.decode($0).id) == id }) {
            _ = store.persist(id: id, json: json)
        }
        if kind == .crash {
            store.persistUnacknowledgedCrashId(id)
        }
        refreshPendingCount()
        return id
    }

    /// Write the unacknowledged crash id directly (the
    /// reporter calls this when a crash prompt is reopened,
    /// and the id file must name the reopened report).
    func setUnacknowledgedCrashId(_ id: String?) {
        store.persistUnacknowledgedCrashId(id)
    }

    /// Clear the unacknowledged crash id (the reporter calls
    /// this when the user dismisses the popup or sends the
    /// report — the popup must not reappear on the next
    /// launch). The queued report file is untouched.
    func clearUnacknowledgedCrashId() {
        store.persistUnacknowledgedCrashId(nil)
    }

    /// Capture + persist + attempt a background flush (never
    /// blocking the caller past the file write). The normal
    /// (non-crash) capture path: errors, manual reports.
    @discardableResult
    func capture(kind: MacBugReportKind, title: String, detail: String? = nil) -> String {
        let id = captureSync(kind: kind, title: title, detail: detail)
        Task { await flushIfEnabled() }
        return id
    }

    /// Whether this process is the real Linkpoint app running
    /// under its own bundle identity — the macOS translation
    /// of Android's `context != null` (mirror cycle 176,
    /// Android `98b61e9e`, `shouldAutoUpload()`): a test
    /// harness, a SwiftUI preview, and a bare command-line
    /// host all lack a real app/runtime context, so none of
    /// them may auto-upload. Parameters exist so the decision
    /// table is pinnable by vectors; production calls use the
    /// defaults (live `Bundle.main` / XCTest probe / preview
    /// environment). A test host's `Bundle.main` is the host
    /// app, so the bundle-identifier check alone is NOT
    /// enough — the XCTest probe is what catches it.
    static func hasRealAppContext(
        bundleIdentifier: String? = Bundle.main.bundleIdentifier,
        isTestHost: Bool = NSClassFromString("XCTestCase") != nil,
        isPreview: Bool = ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != nil
    ) -> Bool {
        bundleIdentifier != nil && !isTestHost && !isPreview
    }

    /// Automatic flushes only (mirror cycle 176): a real app
    /// context AND the toggle on. The toggle alone is not
    /// enough — it defaults ON (Joe's order, spec §Shell
    /// duties 5), so a context-less construction with default
    /// settings would otherwise auto-upload synthetic reports
    /// to the production ingest, exactly the Android leak
    /// (`98b61e9e`). Endpoint validity is enforced downstream
    /// in `MacDiagnosticsReporter.flush` (invalid URL breaks
    /// the flush); macOS has no app key — the ingest is a
    /// bare public URL, so there is no key term to mirror.
    /// Explicit flushes (`flush`, `sendManual`,
    /// `uploadReportNow`) bypass this and stay untouched.
    func shouldAutoUpload() -> Bool {
        Self.hasRealAppContext() && settings.sendBugReports
    }

    /// Flush the queue when automatic sending is ON. Returns
    /// how many were sent. When the toggle is OFF — or there
    /// is no real app context — the queue stays put (capture
    /// still works — evidence is never dropped by a setting
    /// or by a missing context); a MANUAL send bypasses the
    /// toggle AND the context gate because the user explicitly
    /// asked. The login flush funnels through here too: in
    /// the real app the gate passes, so login-flush behaviour
    /// is unchanged — the gate only bites where no real login
    /// can happen (a harness or a preview). That matches the
    /// Android classification, where `onLoginCompleted` stays
    /// ungated because login itself implies a real context.
    @discardableResult
    func flushIfEnabled() async -> Int {
        guard shouldAutoUpload() else {
            if !Self.hasRealAppContext() {
                setStatus("No app context — \(reporter.pendingCount) report(s) queued on-device (automatic upload needs the real app).")
            } else {
                setStatus("Automatic sending is off — \(reporter.pendingCount) report(s) queued on-device.")
            }
            refreshPendingCount()
            return 0
        }
        return await flush()
    }

    /// Flush regardless of the toggle (the MANUAL button's path).
    @discardableResult
    func flush() async -> Int {
        let sent = await reporter.flush()
        store.reconcile(pendingIds: Set(reporter.pendingIds()))
        if sent > 0 {
            setStatus("Sent \(sent) report(s) to Tinker.")
        } else if reporter.pendingCount > 0 {
            setStatus("Could not reach the collector — \(reporter.pendingCount) report(s) stay queued (no network, or no collector key in this build).")
        } else {
            setStatus("Nothing queued — no reports to send.")
        }
        refreshPendingCount()
        return sent
    }

    /// The MANUAL report (Help menu / Settings pane): capture
    /// with the user's optional note, then send immediately
    /// even when automatic sending is off. Returns the report
    /// id and how many were sent.
    func sendManual(note: String?) async -> (id: String, sent: Int) {
        let title = "Manual bug report"
        let detail = (note ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let id = captureSync(kind: .manual, title: title, detail: detail.isEmpty ? nil : detail)
        let sent = await flush()
        return (id, sent)
    }

    /// Session context for the next capture (grid / region /
    /// avatar name). Called by the session cycle on login; the
    /// values are redacted at capture and must never carry
    /// credentials.
    func setContext(key: String, value: String) {
        reporter.setContext(key: key, value: value)
    }

    func clearContext() {
        reporter.clearContext()
    }

    private func refreshPendingCount() {
        // c639: equal-value writes suppressed (every capture
        // and flush refreshes, changed or not).
        let count = reporter.pendingCount
        if Thread.isMainThread {
            if pendingCount != count { pendingCount = count }
        } else {
            DispatchQueue.main.async {
                if self.pendingCount != count {
                    self.pendingCount = count
                }
            }
        }
    }

    /// Every tracked status write goes through here so a
    /// flush running on a background task never publishes
    /// from a background thread.
    private func setStatus(_ text: String) {
        if Thread.isMainThread {
            if lastFlushStatus != text {
                lastFlushStatus = text
            }
        } else {
            DispatchQueue.main.async {
                if self.lastFlushStatus != text {
                    self.lastFlushStatus = text
                }
            }
        }
    }
}
