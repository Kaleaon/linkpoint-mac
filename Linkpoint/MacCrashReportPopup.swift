// Linkpoint for macOS — the post-crash "Send bug report" popup (mirror cycle 84, PR #20).
//
// The macOS mirror of the trunk's `CrashDetectedDialog` +
// `LoginCrashPromptLogic` (`BugReportUi.kt` / `LoginScreen.kt`,
// Android PR #20, merge
// `474f28cf8bf8b2d7f3ad2e35f20d81b4ebbe272a`, first parent
// `d24b2cb3`, Dec 2, 2026, 20:29 CST), translated to macOS
// parameters.
//
// macOS parameters — the TRANSLATION, never a copy:
//   * A sheet attached to the login window (the MFA-sheet
//     precedent in `LoginView`), not a full-screen dialog
//     and not a floating panel: 520 pt wide, keyboard-first
//     (Tab order is visual, Return sends, Escape dismisses
//     as "Not now"). No touch targets, no safe areas.
//   * Mounted once, at the app level (`LinkpointApp`, on the
//     main window group), so it shows on the login window AND
//     in-session — the trunk's `Root.kt` mounts the dialog
//     whenever the state is not DISCONNECTED. One mount
//     covers both; there is no second copy on LoginView.
//   * The "Send bug report" button on the login form (below
//     Log In, trunk `LoginScreen.kt`) opens the Settings
//     window's BUG REPORTS pane — the macOS home of the
//     diagnostics surface — via the standard
//     `showSettingsWindow:` action. It does NOT open a
//     diagnostics overlay: macOS has no such overlay.
//   * Share is `NSSharingServicePicker` anchored to the key
//     window (AppKit, from the button action — no
//     representable, no re-presentation hazard). The file
//     shared is the Markdown payload
//     (`linkpoint-bug-<fingerprint>.md`) in the sandbox temp
//     dir; the picker reads it and the OS cleans it up.
//   * Upload sends through the center's flush (the Vercel
//     ingest — not deployed yet, so it queues on-device like
//     everything else; nothing here fakes a delivery).
//
// The decision helper is pure and testable:
// `MacLoginCrashPromptLogic.shouldShowPostCrashPopup` mirrors
// the trunk's `LoginCrashPromptLogic` exactly (pending crash,
// not logging in, no overlay open, crash severity, not
// reviewed, not dismissed/sent).

import AppKit
import SwiftUI

// MARK: - Decision helper (LoginScreen.kt: LoginCrashPromptLogic)

/// Pure decision helper governing when the post-crash GitHub
/// bug report popup should be automatically presented.
/// (Trunk: `LoginCrashPromptLogic.shouldShowPostCrashPopup`.)
enum MacLoginCrashPromptLogic {
    static func shouldShowPostCrashPopup(
        pendingCrash: MacAutoBugReport?,
        isLoginWorking: Bool = false,
        isOverlayOpen: Bool = false
    ) -> Bool {
        guard let crash = pendingCrash else { return false }
        if isLoginWorking || isOverlayOpen { return false }
        guard crash.severity.isCrashSeverity else { return false }
        if crash.reviewed { return false }
        if crash.status == .dismissed || crash.status == .sent { return false }
        return true
    }
}

// MARK: - The popup (BugReportUi.kt: CrashDetectedDialog)

/// The post-crash popup, as a sheet over the login window (and
/// the session window — see the file header). The report is
/// captured at presentation; the notes field edits a local
/// copy that is saved into the report when the user sends,
/// shares, uploads, or copies.
struct MacCrashDetectedView: View {
    let report: MacAutoBugReport
    @ObservedObject var reporter: MacAutoBugReporter

    @State private var notes: String
    @State private var showTrace = false
    @State private var sendStatus = ""

    init(report: MacAutoBugReport, reporter: MacAutoBugReporter) {
        self.report = report
        self.reporter = reporter
        _notes = State(initialValue: report.userNotes)
    }

    /// The GitHub payload for the current notes, so the
    /// truncation notice is honest about what will actually
    /// be sent. Pure — no network, no clipboard.
    private var githubPreview: MacGitHubIssuePayload {
        MacGitHubBugReportBuilder.build(report: report, additionalNotes: notes)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Previous Crash Detected")
                .font(.headline)
            Text("\(report.severity.label) · \(Date(timeIntervalSince1970: TimeInterval(report.timestampMs) / 1000), format: .dateTime)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("Linkpoint crashed during your previous session. Passwords, auth tokens, session IDs, capability URLs, and public IPs were redacted automatically.")
                .font(.body)
            TextField("What were you doing when it crashed? (optional)", text: $notes, axis: .vertical)
                .lineLimit(3...)
                .textFieldStyle(.roundedBorder)
                .help("Your note travels with the report. It is sanitized before it is sent, like everything else.")
            Button(showTrace ? "Hide Sanitized Stack Trace" : "Inspect Sanitized Stack Trace") {
                showTrace.toggle()
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Show the sanitized stack trace that will be sent.")
            if showTrace {
                ScrollView {
                    Text(report.stackTrace.isEmpty ? "No stack trace was captured." : report.stackTrace)
                        .font(.system(.body, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 180)
            }
            if githubPreview.isTruncated {
                Text("Long stack trace will be trimmed to fit GitHub URL limits; the full sanitized report will also be copied to your clipboard automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !sendStatus.isEmpty {
                Text(sendStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button {
                let (_, launched) = reporter.sendBugReportToGitHub(report: report, additionalNotes: notes)
                if !launched {
                    // The report stays PENDING and this popup
                    // stays up (see the reporter note): the
                    // browser did not open, so nothing was
                    // sent — but the full report IS on the
                    // clipboard for a manual filing.
                    sendStatus = "The browser did not open — the full sanitized report is on your clipboard. Paste it into a new issue at github.com/Kaleaon/linkpoint-mac/issues/new, or try Send again."
                }
            } label: {
                Label("Send bug report", systemImage: "ant.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .help("Copy the full sanitized report to the clipboard and open a pre-filled GitHub issue on Kaleaon/linkpoint-mac.")
            HStack(spacing: 8) {
                Button {
                    shareReport()
                    reporter.dismissCrashPrompt(report.id)
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .help("Share the sanitized Markdown report via the system share sheet.")
                Button {
                    Task {
                        _ = await reporter.uploadReportNow(report.id)
                        reporter.dismissCrashPrompt(report.id)
                    }
                } label: {
                    Label("Upload", systemImage: "arrow.up.circle")
                }
                .help("Send the report to Tinker via the bug collector. The collector is not deployed yet — until it is, this queues the report on-device like everything else.")
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(reporter.copyText(for: report), forType: .string)
                    reporter.dismissCrashPrompt(report.id)
                } label: {
                    Text("Copy Markdown")
                }
                .help("Copy the full sanitized Markdown report to the clipboard.")
                Spacer()
                Button("Not now") {
                    reporter.dismissCrashPrompt(report.id)
                }
                .keyboardShortcut(.cancelAction)
                .help("Dismiss this prompt. The crash report stays queued on-device; it will not pop up again.")
            }
        }
        .padding()
        .frame(width: 520)
        .onExitCommand {
            // Escape dismisses as "Not now" (standard macOS
            // sheet behaviour, the MFA-sheet precedent).
            reporter.dismissCrashPrompt(report.id)
        }
    }

    /// Write the Markdown payload to a temp file and share it
    /// via the system picker, anchored to the key window.
    /// If there is no key window to anchor to (the sheet is
    /// already going away), the clipboard already holds the
    /// payload path — the Copy Markdown button is right there.
    private func shareReport() {
        let markdown = reporter.shareMarkdown(for: report)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(reporter.shareFileName(for: report))
        do {
            try Data(markdown.utf8).write(to: url, options: [.atomic])
        } catch {
            sendStatus = "Could not write the share file — use Copy Markdown instead."
            return
        }
        guard let view = NSApp.keyWindow?.contentView else {
            sendStatus = "No window to anchor the share sheet to — use Copy Markdown instead."
            return
        }
        NSSharingServicePicker(items: [url]).show(relativeTo: .zero, of: view, preferredEdge: .minY)
    }
}
