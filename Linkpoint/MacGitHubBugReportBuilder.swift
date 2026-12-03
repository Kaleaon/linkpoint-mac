// Linkpoint for macOS — the GitHub "Send bug report" issue builder (mirror cycle 84, PR #20).
//
// The macOS mirror of the trunk core's `GitHubBugReportBuilder`
// (`BugReportModels.kt`, added by Android PR #20, merge
// `474f28cf8bf8b2d7f3ad2e35f20d81b4ebbe272a`, first parent
// `d24b2cb3`, Dec 2, 2026, 20:29 CST), translated to macOS
// parameters. The builder is a PURE function over
// `MacAutoBugReport`: sanitize, render a pre-filled issue body,
// percent-encode it into a `github.com/.../issues/new` URL,
// and shrink the stack trace (binary search, never splitting
// a code fence) so the encoded URL fits the budget.
//
// macOS parameters — the TRANSLATION, never a copy:
//   * The issue targets THIS repo, `Kaleaon/linkpoint-mac`.
//     The trunk targets `Kaleaon/Linkpoint-Android`; a macOS
//     crash filed against the Android repo would be misrouted
//     and the repo rule ("each model gets its own repo") would
//     be broken by the report itself. The URL shape, the
//     encoding, the truncation ladder, and the body sections
//     are the trunk's; the owner/repo and the Device line are
//     macOS.
//   * The Device line reads "macOS <version> (`<arch>`)" —
//     there is no Android version or ABI on this platform.
//   * Encoding is RFC 3986 percent-encoding done by hand over
//     UTF-8 bytes (unreserved `A-Z a-z 0-9 - _ . ~` pass
//     through; everything else is `%XX`). The trunk uses
//     `URLEncoder` with `+` rewritten to `%20`; the Swift
//     `addingPercentEncoding` sets do not match that rule
//     exactly, so the encoder is written out — and the vectors
//     script (cycle74-macos-vectors.py, Part L) mirrors it
//     byte-for-byte in Python.
//   * `safeSlice` slices by Swift `Character` (a grapheme
//     cluster is never split). The trunk's surrogate-pair
//     care is a UTF-16 concern and has no Swift equivalent.
//
// The builder NEVER touches the network, the clipboard, or
// the disk: it returns a `MacGitHubIssuePayload` and the
// caller (`MacAutoBugReporter.sendBugReportToGitHub`) does the
// clipboard copy + browser open. `fullMarkdown` is the FULL
// sanitized report for the clipboard — the URL body may be
// truncated, the clipboard never is.
//
// Base follow-up (recorded, not landed here): the trunk's
// builder lives in the SHARED core (`BugReportModels.kt`);
// the base has no such builder yet. When the base lands one,
// this file delegates to it and shrinks to the macOS-only
// seams (the repo URL + the Device line). See
// `docs/DIAGNOSTICS-POPUP-MACOS.md` (base follow-ups).

import Foundation

/// The built GitHub issue: the URL to open, the rendered
/// title/body, the full Markdown for the clipboard, and
/// whether the URL body was truncated to fit the budget.
struct MacGitHubIssuePayload: Equatable {
    var issueUrl: String
    var title: String
    var body: String
    var fullMarkdown: String
    var isTruncated: Bool
}

/// Builds pre-filled GitHub issue URLs against
/// `Kaleaon/linkpoint-mac` with strict sanitization, RFC 3986
/// percent-encoding, and safe encoded-URL truncation so the
/// browser and GitHub's `issues/new` router never reject long
/// stack traces with HTTP 414. (Trunk:
/// `GitHubBugReportBuilder`, `BugReportModels.kt`.)
enum MacGitHubBugReportBuilder {
    static let gitHubOwnerRepo = "Kaleaon/linkpoint-mac"
    static let gitHubIssuesNewUrl = "https://github.com/Kaleaon/linkpoint-mac/issues/new"
    static let defaultMaxEncodedUrlLength = 6_500

    private static let stackTruncationNote =
        "… [Stack trace truncated to fit GitHub URL limit — full sanitized report copied to clipboard]"
    private static let bodyTruncationNote =
        "\n\n… [Report truncated to fit GitHub URL limit — full sanitized report copied to clipboard]"

    /// RFC 3986 percent-encoding of one query component: the
    /// trunk's `URLEncoder` output with `+` rewritten to
    /// `%20`, i.e. spaces are `%20`, never `+`.
    static func encodeQueryComponent(_ raw: String) -> String {
        var out = ""
        out.reserveCapacity(raw.utf8.count)
        for byte in raw.utf8 {
            switch byte {
            case 0x41...0x5A, 0x61...0x7A, 0x30...0x39, // A-Z a-z 0-9
                 0x2D, 0x5F, 0x2E, 0x7E: // - _ . ~
                out.append(Character(UnicodeScalar(byte)))
            default:
                out.append(String(format: "%%%02X", byte))
            }
        }
        return out
    }

    static func composeIssueUrl(title: String, body: String) -> String {
        "\(gitHubIssuesNewUrl)?title=\(encodeQueryComponent(title))&body=\(encodeQueryComponent(body))"
    }

    static func build(
        report: MacAutoBugReport,
        additionalNotes: String = "",
        maxEncodedUrlLength: Int = defaultMaxEncodedUrlLength
    ) -> MacGitHubIssuePayload {
        let safeBudget = max(maxEncodedUrlLength, 320)
        let merged: MacAutoBugReport = {
            guard !additionalNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return report }
            var next = report
            next.userNotes = additionalNotes.trimmingCharacters(in: .whitespacesAndNewlines)
            return next
        }()
        let clean = MacAutoBugReportSanitizer.sanitizeReport(merged)
        let rawSummary = clean.title.isEmpty ? (clean.exceptionClass ?? "Bug report") : clean.title
        let issueTitle = safeSlice("[\(clean.severity.label)] \(rawSummary)", 110)
        let fullMarkdown = MacAutoBugReportFormatter.toMarkdown(clean)

        let fullBody = renderIssueBody(
            report: clean,
            stackSlice: clean.stackTrace,
            stackTruncated: false,
            includeBreadcrumbs: true
        )
        let fullUrl = composeIssueUrl(title: issueTitle, body: fullBody)
        if fullUrl.count <= safeBudget {
            return MacGitHubIssuePayload(
                issueUrl: fullUrl,
                title: issueTitle,
                body: fullBody,
                fullMarkdown: fullMarkdown,
                isTruncated: false
            )
        }

        // First drop breadcrumbs to preserve as much stack trace as possible.
        let noCrumbsFullStack = renderIssueBody(
            report: clean,
            stackSlice: clean.stackTrace,
            stackTruncated: false,
            includeBreadcrumbs: false
        )
        let noCrumbsUrl = composeIssueUrl(title: issueTitle, body: noCrumbsFullStack)
        if noCrumbsUrl.count <= safeBudget {
            return MacGitHubIssuePayload(
                issueUrl: noCrumbsUrl,
                title: issueTitle,
                body: noCrumbsFullStack,
                fullMarkdown: fullMarkdown,
                isTruncated: !clean.breadcrumbs.isEmpty
            )
        }

        // Binary-search stack trace length so the final percent-encoded URL fits strictly within safeBudget.
        if !clean.stackTrace.isEmpty {
            let emptyStackBody = renderIssueBody(
                report: clean,
                stackSlice: "",
                stackTruncated: true,
                includeBreadcrumbs: false
            )
            if composeIssueUrl(title: issueTitle, body: emptyStackBody).count <= safeBudget {
                var low = 0
                var high = clean.stackTrace.count
                var bestLen = 0
                while low <= high {
                    let mid = (low + high) / 2
                    let candidateSlice = safeSlice(clean.stackTrace, mid)
                    let candidateBody = renderIssueBody(
                        report: clean,
                        stackSlice: candidateSlice,
                        stackTruncated: true,
                        includeBreadcrumbs: false
                    )
                    if composeIssueUrl(title: issueTitle, body: candidateBody).count <= safeBudget {
                        bestLen = candidateSlice.count
                        low = mid + 1
                    } else {
                        high = mid - 1
                    }
                }
                let rawSlice = safeSlice(clean.stackTrace, bestLen)
                // Prefer ending on a clean stack-frame newline if one is close by.
                let lastNewline = rawSlice.lastIndex(of: "\n")
                let alignedSlice: String
                if let lastNewline, rawSlice.distance(from: rawSlice.startIndex, to: lastNewline) >= max(rawSlice.count - 120, 1) {
                    alignedSlice = String(rawSlice[..<lastNewline])
                } else {
                    alignedSlice = rawSlice
                }
                let truncatedBody = renderIssueBody(
                    report: clean,
                    stackSlice: alignedSlice,
                    stackTruncated: true,
                    includeBreadcrumbs: false
                )
                return MacGitHubIssuePayload(
                    issueUrl: composeIssueUrl(title: issueTitle, body: truncatedBody),
                    title: issueTitle,
                    body: truncatedBody,
                    fullMarkdown: fullMarkdown,
                    isTruncated: true
                )
            }
        }

        // Fallback when metadata/message alone exceeds a very tight budget: binary-search body prefix directly.
        let baseBody = renderIssueBody(
            report: clean,
            stackSlice: "",
            stackTruncated: false,
            includeBreadcrumbs: false
        )
        var low = 0
        var high = baseBody.count
        var bestBody = bodyTruncationNote.trimmingCharacters(in: .whitespacesAndNewlines)
        while low <= high {
            let mid = (low + high) / 2
            let candidate = safeSlice(baseBody, mid) + bodyTruncationNote
            if composeIssueUrl(title: issueTitle, body: candidate).count <= safeBudget {
                bestBody = candidate
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        var finalUrl = composeIssueUrl(title: issueTitle, body: bestBody)
        var finalTitle = issueTitle
        if finalUrl.count > safeBudget {
            finalTitle = safeSlice(issueTitle, 40)
            bestBody = "Sanitized crash report copied to clipboard."
            finalUrl = composeIssueUrl(title: finalTitle, body: bestBody)
        }
        return MacGitHubIssuePayload(
            issueUrl: finalUrl,
            title: finalTitle,
            body: bestBody,
            fullMarkdown: fullMarkdown,
            isTruncated: true
        )
    }

    /// Slice to at most `maxChars` characters. Swift
    /// `Character` slicing never splits a grapheme cluster,
    /// so no surrogate-pair care is needed (unlike the
    /// trunk's UTF-16 `safeSlice`).
    private static func safeSlice(_ text: String, _ maxChars: Int) -> String {
        if maxChars <= 0 || text.isEmpty { return "" }
        if text.count <= maxChars { return text }
        return String(text.prefix(maxChars))
    }

    private static func renderIssueBody(
        report: MacAutoBugReport,
        stackSlice: String,
        stackTruncated: Bool,
        includeBreadcrumbs: Bool
    ) -> String {
        var lines: [String] = []
        lines.append("## Crash / Bug Summary")
        lines.append("- **Severity:** \(report.severity.label)")
        if let exceptionClass = report.exceptionClass, !exceptionClass.isEmpty {
            lines.append("- **Exception:** `\(exceptionClass)` (thread `\(report.threadName.isEmpty ? "—" : report.threadName)`)")
        }
        lines.append("- **Fingerprint:** `\(report.fingerprint)` (occurrences: \(report.occurrenceCount))")
        lines.append("- **Timestamp:** \(Date(timeIntervalSince1970: TimeInterval(report.timestampMs) / 1000))")
        lines.append("")
        lines.append("## Environment")
        lines.append("- **App Version:** \(report.appVersion.isEmpty ? "—" : report.appVersion) (Filament \(report.filamentVersion.isEmpty ? "—" : report.filamentVersion))")
        lines.append("- **Device:** \(report.deviceModel.isEmpty ? "—" : report.deviceModel)")
        lines.append("- **macOS:** \(report.macOSVersion.isEmpty ? "—" : report.macOSVersion) (`\(report.arch.isEmpty ? "—" : report.arch)`)")
        lines.append("- **Session:** \(report.connectionState.isEmpty ? "—" : report.connectionState) · Region `\(report.regionName.isEmpty ? "—" : report.regionName)` · Theme `\(report.layoutPack.isEmpty ? "—" : report.layoutPack)/\(report.palette.isEmpty ? "—" : report.palette)`")
        if !report.userNotes.isEmpty {
            lines.append("")
            lines.append("## User Notes")
            lines.append(report.userNotes)
        }
        lines.append("")
        lines.append("## Error Message")
        lines.append(report.message.isEmpty ? "—" : report.message)
        if !stackSlice.isEmpty || stackTruncated {
            lines.append("")
            lines.append("## Stack Trace")
            lines.append("```text")
            if !stackSlice.isEmpty {
                lines.append(stackSlice.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            if stackTruncated {
                lines.append(stackTruncationNote)
            }
            lines.append("```")
        }
        if includeBreadcrumbs && !report.breadcrumbs.isEmpty {
            lines.append("")
            lines.append("## Recent Breadcrumbs")
            for b in report.breadcrumbs.suffix(10) {
                lines.append("- `\(Date(timeIntervalSince1970: TimeInterval(b.timestampMs) / 1000))` [\(b.category)] \(b.message)")
            }
        }
        lines.append("")
        lines.append("_Sanitized automatically by Linkpoint — passwords, auth tokens, session IDs, and capability URLs redacted._")
        return lines.joined(separator: "\n")
    }
}
