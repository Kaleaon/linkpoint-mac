import Foundation
import LinkpointBase
import Observation

// MARK: - FIRST XCODE BUILD: confirm the base export spellings
//
// This file is the ONLY place (besides the presence
// views, which touch no framework) that wires
// presence to the generated framework. It is written
// against the standard Kotlin/Native Obj-C export
// shapes for the base symbols named below — every
// one of them is ALREADY used by an in-tree adapter,
// so no new export shape is guessed here; the list
// is the confirmation checklist for the first Xcode
// build, not a set of unknowns (no Xcode on this VM;
// base Apple targets UNVERIFIED). It has NOT been
// compiled against a built framework, and no live
// `ViewerSession` exists in the shell yet, so no
// live session exists to construct this adapter
// with. The adapter takes the session as an attach
// parameter on purpose: it cannot be used before a
// session exists, and it never opens a UDP circuit
// or a login on its own.
//
// Confirm, in the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h):
//   * `ViewerSession.startAnimation(animId:)` and
//     `.stopAnimation(animId:)` — public funs
//     (`ViewerSession.kt:2803` / `:2810`, read at
//     local base-seed `c7a163f`; remote base main
//     was `f251ca87` at the last heads read — the
//     two funs are the MacClientAo adapter's
//     precedent, `session.startAnimation(animId:
//     uuid)`); one AgentAnimation toggle out each,
//     remembered in the core's `ownAnimations`.
//     Both call `requireConnected()` in the core,
//     so this adapter NEVER calls them without
//     first reading `state` — a Kotlin exception
//     crossing into Swift would abort the app.
//   * `ViewerSession.state` — a public `val` of
//     type `StateFlow<ConnectionState>`
//     (`ViewerSession.kt:112-113`); the `.value`
//     read is the voice-controller precedent
//     (`session.voice.state.value as?
//     LinkpointBase.VoiceSessionState`); the enum
//     entry spells `LinkpointBase.ConnectionState
//     .connected` (the same lowercased-first-letter
//     export as `VoiceSessionState.connected`).
//   * `LinkpointBase.Uuid.fromString(_:)` — the
//     AO adapter's precedent (optional, nil on a
//     bad id); the ids here come from the
//     in-tree `MacBuiltInAnimations` table, so a
//     nil is a table bug, never a user input.
// Do NOT work around a mismatch by re-implementing
// the presence arm, the auto-reply send, or the
// teleport decline in Swift: shared behaviour
// travels via linkpoint-base, always. The shell
// holds the config and applies the animation
// sync the core already exports; the live
// auto-reply / decline / AWAY-flag arm waits on
// the base presence surface (B343-1..B343-3 in
// docs/MIRROR-CYCLE-343.md).

// MARK: - The adapter

/// The presence half of the base session, behind a
/// class the presence window + alt switcher drive
/// once a session is connected. Attached with the
/// live `ViewerSession` — never before one exists.
///
/// Threading: the core owns the session; this
/// adapter adds no thread of its own. Status changes
/// apply synchronously through the core's public
/// animation pair (the AO adapter's precedent).
///
/// What this adapter DOES (the shell-side half):
/// persist the Away / Busy messages + the decline
/// flag (the trunk's `Prefs` keys), hold the
/// session-lived status (always Online at launch),
/// clear the auto-reply history on returning to
/// Online (the trunk's `setPresence` rule), and
/// sync the Away / Busy built-in animations through
/// `startAnimation` / `stopAnimation` while
/// attached + connected.
///
/// What it does NOT do (base-blocked, B343-1..
/// B343-3): send auto-replies to incoming IMs, decline
/// teleport offers while Busy, or set the
/// AgentControl.AWAY flag on agent updates — base
/// has no presence config, no BUSY_AUTO_RESPONSE /
/// DENY_LURE dialog codes, and no public agent-update
/// flag surface. The settings window says so in
/// plain words; nothing here pretends otherwise.
@MainActor
@Observable
public final class MacPresenceSessionAdapter {
    /// The live presence config: the stored messages
    /// + flag, with the session-lived status. The
    /// views read this; the adapter owns it.
    public private(set) var config: MacPresenceConfig = MacPresenceStore.loadConfig()
    /// True while a live session is attached. The
    /// views read "Not connected" until the session
    /// cycle attaches one; the config still persists
    /// without a session (the LOD precedent).
    public private(set) var isAttached: Bool = false
    /// One-line status for the presence window
    /// subtitle (the trunk's `system("Presence set
    /// to …")` line, as a read-out).
    public private(set) var statusLine: String = "Not connected — presence settings are saved on this Mac and apply on connect."
    /// The last apply failure, in plain words, or nil
    /// when the last action succeeded. The window
    /// shows this; it never shows a stack trace.
    public private(set) var lastError: String?

    /// The auto-reply rate limiter (the trunk's
    /// `PresenceAutoReplyPolicy`). It has no live
    /// arm to feed it yet — the core's
    /// `onInstantMessage` is the caller on the
    /// trunk, and base has no presence hook (B343-2)
    /// — but the policy object is the port the
    /// base-landing cycle wires in, and its rules
    /// are verified by the cycle's vector check.
    public let autoReplyPolicy = MacPresenceAutoReplyPolicy()

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?

    // MARK: Session cycle

    /// Attach the live session. The session cycle
    /// calls this once a `ViewerSession` exists. The
    /// auto-reply history resets so a previous
    /// login's per-sender cooldowns never suppress
    /// the first reply of this login, and the
    /// current status's animation applies at once
    /// when already connected (a login that restores
    /// Away / Busy mid-session shows it, instead of
    /// waiting for the next status change).
    public func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        if !isAttached { isAttached = true }
        autoReplyPolicy.clearHistory()
        if lastError != nil { lastError = nil }
        if config.status != .online {
            syncAnimations(from: .online, to: config.status, via: session)
        }
        refreshStatusLine()
    }

    /// Detach on logout / teardown. The config
    /// stays (messages + flag are viewer settings,
    /// not session state) but the status returns to
    /// Online — the trunk's launch restore, applied
    /// here because a detached adapter holds no
    /// presence to mirror. The core's own animations
    /// are cleared by the disconnect itself
    /// (`ownAnimations` is cleared on disconnect),
    /// so no stop is sent here — the circuit is
    /// gone, and sending into it would be faked
    /// traffic.
    public func detach() {
        session = nil
        if isAttached { isAttached = false }
        if config.status != .online {
            config = MacPresenceConfig(
                status: .online,
                awayMessage: config.awayMessage,
                busyMessage: config.busyMessage,
                busyAutoDeclineTp: config.busyAutoDeclineTp)
        }
        autoReplyPolicy.clearHistory()
        if lastError != nil { lastError = nil }
        refreshStatusLine()
    }

    /// Alias the session window's Log Out path uses,
    /// matching the other adapters'
    /// `resetOnDisconnected` spelling.
    public func resetOnDisconnected() {
        detach()
    }

    // MARK: Presence verbs

    /// Set the presence status (the trunk's
    /// `ViewerHost.setPresenceStatus` → core
    /// `setPresence`). A no-op when unchanged (the
    /// trunk's early return). Returning to Online
    /// clears the auto-reply history at once. While
    /// attached + connected the Away / Busy
    /// built-in animation syncs through the public
    /// pair; while unattached the status still
    /// changes locally (the window shows it) and the
    /// animation applies on attach.
    public func setPresenceStatus(_ status: MacPresenceStatus) {
        let previous = config.status
        guard previous != status else { return }
        config = MacPresenceConfig(
            status: status,
            awayMessage: config.awayMessage,
            busyMessage: config.busyMessage,
            busyAutoDeclineTp: config.busyAutoDeclineTp)
        if status == .online {
            autoReplyPolicy.clearHistory()
        }
        if let session = session {
            syncAnimations(from: previous, to: status, via: session)
        }
        let line = "Presence set to \(status.label)."
        if statusLine != line { statusLine = line }
        if lastError != nil { lastError = nil }
    }

    /// Save the Away / Busy messages + the decline
    /// flag (the trunk's `ViewerHost
    /// .updatePresenceSettings`). Persists at once
    /// (the trunk's `Prefs` write) and keeps the
    /// current status — settings never flip the
    /// status on their own.
    public func updatePresenceSettings(
        awayMessage: String,
        busyMessage: String,
        busyAutoDeclineTp: Bool
    ) {
        let updated = MacPresenceConfig(
            status: config.status,
            awayMessage: MacPresenceConfig.capped(awayMessage),
            busyMessage: MacPresenceConfig.capped(busyMessage),
            busyAutoDeclineTp: busyAutoDeclineTp)
        if updated != config {
            config = updated
            MacPresenceStore.saveConfig(config)
        }
        if statusLine != "Presence settings saved." {
            statusLine = "Presence settings saved."
        }
        if lastError != nil { lastError = nil }
    }

    // MARK: Animation sync

    /// The trunk's `setPresence` animation half:
    /// stop the previous status's built-in animation
    /// (if any) and start the new one (if any) —
    /// one AgentAnimation toggle each, through the
    /// core's public pair. Guarded on the core's
    /// connected state first: both funs call
    /// `requireConnected()` in the core, and a
    /// Kotlin exception crossing into Swift would
    /// abort the app. Not connected means the
    /// status still changed locally; the animation
    /// applies on the next attach / status change
    /// instead, and the window says so.
    private func syncAnimations(
        from previous: MacPresenceStatus,
        to current: MacPresenceStatus,
        via session: LinkpointBase.ViewerSession
    ) {
        guard isSessionConnected(session) else {
            let message = "Not connected — the \(current.label) animation will apply on connect."
            if lastError != message { lastError = message }
            return
        }
        if let previousUuid = previous.animationUuidString,
           let uuid = LinkpointBase.Uuid.fromString(previousUuid) {
            session.stopAnimation(animId: uuid)
        }
        if let currentUuid = current.animationUuidString,
           let uuid = LinkpointBase.Uuid.fromString(currentUuid) {
            session.startAnimation(animId: uuid)
        }
        if lastError != nil { lastError = nil }
    }

    /// The core's connected state, read the
    /// voice-controller way (`state.value` as the
    /// exported enum). Anything else — no value, a
    /// different spelling, a mid-transition read —
    /// counts as not connected: the safe side is to
    /// not send.
    private func isSessionConnected(_ session: LinkpointBase.ViewerSession) -> Bool {
        guard let state = session.state.value as? LinkpointBase.ConnectionState else { return false }
        return state == .connected
    }

    private func refreshStatusLine() {
        let line = !isAttached
            ? "Not connected — presence settings are saved on this Mac and apply on connect."
            : "Presence: \(config.status.label)."
        if statusLine != line { statusLine = line }
    }
}
