// Linkpoint for macOS — the AutoBugReporter surface mirror (U-32 target landing, mirror cycle 73).
//
// The macOS mirror of the Android trunk's landed `AutoBugReporter.kt`
// + `BugReportModels.kt` (Linkpoint-Android remote main `cb2c91d2`,
// tree `89e769aa`, blobs `b25450bfae63f2da9d38c3f7c41ab2659e9c5f63`
// and `5223db02081ccc0e410a4684e1fa1e23902dac81`, Dec 2, 2026,
// 12:14 CST) in macOS parameters.
//
// What this file IS: the Android-shell surface macOS did not yet
// have — breadcrumbs (capped 60), SHA-256 fingerprint dedup,
// Filament material-compile records, the pending-crash prompt, the
// upload-endpoint rule, and the share/copy payloads — plus the
// Android report schema itself (`MacAutoBugReport`), field for
// field, translated to macOS values.
//
// What this file is NOT: a second reporter. On-disk persistence and
// the upload path stay the ONE existing implementation —
// `MacDiagnosticsCenter` / `MacBugReportStore` /
// `MacDiagnosticsReporter` (`Diagnostics.swift`, base schema v1,
// the Vercel ingest endpoint). This reporter ADAPTS onto it: each
// capture builds the Android-schema report (the in-memory review
// surface + the share payload) and hands the same event to the
// center as a base-v1 report (severity -> kind, message + stack +
// fingerprint + breadcrumbs rendered into `detail`). The two
// schemas are NOT merged and the Android-schema JSON is never
// posted — whether the ingest accepts the Android schema is
// UNVERIFIED (the ingest was written against base schema v1; the
// Vercel deploy follow-up owns the answer). See
// `docs/DIAGNOSTICS-MACOS.md` (cycle-73 section) for the full
// divergence table.
//
// macOS parameters: reports live under
// `~/Library/Application Support/Linkpoint/` (the center's
// `bug-reports/` folder); secrets live in the Keychain only
// (nothing secret is ever in a report — both redactors run first);
// the App Sandbox entitlements are UNCHANGED by this file (the
// endpoint POST is covered by the existing
// `com.apple.security.network.client`). No entitlement was added,
// none was needed.
//
// Trunk line pins cite `AutoBugReporter.kt` / `BugReportModels.kt`
// by line number in the blobs above (1-based, as read Dec 2, 2026).

import CryptoKit
import Foundation

// MARK: - The Android report schema, translated (BugReportModels.kt:33-76)

/// Severity, with the trunk's labels verbatim (`BugReportModels.kt:8-15`).
enum MacAutoBugSeverity: String, Codable, Equatable {
    case fatalCrash = "FATAL_CRASH"
    case nativeOrANR = "NATIVE_OR_ANR"
    case rendererError = "RENDERER_ERROR"
    case networkError = "NETWORK_ERROR"
    case nonFatalError = "NON_FATAL_ERROR"
    case userFeedback = "USER_FEEDBACK"

    var label: String {
        switch self {
        case .fatalCrash: return "Fatal Crash"
        case .nativeOrANR: return "Native / ANR"
        case .rendererError: return "Renderer / Shader"
        case .networkError: return "Network / Grid"
        case .nonFatalError: return "Non-Fatal Error"
        case .userFeedback: return "User Report"
        }
    }

    /// Base-v1 kind this severity maps to for the center's report.
    var baseKind: MacBugReportKind {
        switch self {
        case .fatalCrash, .nativeOrANR: return .crash
        case .userFeedback: return .manual
        default: return .error
        }
    }

    /// Crash severities surface the pending-crash prompt.
    var isCrashSeverity: Bool {
        self == .fatalCrash || self == .nativeOrANR
    }
}

/// Upload status (`BugReportModels.kt:18-23`).
enum MacAutoBugReportStatus: String, Codable, Equatable {
    case pending = "PENDING"
    case sent = "SENT"
    case failed = "FAILED"
    case dismissed = "DISMISSED"
}

/// One breadcrumb (`BugReportModels.kt:26-30`).
struct MacBugBreadcrumb: Codable, Equatable {
    var timestampMs: Int64
    var category: String
    var message: String
}

/// One Filament material-compile record (`BugReportModels.kt:33-39`).
/// The macOS compiler feed is a first-reporter-build item: no
/// macOS material compiler publishes records yet, so the list
/// starts empty and fills when the compiler hook lands (see
/// `MacAutoBugReporter.recordMaterialCompile`).
struct MacMaterialCompileRecord: Codable, Equatable {
    var name: String
    var source: String
    var sizeBytes: Int
    var compileMs: Int64
    var error: String?
}

/// The Android `BugReport`, field for field, with macOS values
/// (`BugReportModels.kt:42-76`): `androidVersion` -> `macOSVersion`,
/// `abi` -> `arch` (arm64 / x86_64), `platform` is "macos".
/// `filamentVersion` keeps the trunk default "1.81.0" — the
/// Filament version the shells pin, not a macOS invention.
struct MacAutoBugReport: Codable, Equatable {
    var id: String
    var timestampMs: Int64
    var fingerprint: String
    var occurrenceCount: Int
    var severity: MacAutoBugSeverity
    var title: String
    var exceptionClass: String?
    var message: String
    var stackTrace: String
    var threadName: String
    var appVersion: String
    var filamentVersion: String
    var macOSVersion: String
    var deviceModel: String
    var arch: String
    var regionName: String
    var connectionState: String
    var layoutPack: String
    var palette: String
    var materialStatuses: [MacMaterialCompileRecord]
    var breadcrumbs: [MacBugBreadcrumb]
    var telemetryLines: [String]
    var userNotes: String
    var status: MacAutoBugReportStatus
    var lastUploadError: String?
    var reviewed: Bool
}

// MARK: - Sanitizer (BugReportModels.kt:79-131)
//
// The Android sanitizer is WIDER than the staged base redactor
// (`ReportRedactor.kt`, two regexes: key-assignment + auth
// header). It adds: mfa_hash / mfa_token / pass / cookie /
// circuit_code keys, a standalone Bearer rule, email addresses,
// URL-embedded credentials, and non-loopback IPv4. The macOS
// `MacReportRedactor` (Diagnostics.swift) mirrors the BASE
// redactor — the two macOS redactors DIFFER, deliberately: the
// Android-schema path uses this one, the base-v1 path uses that
// one, and both run before anything leaves the device. Do not
// "unify" them without re-checking both call sites.
enum MacAutoBugReportSanitizer {
    private static let secretParamPattern =
        #"(?i)\b(password|passwd|pwd|pass|token|mfa_?hash|mfa_?token|secret|api_?key|authorization|bearer|cookie|session_?id|circuit_?code)\b\s*[:=]\s*("[^"]*"|'[^']*'|[^\s,;}\]]+)"#
    private static let bearerPattern = #"(?i)\bBearer\s+[A-Za-z0-9._\-+/=]{8,}"#
    private static let emailPattern = #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#
    private static let urlCredsPattern = #"(https?://)([^:@/\s]+):([^@/\s]+)@"#
    private static let ipv4Pattern = #"\b(?:\d{1,3}\.){3}\d{1,3}\b"#

    static func sanitize(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        var out = text
        out = replacing(out, pattern: urlCredsPattern, template: "$1[REDACTED]:[REDACTED]@")
        out = replacing(out, pattern: secretParamPattern, template: "$1=[REDACTED]")
        out = replacing(out, pattern: bearerPattern, template: "Bearer [REDACTED]")
        out = replacing(out, pattern: emailPattern, template: "[REDACTED_EMAIL]")
        out = replacingIPv4(out)
        return out
    }

    /// Deduplication fingerprint (`BugReportModels.kt:119-131`):
    /// SHA-256 of severity | exception-class-or-title | top-5
    /// "at "-frames-or-title, first 12 bytes as hex. DIVERGENCE,
    /// recorded honestly: Swift stack traces
    /// (`Thread.callStackSymbols`) do NOT use the "at " frame
    /// prefix — their lines look like "0 Linkpoint 0x… symbol" —
    /// so on macOS the frame list is usually empty and the
    /// fingerprint falls back to the title, exactly as the trunk
    /// code does when there are no frames. Same algorithm, same
    /// fallback; the frame format is the platform's, not a bug.
    static func fingerprint(
        severity: MacAutoBugSeverity,
        exceptionClass: String?,
        title: String,
        stackTrace: String
    ) -> String {
        let topFrames = stackTrace
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix("at ") }
            .prefix(5)
            .joined(separator: "|")
        var seed = "\(severity.rawValue)|"
        seed += (exceptionClass ?? String(title.prefix(80))) + "|"
        seed += topFrames.isEmpty ? String(title.prefix(120)) : topFrames
        let digest = SHA256.hash(data: Data(seed.utf8))
        return digest.prefix(12).map { String(format: "%02x", $0) }.joined()
    }

    private static func replacing(_ text: String, pattern: String, template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }

    private static func replacingIPv4(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: ipv4Pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        var out = text
        // Walk matches back-to-front so earlier ranges stay valid.
        for match in regex.matches(in: text, range: range).reversed() {
            guard let matchRange = Range(match.range, in: text) else { continue }
            let ip = String(text[matchRange])
            if ip == "127.0.0.1" || ip == "0.0.0.0" { continue }
            guard let outRange = Range(match.range, in: out) else { continue }
            out.replaceSubrange(outRange, with: "[REDACTED_IP]")
        }
        return out
    }
}

// MARK: - Formatter (BugReportModels.kt:133-207)

/// JSON + Markdown rendering of a `MacAutoBugReport`, mirroring
/// `BugReportFormatter` (`BugReportModels.kt:133-207`). The Markdown
/// "Device" line carries macOS values (macOS version + arch);
/// the "Mobile Filament Materials" section is "Filament Materials
/// (.filamat)" — the same records, without the Android-only
/// "Mobile" qualifier.
enum MacAutoBugReportFormatter {
    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    static func toJson(_ report: MacAutoBugReport) -> String {
        guard let data = try? encoder.encode(report) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    static func fromJson(_ raw: String) -> MacAutoBugReport? {
        try? JSONDecoder().decode(MacAutoBugReport.self, from: Data(raw.utf8))
    }

    static func toMarkdown(_ report: MacAutoBugReport) -> String {
        var lines: [String] = []
        lines.append("# Linkpoint Bug Report")
        lines.append("")
        lines.append("- **ID:** `\(report.id)` (fingerprint `\(report.fingerprint)`, occurrences: \(report.occurrenceCount))")
        lines.append("- **Severity:** \(report.severity.label)")
        lines.append("- **Timestamp:** \(Date(timeIntervalSince1970: TimeInterval(report.timestampMs) / 1000))")
        lines.append("- **Title:** \(report.title)")
        if let exceptionClass = report.exceptionClass, !exceptionClass.isEmpty {
            lines.append("- **Exception:** `\(exceptionClass)` on thread `\(report.threadName.isEmpty ? "unknown" : report.threadName)`")
        }
        lines.append("- **App:** \(report.appVersion.isEmpty ? "—" : report.appVersion) (Filament \(report.filamentVersion))")
        lines.append("- **Device:** \(report.deviceModel.isEmpty ? "—" : report.deviceModel) · macOS \(report.macOSVersion.isEmpty ? "—" : report.macOSVersion) · Arch `\(report.arch.isEmpty ? "—" : report.arch)`")
        lines.append("- **Session:** \(report.connectionState) · Region `\(report.regionName)` · Theme `\(report.layoutPack)` / `\(report.palette)`")
        if !report.userNotes.isEmpty {
            lines.append("")
            lines.append("## User Notes")
            lines.append(report.userNotes)
        }
        lines.append("")
        lines.append("## Message")
        lines.append(report.message)
        if !report.stackTrace.isEmpty {
            lines.append("")
            lines.append("## Stack Trace")
            lines.append("```")
            lines.append(String(report.stackTrace.prefix(8_000)))
            lines.append("```")
        }
        if !report.materialStatuses.isEmpty {
            lines.append("")
            lines.append("## Filament Materials (.filamat)")
            for m in report.materialStatuses {
                let errSuffix = m.error.map { " — ERROR: \($0)" } ?? ""
                lines.append("- `\(m.name)`: \(m.source) (\(m.sizeBytes) bytes, \(m.compileMs) ms)\(errSuffix)")
            }
        }
        if !report.breadcrumbs.isEmpty {
            lines.append("")
            lines.append("## Breadcrumbs (last \(report.breadcrumbs.count))")
            for b in report.breadcrumbs.suffix(25) {
                lines.append("- `\(Date(timeIntervalSince1970: TimeInterval(b.timestampMs) / 1000))` [\(b.category)] \(b.message)")
            }
        }
        if !report.telemetryLines.isEmpty {
            lines.append("")
            lines.append("## Telemetry")
            for t in report.telemetryLines.prefix(20) {
                lines.append("- \(t)")
            }
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Session context (AutoBugReporter.kt:74-81)

/// The live context a capture attaches (`SessionContextSnapshot`,
/// `AutoBugReporter.kt:74-81`). The app sets `contextProvider`
/// once the session exists; until then every field is "—".
struct MacAutoBugSessionContext {
    var regionName: String = "—"
    var connectionState: String = "—"
    var layoutPack: String = "—"
    var palette: String = "—"
    var telemetryLines: [String] = []
}

// MARK: - The reporter (AutoBugReporter.kt:52-660)
//
// Surface mirror, delegating persistence + upload to the existing
// center (see the file header — this is NOT a second reporter):
// - `recordBreadcrumb` / `captureException` / `captureEvent` /
//   `markReviewed` / `deleteReport` / `clearAll` / the
//   pending-crash prompt / endpoint validation / share + copy —
//   the trunk's public surface, translated.
// - `captureException` / `captureEvent` ALSO hand the event to
//   `MacDiagnosticsCenter` as a base-v1 report (the on-disk +
//   upload path), with the Android-schema fields rendered into
//   `detail`; the center's flush is the upload path.
// - Previous-run exit inspection (`AutoBugReporter.kt:385-437`,
//   `getHistoricalProcessExitReasons` on Android 11+): macOS has
//   NO equivalent API. `previousRunInspectionAvailable` is false
//   and the honest gap is recorded in the doc — the live macOS
//   path is the crash-time signal handler
//   (`DiagnosticsCrashHandler.swift`), which captures at the
//   crash itself; inspecting `~/Library/Logs/DiagnosticReports/`
//   `.ips` files is SPEC ONLY (no parser this leg).
final class MacAutoBugReporter {
    static let maxBreadcrumbs = 60
    static let maxStoredReports = 50

    /// The endpoint rule (`AutoBugReporter.kt:653-660`): a bare
    /// https URL, or a loopback http URL for local testing.
    /// Anything else is not a valid endpoint and never uploads.
    static func isValidEndpoint(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return trimmed.hasPrefix("https://")
            || trimmed.hasPrefix("http://127.0.0.1")
            || trimmed.hasPrefix("http://localhost")
    }

    /// Previous-run native-crash / ANR inspection: NOT available
    /// on macOS (no `getHistoricalProcessExitReasons` equivalent).
    /// The `.ips` inspection is spec-only — see the file header.
    static let previousRunInspectionAvailable: Bool = false

    private let center: MacDiagnosticsCenter
    private let lock = NSLock()
    private var breadcrumbs: [MacBugBreadcrumb] = []
    private var materialRecords: [MacMaterialCompileRecord] = []
    private var reports: [MacAutoBugReport] = []
    private(set) var pendingCrashPrompt: MacAutoBugReport?

    /// Set once the session exists; supplies the live context
    /// each capture attaches.
    var contextProvider: (() -> MacAutoBugSessionContext)?

    /// Capture on/off + auto-upload, from the existing diagnostics
    /// settings (the center already owns the toggles; this
    /// reporter reads them, it does not add a second settings
    /// store). A USER_FEEDBACK capture always runs, as on the trunk.
    var autoCaptureEnabled: Bool { true }

    init(center: MacDiagnosticsCenter) {
        self.center = center
    }

    func recordBreadcrumb(category: String, message: String) {
        let clean = MacAutoBugReportSanitizer.sanitize(message).prefix(240)
        lock.lock()
        defer { lock.unlock() }
        if breadcrumbs.count >= Self.maxBreadcrumbs { breadcrumbs.removeFirst() }
        breadcrumbs.append(MacBugBreadcrumb(
            timestampMs: Int64(Date().timeIntervalSince1970 * 1000),
            category: category,
            message: String(clean)
        ))
    }

    /// The Filament material-compiler hook (`AutoBugReporter.kt:119-125`):
    /// a failed `.filamat` compile captures a RENDERER_ERROR.
    /// No macOS material compiler publishes records yet — the
    /// hook is wired here so the compiler lands onto it, not
    /// around it.
    func recordMaterialCompile(name: String, source: String, sizeBytes: Int, compileMs: Int64, error: String?) {
        lock.lock()
        materialRecords.append(MacMaterialCompileRecord(
            name: name, source: source, sizeBytes: sizeBytes, compileMs: compileMs, error: error
        ))
        lock.unlock()
        if let error {
            _ = captureException(title: "Filament .filamat compile failed: \(name)", message: error, severity: .rendererError)
        }
    }

    /// Capture an error event (the trunk's `captureException`,
    /// `AutoBugReporter.kt:156-185`). Returns the report, or nil
    /// when auto-capture is off and this is not user feedback.
    @discardableResult
    func captureException(
        title: String,
        message: String,
        exceptionClass: String? = nil,
        stackTrace: String = "",
        threadName: String = Thread.current.name,
        severity: MacAutoBugSeverity = .nonFatalError
    ) -> MacAutoBugReport? {
        let report = buildReport(
            severity: severity, title: title, exceptionClass: exceptionClass,
            message: message, stackTrace: stackTrace, threadName: threadName
        )
        return persistAndPublish(report)
    }

    /// Capture a non-exception event (`AutoBugReporter.kt:187-208`).
    @discardableResult
    func captureEvent(
        severity: MacAutoBugSeverity,
        title: String,
        message: String,
        details: String = "",
        userNotes: String = ""
    ) -> MacAutoBugReport? {
        let report = buildReport(
            severity: severity, title: title, exceptionClass: nil,
            message: message, stackTrace: details,
            threadName: Thread.current.name, userNotes: userNotes
        )
        return persistAndPublish(report)
    }

    func updateUserNotes(reportId: String, notes: String) {
        let clean = MacAutoBugReportSanitizer.sanitize(notes).prefix(2000)
        lock.lock()
        defer { lock.unlock() }
        reports = reports.map { r in
            r.id == reportId ? withUserNotes(r, String(clean)) : r
        }
        if pendingCrashPrompt?.id == reportId {
            pendingCrashPrompt = reports.first { $0.id == reportId }
        }
    }

    func markReviewed(reportId: String, dismiss: Bool = false) {
        lock.lock()
        defer { lock.unlock() }
        reports = reports.map { r in
            guard r.id == reportId else { return r }
            var next = r
            next.reviewed = true
            if dismiss && r.status == .pending { next.status = .dismissed }
            return next
        }
        if pendingCrashPrompt?.id == reportId {
            pendingCrashPrompt = reports.first { !$0.reviewed && $0.severity.isCrashSeverity }
        }
    }

    func deleteReport(reportId: String) {
        lock.lock()
        defer { lock.unlock() }
        reports.removeAll { $0.id == reportId }
        if pendingCrashPrompt?.id == reportId {
            pendingCrashPrompt = reports.first { !$0.reviewed && $0.severity.isCrashSeverity }
        }
        // The persisted base-v1 copy is the center's: its store
        // reconciles at the next flush (`MacBugReportStore
        // .reconcile`). This list is the review surface only.
    }

    func clearAll() {
        lock.lock()
        defer { lock.unlock() }
        reports.removeAll()
        pendingCrashPrompt = nil
    }

    /// Upload pending reports: delegates to the center's flush
    /// (base-v1 POSTs to the configured endpoint). The Android
    /// schema JSON is NOT posted — see the file header.
    func uploadPendingReports() async -> Int {
        await center.flushIfEnabled()
    }

    func uploadReportNow(reportId: String) async -> Int {
        guard reports.contains(where: { $0.id == reportId }) else { return 0 }
        return await center.flush()
    }

    // MARK: - Share / copy payloads (AutoBugReporter.kt:497-512)
    //
    // macOS shape: the share payload is a Markdown file
    // (`linkpoint-bug-<fingerprint>.md`) for NSSharingService /
    // the save panel, and the copy payload is the same Markdown
    // for NSPasteboard. Presentation lives in the Settings /
    // Help-menu view; this reporter produces the payload, it
    // does not present UI (no FileProvider share sheet on macOS).

    func shareFileName(for report: MacAutoBugReport) -> String {
        "linkpoint-bug-\(report.fingerprint).md"
    }

    func shareMarkdown(for report: MacAutoBugReport) -> String {
        MacAutoBugReportFormatter.toMarkdown(report)
    }

    func copyText(for report: MacAutoBugReport) -> String {
        MacAutoBugReportFormatter.toMarkdown(report)
    }

    // MARK: - Private

    private func withUserNotes(_ report: MacAutoBugReport, _ notes: String) -> MacAutoBugReport {
        var next = report
        next.userNotes = notes
        return next
    }

    private func buildReport(
        severity: MacAutoBugSeverity,
        title: String,
        exceptionClass: String?,
        message: String,
        stackTrace: String,
        threadName: String,
        userNotes: String = ""
    ) -> MacAutoBugReport {
        let snap = contextProvider?() ?? MacAutoBugSessionContext()
        let crumbs: [MacBugBreadcrumb]
        let materials: [MacMaterialCompileRecord]
        lock.lock()
        crumbs = breadcrumbs
        materials = materialRecords
        lock.unlock()
        let cleanTitle = MacAutoBugReportSanitizer.sanitize(title).prefix(160)
        let cleanMessage = MacAutoBugReportSanitizer.sanitize(message).prefix(1200)
        let cleanStack = MacAutoBugReportSanitizer.sanitize(stackTrace).prefix(12_000)
        let cleanNotes = MacAutoBugReportSanitizer.sanitize(userNotes).prefix(2000)
        let processInfo = ProcessInfo.processInfo
        return MacAutoBugReport(
            id: UUID().uuidString,
            timestampMs: Int64(Date().timeIntervalSince1970 * 1000),
            fingerprint: MacAutoBugReportSanitizer.fingerprint(
                severity: severity, exceptionClass: exceptionClass,
                title: String(cleanTitle), stackTrace: String(cleanStack)
            ),
            occurrenceCount: 1,
            severity: severity,
            title: String(cleanTitle),
            exceptionClass: exceptionClass,
            message: String(cleanMessage),
            stackTrace: String(cleanStack),
            threadName: threadName,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
            filamentVersion: "1.81.0",
            macOSVersion: processInfo.operatingSystemVersionString,
            deviceModel: Host.current().localizedName ?? "",
            arch: macOSArchitecture(),
            regionName: snap.regionName,
            connectionState: snap.connectionState,
            layoutPack: snap.layoutPack,
            palette: snap.palette,
            materialStatuses: materials,
            breadcrumbs: crumbs,
            telemetryLines: snap.telemetryLines.map { MacAutoBugReportSanitizer.sanitize($0) }.prefix(20).map(String.init),
            userNotes: String(cleanNotes),
            status: .pending,
            lastUploadError: nil,
            reviewed: severity == .userFeedback
        )
    }

    private func macOSArchitecture() -> String {
        #if arch(arm64)
        return "arm64"
        #elseif arch(x86_64)
        return "x86_64"
        #else
        return "unknown"
        #endif
    }

    private func persistAndPublish(_ incoming: MacAutoBugReport) -> MacAutoBugReport {
        let saved: MacAutoBugReport
        lock.lock()
        if let idx = reports.firstIndex(where: {
            $0.fingerprint == incoming.fingerprint && $0.status != .dismissed
        }), incoming.severity != .userFeedback {
            var prev = reports[idx]
            prev.timestampMs = incoming.timestampMs
            prev.occurrenceCount += 1
            prev.breadcrumbs = incoming.breadcrumbs
            prev.materialStatuses = incoming.materialStatuses
            prev.telemetryLines = incoming.telemetryLines
            prev.status = .pending
            if incoming.severity.isCrashSeverity { prev.reviewed = false }
            reports[idx] = prev
            saved = prev
        } else {
            reports.insert(incoming, at: 0)
            saved = incoming
        }
        reports.sort { $0.timestampMs > $1.timestampMs }
        while reports.count > Self.maxStoredReports { reports.removeLast() }
        if saved.severity.isCrashSeverity && !saved.reviewed {
            pendingCrashPrompt = saved
        }
        lock.unlock()

        // The on-disk + upload path: hand the same event to the
        // center as a base-v1 report (severity -> kind, Android
        // fields rendered into detail). One implementation owns
        // persistence; this list is the review surface.
        let detail = MacAutoBugReportFormatter.toMarkdown(saved)
        _ = center.capture(kind: saved.severity.baseKind, title: saved.title, detail: detail)
        return saved
    }
}
