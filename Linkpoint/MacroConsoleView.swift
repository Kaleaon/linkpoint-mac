import LinkpointBase
import SwiftUI

// MARK: - Macro console (U-59, design §14) — the `/lua` console UI
//
// A macOS window (Window menu → Macro Console, Ctrl+Opt+L — Cool
// VL's console shortcut, translated to macOS modifier names — and
// a button on the session screen), NOT a sheet and NOT a phone
// layout. macOS parameters, translated from the iOS console, never
// copied: a resizable desktop window with a menu bar above it; the
// automation script in a multi-line editor the user can actually
// read; the one-line command field below the log; mouse + keyboard
// first throughout — Tab moves through editor → Save → Run Script
// → command field → Run → Close in visual order, Return submits
// the command field (and is the default action on Run), Escape
// dismisses the window (standard macOS behaviour).
//
// What it does: run the automation script file (save, then run the
// saved text as `LOCAL_FILE`), run one `/lua` line at a time
// (`CONSOLE`), show `print` output and errors with their line
// numbers, and show which `on chat` / `on im` callbacks are
// registered right now. What it does NOT do: there is no script
// editor beyond the file's own text (no variables, conditionals,
// or loops exist in the v1 grammar — a script that tries them fails
// to parse in the core, and the console shows the error with its
// line number), no background threads, no botting affordance, and
// no chat-bar `/lua` interception — the chat bar does not exist in
// the macOS shell yet; when it lands it calls
// `runMacroCommand(line:source: .chatLine)` through this same
// adapter.
//
// This file requires the framework (it holds the adapter type), so
// it compiles only with the built framework — same as the adapter.
// The settings + script stores (`MacroSettings.swift`) do not.
//
// Until the session cycle wires a live `ViewerSession`, the console
// opens in its honest not-connected state: the script editor and
// settings still work (the file is the user's, session or not),
// but Run is disabled and says why. The console never fakes a run
// against a session that does not exist.

/// One console output line. `isError` lines (failures, denials,
/// bridging errors) render red; everything else renders in the
/// standard text colour. Echo lines start with `> `.
struct MacroConsoleLine: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let isError: Bool
}

@MainActor
final class MacroConsoleViewModel: ObservableObject {
    @Published private(set) var log: [MacroConsoleLine] = []
    @Published var commandLine = ""
    @Published var scriptText = ""
    @Published private(set) var account: String?
    @Published private(set) var scriptFileName = "automation.macro"
    @Published private(set) var callbacks: [MacMacroCallback] = []
    @Published private(set) var isRunning = false
    @Published private(set) var isAttached = false

    private var adapter: LinkpointBaseMacroAdapter?
    private var store: MacroSettingsStore?

    /// True only when a live session is attached and no run is in
    /// flight. Run stays disabled — with the reason on screen —
    /// until then; the console never pretends to run a macro
    /// against a session that does not exist.
    var canRun: Bool { isAttached && !isRunning }

    /// The status line the console shows at the top. Three honest
    /// states, no fourth: not logged in, logged in without a live
    /// session yet, attached.
    var statusText: String {
        guard let account else {
            return "Not logged in — log in to use the macro console."
        }
        if isAttached {
            return "Connected as \(account) — macros run against the live session."
        }
        return "Logged in as \(account) — macros will run once the session cycle wires the live ViewerSession (no live session in the shell yet)."
    }

    /// Point the console at an account (called when the window
    /// opens and when the login changes): loads that account's
    /// settings + script text. A nil account clears the editor —
    /// macro settings and scripts are per-account, and another
    /// account's script must never leak into this window.
    func configure(account: String?) {
        guard account != self.account else { return }
        self.account = account
        callbacks = []
        if let account {
            let newStore = MacroSettingsStore(account: account)
            store = newStore
            scriptFileName = newStore.scriptFileName
            scriptText = newStore.loadScript()
        } else {
            store = nil
            scriptText = ""
        }
    }

    /// Attach the live session's adapter — called by the session
    /// cycle once a `ViewerSession` exists, never before. Pushes
    /// the stored settings into the session at once, refreshes the
    /// callback list, and says so in the log.
    func attach(adapter: LinkpointBaseMacroAdapter) {
        self.adapter = adapter
        isAttached = true
        if let settings = store?.settings {
            adapter.applySettings(settings)
        }
        refreshCallbacks()
        append("Macro console attached — /lua commands run against the live session.", isError: false)
    }

    /// Drop the adapter on logout. The settings and the script
    /// stay on disk (per-account, NOT cleared on disconnect); the
    /// callback list clears, because the core clears its callbacks
    /// on connect and a fresh login starts with none.
    func detach() {
        adapter = nil
        isAttached = false
        callbacks = []
    }

    /// Run the one-line field as a `/lua` console line. The user
    /// may type the prefix or a bare command — the core strips the
    /// configured prefix when present. A blank line does nothing.
    func runCommandLine() {
        let line = commandLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, let adapter, !isRunning else { return }
        commandLine = ""
        append("> \(line)", isError: false)
        isRunning = true
        Task {
            do {
                let result = try await adapter.runCommand(line, source: .console)
                appendResult(result)
            } catch {
                append("Console error: \(error.localizedDescription)", isError: true)
            }
            isRunning = false
            refreshCallbacks()
        }
    }

    /// Save the editor, then run the saved text as the automation
    /// script (`LOCAL_FILE`). The file is the source of truth: the
    /// console runs what it saved, never an unsaved draft.
    func runAutomationScript() {
        guard let adapter, let store, !isRunning else { return }
        store.saveScript(scriptText)
        append("Running \(store.scriptFileName)…", isError: false)
        isRunning = true
        let text = scriptText
        Task {
            do {
                let result = try await adapter.runScript(text, source: .localFile)
                appendResult(result)
            } catch {
                append("Console error: \(error.localizedDescription)", isError: true)
            }
            isRunning = false
            refreshCallbacks()
        }
    }

    /// Save the editor text to the account's script file.
    func saveScript() {
        guard let store else { return }
        store.saveScript(scriptText)
        append("Saved \(store.scriptFileName).", isError: false)
    }

    /// Open the script file in the Finder (selected), so the user
    /// can open it in their own editor.
    func revealScriptInFinder() {
        store?.revealScriptInFinder()
    }

    /// Re-read the registered callbacks from the core. Called
    /// after every run and on attach: it is the only honest answer
    /// to "what is listening right now".
    func refreshCallbacks() {
        callbacks = adapter?.registeredCallbacks() ?? []
    }

    private func append(_ text: String, isError: Bool) {
        log.append(MacroConsoleLine(text: text, isError: isError))
    }

    /// The run's `print` lines first, then one outcome line. A
    /// failure carries the core's error text — with its line number
    /// where the core has one — so a bad script tells the user
    /// exactly which line to fix.
    private func appendResult(_ result: MacMacroRunResult) {
        for line in result.log {
            append(line, isError: false)
        }
        switch result.outcome {
        case .completed:
            append("Done — \(result.stepsUsed) step(s).", isError: false)
        case .stopped:
            append("Stopped after \(result.stepsUsed) step(s).", isError: false)
        case .failed:
            if let error = result.errorDescription {
                append("Failed after \(result.stepsUsed) step(s): \(error)", isError: true)
            } else {
                append("Failed after \(result.stepsUsed) step(s).", isError: true)
            }
        }
    }
}

struct MacroConsoleView: View {
    @ObservedObject var model: MacroConsoleViewModel
    var account: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.statusText)
                .font(.callout)
                .foregroundStyle(.secondary)

            GroupBox("Automation script — \(model.scriptFileName)") {
                VStack(alignment: .leading, spacing: 8) {
                    TextEditor(text: $model.scriptText)
                        .font(.body.monospaced())
                        .frame(minHeight: 140)
                        .disabled(model.account == nil)
                    HStack {
                        Button("Save Script") { model.saveScript() }
                            .disabled(model.account == nil)
                        Button("Run Script") { model.runAutomationScript() }
                            .disabled(!model.canRun)
                        Button("Reveal in Finder") { model.revealScriptInFinder() }
                            .disabled(model.account == nil)
                        Spacer()
                        Text("v1 grammar: say / whisper / shout / im / teleport / home / sit / stand / moveitem / wait / print / stop, on chat / on im. No variables, conditionals, or loops.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(8)
            }

            GroupBox("Output") {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if model.log.isEmpty {
                            Text("No output yet — run a script or type a /lua command below.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(model.log) { line in
                            Text(line.text)
                                .foregroundStyle(line.isError ? .red : .primary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                }
                .frame(minHeight: 120)
                .textSelection(.enabled)
            }

            GroupBox("Registered callbacks — \(model.callbacks.count)") {
                VStack(alignment: .leading, spacing: 4) {
                    if model.callbacks.isEmpty {
                        Text("None — register one with an `on chat …` or `on im …` line. Callbacks live until logout.")
                            .foregroundStyle(.secondary)
                    }
                    // Enumerated by position, not by content: two
                    // identical `on` lines register two identical
                    // callbacks, and ForEach ids must be unique.
                    ForEach(Array(model.callbacks.enumerated()), id: \.offset) { _, callback in
                        Text("on \(callback.kind == .chat ? "chat" : "im")\(callback.fromId.map { " from \($0)" } ?? "") → \(callback.commandDescription) (\(callback.source))")
                    }
                    Button("Refresh") { model.refreshCallbacks() }
                        .disabled(!model.isAttached)
                }
                .padding(8)
            }

            HStack {
                TextField("/lua say \"Hello\"", text: $model.commandLine)
                    .textFieldStyle(.roundedBorder)
                    .font(.body.monospaced())
                    .disabled(!model.canRun)
                    .onSubmit { model.runCommandLine() }
                    .help("One /lua line — type the /lua prefix or a bare command. Return runs it.")
                Button("Run") { model.runCommandLine() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!model.canRun)
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(16)
        .frame(minWidth: 560, minHeight: 480)
        .onAppear { model.configure(account: account) }
        .onChange(of: account) { model.configure(account: $0) }
        .onExitCommand { dismiss() }
    }
}
