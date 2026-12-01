import Foundation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place that touches the generated
// framework for CmdLine. It is written against the standard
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
//   * `ViewerSession.cmdLineSettings` — public `val` of type
//     `StateFlow<CmdLineSettings>` (ViewerSession.kt:545-546);
//     the `.value` read is the CameraSessionAdapter precedent;
//   * `CmdLineSettings(enabled:words:)` — Kotlin data class;
//     confirm the generated initializer's parameter labels +
//     order and the `Map<String, String>` → NSDictionary
//     bridging spelled here;
//   * `CmdLine.Command` enum case names (Swift
//     `.teleportPosition` / `.teleportHeight` / ... — the
//     Kotlin UPPER_SNAKE names lower-camel-cased by the
//     exporter) and `defaultWord`;
//   * `CmdLineResult` sealed-class export shape (`.Consumed`
//     / `.NotACommand` / `.Disabled` — the generated subclass
//     names are the one thing this file cannot guess; until
//     the header names them, the result is rendered with the
//     core's own `toString` where typed access is impossible);
//   * `ViewerSession.sendChatLine(text:chatType:channel:)` /
//     `.runChatCommand(line:)` (ViewerSession.kt:5547-5574) —
//     Kotlin `suspend fun`s; confirm the completion-handler
//     shape spelled here (the login service's
//     `withCheckedThrowingContinuation` pattern is the model)
//     and that a thrown Kotlin exception crosses as NSError;
//   * `ViewerSession.updateCmdLineSettings(settings:)` /
//     `.loadCmdLineSettings(text:)` / `.cmdLineSettingsText()`
//     (ViewerSession.kt:5460-5470),
//     `.setDrawDistance(meters:)` / `.drawDistanceMeters()`
//     (:5480-5495), `.setBandwidthKbps(kbps:)` /
//     `.bandwidthKbps()` (:5495-5505), `.clearChat()` (:5505);
//     confirm the Kotlin `Float` → Swift `Float` mapping for
//     the draw-distance verbs and `Int` → `Int32` for the
//     bandwidth verbs.
// Do NOT work around a mismatch by re-implementing the word
// table, the parsing, the evaluator, or the dispatch in Swift:
// shared behaviour travels via linkpoint-base, always. The
// shell hands the core TEXT and reads back the RESULT.

import LinkpointBase

// MARK: - The adapter

/// The CmdLine half of the base session, behind a class the
/// chat composer drives once a session is connected.
/// Constructed with the live `ViewerSession` — never before one
/// exists.
///
/// The composer calls `sendChatLine` for every non-macro line
/// (steps 5–6 of `MacChatComposer`'s pipeline): the core
/// matches the first word against the configured words, runs
/// the command, and reports as a local system line — or sends
/// the line as chat when it is not a command. The shell never
/// sees the word table's decision except as the returned Bool.
final class LinkpointBaseCmdLineAdapter {
    private let session: LinkpointBase.ViewerSession

    init(session: LinkpointBase.ViewerSession) {
        self.session = session
    }

    // MARK: Sending chat (the composer's one call)

    /// Send a channel-0 chat line through the CmdLine
    /// interceptor (`ViewerSession.sendChatLine`): a command
    /// word is consumed — its report goes out as a local
    /// system line — and anything else is sent as chat.
    /// Returns true when the line was consumed. Non-zero
    /// channels bypass CmdLine entirely (D65.15) and are sent
    /// as chat. The default `chatType` 1 is Say (the core's
    /// default); the composer passes 0/1/2 for whisper/say/
    /// shout when the chat-type triggers land.
    func sendChatLine(_ text: String, chatType: Int32 = 1, channel: Int32 = 0) async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            session.sendChatLine(text: text, chatType: chatType, channel: channel) { consumed, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: consumed ?? false)
                }
            }
        }
    }

    /// Run one chat-bar line as a CmdLine command
    /// (`ViewerSession.runChatCommand`): after the shell's
    /// gesture expansion and trim, the first word is matched
    /// against the configured words. A line whose first word
    /// is no command is not a command. Grid verbs report "Not
    /// connected" while offline; local verbs (calc, rolld,
    /// clrchat, cpcampos) work offline. A malformed command is
    /// consumed with a usage report — it is never sent as chat.
    func runChatCommand(_ line: String) async throws -> MacCmdLineResult {
        let result: LinkpointBase.CmdLineResult = try await withCheckedThrowingContinuation { continuation in
            session.runChatCommand(line: line) { runResult, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let runResult {
                    continuation.resume(returning: runResult)
                } else {
                    continuation.resume(throwing: CmdLineAdapterError.bridgingFailure("runChatCommand returned neither a result nor an error"))
                }
            }
        }
        return MacCmdLineResult(result)
    }

    // MARK: Settings

    /// Push the shell's settings into the core
    /// (`ViewerSession.updateCmdLineSettings`). The shell
    /// persists them (`MacCmdLineStore`); the core owns the
    /// shape and the defaults. Call on connect and after every
    /// Settings-pane change while connected. Settings are
    /// per-account and survive disconnect — the core never
    /// clears them.
    func applySettings(_ settings: MacCmdLineSettings) {
        session.updateCmdLineSettings(settings: settings.toBase())
    }

    /// The core's current settings, as the shell model
    /// (`ViewerSession.cmdLineSettings.value`).
    func currentSettings() -> MacCmdLineSettings {
        MacCmdLineSettings(base: session.cmdLineSettings.value)
    }

    /// Load the store's file text into the core
    /// (`ViewerSession.loadCmdLineSettings`). Null text =
    /// defaults (ON, Firestorm words). Call once on connect,
    /// before the first apply.
    func loadSettings(text: String?) {
        session.loadCmdLineSettings(text: text)
    }

    /// The core's settings as the shell's per-account file text
    /// (`ViewerSession.cmdLineSettingsText()` — the core's own
    /// serialize). The store writes this text.
    func settingsText() -> String {
        session.cmdLineSettingsText()
    }

    // MARK: The `dd` / `bw` / `clrchat` verbs

    /// The effective draw distance in metres: the `dd`
    /// override, else the viewer-mode default
    /// (`ViewerSession.drawDistanceMeters()`).
    func drawDistanceMeters() -> Float {
        session.drawDistanceMeters()
    }

    /// Set the per-login draw-distance override (`dd`,
    /// clamped 16..1024 m — D65.10) and push it live on the
    /// next AgentUpdate (`ViewerSession.setDrawDistance`).
    /// Cleared on disconnect. Returns the clamped value.
    func setDrawDistance(_ meters: Float) -> Float {
        session.setDrawDistance(meters: meters)
    }

    /// The bandwidth target in KBPS (`ViewerSession.bandwidthKbps()`).
    func bandwidthKbps() -> Int {
        Int(session.bandwidthKbps())
    }

    /// Set the bandwidth target in KBPS (`bw`, clamped
    /// 50..3000 — D65.11) and push a rescaled AgentThrottle
    /// live (`ViewerSession.setBandwidthKbps`). Cleared on
    /// disconnect; the next region entry re-sends the current
    /// target. Returns the clamped value.
    func setBandwidthKbps(_ kbps: Int) -> Int {
        Int(session.setBandwidthKbps(kbps: Int32(kbps)))
    }

    /// Clear the chat transcript (`clrchat`,
    /// `ViewerSession.clearChat`). Clears the view's rows only
    /// — the history store is untouched (U-54 owns history).
    func clearChat() {
        session.clearChat()
    }

    // MARK: Store sync (the session cycle's seam)

    /// Load the store's file into the core on connect, then
    /// hand the core's (parsed, fail-safe) settings back to
    /// the store's model.
    func attachStore(_ store: MacCmdLineStore) {
        loadSettings(text: store.loadFileText())
        let current = currentSettings()
        if current != store.settings {
            store.update(current)
        }
    }

    /// Push the store's current model into the core (on every
    /// Settings-pane change while connected).
    func pushStore(_ store: MacCmdLineStore) {
        applySettings(store.settings)
    }
}

/// The adapter's own failures — the core never throws out of
/// `runChatCommand` except on a cancelled scope, so a nil
/// result here means the bridging itself failed, not the
/// command.
enum CmdLineAdapterError: Error, LocalizedError {
    case bridgingFailure(String)

    var errorDescription: String? {
        switch self {
        case .bridgingFailure(let detail):
            return "The CmdLine call came back without a result (\(detail))."
        }
    }
}

// MARK: - Mapping: Swift model <-> core model

extension MacCmdLineCommand {
    /// The core enum value.
    ///
    /// FIRST XCODE BUILD: confirm the generated case names
    /// spelled here (see the banner).
    func toBase() -> LinkpointBase.CmdLineCommand {
        switch self {
        case .teleportPosition: return .teleportPosition
        case .teleportHeight: return .teleportHeight
        case .teleportGround: return .teleportGround
        case .teleportHome: return .teleportHome
        case .teleportRegion: return .teleportRegion
        case .drawDistance: return .drawDistance
        case .uuidToName: return .uuidToName
        case .offerTeleport: return .offerTeleport
        case .calc: return .calc
        case .cameraCopy: return .cameraCopy
        case .cameraPaste: return .cameraPaste
        case .dice: return .dice
        case .bandwidth: return .bandwidth
        case .animationOverride: return .animationOverride
        case .clearChat: return .clearChat
        case .teleportToCamera: return .teleportToCamera
        case .teleportToPerson: return .teleportToPerson
        case .touch: return .touch
        case .sitOn: return .sitOn
        case .standUp: return .standUp
        }
    }

    init(base: LinkpointBase.CmdLineCommand) {
        switch base {
        case .teleportPosition: self = .teleportPosition
        case .teleportHeight: self = .teleportHeight
        case .teleportGround: self = .teleportGround
        case .teleportHome: self = .teleportHome
        case .teleportRegion: self = .teleportRegion
        case .drawDistance: self = .drawDistance
        case .uuidToName: self = .uuidToName
        case .offerTeleport: self = .offerTeleport
        case .calc: self = .calc
        case .cameraCopy: self = .cameraCopy
        case .cameraPaste: self = .cameraPaste
        case .dice: self = .dice
        case .bandwidth: self = .bandwidth
        case .animationOverride: self = .animationOverride
        case .clearChat: self = .clearChat
        case .teleportToCamera: self = .teleportToCamera
        case .teleportToPerson: self = .teleportToPerson
        case .touch: self = .touch
        case .sitOn: self = .sitOn
        case .standUp: self = .standUp
        @unknown default: self = .calc
        }
    }
}

extension MacCmdLineSettings {
    func toBase() -> LinkpointBase.CmdLineSettings {
        LinkpointBase.CmdLineSettings(
            enabled: enabled,
            words: words as NSDictionary)
    }

    init(base: LinkpointBase.CmdLineSettings) {
        self.init(
            enabled: base.enabled,
            words: (base.words as? [String: String]) ?? [:])
    }
}

extension MacCmdLineResult {
    /// From the core's sealed class.
    ///
    /// FIRST XCODE BUILD: confirm the generated subclass
    /// names spelled here (see the banner) — `Consumed` /
    /// `NotACommand` / `Disabled` as separate classes is the
    /// standard Kotlin/Native sealed-class export, but the
    /// exact names are unguessable until the header is read.
    /// If they differ, fix only this initializer.
    init(_ core: LinkpointBase.CmdLineResult) {
        if let consumed = core as? LinkpointBase.CmdLineResultConsumed {
            self = .consumed(consumed.report)
        } else if core is LinkpointBase.CmdLineResultNotACommand {
            self = .notACommand
        } else if core is LinkpointBase.CmdLineResultDisabled {
            self = .disabled
        } else {
            self = .notACommand
        }
    }
}
