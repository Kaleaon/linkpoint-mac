import Foundation
import Observation
import SwiftUI

// MARK: - Bug-report settings (spec §Shell duties 5, macOS parameters)
//
// A pane of the app's Settings window — Tab moves through the
// controls in order, Return in the note field sends the manual
// report, Escape closes the Settings window (standard macOS
// behaviour). No touch targets, no safe areas, no sheets — a
// resizable desktop window pane (the LOD pane precedent).
//
// Persistence follows the LOD precedent: UserDefaults, per
// machine, behind the single `DiagnosticsSettingsStore` seam —
// per-machine vs per-account is undecided for these prefs too
// (the O-LOD-UI-4 class), and the store is the one seam that
// moves if Joe decides per-account.

/// The bug-report settings as the macOS shell holds them.
struct MacDiagnosticsSettings: Equatable {
    /// "Send bug reports to Tinker automatically" — default ON,
    /// Joe's order (spec §Shell duties 5). When OFF, captures
    /// still queue on-device (evidence is never dropped by a
    /// setting); only the automatic flush stops. A MANUAL send
    /// bypasses the toggle because the user explicitly asked.
    var sendBugReports: Bool = true
    /// Endpoint override. Empty = the default public ingest URL
    /// (`MacDiagnosticsReporter.defaultEndpoint`). A bare URL
    /// only — no secrets ever ship in the app or in settings.
    var endpointOverride: String = ""

    static let viewerDefaults = MacDiagnosticsSettings()
}

/// Owns the bug-report settings: loads the stored settings (or
/// the defaults when nothing is stored), persists every change.
@Observable
final class DiagnosticsSettingsStore {
    private(set) var settings: MacDiagnosticsSettings

    @ObservationIgnored private let defaults: UserDefaults
    private static let sendBugReportsKey = "linkpoint.sendBugReports"
    private static let endpointOverrideKey = "linkpoint.bugReportEndpointOverride"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.settings = Self.load(from: defaults)
    }

    /// The endpoint the reporter actually posts to: the override
    /// when the user typed one, else the default ingest URL.
    var effectiveEndpoint: String {
        let override = settings.endpointOverride.trimmingCharacters(in: .whitespacesAndNewlines)
        return override.isEmpty ? MacDiagnosticsReporter.defaultEndpoint : override
    }

    /// Replace the settings and persist them immediately.
    /// Called from the Settings pane; the reporter reads the
    /// endpoint at flush time, so an override takes effect on
    /// the next flush without a restart.
    func update(_ newValue: MacDiagnosticsSettings) {
        guard newValue != settings else { return }
        settings = newValue
        save()
    }

    func resetToDefaults() {
        update(.viewerDefaults)
    }

    private static func load(from defaults: UserDefaults) -> MacDiagnosticsSettings {
        var settings = MacDiagnosticsSettings.viewerDefaults
        if defaults.object(forKey: sendBugReportsKey) != nil {
            settings.sendBugReports = defaults.bool(forKey: sendBugReportsKey)
        }
        if let override = defaults.string(forKey: endpointOverrideKey) {
            settings.endpointOverride = override
        }
        return settings
    }

    private func save() {
        defaults.set(settings.sendBugReports, forKey: Self.sendBugReportsKey)
        defaults.set(settings.endpointOverride, forKey: Self.endpointOverrideKey)
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)

struct DiagnosticsSettingsView: View {
    @ObservedObject var center: MacDiagnosticsCenter
    var store: DiagnosticsSettingsStore
    // The auto bug reporter (mirror cycle 84, PR #20): the
    // "Send via GitHub" manual button opens a pre-filled
    // GitHub issue on Kaleaon/linkpoint-mac through it. The
    // "Send bug report now" button above still goes through
    // the center to Tinker (the Vercel ingest) — the two
    // sends are different destinations and both stay.
    @ObservedObject var reporter: MacAutoBugReporter

    /// The MANUAL report's optional user note. Local state —
    /// it is never persisted (a note belongs to the one report
    /// it is sent with, not to settings).
    @State private var manualNote: String = ""
    @State private var manualStatus: String = ""

    var body: some View {
        Form {
            Section("Bug reports") {
                Toggle("Send bug reports to Tinker automatically", isOn: sendBinding)
                    .help("When on, crash and error reports are sent to Tinker as soon as they are captured, and queued reports go out at launch and after login. When off, reports still queue on-device — nothing is lost, nothing is sent until you send it.")
                Text("Default on — Joe's order (Dec 1, 2026). Reports carry the log tail and a crash or error description, never credentials, session keys, or chat content: secrets are stripped before a report is queued.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Endpoint override", text: endpointBinding)
                    .help("Leave blank for the default ingest URL (https://linkpoint-reports.vercel.app/report). A bare URL only — no secrets ever go here.")
                Text("Endpoint in use: \(store.effectiveEndpoint)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Reports queued on-device: \(center.pendingCount)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(center.lastFlushStatus)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Send a bug report now") {
                TextField("Optional note — what went wrong?", text: $manualNote)
                    .help("Describe what happened, in your own words. The note travels with the report; the log tail and the app version travel with it too.")
                    .onSubmit {
                        sendManual()
                    }
                Button("Send bug report now") {
                    sendManual()
                }
                .help("Capture a MANUAL report with your note and send it to Tinker immediately — even when automatic sending is off.")
                .keyboardShortcut(.return, modifiers: .command)
                Button("Send bug report via GitHub") {
                    sendManualViaGitHub()
                }
                .help("Capture a MANUAL report with your note, copy the full sanitized report to the clipboard, and open a pre-filled GitHub issue on Kaleaon/linkpoint-mac in your browser.")
                if !manualStatus.isEmpty {
                    Text(manualStatus)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("The ingest endpoint is not deployed yet (Vercel team-scope 403, awaiting Joe's reconnect decision) — until it deploys, a manual send queues the report on-device like everything else and the next flush retries it. Nothing here fakes a delivery.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 340)
    }

    private var sendBinding: Binding<Bool> {
        Binding(
            get: { store.settings.sendBugReports },
            set: { newValue in
                var next = store.settings
                next.sendBugReports = newValue
                store.update(next)
            }
        )
    }

    private var endpointBinding: Binding<String> {
        Binding(
            get: { store.settings.endpointOverride },
            set: { newValue in
                var next = store.settings
                next.endpointOverride = newValue
                store.update(next)
            }
        )
    }

    private func sendManual() {
        let note = manualNote.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let (_, sent) = await center.sendManual(note: note.isEmpty ? nil : note)
            await MainActor.run {
                if sent > 0 {
                    manualStatus = "Report sent to Tinker."
                    manualNote = ""
                } else {
                    manualStatus = "Report queued on-device — the collector could not be reached (endpoint not deployed yet, or no network). It will go out on the next flush."
                }
            }
        }
    }

    /// Manual GitHub send (mirror cycle 84, PR #20): the
    /// reporter's manual flow — capture a USER_FEEDBACK
    /// report, copy the full Markdown to the clipboard, open
    /// the pre-filled issue. The note is the summary's first
    /// line when there is one; an empty note sends the
    /// default "Bug report from Linkpoint …" title. A failed
    /// browser open leaves the report PENDING (see the
    /// reporter note) and says so here — the clipboard copy
    /// is the manual path.
    private func sendManualViaGitHub() {
        let note = manualNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let summary = note.components(separatedBy: .newlines).first ?? ""
        let (_, launched) = reporter.createAndSendManualBugReportToGitHub(
            summary: summary, notes: note)
        if launched {
            manualStatus = "Opened a pre-filled GitHub issue on Kaleaon/linkpoint-mac. The full sanitized report is also on your clipboard."
            manualNote = ""
        } else {
            manualStatus = "The browser did not open — the full sanitized report is on your clipboard. Paste it into a new issue at github.com/Kaleaon/linkpoint-mac/issues/new."
        }
    }
}
