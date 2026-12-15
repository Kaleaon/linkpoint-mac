import Foundation
import Observation
import SwiftUI

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides LinkpointBaseLoginService.swift)
// that touches the generated framework for animation override. It is
// written against the standard Kotlin/Native Obj-C export shapes for
// the base symbols named in docs/ANIMATION-OVERRIDE-MACOS.md — it has
// NOT been compiled against a built framework (no Xcode on this VM;
// base Apple targets UNVERIFIED), and no live `ViewerSession` exists
// in the shell yet, so no live session exists to construct this
// adapter with. The adapter takes the session as an attach parameter
// on purpose: it cannot be used before a session exists, and it
// never opens a UDP circuit or a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the module
// name itself is the first thing to confirm: Kotlin/Native derives it
// from the base project name `linkpoint-base`, so it may arrive as
// `LinkpointBase` or `linkpoint_base`) and correct, in this file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `ViewerSession.animationOverride` — public `val
//     animationOverride: AoEngine` (ViewerSession.kt:430);
//   * `ViewerSession.setAnimationOverrideEnabled(enabled:)`
//     (ViewerSession.kt:2210), `.selectAoSet(set:)`
//     (:2215), `.updateAoState(state:config:)` (:2221),
//     `.cycleAoStateNext()` (:2226), `.cycleAoStatePrevious()`
//     (:2231), `.reassertAlwaysAnimations()` (:2236),
//     `.aoCurrentState()` (:2198 — returns `AoState?`),
//     `.aoPlaying()` (:2201 — returns `Set<Uuid>`);
//   * `AoSet` — Kotlin data class (AnimationOverride.kt): confirm
//     the constructor's parameter labels and order (name,
//     inventoryId, sitOverride, smart, mouselookStandDisable,
//     states) — Kotlin default arguments do NOT cross into Swift,
//     so all six parameters are passed explicitly here;
//   * `AoStateConfig` / `AoStep` / `AoTrack` / `AoAnimation` —
//     Kotlin data classes; confirm each constructor's labels and
//     order (see docs/ANIMATION-OVERRIDE-MACOS.md §3 for the
//     field lists), and that `AoStateConfig.state` takes the
//     `AoState` enum;
//   * `AoState` — Kotlin enum (26 cases); confirm the Swift case
//     spellings (`.standing` … `.always`) and that the enum
//     crosses as an Obj-C enum rather than a class;
//   * `AoSet.toLlsdXml()` — the instance serial form, and
//     `AoSet.fromLlsdXml(xml:)` — the companion parse; confirm
//     whether the companion surfaces as
//     `AoSet.companion.fromLlsdXml(xml:)` (the `Messages.*
//     .companion` precedent) or as a static on the class;
//   * `Uuid.companion.fromString(_:)` — the strict-canonical
//     parse (base docs/UUID-DECISION.md); confirm the companion
//     shape, and whether `Uuid.toString()` surfaces as
//     `description` (the Animesh adapter precedent uses
//     `.description` on the Uuid it reads);
//   * `Map<AoState, AoStateConfig>` → NSDictionary bridging
//     with `AoState` keys (the Animesh `Map<Uuid, …>` precedent
//     uses NSDictionary iteration — confirm the same shape holds
//     for enum keys);
//   * `Set<Uuid>` → NSSet bridging for `aoPlaying()`.
// Do NOT work around a mismatch by re-implementing the engine,
// the signal diff, the effective playlist, or the LLSD serial
// form in Swift: shared behaviour travels via linkpoint-base,
// always. The shell reads the core's results and hands the core
// the actions; the per-account file holds the core's own bytes.

import LinkpointBase

// MARK: - The adapter

/// The animation-override half of the base session, behind a
/// class the Settings window's Animation Override pane drives
/// once a session is connected. Attached with the live
/// `ViewerSession` — never before one exists.
///
/// Threading: the core owns the engine, the signal diff, the
/// effective playlist, and the tick loop (100 ms, the session's
/// own job — ViewerSession.kt:2906); this adapter adds no thread
/// of its own. The set files are written on the main actor: one
/// save per change, atomic, from the core's own `toLlsdXml()`.
///
/// Account: the adapter follows the login like the Area Search
/// adapter — a new account loads that account's selected set
/// into the core; a logout clears the live read-out but never
/// the files, and never clears the core's set itself (the next
/// login loads its own set over it).
@MainActor
@Observable
final class MacAnimationOverrideSessionAdapter {

    /// True while the override is enabled in the core
    /// (`AoEngine.enabled`). The pane toggles this; the core
    /// starts the Always animations and stops the overridden
    /// built-in on the enable transition (and only there).
    private(set) var isEnabled: Bool = false
    /// The name of the selected set, or nil when none is
    /// selected. The pane lists the account's set files; the
    /// selection persists per account (the store owns it).
    private(set) var selectedSetName: String?
    /// The AO state currently driving a step, from the last
    /// signaled built-in (nil when none). Nil while no session
    /// is attached — the pane shows "Not connected" then.
    private(set) var currentState: MacAoState?
    /// The AO animation ids the engine currently has started
    /// (steps + tracks + Always), as strings. Empty while no
    /// session is attached.
    private(set) var playing: [String] = []
    /// True while a live session is attached. The pane reads
    /// "Not connected" until the session cycle attaches one.
    private(set) var isConnected: Bool = false
    /// The last load / save / apply failure, in plain words, or
    /// nil when the last action succeeded. The pane shows this;
    /// it never shows a stack trace.
    private(set) var lastError: String?

    /// The account the set files belong to, or nil when signed
    /// out. Set by the app on login change.
    private(set) var account: String?

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?

    // MARK: - Session cycle

    /// Attach the live session. The session cycle calls this
    /// once a `ViewerSession` exists, then pushes the stored
    /// selection with `applySettings(_:)` — the adapter holds
    /// no selection of its own until then, so attach loads
    /// nothing and applies nothing. Until then the adapter
    /// holds no read-out and the pane never applies.
    func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        if isConnected != true { isConnected = true }
        refreshReadout()
    }

    /// Detach on logout / teardown. The read-out clears with
    /// the session; the set files are untouched, and the core's
    /// set is left as-is: the next login loads its own set
    /// over it.
    func detach() {
        session = nil
        if isConnected != false { isConnected = false }
        if currentState != nil { currentState = nil }
        if playing != [] { playing = [] }
        if lastError != nil { lastError = nil }
        if isEnabled != false { isEnabled = false }
    }

    /// Alias the session window's Log Out path uses, matching
    /// the other adapters' `resetOnDisconnected` spelling.
    func resetOnDisconnected() {
        detach()
    }

    // MARK: - Account

    /// Point the adapter at an account (called when the login
    /// changes): the pane's set list re-reads from that
    /// account's folder. The selection mirror clears — the app
    /// calls `applySettings(_:)` with the new account's stored
    /// selection immediately after `setAccount` (same onChange
    /// closure), so the core never serves the old account's set
    /// to the new login. Signed out it holds no sets and writes
    /// nothing. This method touches no core state itself.
    func setAccount(_ account: String?) {
        if self.account != account { self.account = account }
        if selectedSetName != nil { selectedSetName = nil }
        if isEnabled != false { isEnabled = false }
    }

    /// Push a stored selection into the core — the session
    /// cycle's apply path (the LOD `lodFactor` pattern): the
    /// app calls this after `attach(session:)` and after
    /// `setAccount(_:)`, and the Settings pane's onChange
    /// calls it on every selection change. Guarded, so
    /// repeated calls with the same selection are no-ops: the
    /// core's `selectSet` stops everything and restarts, so it
    /// must never run when nothing changed.
    func applySettings(_ settings: MacAnimationOverrideSettings) {
        setEnabled(settings.enabled)
        selectSet(named: settings.selectedSetName)
    }

    // MARK: - Verbs (the session surface, ViewerSession.kt:2198-2236)

    /// Enable or disable the override in the core. Enabling
    /// starts the Always animations, stops the overridden
    /// built-in on the sim, and re-applies the override for
    /// the last signaled motion; disabling stops every AO
    /// animation and restores the Linden one. The transition
    /// toggles go out as one batched AgentAnimation message.
    /// The enable-time built-in STOP is the one place the
    /// overridden built-in itself is stopped (Firestorm
    /// enable():796 — the normal override start path sends
    /// no STOP for it).
    /// A repeated call with the same value is a no-op — the
    /// core's `enable()` already guards it, and the mirror
    /// must not re-apply a value the core already holds.
    /// Persists the flag in the store (the caller owns the
    /// store write — see `AnimationOverrideSettingsStore`).
    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        session?.setAnimationOverrideEnabled(enabled: enabled)
        refreshReadout()
    }

    /// Select the active AO set (nil deselects); the new set
    /// takes over the current motion when enabled. The set is
    /// loaded from the account's file first — a missing file
    /// leaves the selection unchanged and records the error.
    /// Re-selecting the set that is already selected is a
    /// no-op (the core's `selectSet` stops everything and
    /// restarts, so it must never run when nothing changed);
    /// a hand-edited file is picked up on the next login,
    /// when the mirror clears and the set is selected fresh.
    func selectSet(named name: String?) {
        guard name != selectedSetName else { return }
        guard let name else {
            selectedSetName = nil
            session?.selectAoSet(set: nil)
            refreshReadout()
            return
        }
        guard let account, let set = loadSet(named: name, account: account) else {
            if lastError != "No animation-override set named “\(name)” for this account." { lastError = "No animation-override set named “\(name)” for this account." }
            return
        }
        selectedSetName = name
        if lastError != nil { lastError = nil }
        session?.selectAoSet(set: set)
        refreshReadout()
    }

    /// Replace one state's configuration in the active set; a
    /// playing state re-syncs its step and tracks. The updated
    /// set is saved back to the account's file.
    func updateState(_ state: MacAoState, config: MacAoStateConfig) {
        guard let session, let account, let name = selectedSetName,
              var set = loadSet(named: name, account: account) else {
            if lastError != "No set is selected — pick a set before editing a state." { lastError = "No set is selected — pick a set before editing a state." }
            return
        }
        set.states[state] = config
        session.updateAoState(state: macAoCoreState(state), config: macAoCoreStateConfig(config))
        saveSet(set, account: account)
        refreshReadout()
    }

    /// Cycle the active state's step forward (the shell's next-stand).
    func cycleNext() {
        session?.cycleAoStateNext()
        refreshReadout()
    }

    /// Cycle the active state's step backward (the shell's previous-stand).
    func cyclePrevious() {
        session?.cycleAoStatePrevious()
        refreshReadout()
    }

    /// Re-assert the Always animations in full (teleport /
    /// region change, llagent.cpp:5719).
    func reassertAlways() {
        session?.reassertAlwaysAnimations()
        refreshReadout()
    }

    // MARK: - Read-out

    /// Refresh the pane's read-out from the core. A no-op
    /// while no session is attached.
    func refreshReadout() {
        guard let session else { return }
        let nextState = session.aoCurrentState().map { macAoState($0) }
        if currentState != nextState { currentState = nextState }
        let nextPlaying = (session.aoPlaying() as? Set<LinkpointBase.Uuid> ?? [])
            .map { $0.description }
            .sorted()
        if playing != nextPlaying { playing = nextPlaying }
    }

    // MARK: - Persistence (the core owns the format — D-U65-M1)

    /// Load one set from the account's file, parsed by the
    /// core's own `AoSet.fromLlsdXml`. Nil when the file is
    /// missing or unparseable — a corrupt file fails safe to
    /// "no set", never to a half-parsed set.
    func loadSet(named name: String, account: String) -> MacAoSet? {
        guard let url = MacAoSetFile.fileURL(for: name, account: account),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return nil
        }
        guard let core = LinkpointBase.AoSet.companion.fromLlsdXml(xml: text) else {
            return nil
        }
        return macAoSet(core)
    }

    /// Save one set to the account's file, serialised by the
    /// core's own `AoSet.toLlsdXml`. The write is atomic
    /// (a torn file must never be mistaken for a set); the
    /// directory is created on first use. A failed save
    /// records the error and leaves the in-core set alone.
    func saveSet(_ set: MacAoSet, account: String) {
        guard let url = MacAoSetFile.fileURL(for: set.name, account: account) else {
            if lastError != "No account is signed in — the set cannot be saved." { lastError = "No account is signed in — the set cannot be saved." }
            return
        }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try macAoCoreSet(set).toLlsdXml().write(
                to: url, atomically: true, encoding: .utf8)
            if lastError != nil { lastError = nil }
        } catch {
            if lastError != "Could not save the set “\(set.name)”: \(error.localizedDescription)" { lastError = "Could not save the set “\(set.name)”: \(error.localizedDescription)" }
        }
    }

    /// The set names on disk for the current account, by file
    /// name, sorted. Empty while signed out or before the
    /// first set is saved — an empty set list, never an error.
    func availableSetNames() -> [String] {
        MacAoSetFile.setNames(for: account)
    }
}

// MARK: - Swift ↔ core conversion (field for field, no behaviour)

/// The core `AoState` for a Swift state. FIRST XCODE BUILD:
/// confirm the Swift case spellings (see the banner).
private func macAoCoreState(_ state: MacAoState) -> LinkpointBase.AoState {
    switch state {
    case .standing: return .standing
    case .walking: return .walking
    case .running: return .running
    case .sitting: return .sitting
    case .sittingOnGround: return .sittingOnGround
    case .crouching: return .crouching
    case .crouchWalking: return .crouchWalking
    case .landing: return .landing
    case .softLanding: return .softLanding
    case .standingUp: return .standingUp
    case .falling: return .falling
    case .flyingDown: return .flyingDown
    case .flyingUp: return .flyingUp
    case .flying: return .flying
    case .flyingSlow: return .flyingSlow
    case .hovering: return .hovering
    case .jumping: return .jumping
    case .preJumping: return .preJumping
    case .turningRight: return .turningRight
    case .turningLeft: return .turningLeft
    case .typing: return .typing
    case .floating: return .floating
    case .swimmingForward: return .swimmingForward
    case .swimmingUp: return .swimmingUp
    case .swimmingDown: return .swimmingDown
    case .always: return .always
    }
}

/// The Swift state for a core `AoState`.
private func macAoState(_ state: LinkpointBase.AoState) -> MacAoState {
    switch state {
    case .standing: return .standing
    case .walking: return .walking
    case .running: return .running
    case .sitting: return .sitting
    case .sittingOnGround: return .sittingOnGround
    case .crouching: return .crouching
    case .crouchWalking: return .crouchWalking
    case .landing: return .landing
    case .softLanding: return .softLanding
    case .standingUp: return .standingUp
    case .falling: return .falling
    case .flyingDown: return .flyingDown
    case .flyingUp: return .flyingUp
    case .flying: return .flying
    case .flyingSlow: return .flyingSlow
    case .hovering: return .hovering
    case .jumping: return .jumping
    case .preJumping: return .preJumping
    case .turningRight: return .turningRight
    case .turningLeft: return .turningLeft
    case .typing: return .typing
    case .floating: return .floating
    case .swimmingForward: return .swimmingForward
    case .swimmingUp: return .swimmingUp
    case .swimmingDown: return .swimmingDown
    case .always: return .always
    @unknown default: return .standing
    }
}

/// The core `Uuid` for a Swift UUID string. FIRST XCODE BUILD:
/// confirm the companion shape (see the banner) — the parse is
/// strict-canonical, so a non-canonical string must fail here
/// rather than reach the core.
private func macAoCoreUuid(_ string: String) -> LinkpointBase.Uuid {
    LinkpointBase.Uuid.companion.fromString(string: string)
}

/// The core `AoAnimation` for a Swift animation.
private func macAoCoreAnimation(_ animation: MacAoAnimation) -> LinkpointBase.AoAnimation {
    LinkpointBase.AoAnimation(
        name: animation.name,
        assetId: macAoCoreUuid(animation.assetId),
        inventoryId: macAoCoreUuid(animation.inventoryId),
        sortOrder: Int32(animation.sortOrder))
}

/// The core `AoStep` for a Swift step.
private func macAoCoreStep(_ step: MacAoStep) -> LinkpointBase.AoStep {
    LinkpointBase.AoStep(
        name: step.name,
        inventoryId: macAoCoreUuid(step.inventoryId),
        sortOrder: Int32(step.sortOrder),
        members: step.members.map { macAoCoreAnimation($0) })
}

/// The core `AoTrack` for a Swift track.
private func macAoCoreTrack(_ track: MacAoTrack) -> LinkpointBase.AoTrack {
    LinkpointBase.AoTrack(
        name: track.name,
        inventoryId: macAoCoreUuid(track.inventoryId),
        cycle: track.cycle,
        random: track.random,
        cycleTime: track.cycleTime,
        animations: track.animations.map { macAoCoreAnimation($0) })
}

/// The core `AoStateConfig` for a Swift state configuration.
private func macAoCoreStateConfig(_ config: MacAoStateConfig) -> LinkpointBase.AoStateConfig {
    LinkpointBase.AoStateConfig(
        state: macAoCoreState(config.state),
        cycle: config.cycle,
        random: config.random,
        cycleTime: config.cycleTime,
        steps: config.steps.map { macAoCoreStep($0) },
        tracks: config.tracks.map { macAoCoreTrack($0) })
}

/// The core `AoSet` for a Swift set. The states map is built in
/// enum order (the core's `toXml` iterates `AoState.entries`
/// anyway, so the order here is cosmetic — but explicit is
/// cheaper than a debugging session).
private func macAoCoreSet(_ set: MacAoSet) -> LinkpointBase.AoSet {
    var states: [LinkpointBase.AoState: LinkpointBase.AoStateConfig] = [:]
    for state in MacAoState.allCases {
        if let config = set.states[state] {
            states[macAoCoreState(state)] = macAoCoreStateConfig(config)
        }
    }
    return LinkpointBase.AoSet(
        name: set.name,
        inventoryId: macAoCoreUuid(set.inventoryId),
        sitOverride: set.sitOverride,
        smart: set.smart,
        mouselookStandDisable: set.mouselookStandDisable,
        states: states)
}

/// The Swift set for a core `AoSet`. The states map crosses as
/// an NSDictionary keyed by `AoState` (the Animesh precedent);
/// an entry whose state or config fails to bridge is skipped,
/// never guessed.
private func macAoSet(_ core: LinkpointBase.AoSet) -> MacAoSet {
    var states: [MacAoState: MacAoStateConfig] = [:]
    if let raw = core.states as? NSDictionary {
        for case let (key as LinkpointBase.AoState, value as LinkpointBase.AoStateConfig) in raw {
            states[macAoState(key)] = macAoStateConfig(value)
        }
    }
    return MacAoSet(
        name: core.name,
        inventoryId: core.inventoryId.description,
        sitOverride: core.sitOverride,
        smart: core.smart,
        mouselookStandDisable: core.mouselookStandDisable,
        states: states)
}

/// The Swift state configuration for a core `AoStateConfig`.
private func macAoStateConfig(_ core: LinkpointBase.AoStateConfig) -> MacAoStateConfig {
    MacAoStateConfig(
        state: macAoState(core.state),
        cycle: core.cycle,
        random: core.random,
        cycleTime: core.cycleTime,
        steps: (core.steps as? [LinkpointBase.AoStep] ?? []).map { macAoStep($0) },
        tracks: (core.tracks as? [LinkpointBase.AoTrack] ?? []).map { macAoTrack($0) })
}

/// The Swift step for a core `AoStep`.
private func macAoStep(_ core: LinkpointBase.AoStep) -> MacAoStep {
    MacAoStep(
        name: core.name,
        inventoryId: core.inventoryId.description,
        sortOrder: Int(core.sortOrder),
        members: (core.members as? [LinkpointBase.AoAnimation] ?? []).map { macAoAnimation($0) })
}

/// The Swift track for a core `AoTrack`.
private func macAoTrack(_ core: LinkpointBase.AoTrack) -> MacAoTrack {
    MacAoTrack(
        name: core.name,
        inventoryId: core.inventoryId.description,
        cycle: core.cycle,
        random: core.random,
        cycleTime: core.cycleTime,
        animations: (core.animations as? [LinkpointBase.AoAnimation] ?? []).map { macAoAnimation($0) })
}

/// The Swift animation for a core `AoAnimation`.
private func macAoAnimation(_ core: LinkpointBase.AoAnimation) -> MacAoAnimation {
    MacAoAnimation(
        name: core.name,
        assetId: core.assetId.description,
        inventoryId: core.inventoryId.description,
        sortOrder: Int(core.sortOrder))
}
