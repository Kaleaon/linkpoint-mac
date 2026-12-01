import Foundation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides the store's file
// round-trip below) that touches the generated framework for
// Omnifilter / CmdLine. It is written against the standard
// Kotlin/Native Obj-C export shapes for the base symbols named
// in docs/OMNIFILTER-MACOS.md — it has NOT been compiled
// against a built framework (no Xcode on this VM; base Apple
// targets UNVERIFIED), and no live `ViewerSession` exists in
// the shell yet, so no live session exists to construct this
// adapter with. The adapter takes the session as an init
// parameter on purpose: it cannot be used before a session
// exists, and it never opens a UDP circuit or a login on its
// own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the
// module name itself is the first thing to confirm) and
// correct, in this file only:
//   * the `import` below and every `LinkpointBase.`
//     qualification;
//   * `ViewerSession.omnifilterSettings` / `.cmdLineSettings`
//     / `.filterLog` — public `val`s of type
//     `StateFlow<OmnifilterSettings>` /
//     `StateFlow<CmdLineSettings>` /
//     `StateFlow<List<FilterLogEntry>>` (ViewerSession.kt:
//     541-555); the `.value` read is the CameraSessionAdapter
//     precedent (`session.cameraPresetSettings.value`);
//     confirm the Kotlin `List` → NSArray and `Set` → NSSet
//     bridging spelled here, and that reading `.value` from
//     the main actor is safe (the camera adapter does the same);
//   * `OmnifilterSettings(enabled:selectedRuleSet:ruleSets:)`
//     / `OmnifilterRuleSet(name:rules:)` /
//     `MessageRule(name:enabled:order:sender:senderMatch:
//     senderCaseInsensitive:content:contentMatch:
//     contentCaseInsensitive:region:ownerId:types:chatReplace:
//     buttonReply:textBoxReply:replyDelayMs:)` — Kotlin data
//     classes; confirm the generated initializer's parameter
//     labels + order (Kotlin constructor order), the
//     `Int` → `Int32` mapping for `order` / `replyDelayMs`,
//     the `Double` mapping for `replyDelaySeconds`, and that
//     `ownerId: Uuid?` takes an optional;
//   * `Uuid.fromString(_:)` — the string→Uuid factory; confirm
//     it throws / returns nil on a malformed string the way
//     spelled here (the core's `runCatching { Uuid.fromString
//     }` implies a throwing factory; the editor pre-validates
//     the shape, so a throw here is a bug, not a user error);
//     and `uuid.description` for the Uuid→String direction
//     (the MacroSessionAdapter precedent uses `.description`
//     for `fromId`);
//   * `MessageSourceType` / `FieldMatchKind` enum case names
//     (Swift `.localChat` / `.groupChat` / ... — Kotlin
//     UPPER_SNAKE / PascalCase names lower-camel-cased by the
//     exporter) and their `firestormOrdinal` Int properties;
//   * `OmnifilterSettings.serialize()` / `.parse(text:)`
//     (companion `parse` — confirm it exports as a type method
//     and that a corrupt body returns the DEFAULT rather than
//     throwing, matching the core's `runCatching`);
//   * `ViewerSession.updateOmnifilterSettings(settings:)` /
//     `.loadOmnifilterSettings(text:)` /
//     `.omnifilterSettingsText()` (ViewerSession.kt:5259-5269),
//     `.importOmnifilterRuleSet(name:body:)` /
//     `.exportOmnifilterRuleSet(name:)` / `.clearFilterLog()`
//     (:5278-5295) — confirm the `OmnifilterImportResult`
//     sealed-class export shape (`.Imported` / `.Rejected`
//     subclasses; the generated subclass names are the one
//     thing this file cannot guess — until the header names
//     them, the result is rendered with the core's own
//     `toString` where typed access is impossible);
//   * `CmdLineSettings` / `CmdLine.Command` — see
//     CmdLineSessionAdapter.swift's banner, same confirmations.
// Do NOT work around a mismatch by re-implementing the
// matcher, the LLSD format, the notecard parse, or the
// enforcement gate in Swift: shared behaviour travels via
// linkpoint-base, always. The shell hands the core TEXT and
// reads back the RESULT.

import LinkpointBase

// MARK: - The adapter

/// The Omnifilter half of the base session, behind a class the
/// message-rules window drives once a session is connected.
/// Constructed with the live `ViewerSession` — never before one
/// exists.
///
/// Threading: the core owns the matcher, the hooks, the
/// auto-answer delays, and the filter-log cap (200 rows); this
/// adapter adds no thread of its own. Reads of the three
/// StateFlows are synchronous `.value` snapshots (the camera
/// adapter precedent) — the editor polls the log on a 1 s
/// timer while open (WinUI spec §4 / §9.1) instead of
/// subscribing, so no 1 Hz event flood and no new event kind.
final class LinkpointBaseOmnifilterAdapter {
    private let session: LinkpointBase.ViewerSession

    init(session: LinkpointBase.ViewerSession) {
        self.session = session
    }

    // MARK: Settings

    /// Push the shell's settings into the core
    /// (`ViewerSession.updateOmnifilterSettings`). The shell
    /// persists them (`MacOmnifilterStore`); the core owns the
    /// shape and the defaults. Call on connect and after every
    /// editor change while connected. Settings are per-account
    /// and survive disconnect — the core never clears them.
    func applySettings(_ settings: MacOmnifilterSettings) {
        session.updateOmnifilterSettings(settings: settings.toBase())
    }

    /// The core's current settings, as the shell model
    /// (`ViewerSession.omnifilterSettings.value`).
    func currentSettings() -> MacOmnifilterSettings {
        MacOmnifilterSettings(base: session.omnifilterSettings.value)
    }

    /// Load the store's file text into the core
    /// (`ViewerSession.loadOmnifilterSettings`). Null text =
    /// defaults (OFF). Call once on connect, before the first
    /// apply — the core parses tolerantly and fails safe to OFF.
    func loadSettings(text: String?) {
        session.loadOmnifilterSettings(text: text)
    }

    /// The core's settings as the shell's per-account file text
    /// (`ViewerSession.omnifilterSettingsText()` — the core's
    /// own serialize, D-U65-M1). The store writes this text.
    func settingsText() -> String {
        session.omnifilterSettingsText()
    }

    // MARK: Rule-set notecards (import / export)

    /// Import one Firestorm notecard body as a rule set named
    /// [name] (`ViewerSession.importOmnifilterRuleSet`). The
    /// body's own name is ignored — the set is stored under
    /// the name given here. A duplicate name is rejected, and
    /// a bad header / version > 4 is rejected; both come back
    /// as `.rejected(reason)`, never as a throw.
    func importRuleSet(name: String, body: String) -> MacOmnifilterImportResult {
        MacOmnifilterImportResult(session.importOmnifilterRuleSet(name: name, body: body))
    }

    /// Export one rule set as a Firestorm notecard body
    /// (`ViewerSession.exportOmnifilterRuleSet`), or nil when
    /// no set has that name. The inventory write itself
    /// (creating the notecard item) is shell work and is NOT
    /// done here — this returns the body text for the save
    /// panel (the notecard-inventory write is a follow-up,
    /// docs/OMNIFILTER-MACOS.md).
    func exportRuleSet(name: String) -> String? {
        session.exportOmnifilterRuleSet(name: name)
    }

    // MARK: Filter log

    /// The visible filter log, newest last, capped at 200 rows
    /// by the core (`ViewerSession.filterLog.value`). The
    /// editor polls this on a 1 s timer while open; the log is
    /// session-scoped and cleared on logout by the core.
    func filterLog() -> [MacFilterLogEntry] {
        guard let raw = session.filterLog.value as? NSArray else {
            return []
        }
        return raw.compactMap { item in
            guard let entry = item as? LinkpointBase.FilterLogEntry else {
                return nil
            }
            return MacFilterLogEntry(
                timestampMs: Int64(entry.timestampMs),
                ruleName: entry.ruleName,
                action: entry.action)
        }
    }

    /// Clear the visible filter log (`ViewerSession.clearFilterLog`).
    /// Clears the view only — the file is untouched (the log is
    /// not persisted).
    func clearFilterLog() {
        session.clearFilterLog()
    }

    // MARK: Store sync (the session cycle's seam)

    /// Load the store's file into the core on connect, then
    /// hand the core's (parsed, fail-safe) settings back to
    /// the store's model — so the editor shows what the core
    /// actually holds, not what the file claimed.
    func attachStore(_ store: MacOmnifilterStore) {
        loadSettings(text: store.loadFileText())
        let current = currentSettings()
        if current != store.settings {
            store.update(current)
        }
    }

    /// Push the store's current model into the core (on every
    /// editor change while connected).
    func pushStore(_ store: MacOmnifilterStore) {
        applySettings(store.settings)
    }
}

// MARK: - Import result (plain Swift)

/// The result of importing one notecard body. Mirrors base
/// `OmnifilterImportResult` (sealed class): `Imported` carries
/// the stored set, `Rejected` the reason.
enum MacOmnifilterImportResult: Equatable {
    case imported(MacOmnifilterRuleSet)
    case rejected(String)
}

// MARK: - Mapping: Swift model <-> core model

extension MacMessageSourceType {
    /// The core enum value.
    ///
    /// FIRST XCODE BUILD: confirm the generated case names
    /// spelled here (see the banner).
    func toBase() -> LinkpointBase.MessageSourceType {
        switch self {
        case .localChat: return .localChat
        case .groupChat: return .groupChat
        case .notice: return .notice
        case .invite: return .invite
        case .instantMessage: return .instantMessage
        case .objectChat: return .objectChat
        case .objectIm: return .objectIm
        case .dialog: return .dialog
        case .friendship: return .friendship
        case .offer: return .offer
        case .tpLure: return .tpLure
        case .tpRequest: return .tpRequest
        case .loadUrl: return .loadUrl
        }
    }

    init(base: LinkpointBase.MessageSourceType) {
        switch base {
        case .localChat: self = .localChat
        case .groupChat: self = .groupChat
        case .notice: self = .notice
        case .invite: self = .invite
        case .instantMessage: self = .instantMessage
        case .objectChat: self = .objectChat
        case .objectIm: self = .objectIm
        case .dialog: self = .dialog
        case .friendship: self = .friendship
        case .offer: self = .offer
        case .tpLure: self = .tpLure
        case .tpRequest: self = .tpRequest
        case .loadUrl: self = .loadUrl
        @unknown default: self = .localChat
        }
    }
}

extension MacFieldMatchKind {
    func toBase() -> LinkpointBase.FieldMatchKind {
        switch self {
        case .exact: return .exact
        case .substring: return .substring
        case .regex: return .regex
        }
    }

    init(base: LinkpointBase.FieldMatchKind) {
        switch base {
        case .exact: self = .exact
        case .substring: self = .substring
        case .regex: self = .regex
        @unknown default: self = .substring
        }
    }
}

extension MacMessageRule {
    /// The core data class. `hasTextBoxReply` decides whether
    /// `textBoxReply` is carried: the core writes the key
    /// always, and an empty string is a real action (submit
    /// blank) — but the Swift model must not invent a textbox
    /// reply for a rule whose action is Chat Replace or Button
    /// Reply. The mapping carries the text only when the
    /// editor's action is Text Box Reply; the core treats a
    /// missing key as "" at parse time, so the round-trip is
    /// exact for editor-written rules (an imported rule that
    /// carries a textbox reply alongside another action keeps
    /// it — `init(base:)` records presence from the core's
    /// own value, see below).
    ///
    /// FIRST XCODE BUILD: confirm the generated data-class
    /// initializer's labels + order and the Int → Int32
    /// mapping spelled here (see the banner).
    func toBase() -> LinkpointBase.MessageRule {
        LinkpointBase.MessageRule(
            name: name,
            enabled: enabled,
            order: Int32(order),
            sender: sender,
            senderMatch: senderMatch.toBase(),
            senderCaseInsensitive: senderCaseInsensitive,
            content: content,
            contentMatch: contentMatch.toBase(),
            contentCaseInsensitive: contentCaseInsensitive,
            region: region,
            ownerId: ownerId.flatMap { LinkpointBase.Uuid.fromString($0) },
            types: Set(types.map { $0.toBase() }) as NSSet,
            chatReplace: chatReplace,
            buttonReply: buttonReply,
            textBoxReply: hasTextBoxReply ? textBoxReply : "",
            replyDelayMs: Int32(replyDelayMs))
    }

    /// From the core data class. `hasTextBoxReply` is true
    /// exactly when the core's `textBoxReply` is non-empty —
    /// the core stores no separate presence flag, and its
    /// dialog hook decides by the DIALOG's shape, not by a
    /// flag: a textbox dialog (zero buttons) is ALWAYS
    /// answered with `textBoxReply` (empty submits blank),
    /// while a button dialog reads `buttonReply` only
    /// (ViewerSession.kt:5433-5450). So an empty textbox
    /// string is indistinguishable from absent in the core
    /// model — and the file round-trip is unaffected either
    /// way, because the core writes the key always. An
    /// imported rule whose only action is an empty textbox
    /// reply therefore reads back as a DROP rule in the
    /// editor; picking Text Box Reply in the editor restores
    /// the blank-submit meaning without changing the file.
    init(base: LinkpointBase.MessageRule) {
        let hasTextBox = !base.textBoxReply.isEmpty
        self.init(
            name: base.name,
            enabled: base.enabled,
            order: Int(base.order),
            sender: base.sender,
            senderMatch: MacFieldMatchKind(base: base.senderMatch),
            senderCaseInsensitive: base.senderCaseInsensitive,
            content: base.content,
            contentMatch: MacFieldMatchKind(base: base.contentMatch),
            contentCaseInsensitive: base.contentCaseInsensitive,
            region: base.region,
            ownerId: base.ownerId?.description,
            types: Set((base.types as? Set<LinkpointBase.MessageSourceType> ?? [])
                .map { MacMessageSourceType(base: $0) }),
            chatReplace: base.chatReplace,
            buttonReply: base.buttonReply,
            textBoxReply: base.textBoxReply,
            hasTextBoxReply: hasTextBox,
            replyDelayMs: Int(base.replyDelayMs))
    }
}

extension MacOmnifilterRuleSet {
    func toBase() -> LinkpointBase.OmnifilterRuleSet {
        LinkpointBase.OmnifilterRuleSet(
            name: name,
            rules: rules.map { $0.toBase() } as NSArray)
    }

    init(base: LinkpointBase.OmnifilterRuleSet) {
        self.init(
            name: base.name,
            rules: ((base.rules as? NSArray) ?? [])
                .compactMap { $0 as? LinkpointBase.MessageRule }
                .map { MacMessageRule(base: $0) })
    }
}

extension MacOmnifilterSettings {
    func toBase() -> LinkpointBase.OmnifilterSettings {
        LinkpointBase.OmnifilterSettings(
            enabled: enabled,
            selectedRuleSet: selectedRuleSet,
            ruleSets: ruleSets.map { $0.toBase() } as NSArray)
    }

    init(base: LinkpointBase.OmnifilterSettings) {
        self.init(
            enabled: base.enabled,
            selectedRuleSet: base.selectedRuleSet,
            ruleSets: ((base.ruleSets as? NSArray) ?? [])
                .compactMap { $0 as? LinkpointBase.OmnifilterRuleSet }
                .map { MacOmnifilterRuleSet(base: $0) })
    }
}

extension MacOmnifilterImportResult {
    /// From the core's sealed class.
    ///
    /// FIRST XCODE BUILD: confirm the generated subclass
    /// names spelled here (see the banner) — `Imported` /
    /// `Rejected` as separate classes is the standard
    /// Kotlin/Native sealed-class export, but the exact names
    /// are unguessable until the header is read. If they
    /// differ, fix only this initializer.
    init(_ core: LinkpointBase.OmnifilterImportResult) {
        if let imported = core as? LinkpointBase.OmnifilterImportResultImported {
            self = .imported(MacOmnifilterRuleSet(base: imported.ruleSet))
        } else if let rejected = core as? LinkpointBase.OmnifilterImportResultRejected {
            self = .rejected(rejected.reason)
        } else {
            self = .rejected("Not an Omnifilter notecard (bad header or version)")
        }
    }
}

// MARK: - The store's file round-trip (D-U65-M1)
//
// The store (Omnifilter.swift, framework-free) persists
// through these two free functions so it never writes LLSD
// itself: the core data class is the only writer/reader of
// the format. The signatures expose plain Swift types only,
// so the framework-free file can call them.

/// The core's canonical file text for [settings]
/// (`OmnifilterSettings.serialize()` — LLSD XML, header
/// `# linkpoint-omnifilter` v1).
func macOmnifilterSettingsText(_ settings: MacOmnifilterSettings) -> String {
    settings.toBase().serialize()
}

/// Parse file text into the shell model
/// (`OmnifilterSettings.parse(text)` — tolerant, fails safe
/// to DEFAULT/OFF on corrupt input).
func macOmnifilterSettingsFromText(_ text: String) -> MacOmnifilterSettings {
    MacOmnifilterSettings(base: LinkpointBase.OmnifilterSettings.parse(text: text))
}
