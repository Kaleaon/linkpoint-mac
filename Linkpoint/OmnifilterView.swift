import AppKit
import Foundation
import Observation
import SwiftUI

// MARK: - Omnifilter views (U-65, design §14) — macOS shell side
//
// The Settings-window pane (`OmnifilterSettingsView`), the
// separate resizable editor window
// (`OmnifilterEditorView`, WindowGroup "message-rules",
// 720×560 reference), and the filter-log surface
// (`OmnifilterFilterLogView`). macOS parameters throughout:
// mouse + keyboard first (Tab order, Return submits, Escape
// dismisses via `.onExitCommand`), no touch targets, no safe
// areas, no sheets — a resizable desktop window + a Settings
// pane, like the rest of the app's settings.
//
// The views operate on the stores
// (`MacOmnifilterStore` / `MacCmdLineStore`) and on the
// editor model below; they never touch the framework. The
// session cycle attaches the live adapters later
// (`OmnifilterEditorModel.attach(...)`) — until then the
// editor edits + persists rules offline (the file round-trip
// needs no session, D-U65-M1), and the session-backed parts
// (filter log, notecard import/export, the apply push) show
// honest not-connected lines instead of fake data.
//
// Milestone honesty (D-U65-1 / D-U65-4): in M2 nothing
// Omnifilter/CmdLine exists. The core half HAS landed (base
// remote main 679aebeb), so the M2 condition is not the
// current state — but the shell has no live session attached
// yet, so the master toggles are visible-but-disabled until a
// session attaches, with the honest line "Message rules apply
// once a session is connected." The toggles never look live
// before they are live, and they are never hidden.

// MARK: - Editor model (framework-free; the session cycle attaches)

/// The message-rules window's model. Lives at the app level
/// so the editor window and the Settings pane share it — and
/// so the session cycle can attach the live session's
/// adapters to it once a session exists (the macro console's
/// `MacroConsoleViewModel` pattern). Until then the window
/// opens in its honest not-connected state: rule editing +
/// file persistence work (they need no session), the filter
/// log reads empty, and import/export refuse with a status
/// line.
///
/// The log is polled, not pushed: while the editor window is
/// open the view calls `refreshLog()` on a 1 s timer (WinUI
/// spec §4 / §9.1 — no 1 Hz event flood, no new event kind).
/// When the window is closed nothing polls.
@Observable
final class OmnifilterEditorModel {
    /// The visible filter log, newest last (core caps at 200).
    var logEntries: [MacFilterLogEntry] = []
    /// The status line the editor shows under the header
    /// (import/export results, not-connected notes).
    var statusLine: String?
    /// True once the session cycle has attached the live
    /// adapters. The rule editor does not need it; the log
    /// and the notecards do.
    private(set) var sessionAttached = false

    @ObservationIgnored var onApplySettings: ((MacOmnifilterSettings) -> Void)?
    @ObservationIgnored var onRefreshLog: (() -> [MacFilterLogEntry])?
    @ObservationIgnored var onClearLog: (() -> Void)?
    @ObservationIgnored var onImport: ((String, String) -> MacOmnifilterImportResult)?
    @ObservationIgnored var onExport: ((String) -> String?)?

    /// Attach the live session's verbs (called by the session
    /// cycle on connect; the adapter methods are passed as
    /// closures so this file never imports the framework).
    func attach(
        applySettings: ((MacOmnifilterSettings) -> Void)? = nil,
        refreshLog: (() -> [MacFilterLogEntry])? = nil,
        clearLog: (() -> Void)? = nil,
        importRuleSet: ((String, String) -> MacOmnifilterImportResult)? = nil,
        exportRuleSet: ((String) -> String?)? = nil
    ) {
        onApplySettings = applySettings
        onRefreshLog = refreshLog
        onClearLog = clearLog
        onImport = importRuleSet
        onExport = exportRuleSet
        sessionAttached = refreshLog != nil || applySettings != nil
        if sessionAttached {
            refreshLogNow()
        }
    }

    /// Detach on logout: the log clears (session-scoped, the
    /// core clears it too) and the session verbs go away.
    func detach() {
        onApplySettings = nil
        onRefreshLog = nil
        onClearLog = nil
        onImport = nil
        onExport = nil
        sessionAttached = false
        logEntries = []
        statusLine = nil
    }

    /// Push the store's settings into the core (no-op without
    /// a session — the store already persisted the file).
    func applySettings(_ settings: MacOmnifilterSettings) {
        onApplySettings?(settings)
    }

    /// Poll the core's filter log (called on the 1 s timer
    /// while the editor is open).
    func refreshLogNow() {
        guard let entries = onRefreshLog?() else { return }
        if entries != logEntries { logEntries = entries }
    }

    /// Clear the visible filter log (view only — the file is
    /// untouched, the log is not persisted).
    func clearLog() {
        onClearLog?()
        if !logEntries.isEmpty { logEntries = [] }
    }

    /// Import one notecard body under [name]. Returns the
    /// result for the editor to report, or nil when no session
    /// is attached (the editor shows the honest line).
    func importRuleSet(name: String, body: String) -> MacOmnifilterImportResult? {
        guard let onImport else {
            statusLine = "Rule-set notecards need a live session."
            return nil
        }
        let result = onImport(name, body)
        switch result {
        case .imported(let set):
            statusLine = "Imported rule set “\(set.name)” (\(set.rules.count) rules)."
        case .rejected(let reason):
            statusLine = "Import refused: \(reason)"
        }
        return result
    }

    /// Export one rule set as a notecard body, or nil when no
    /// session is attached / no set has that name.
    func exportRuleSet(name: String) -> String? {
        guard let onExport else {
            statusLine = "Rule-set notecards need a live session."
            return nil
        }
        return onExport(name)
    }
}

// MARK: - Settings pane (menu-bar Settings window, CHAT tab)

///
/// The CHAT pane: the two master toggles + the CmdLine word
/// list + the link into the editor window. The toggles are
/// visible-but-disabled until a session attaches (see the
/// header note); the word list is display-only — renaming a
/// word is a follow-up, not this chunk (WinUI spec §6.1).
///
/// The pane writes through to the stores on every change
/// (the MacroSettingsView pattern): the file persists at
/// once, and `onOmnifilterChange` / `onCmdLineChange` push
/// into the live session when the session cycle wires them
/// (nil until then — the settings still persist locally
/// without one).
struct OmnifilterSettingsView: View {
    var omnifilterStore: MacOmnifilterStore
    var cmdLineStore: MacCmdLineStore
    /// True once the session cycle has attached the live
    /// adapters. The toggles are disabled until then.
    var sessionAttached: Bool = false
    var onOmnifilterChange: ((MacOmnifilterSettings) -> Void)? = nil
    var onCmdLineChange: ((MacCmdLineSettings) -> Void)? = nil

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Form {
            Section("Message rules (Omnifilter)") {
                Toggle("Message rules (Omnifilter)", isOn: omnifilterBinding)
                    .disabled(!sessionAttached)
                    .help("The master toggle (Firestorm's Omnifilter). OFF means the matcher never runs: every message is delivered unfiltered and no rule fires. Shipped OFF — rules ship OFF (D-U65-2), auto-replies fire only on your own explicit rules.")
                if !sessionAttached {
                    Text("Message rules apply once a session is connected.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if !omnifilterStore.settings.enabled {
                    Text("Off — every message is delivered unfiltered and no rule fires.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text("On — the selected rule set (\(omnifilterStore.settings.selected().name)) filters incoming chat, IMs, dialogs, and offers. Every auto-reply is logged in the filter log.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Open Message Rules…") {
                    openWindow(id: "message-rules")
                }
                .help("Open the rule editor window — rule sets, the rule list, the one-rule editor, and the filter log.")
            }

            Section("Chat commands (CmdLine)") {
                Toggle("Chat commands (CmdLine)", isOn: cmdLineBinding)
                    .disabled(!sessionAttached)
                    .help("The FSCmdLine master toggle, shipped ON. OFF means the composer skips the CmdLine step entirely: every line goes to chat (the /lua check still runs — U-59 is independent of this toggle).")
                if !sessionAttached {
                    Text("Chat commands apply once a session is connected.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Command words") {
                ForEach(MacCmdLineCommand.allCases) { command in
                    HStack {
                        Text(command.wordText(cmdLineStore.settings))
                            .font(.system(.body, design: .monospaced))
                            .frame(width: 80, alignment: .leading)
                        Text(command.summary)
                            .foregroundStyle(.secondary)
                    }
                }
                Text("Words are the Firestorm 7.2.5 shipped defaults. Renaming a word is a follow-up — the setting exists in the file, the rename UI does not yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Reset message rules to viewer defaults") {
                    omnifilterStore.resetToViewerDefaults()
                    onOmnifilterChange?(.viewerDefaults)
                }
                .help("Master OFF, “Default” set, zero rules.")
                Button("Reset chat commands to viewer defaults") {
                    cmdLineStore.resetToViewerDefaults()
                    onCmdLineChange?(.viewerDefaults)
                }
                .help("ON, Firestorm 7.2.5 words.")
            } footer: {
                Text("Automatic script-dialog replies touch the RLVa enforcement duty (U-42): rules fire only on your own explicit rules, one reply per incoming message, first match only, delay capped at 3 s — and the RLVa gate sits beside the match in the core, never in this UI.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 480, minHeight: 420)
    }

    private var omnifilterBinding: Binding<Bool> {
        Binding(
            get: { omnifilterStore.settings.enabled },
            set: { newValue in
                var next = omnifilterStore.settings
                next.enabled = newValue
                omnifilterStore.update(next)
                onOmnifilterChange?(next)
            }
        )
    }

    private var cmdLineBinding: Binding<Bool> {
        Binding(
            get: { cmdLineStore.settings.enabled },
            set: { newValue in
                var next = cmdLineStore.settings
                next.enabled = newValue
                cmdLineStore.update(next)
                onCmdLineChange?(next)
            }
        )
    }
}

private extension MacCmdLineCommand {
    /// The configured word ("" renders as "(disabled)").
    func wordText(_ settings: MacCmdLineSettings) -> String {
        let word = settings.word(self)
        return word.isEmpty ? "(disabled)" : word
    }
}

// MARK: - Editor window (separate resizable window, WindowGroup "message-rules")

/// The message-rules editor window: rule-set manager, rule
/// list (user order IS priority order), one-rule editor pane,
/// filter-log tab, notecard import/export. Title:
/// `MESSAGE RULES · OMNIFILTER`. Size: 720×560 reference;
/// resizable (the WindowGroup sets the default size; the
/// window system remembers the last size/position per
/// machine).
///
/// Keyboard-first: Tab moves through the controls in order,
/// Return commits a typed value (write-through on every
/// change — there is no SAVE button; the file is written on
/// every change, the MacroSettingsView pattern), Escape
/// dismisses the window (`.onExitCommand`, the K-U64-3
/// precedent: a child window must never trap the user).
///
/// An invalid rule (bad owner UUID, no source type, empty
/// button label) cannot be left: selecting another rule while
/// the current one has errors keeps the editor on the rule
/// with the error line shown — the shell never pushes an
/// invalid document to the core.
struct OmnifilterEditorView: View {
    var store: MacOmnifilterStore
    var model: OmnifilterEditorModel
    var account: String?

    @Environment(\.dismiss) private var dismiss

    /// The selected rule's `order` within the selected set.
    @State private var selectedRuleOrder: Int?
    /// New rule-set name field.
    @State private var newSetName: String = ""
    /// Rule-set rename field (shown when renaming).
    @State private var renamingSet: String?
    @State private var renameText: String = ""
    /// Import staging: the picked file's body + proposed name.
    @State private var importBody: String?
    @State private var importName: String = ""
    /// Which tab is showing (rules / log).
    @State private var tab: MacOmnifilterTab = .rules

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if let loadError = store.loadError {
                Text(loadError)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }
            if let status = model.statusLine {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
            }
            TabView(selection: $tab) {
                rulesTab
                    .tabItem { Text("Rules") }
                    .tag(MacOmnifilterTab.rules)
                OmnifilterFilterLogView(
                    entries: model.logEntries,
                    sessionAttached: model.sessionAttached,
                    onRefresh: { model.refreshLogNow() },
                    onClear: { model.clearLog() }
                )
                .tabItem { Text("Filter Log") }
                .tag(MacOmnifilterTab.log)
            }
            footer
        }
        .frame(minWidth: 640, minHeight: 480)
        .onExitCommand { dismiss() }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            // The log polls on a 1 s timer while the window is
            // open (WinUI spec §4); when the window is closed
            // nothing polls. Only the log tab polls.
            if tab == .log {
                model.refreshLogNow()
            }
        }
        .onAppear {
            if selectedRuleOrder == nil {
                selectedRuleOrder = store.settings.selectedRules().first?.order
            }
        }
    }

    // MARK: Header (master toggle + rule-set manager)

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("MESSAGE RULES · OMNIFILTER")
                    .font(.headline)
                Spacer()
                Toggle("Omnifilter", isOn: masterBinding)
                    .help("The master toggle. OFF means the matcher never runs: every message is delivered unfiltered and no rule fires. Shipped OFF.")
            }
            HStack {
                Picker("Rule set", selection: selectedSetBinding) {
                    ForEach(store.settings.ruleSets) { set in
                        Text(set.name).tag(set.name)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 220)
                TextField("New set name", text: $newSetName)
                    .frame(maxWidth: 160)
                Button("Add Set") { addSet() }
                    .disabled(newSetName.trimmingCharacters(in: .whitespaces).isEmpty
                        || store.settings.ruleSets.contains { $0.name == newSetName.trimmingCharacters(in: .whitespaces) })
                Button("Rename Set") {
                    renamingSet = store.settings.selectedRuleSet
                    renameText = store.settings.selectedRuleSet
                }
                .disabled(store.settings.selectedRuleSet == MacOmnifilterSettings.defaultSetName)
                Button("Delete Set") { deleteSelectedSet() }
                    .disabled(store.settings.selectedRuleSet == MacOmnifilterSettings.defaultSetName)
            }
            if renamingSet != nil {
                HStack {
                    TextField("Rename to", text: $renameText)
                        .frame(maxWidth: 220)
                    Button("Rename") { renameSet() }
                        .disabled(renameText.trimmingCharacters(in: .whitespaces).isEmpty
                            || store.settings.ruleSets.contains { $0.name == renameText.trimmingCharacters(in: .whitespaces) })
                    Button("Cancel") { renamingSet = nil }
                }
            }
            Text("“Default” is always present and cannot be removed or renamed. Deleting the selected set falls back to “Default”. A set with zero rules is a valid, empty set.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: Rules tab (list + one-rule editor)

    private var rulesTab: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button("Add Rule") { addRule() }
                Button("Delete Rule") { deleteSelectedRule() }
                    .disabled(selectedRule == nil)
                Button("Move Up") { moveSelectedRule(by: -1) }
                    .disabled(!canMoveSelectedRule(by: -1))
                Button("Move Down") { moveSelectedRule(by: 1) }
                    .disabled(!canMoveSelectedRule(by: 1))
                Spacer()
                Text("First enabled rule in user order wins — the list IS the priority order.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            Divider()
            HSplitView {
                List(selection: $selectedRuleOrder) {
                    ForEach(store.settings.selectedRules()) { rule in
                        HStack(spacing: 8) {
                            Toggle("", isOn: ruleEnabledBinding(rule))
                                .labelsHidden()
                                .toggleStyle(.checkbox)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rule.name.isEmpty ? "Untitled rule" : rule.name)
                                    .font(.body)
                                Text(rule.summary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(rule.actionChip)
                                .font(.caption)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.secondary.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        }
                        .tag(rule.order)
                    }
                }
                .frame(minWidth: 240)
                if let rule = selectedRule {
                    MacMessageRuleEditor(rule: rule, onChange: { updateSelectedRule($0) })
                        .frame(minWidth: 320)
                } else {
                    Text("Pick a rule to edit, or add one.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    // MARK: Footer (import / export / close)

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let body = importBody {
                HStack {
                    TextField("Import as rule set", text: $importName)
                        .frame(maxWidth: 220)
                    Button("Import") {
                        if let result = model.importRuleSet(name: importName.trimmingCharacters(in: .whitespaces), body: body),
                           case .imported(let set) = result {
                            var next = store.settings.withRuleSet(set)
                            next.selectedRuleSet = set.name
                            store.update(next)
                            model.applySettings(next)
                            selectedRuleOrder = set.rules.first?.order
                        }
                        importBody = nil
                        importName = ""
                    }
                    .disabled(importName.trimmingCharacters(in: .whitespaces).isEmpty
                        || store.settings.ruleSets.contains { $0.name == importName.trimmingCharacters(in: .whitespaces) })
                    Button("Cancel") {
                        importBody = nil
                        importName = ""
                    }
                }
            }
            HStack {
                Button("Import…") { pickImportFile() }
                    .disabled(!model.sessionAttached)
                    .help(model.sessionAttached
                        ? "Import a Firestorm Omnifilter notecard (header + version ≤ 4 validated; duplicate names rejected)."
                        : "Rule-set notecards need a live session.")
                Button("Export…") { pickExportFile() }
                    .disabled(!model.sessionAttached)
                    .help(model.sessionAttached
                        ? "Export the selected rule set as a Firestorm notecard named [Omnifilter] <name>."
                        : "Rule-set notecards need a live session.")
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            Text("Notecards are the interchange format; the file is the live store. Export writes a file — the inventory write (creating the notecard item in-world) is a follow-up.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: Bindings + mutations (write-through to the store)

    private var masterBinding: Binding<Bool> {
        Binding(
            get: { store.settings.enabled },
            set: { newValue in
                var next = store.settings
                next.enabled = newValue
                store.update(next)
                model.applySettings(next)
            }
        )
    }

    private var selectedSetBinding: Binding<String> {
        Binding(
            get: { store.settings.selectedRuleSet },
            set: { newValue in
                // c671 filter cue site: this setter
                // is driven only by the rule-set
                // picker (user origin); add/delete/
                // import fallbacks write the store
                // directly and stay silent. A
                // refused change (rule errors)
                // returns before any cue.
                guard !hasRuleErrors else { return }
                let previous =
                    store.settings.selectedRuleSet
                var next = store.settings
                next.selectedRuleSet = newValue
                store.update(next)
                selectedRuleOrder = next.selectedRules().first?.order
                MacUiCueCallSitePlayer671.shared
                    .filterChanged(
                        from: previous, to: newValue)
            }
        )
    }

    /// The currently selected rule (if any), from the store.
    private var selectedRule: MacMessageRule? {
        guard let order = selectedRuleOrder else { return nil }
        return store.settings.selectedRules().first { $0.order == order }
    }

    /// True when the selected rule currently has blocking
    /// errors — changing selection is refused until they are
    /// fixed (WinUI spec §2.2: the pane stays on the rule).
    private var hasRuleErrors: Bool {
        guard let rule = selectedRule else { return false }
        return !MacMessageRuleValidation.errors(for: rule).isEmpty
    }

    private func ruleEnabledBinding(_ rule: MacMessageRule) -> Binding<Bool> {
        Binding(
            get: { rule.enabled },
            set: { newValue in
                updateRule(rule.order) { $0.enabled = newValue }
            }
        )
    }

    /// Apply a mutation to one rule (by order) and persist.
    private func updateRule(_ order: Int, _ mutate: (inout MacMessageRule) -> Void) {
        var next = store.settings
        guard let setIndex = next.ruleSets.firstIndex(where: { $0.name == next.selectedRuleSet }),
              let ruleIndex = next.ruleSets[setIndex].rules.firstIndex(where: { $0.order == order }) else {
            return
        }
        mutate(&next.ruleSets[setIndex].rules[ruleIndex])
        next.ruleSets[setIndex] = next.ruleSets[setIndex].renumbered()
        store.update(next)
        model.applySettings(next)
    }

    /// Apply a mutation to the selected rule (the editor pane's
    /// write-through path).
    private func updateSelectedRule(_ mutate: (inout MacMessageRule) -> Void) {
        guard let order = selectedRuleOrder else { return }
        updateRule(order, mutate)
    }

    private func addSet() {
        let name = newSetName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty,
              !store.settings.ruleSets.contains(where: { $0.name == name }) else {
            return
        }
        var next = store.settings.withRuleSet(MacOmnifilterRuleSet(name: name, rules: []))
        next.selectedRuleSet = name
        store.update(next)
        model.applySettings(next)
        newSetName = ""
        selectedRuleOrder = nil
    }

    private func renameSet() {
        guard let old = renamingSet else { return }
        let name = renameText.trimmingCharacters(in: .whitespaces)
        guard let next = store.settings.renamingRuleSet(old, to: name) else { return }
        store.update(next)
        model.applySettings(next)
        renamingSet = nil
    }

    private func deleteSelectedSet() {
        let name = store.settings.selectedRuleSet
        guard name != MacOmnifilterSettings.defaultSetName else { return }
        let next = store.settings.withoutRuleSet(name)
        store.update(next)
        model.applySettings(next)
        selectedRuleOrder = next.selectedRules().first?.order
    }

    private func addRule() {
        var next = store.settings
        guard let setIndex = next.ruleSets.firstIndex(where: { $0.name == next.selectedRuleSet }) else {
            return
        }
        let order = next.ruleSets[setIndex].rules.count
        next.ruleSets[setIndex].rules.append(.fresh(order: order))
        next.ruleSets[setIndex] = next.ruleSets[setIndex].renumbered()
        store.update(next)
        model.applySettings(next)
        // The editor opens on the new rule immediately, so an
        // actionless rule is never saved by accident (a fresh
        // rule defaults to Chat Replace / empty = DROP with the
        // warning shown, until the user picks an action).
        selectedRuleOrder = order
    }

    private func deleteSelectedRule() {
        guard let order = selectedRuleOrder else { return }
        var next = store.settings
        guard let setIndex = next.ruleSets.firstIndex(where: { $0.name == next.selectedRuleSet }) else {
            return
        }
        next.ruleSets[setIndex].rules.removeAll { $0.order == order }
        next.ruleSets[setIndex] = next.ruleSets[setIndex].renumbered()
        store.update(next)
        model.applySettings(next)
        selectedRuleOrder = next.selectedRules().first?.order
    }

    private func canMoveSelectedRule(by delta: Int) -> Bool {
        guard let order = selectedRuleOrder else { return false }
        let count = store.settings.selectedRules().count
        let target = order + delta
        return target >= 0 && target < count
    }

    private func moveSelectedRule(by delta: Int) {
        guard let order = selectedRuleOrder else { return }
        var next = store.settings
        guard let setIndex = next.ruleSets.firstIndex(where: { $0.name == next.selectedRuleSet }) else {
            return
        }
        var rules = next.ruleSets[setIndex].rules.sorted { $0.order < $1.order }
        let target = order + delta
        guard target >= 0 && target < rules.count else { return }
        rules.swapAt(order, target)
        next.ruleSets[setIndex].rules = rules
        next.ruleSets[setIndex] = next.ruleSets[setIndex].renumbered()
        store.update(next)
        model.applySettings(next)
        selectedRuleOrder = target
    }

    // MARK: Notecard import / export (open/save panels)

    /// Pick a notecard file to import. The panel grants
    /// access to the picked file for this one read — no
    /// security-scoped bookmark is needed (and none is kept);
    /// persisting a default import/export folder WOULD need
    /// one — that is the follow-up, not this chunk.
    private func pickImportFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.plainText]
        panel.message = "Choose an Omnifilter notecard to import."
        guard panel.runModal() == .OK, let url = panel.url,
              let body = try? String(contentsOf: url, encoding: .utf8) else {
            return
        }
        importBody = body
        importName = url.deletingPathExtension().lastPathComponent
            .replacingOccurrences(of: "[Omnifilter] ", with: "")
    }

    /// Export the selected set via a save panel. Writes the
    /// notecard body to a file — the inventory write
    /// (creating the notecard item in-world) is a follow-up.
    private func pickExportFile() {
        let setName = store.settings.selectedRuleSet
        guard let body = model.exportRuleSet(name: setName) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(MacOmnifilterNotecard.notecardName(setName: setName)).txt"
        panel.message = "Export the “\(setName)” rule set as a Firestorm notecard."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try body.write(to: url, atomically: true, encoding: .utf8)
            model.statusLine = "Exported rule set “\(setName)”."
        } catch {
            model.statusLine = "Export failed: \(error.localizedDescription)"
        }
    }
}

private enum MacOmnifilterTab {
    case rules
    case log
}

// MARK: - One-rule editor pane

/// Edits the selected rule, field for field onto the core's
/// needle model (WinUI spec §2.2). Every field writes through
/// to the store on change (no SAVE button). The "Aa" checkbox
/// means CASE SENSITIVE when checked (K-U65-3 — the model's
/// flag is `*_case_insensitive`, so the toggle binds to its
/// negation). Sender regex is a FULL match, content regex a
/// partial/search match (K-U65-4) — the per-field hints say
/// so. The Reply Delay slider shows only for Button Reply /
/// Text Box Reply (a Chat Replace has no delay).
struct MacMessageRuleEditor: View {
    var rule: MacMessageRule
    var onChange: ((inout MacMessageRule) -> Void) -> Void

    var body: some View {
        Form {
            Section("Rule") {
                TextField("Name", text: binding(\.name))
                    .help("Not a match field; the log and the list show it. Empty renders as “Untitled rule” in the list, never as a blank row.")
                Toggle("Enabled", isOn: binding(\.enabled))
                    .help("A disabled rule never matches (first-enabled-rule wins skips it).")
            }

            Section("Sender") {
                TextField("Sender", text: binding(\.sender))
                    .help("Empty matches any sender.")
                Picker("Match", selection: binding(\.senderMatch)) {
                    ForEach(MacFieldMatchKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                Toggle("Aa — case sensitive", isOn: caseSensitiveBinding(\.senderCaseInsensitive))
                    .help("On means CASE SENSITIVE. New rules default to case-insensitive substring on both fields.")
                if rule.senderMatch == .regex {
                    Text("Regex matches the whole sender name.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Content") {
                TextField("Content", text: binding(\.content))
                    .help("Empty matches anything.")
                Picker("Match", selection: binding(\.contentMatch)) {
                    ForEach(MacFieldMatchKind.allCases) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                Toggle("Aa — case sensitive", isOn: caseSensitiveBinding(\.contentCaseInsensitive))
                    .help("On means CASE SENSITIVE.")
                if rule.contentMatch == .regex {
                    Text("Regex matches anywhere in the message.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Region / owner") {
                TextField("Region", text: binding(\.region))
                    .help("Exact match only. Empty = any region.")
                TextField("Owner UUID", text: ownerBinding)
                    .help("Exact UUID only. Empty = any owner. The owner needle matches the dialog/offer's ownerId, never fromId (K-U65-7).")
            }

            Section("Message types") {
                Text("At least one must be checked. Empty matches ANY type in the core — the editor refuses to save that.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], alignment: .leading) {
                    ForEach(MacMessageSourceType.allCases) { type in
                        Toggle(type.label, isOn: typeBinding(type))
                    }
                }
            }

            Section("Action") {
                Picker("Action", selection: actionBinding) {
                    ForEach(MacRuleAction.allCases) { action in
                        Text(action.label).tag(action)
                    }
                }
                .pickerStyle(.segmented)
                switch rule.editorAction {
                case .chatReplace:
                    TextField("Replacement", text: binding(\.chatReplace))
                        .help("The delivered line is rewritten as “Omnifilter Replacement: [REPLACEMENT]”. An EMPTY replacement DROPS the message — a drop is never a surprise.")
                case .buttonReply:
                    TextField("Button label", text: binding(\.buttonReply))
                        .help("The label to click, including “Ignore”. Matches a dialog button label (the dialog haystack carries one “button_name=<label>” line per button). A Button Reply rule with no matching button does nothing: the dialog surfaces normally.")
                case .textBoxReply:
                    TextField("Reply text", text: binding(\.textBoxReply))
                        .help("Empty submits blank (not Ignore).")
                }
                if rule.editorAction != .chatReplace {
                    HStack {
                        Text("Reply delay")
                        Slider(value: delayBinding, in: 0...3, step: 0.1)
                        Text(String(format: "%.1f s", rule.replyDelaySeconds))
                            .font(.system(.body, design: .monospaced))
                            .frame(width: 44, alignment: .trailing)
                    }
                    .help("0–3 s in 0.1 s steps (31 values). The core waits, then answers; a delayed reply that arrives after the dialog was answered by hand is dropped, never sent twice.")
                }
            }

            Section("Problems") {
                ForEach(MacMessageRuleValidation.errors(for: rule), id: \.self) { error in
                    Text(error)
                        .foregroundStyle(.red)
                }
                ForEach(MacMessageRuleValidation.warnings(for: rule), id: \.self) { warning in
                    Text(warning)
                        .foregroundStyle(.orange)
                }
                if MacMessageRuleValidation.errors(for: rule).isEmpty
                    && MacMessageRuleValidation.warnings(for: rule).isEmpty {
                    Text("No problems — this rule is ready.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    /// A binding onto one field: writes through to the store
    /// via `onChange`.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacMessageRule, Value>) -> Binding<Value> {
        Binding(
            get: { rule[keyPath: keyPath] },
            set: { newValue in
                onChange { $0[keyPath: keyPath] = newValue }
            }
        )
    }

    /// The "Aa" toggle binds to the NEGATION of the model's
    /// `*_case_insensitive` flag (K-U65-3).
    private func caseSensitiveBinding(_ keyPath: WritableKeyPath<MacMessageRule, Bool>) -> Binding<Bool> {
        Binding(
            get: { !rule[keyPath: keyPath] },
            set: { newValue in
                onChange { $0[keyPath: keyPath] = !newValue }
            }
        )
    }

    /// The owner field: nil renders as "" and "" writes back
    /// as nil (any owner).
    private var ownerBinding: Binding<String> {
        Binding(
            get: { rule.ownerId ?? "" },
            set: { newValue in
                onChange {
                    $0.ownerId = newValue.trimmingCharacters(in: .whitespaces).isEmpty
                        ? nil : newValue.trimmingCharacters(in: .whitespaces)
                }
            }
        )
    }

    private var actionBinding: Binding<MacRuleAction> {
        Binding(
            get: { rule.editorAction },
            set: { newValue in
                onChange { $0.setEditorAction(newValue) }
            }
        )
    }

    private func typeBinding(_ type: MacMessageSourceType) -> Binding<Bool> {
        Binding(
            get: { rule.types.contains(type) },
            set: { newValue in
                onChange {
                    if newValue {
                        $0.types.insert(type)
                    } else {
                        $0.types.remove(type)
                    }
                }
            }
        )
    }

    /// The delay slider, in seconds (the model stores ms).
    private var delayBinding: Binding<Double> {
        Binding(
            get: { rule.replyDelaySeconds },
            set: { newValue in
                onChange { $0.replyDelayMs = Int((newValue * 1000).rounded()) }
            }
        )
    }
}

// MARK: - Filter-log surface

/// The filter-log tab: one row per rule action (drop,
/// replace, button reply, text-box reply), newest last,
/// auto-scrolling while open. The log shows at most 200 rows
/// (the core's cap); CLEAR LOG empties the view only (the
/// file is untouched — the log is not persisted). A dropped
/// line appears here even though it never reaches chat
/// history — the log is the audit trail for drops (D-U65-10).
/// The log never carries the original message body.
struct OmnifilterFilterLogView: View {
    var entries: [MacFilterLogEntry]
    var sessionAttached: Bool
    var onRefresh: () -> Void
    var onClear: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Every auto-reply and every drop is logged here, visibly — the filter's actions are inspectable, never silent.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Refresh") { onRefresh() }
                    .disabled(!sessionAttached)
                Button("Clear Log") { onClear() }
                    .disabled(!sessionAttached || entries.isEmpty)
                    .help("Clears the view only — the file is untouched; the log is not persisted.")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            if !sessionAttached {
                Text("The filter log needs a live session.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if entries.isEmpty {
                Text("No filter actions yet this session.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(Array(entries.enumerated()), id: \.offset) { _, entry in
                    HStack(spacing: 8) {
                        Text(entry.timeText)
                            .font(.system(.body, design: .monospaced))
                        Text(entry.ruleName.isEmpty ? "Untitled rule" : entry.ruleName)
                            .frame(width: 140, alignment: .leading)
                            .lineLimit(1)
                        Text(entry.actionChip)
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            .frame(width: 90)
                        Text(entry.action)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
        }
    }
}
