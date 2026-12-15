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

import AppKit
import CryptoKit
import Foundation
import Observation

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
    /// The base-v1 report id for this report's on-disk copy
    /// (the `MacDiagnosticsCenter` queue), set by
    /// `persistAndPublish` once the center has captured it.
    /// The unacknowledged-crash-id file stores THIS id, so the
    /// pending-crash prompt survives a relaunch: the base-v1
    /// store is the only disk truth, and the id file is the
    /// review state. `nil` until the center capture returns
    /// (reports rebuilt from disk carry the base id as `id`).
    /// macOS-only link field — the trunk's `BugReport` has no
    /// such field. Never a secret; never in the Markdown body.
    var baseReportId: String? = nil
}

// MARK: - Sanitizer (BugReportModels.kt:79-131, PR #20 hardening)
//
// PR #20 hardened the trunk sanitizer (merge `474f28cf`):
// capability URLs (`/cap/<token>`, `/caps/<token>`,
// `/CAPS/<token>`), sensitive URL query parameters, XML-RPC /
// LLSD secret elements, JSON/quoted key-value secrets, and
// `Basic` auth joined `Bearer`. The macOS sanitizer mirrors
// the hardened set — the GitHub issue URL and the clipboard
// Markdown are built from sanitized text, and a report
// rebuilt from disk (base-v1 JSON, redacted by the NARROWER
// base redactor) is re-sanitized here before it is shown or
// sent, so the wide rules are the last word on both paths.
// The base redactor (`MacReportRedactor`, Diagnostics.swift)
// still mirrors base's two regexes — the two macOS redactors
// DIFFER, deliberately (cycle-73 divergence 2); do not
// "unify" them without re-checking both call sites.
enum MacAutoBugReportSanitizer {
    /// The trunk's `SECRET_KEYS` (`BugReportModels.kt`,
    /// PR #20): a key-shaped token, optionally prefixed by
    /// word characters, or one of the bare words. The first
    /// alternative carries the prefix class; the bare words
    /// (`pass`, `authorization`, `bearer`, `cookie`,
    /// `set-cookie`, `id0`) do not.
    private static let secretKeys =
        #"[A-Za-z0-9_.\-]*(?:password|passwd|pwd|passphrase|token|secret|api_?key|session_?id|circuit_?code|seed_?capability|cap_?url|mfa_?hash)|pass|authorization|bearer|cookie|set-cookie|id0"#
    private static let secretParamPattern =
        #"(?i)(?:(["'])("# + secretKeys + #")\1|\b("# + secretKeys + #")\b)\s*[:=]\s*(?!\[REDACTED|"\[REDACTED|'\[REDACTED)("[^"]*"|'[^']*'|[^\s,;&}<>)\]]+)"#
    private static let capabilityUrlPattern =
        #"(?i)https?://[^\s"'<>)\],;]+/(?:caps|cap)(?:/[^\s"'<>)\],;]*)?(?=[?#\s"'<>)\],;]|$)"#
    private static let urlQuerySecretPattern =
        #"(?i)([?&](?:"# + secretKeys + #")=)(?!\[REDACTED)[^&\s"'<>)\],;]+"#
    private static let xmlLlsdSecretPattern =
        #"(?is)(<(?:name|key)>\s*(?:"# + secretKeys + #")\s*</(?:name|key)>\s*(?:<value>\s*)?<(?:string|uuid|uri|binary)>)(?!\[REDACTED)[^<]*(</(?:string|uuid|uri|binary)>)"#
    private static let bearerBasicPattern = #"(?i)\b(Bearer|Basic)\s+(?!\[REDACTED)[A-Za-z0-9._\-+/=]{6,}"#
    private static let emailPattern = #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#
    private static let urlCredsPattern = #"(https?://)(?!\[REDACTED\]:)([^:@/\s]+):([^@/\s]+)@"#
    private static let ipv4Pattern = #"\b(?:\d{1,3}\.){3}\d{1,3}\b"#

    static func sanitize(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        var out = text
        out = replacing(out, pattern: urlCredsPattern, template: "$1[REDACTED]:[REDACTED]@")
        out = replacing(out, pattern: capabilityUrlPattern, template: "[REDACTED_CAP_URL]")
        out = replacing(out, pattern: urlQuerySecretPattern, template: "$1[REDACTED]")
        out = replacing(out, pattern: xmlLlsdSecretPattern, template: "$1[REDACTED]$2")
        out = replacingSecretParams(out)
        out = replacing(out, pattern: bearerBasicPattern, template: "$1 [REDACTED]")
        out = replacing(out, pattern: emailPattern, template: "[REDACTED_EMAIL]")
        out = replacingIPv4(out)
        return out
    }

    /// Sanitize every string and diagnostic collection field
    /// of a report (`BugReportSanitizer.sanitizeReport`, PR
    /// #20), with the trunk's field caps. Applied at BUILD
    /// time and again at FORMAT time, so a report rebuilt
    /// from disk is never shown or sent unsanitized.
    static func sanitizeReport(_ report: MacAutoBugReport) -> MacAutoBugReport {
        var clean = report
        clean.title = String(sanitize(report.title).prefix(160))
        clean.exceptionClass = report.exceptionClass.map { String(sanitize($0).prefix(160)) }
        clean.message = String(sanitize(report.message).prefix(1_200))
        clean.stackTrace = String(sanitize(report.stackTrace).prefix(64_000))
        clean.threadName = String(sanitize(report.threadName).prefix(120))
        clean.appVersion = String(sanitize(report.appVersion).prefix(80))
        clean.filamentVersion = String(sanitize(report.filamentVersion).prefix(40))
        clean.macOSVersion = String(sanitize(report.macOSVersion).prefix(80))
        clean.deviceModel = String(sanitize(report.deviceModel).prefix(120))
        clean.arch = String(sanitize(report.arch).prefix(60))
        clean.regionName = String(sanitize(report.regionName).prefix(120))
        clean.connectionState = String(sanitize(report.connectionState).prefix(60))
        clean.layoutPack = String(sanitize(report.layoutPack).prefix(60))
        clean.palette = String(sanitize(report.palette).prefix(60))
        clean.materialStatuses = report.materialStatuses.map { m in
            var next = m
            next.name = String(sanitize(m.name).prefix(80))
            next.source = String(sanitize(m.source).prefix(80))
            next.error = m.error.map { String(sanitize($0).prefix(240)) }
            return next
        }
        clean.breadcrumbs = report.breadcrumbs.map { b in
            var next = b
            next.category = String(sanitize(b.category).prefix(40))
            next.message = String(sanitize(b.message).prefix(240))
            return next
        }
        clean.telemetryLines = report.telemetryLines.map { String(sanitize($0).prefix(240)) }
        clean.userNotes = String(sanitize(report.userNotes).prefix(2_000))
        clean.lastUploadError = report.lastUploadError.map { String(sanitize($0).prefix(240)) }
        return clean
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

    /// The secret key-value replacement (`BugReportModels.kt`,
    /// PR #20): a fixed template cannot express it, because
    /// the quoted form keeps its quotes and its key
    /// (`"password": "[REDACTED]"`) while the bare form
    /// rewrites to `key=[REDACTED]`. Walk matches
    /// back-to-front so earlier ranges stay valid. Groups:
    /// 1 = quote, 2 = key (quoted form), 3 = key (bare form),
    /// 4 = value.
    private static func replacingSecretParams(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: secretParamPattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        var out = text
        for match in regex.matches(in: text, range: range).reversed() {
            guard let matchRange = Range(match.range, in: out) else { continue }
            let quote = match.range(at: 1).location != NSNotFound ? (text as NSString).substring(with: match.range(at: 1)) : ""
            var key = ""
            if match.range(at: 2).location != NSNotFound {
                key = (text as NSString).substring(with: match.range(at: 2))
            } else if match.range(at: 3).location != NSNotFound {
                key = (text as NSString).substring(with: match.range(at: 3))
            }
            if key.isEmpty { key = "secret" }
            let replacement: String
            if !quote.isEmpty {
                replacement = "\(quote)\(key)\(quote): \"[REDACTED]\""
            } else {
                replacement = "\(key)=[REDACTED]"
            }
            out.replaceSubrange(matchRange, with: replacement)
        }
        return out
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
        guard let data = try? encoder.encode(MacAutoBugReportSanitizer.sanitizeReport(report)) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    static func fromJson(_ raw: String) -> MacAutoBugReport? {
        try? JSONDecoder().decode(MacAutoBugReport.self, from: Data(raw.utf8))
    }

    static func toMarkdown(_ report: MacAutoBugReport) -> String {
        // Sanitize at format time too (PR #20): a report
        // rebuilt from disk was redacted by the narrower base
        // redactor, so the wide rules run again here before
        // anything is shown, copied, or sent.
        let report = MacAutoBugReportSanitizer.sanitizeReport(report)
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
//   `markReviewed` / `dismissCrashPrompt` / `reopenCrashPrompt` /
//   `deleteReport` / `clearAll` / the pending-crash prompt /
//   endpoint validation / share + copy / GitHub send — the
//   trunk's public surface, translated.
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
//
// @Observable with a version clock (batch 19, c637): the locked `reports` /
// `pendingCrashPrompt` storage stays the single source of
// truth (the crash path must never wait on the main thread),
// and every mutation bumps `stateVersion` on the main queue
// so SwiftUI re-reads the plain properties. Views observe the
// object and read `reports` / `pendingCrashPrompt` fresh on
// each render — there is no second copy of the state.
@Observable
final class MacAutoBugReporter {
    static let maxBreadcrumbs = 60
    static let maxStoredReports = 50

    /// Bumped (on the main queue) after every mutation, so
    /// SwiftUI views observing this reporter re-render.
    private(set) var stateVersion = 0

    private func bump() {
        if Thread.isMainThread {
            stateVersion += 1
        } else {
            DispatchQueue.main.async { self.stateVersion += 1 }
        }
    }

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

    @ObservationIgnored private let center: MacDiagnosticsCenter
    @ObservationIgnored private let lock = NSLock()
    @ObservationIgnored private var breadcrumbs: [MacBugBreadcrumb] = []
    @ObservationIgnored private var materialRecords: [MacMaterialCompileRecord] = []
    private(set) var reports: [MacAutoBugReport] = []
    private(set) var pendingCrashPrompt: MacAutoBugReport?

    /// Set once the session exists; supplies the live context
    /// each capture attaches.
    @ObservationIgnored var contextProvider: (() -> MacAutoBugSessionContext)?

    /// Capture on/off + auto-upload, from the existing diagnostics
    /// settings (the center already owns the toggles; this
    /// reporter reads them, it does not add a second settings
    /// store). A USER_FEEDBACK capture always runs, as on the trunk.
    var autoCaptureEnabled: Bool { true }

    init(center: MacDiagnosticsCenter) {
        self.center = center
        // Relaunch restore (PR #20): a crash captured by the
        // previous run wrote its base-v1 report to the store
        // AND its id to the unacknowledged-crash-id file before
        // the process died. Rebuild the pending prompt from
        // those two files, so the login screen shows the popup
        // on the next launch — without this the prompt could
        // never appear, because the in-memory list dies with
        // the crashed process. A stale id (report file gone)
        // clears the file and shows nothing.
        restorePendingCrashFromStore()
    }

    func recordBreadcrumb(category: String, message: String) {
        let clean = MacAutoBugReportSanitizer.sanitize(message).prefix(240)
        lock.lock()
        defer { lock.unlock() }
        // Cycle 427 (Android e2584fd5 B, #50): suppress
        // consecutive duplicates so a repeating state emission
        // (e.g. "Entered region X" on every ~1 s position sync)
        // cannot flood the ring and evict crash diagnostics.
        if let last = breadcrumbs.last,
           last.category == category, last.message == String(clean) {
            return
        }
        if breadcrumbs.count >= Self.maxBreadcrumbs { breadcrumbs.removeFirst() }
        breadcrumbs.append(MacBugBreadcrumb(
            timestampMs: Int64(Date().timeIntervalSince1970 * 1000),
            category: category,
            message: String(clean)
        ))
    }

    /// Recent breadcrumbs (mirror cycle 447, Android
    /// `recentBreadcrumbs`): last N under the same lock,
    /// limit clamped 1...60, default 30.
    func recentBreadcrumbs(limit: Int = MacAutoBug447.defaultRecentLimit)
        -> [MacBugBreadcrumb] {
        lock.lock()
        defer { lock.unlock() }
        return MacAutoBug447.recent(breadcrumbs, limit: limit)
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
        threadName: String = Thread.current.name ?? "",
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
            threadName: Thread.current.name ?? "", userNotes: userNotes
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
        bump()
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
            pendingCrashPrompt = selectPendingCrash(reports, preferredId: nil)
            syncUnacknowledgedCrashIdLocked()
        }
        bump()
    }

    /// Dismisses the post-crash popup on the login screen and
    /// synchronously marks unacknowledged crash prompts as
    /// reviewed/dismissed so the dialog does not reappear on
    /// subsequent launches (`AutoBugReporter.kt`,
    /// `dismissCrashPrompt`, PR #20). Unlike `markReviewed`,
    /// this dismisses ALL unacknowledged crashes, not just the
    /// one shown — the popup is one prompt for the run's crash,
    /// and "Not now" means "not now for this crash", full stop.
    /// The persisted id file is cleared, so a relaunch shows
    /// nothing. The queued base-v1 report is NOT deleted: the
    /// prompt dismissal is about the popup, not the evidence —
    /// the report still flushes to Tinker on the next flush
    /// (the same rule as the settings toggle: evidence is
    /// never dropped by a prompt action).
    func dismissCrashPrompt(reportId: String? = nil) {
        let targetId = reportId ?? pendingCrashPrompt?.id
        lock.lock()
        defer { lock.unlock() }
        reports = reports.map { r in
            if r.id == targetId || isUnacknowledgedCrash(r) {
                var next = r
                next.reviewed = true
                if next.status == .pending { next.status = .dismissed }
                return next
            }
            return r
        }
        pendingCrashPrompt = nil
        center.clearUnacknowledgedCrashId()
        bump()
    }

    /// Reopens a dismissed crash prompt
    /// (`AutoBugReporter.kt`, `reopenCrashPrompt`, PR #20): the
    /// report goes back to PENDING + unreviewed and becomes
    /// the pending prompt, and the id file is rewritten so the
    /// popup survives a relaunch too. The login screen's
    /// "Details" path and the diagnostics list use this.
    func reopenCrashPrompt(reportId: String) {
        lock.lock()
        defer { lock.unlock() }
        guard let target = reports.first(where: { $0.id == reportId }) else { return }
        let reopenedStatus: MacAutoBugReportStatus = target.status == .dismissed ? .pending : target.status
        var reopened = target
        reopened.reviewed = false
        reopened.status = reopenedStatus
        reports = reports.map { $0.id == reopened.id ? reopened : $0 }
        pendingCrashPrompt = reopened
        syncUnacknowledgedCrashIdLocked()
        bump()
    }

    func deleteReport(reportId: String) {
        lock.lock()
        defer { lock.unlock() }
        reports.removeAll { $0.id == reportId }
        if pendingCrashPrompt?.id == reportId {
            pendingCrashPrompt = selectPendingCrash(
                reports, preferredId: center.store.loadUnacknowledgedCrashId())
            syncUnacknowledgedCrashIdLocked()
        }
        // The persisted base-v1 copy is the center's: its store
        // reconciles at the next flush (`MacBugReportStore
        // .reconcile`). This list is the review surface only.
        bump()
    }

    func clearAll() {
        lock.lock()
        defer { lock.unlock() }
        reports.removeAll()
        pendingCrashPrompt = nil
        center.clearUnacknowledgedCrashId()
        bump()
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

    // MARK: - GitHub Send flow (AutoBugReporter.kt, PR #20)
    //
    // macOS shape: the full sanitized Markdown goes to
    // NSPasteboard FIRST (so the report is in the user's
    // hands even if the browser never opens), then the
    // pre-filled issue URL opens in the default browser via
    // NSWorkspace. If the browser open fails, the caller is
    // told (`launched == false`) and the clipboard copy is
    // the fallback.
    //
    // DELIBERATE macOS deviation (recorded, not hidden): the
    // trunk marks the report SENT once the payload was built
    // and the launch attempted, because its share-sheet
    // fallback fires when the browser fails. macOS has no
    // automatic share fallback from the reporter, so a failed
    // browser open leaves the report PENDING and the popup in
    // place — claiming SENT for a report that never left the
    // machine would be false. The popup then says the full
    // report is on the clipboard and offers a retry. On a
    // successful open the report is marked SENT + reviewed
    // and the prompt cleared, exactly as on the trunk.
    //
    // The issue targets `Kaleaon/linkpoint-mac` (this repo) —
    // see `MacGitHubBugReportBuilder`. No token, no API call:
    // the pre-filled `issues/new` URL is a plain browser open
    // and the user files the issue from their own GitHub
    // session. Nothing secret is in the URL: the payload is
    // built from the sanitized report only.

    /// Builds a sanitized, URL-encoded GitHub new-issue
    /// payload for this repo, copies the full sanitized
    /// Markdown report to the clipboard, opens the browser,
    /// and — on a successful open — marks the crash
    /// acknowledged so the popup will not repeat. Returns the
    /// payload and whether the browser open succeeded.
    @discardableResult
    func sendBugReportToGitHub(
        report: MacAutoBugReport,
        additionalNotes: String = ""
    ) -> (payload: MacGitHubIssuePayload, launched: Bool) {
        if !additionalNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            updateUserNotes(reportId: report.id, notes: additionalNotes)
        }
        let latest: MacAutoBugReport = {
            lock.lock()
            defer { lock.unlock() }
            return reports.first { $0.id == report.id } ?? report
        }()
        let payload = MacGitHubBugReportBuilder.build(
            report: latest, additionalNotes: additionalNotes)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(payload.fullMarkdown, forType: .string)
        var launched = false
        if let url = URL(string: payload.issueUrl) {
            launched = NSWorkspace.shared.open(url)
        }
        guard launched else {
            // The browser did not open: the report stays
            // PENDING and the popup stays up (see the note
            // above). The clipboard already holds the full
            // report, so the user can file it manually.
            bump()
            return (payload, false)
        }

        lock.lock()
        defer { lock.unlock() }
        let exists = reports.contains { $0.id == latest.id }
        if exists {
            reports = reports.map { r in
                if r.id == latest.id {
                    var next = r
                    next.status = .sent
                    next.reviewed = true
                    next.lastUploadError = nil
                    return next
                } else if isUnacknowledgedCrash(r) {
                    var next = r
                    next.reviewed = true
                    return next
                }
                return r
            }
        } else {
            var saved = latest
            saved.status = .sent
            saved.reviewed = true
            saved.lastUploadError = nil
            reports.insert(saved, at: 0)
        }
        pendingCrashPrompt = nil
        center.clearUnacknowledgedCrashId()
        bump()
        return (payload, true)
    }

    /// Convenience helper for a manual "Send bug report"
    /// submission (`AutoBugReporter.kt`,
    /// `createAndSendManualBugReportToGitHub`, PR #20):
    /// creates a sanitized USER_FEEDBACK report with live
    /// session/device diagnostics and opens it as a
    /// pre-filled GitHub issue. The Settings BUG REPORTS pane
    /// calls this from its "Send via GitHub" button.
    @discardableResult
    func createAndSendManualBugReportToGitHub(
        summary: String,
        notes: String
    ) -> (payload: MacGitHubIssuePayload, launched: Bool) {
        let appVersion = MacVersionPolicy.marketingVersion()
        let cleanSummary = summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Bug report from Linkpoint \(appVersion)"
            : summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let created = captureEvent(
            severity: .userFeedback,
            title: cleanSummary,
            message: cleanNotes.isEmpty ? cleanSummary : cleanNotes,
            userNotes: cleanNotes
        ) ?? buildReport(
            severity: .userFeedback,
            title: cleanSummary,
            exceptionClass: nil,
            message: cleanNotes.isEmpty ? cleanSummary : cleanNotes,
            stackTrace: "",
            threadName: Thread.current.name ?? ""
        )
        return sendBugReportToGitHub(report: created, additionalNotes: cleanNotes)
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
        // PR #20: the trunk sanitizes the exception class too,
        // caps the stack trace at 64_000 (was 12_000), and
        // blanks a missing thread name to "—". The fingerprint
        // is computed from the SANITIZED title/stack, as on
        // the trunk. The whole report is re-sanitized by
        // `sanitizeReport` on the way out, so a field added
        // later cannot leak either.
        let cleanTitle = MacAutoBugReportSanitizer.sanitize(title).prefix(160)
        let cleanException = exceptionClass.map { String(MacAutoBugReportSanitizer.sanitize($0).prefix(160)) }
        let cleanStack = MacAutoBugReportSanitizer.sanitize(stackTrace).prefix(64_000)
        let processInfo = ProcessInfo.processInfo
        let rawReport = MacAutoBugReport(
            id: UUID().uuidString,
            timestampMs: Int64(Date().timeIntervalSince1970 * 1000),
            fingerprint: MacAutoBugReportSanitizer.fingerprint(
                severity: severity, exceptionClass: cleanException,
                title: String(cleanTitle), stackTrace: String(cleanStack)
            ),
            occurrenceCount: 1,
            severity: severity,
            title: title,
            exceptionClass: exceptionClass,
            message: message,
            stackTrace: stackTrace,
            threadName: threadName.isEmpty ? "—" : threadName,
            appVersion: MacVersionPolicy.marketingVersion(),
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
            userNotes: userNotes,
            status: .pending,
            lastUploadError: nil,
            reviewed: severity == .userFeedback
        )
        return MacAutoBugReportSanitizer.sanitizeReport(rawReport)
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
        var saved: MacAutoBugReport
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
        if isUnacknowledgedCrash(saved) {
            pendingCrashPrompt = saved
        }
        lock.unlock()

        // The on-disk + upload path: hand the same event to the
        // center as a base-v1 report (severity -> kind, Android
        // fields rendered into detail). One implementation owns
        // persistence; this list is the review surface. The
        // center returns the base-v1 id — record it on the
        // report, so the unacknowledged-crash-id file can point
        // at the on-disk copy and the popup survives a relaunch.
        // For a crash severity the center writes the id file
        // itself, synchronously, inside `captureSync`.
        let detail = MacAutoBugReportFormatter.toMarkdown(saved)
        let baseId = center.capture(kind: saved.severity.baseKind, title: saved.title, detail: detail)
        lock.lock()
        if let idx = reports.firstIndex(where: { $0.id == saved.id }) {
            reports[idx].baseReportId = baseId
            saved.baseReportId = baseId
        }
        lock.unlock()
        bump()
        return saved
    }

    // MARK: - Pending-crash selection + relaunch restore (PR #20)

    /// The trunk's `isUnacknowledgedCrash`
    /// (`AutoBugReporter.kt`, PR #20): a crash severity that
    /// has not been reviewed and is neither dismissed nor sent.
    private func isUnacknowledgedCrash(_ report: MacAutoBugReport) -> Bool {
        report.severity.isCrashSeverity
            && !report.reviewed
            && report.status != .dismissed
            && report.status != .sent
    }

    /// The trunk's `selectPendingCrash`
    /// (`AutoBugReporter.kt`, PR #20): the preferred id
    /// first (the persisted unacknowledged-crash-id), else
    /// the newest unacknowledged crash.
    private func selectPendingCrash(_ reports: [MacAutoBugReport], preferredId: String?) -> MacAutoBugReport? {
        if let preferredId, !preferredId.isEmpty {
            if let found = reports.first(where: { ($0.baseReportId ?? $0.id) == preferredId && isUnacknowledgedCrash($0) }) {
                return found
            }
        }
        return reports.first { isUnacknowledgedCrash($0) }
    }

    /// Write the pending prompt's base-v1 id to the
    /// unacknowledged-crash-id file (or clear the file when
    /// there is no pending prompt). Call ONLY with `lock`
    /// held. The file IS the review state: its presence is
    /// what makes the popup reappear on the next launch.
    private func syncUnacknowledgedCrashIdLocked() {
        if let pending = pendingCrashPrompt {
            center.setUnacknowledgedCrashId(pending.baseReportId ?? pending.id)
        } else {
            center.clearUnacknowledgedCrashId()
        }
    }

    /// Relaunch restore: read the unacknowledged-crash-id
    /// file, find that report in the center's store, and
    /// rebuild the pending prompt from the base-v1 JSON.
    /// The rebuilt report's `id` IS the base-v1 id (the two
    /// namespaces unify for a crash that came through the
    /// center's crash handler — the only path that writes the
    /// id file from a dying process). A stale id (the report
    /// file is gone) clears the file and shows nothing.
    private func restorePendingCrashFromStore() {
        guard let unacknowledgedId = center.store.loadUnacknowledgedCrashId(),
              !unacknowledgedId.isEmpty else { return }
        let stored = center.store.load()
        guard let json = stored.first(where: {
            (try? MacBugReportJson.decode($0).id) == unacknowledgedId
        }), let base = try? MacBugReportJson.decode(json),
              base.kind == .crash else {
            center.clearUnacknowledgedCrashId()
            return
        }
        let rebuilt = reportFromBaseReport(base)
        lock.lock()
        reports.insert(rebuilt, at: 0)
        pendingCrashPrompt = rebuilt
        lock.unlock()
    }

    /// Rebuild an Android-schema report from a base-v1 crash
    /// report. Field mapping: `epochMs` -> `timestampMs`,
    /// kind CRASH -> FATAL_CRASH, `detail` (message + stack,
    /// already redacted by the base redactor) -> `message` +
    /// `stackTrace`, `logTail` -> `telemetryLines`, context
    /// `region` -> `regionName`. The fingerprint is
    /// recomputed from the sanitized title/detail (the Swift
    /// frame fallback applies — see the sanitizer note). The
    /// rebuilt report is re-sanitized by the wide sanitizer
    /// at format time, so the base redactor's narrower rules
    /// are never the last word on what is shown or sent.
    private func reportFromBaseReport(_ base: MacBugReport) -> MacAutoBugReport {
        let detail = base.detail
        let region = base.context["region"] ?? "—"
        let rawReport = MacAutoBugReport(
            id: base.id,
            timestampMs: base.epochMs,
            fingerprint: MacAutoBugReportSanitizer.fingerprint(
                severity: .fatalCrash, exceptionClass: nil,
                title: base.title, stackTrace: detail
            ),
            occurrenceCount: 1,
            severity: .fatalCrash,
            title: base.title,
            exceptionClass: nil,
            message: String(detail.prefix(1_200)),
            stackTrace: detail,
            threadName: "—",
            appVersion: base.appVersion,
            filamentVersion: "1.81.0",
            macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            deviceModel: Host.current().localizedName ?? "",
            arch: macOSArchitecture(),
            regionName: region,
            connectionState: "DISCONNECTED",
            layoutPack: "—",
            palette: "—",
            materialStatuses: [],
            breadcrumbs: [],
            telemetryLines: Array(base.logTail.prefix(20)),
            userNotes: "",
            status: .pending,
            lastUploadError: nil,
            reviewed: false,
            baseReportId: base.id
        )
        return MacAutoBugReportSanitizer.sanitizeReport(rawReport)
    }
}

// MARK: - Mirror cycle 427 (macOS): region breadcrumb dedupe (Android e2584fd5 B, #50)
//
// Android: region breadcrumbs distinct on (handle, name) —
// RegionInfo.position is a FloatArray (reference equality), so
// every ~1 s position sync re-emitted an "unequal" region and
// flooded the ring. The macOS session feed applies this gate
// before recordBreadcrumb; the consecutive-duplicate guard in
// recordBreadcrumb above is the second line of defence, exactly
// as Android layered distinctUntilChanged + AutoBugReporter
// dedupe. Blank/absent names never breadcrumb (Android
// takeIf { isNotBlank }) but still update the distinct key, so
// re-entering the same named region after a blank one records.

struct MacRegionBreadcrumbGate427 {
    private var lastHandle: UInt64?
    private var lastName: String?
    private var hasSeen = false

    /// Returns the region name to breadcrumb, or nil to skip.
    mutating func breadcrumbName(handle: UInt64?, name: String?) -> String? {
        if hasSeen, handle == lastHandle, name == lastName {
            return nil
        }
        hasSeen = true
        lastHandle = handle
        lastName = name
        guard let name, !name.trimmingCharacters(
            in: .whitespacesAndNewlines).isEmpty else { return nil }
        return name
    }
}

enum MacBreadcrumb427TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        var gate = MacRegionBreadcrumbGate427()
        check("firstRegion", gate.breadcrumbName(
            handle: 1, name: "Ahern") == "Ahern")
        check("positionSyncSuppressed", gate.breadcrumbName(
            handle: 1, name: "Ahern") == nil)
        check("regionChange", gate.breadcrumbName(
            handle: 2, name: "Ahern") == "Ahern")
        check("nameChange", gate.breadcrumbName(
            handle: 2, name: "Beta") == "Beta")
        check("blankSkipped", gate.breadcrumbName(
            handle: 3, name: "  ") == nil)
        check("nilSkipped", gate.breadcrumbName(
            handle: nil, name: nil) == nil)
        check("reenterAfterNil", gate.breadcrumbName(
            handle: 2, name: "Beta") == "Beta")
        return failures
    }
}
