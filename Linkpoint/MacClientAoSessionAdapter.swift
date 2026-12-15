import Foundation
import Observation
import SwiftUI

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides
// `MacClientAoStore.swift`, which touches no framework)
// that wires the D261 client-side AO to the generated
// framework. It is written against the standard
// Kotlin/Native Obj-C export shapes for the base symbols
// named in `docs/MIRROR-CYCLE-339.md` — it has NOT been
// compiled against a built framework (no Xcode on this
// VM; base Apple targets UNVERIFIED), and no live
// `ViewerSession` exists in the shell yet, so no live
// session exists to construct this adapter with. The
// adapter takes the session as an attach parameter on
// purpose: it cannot be used before a session exists,
// and it never opens a UDP circuit or a login on its
// own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h
// — the module name itself is the first thing to
// confirm: Kotlin/Native derives it from the base
// project name `linkpoint-base`, so it may arrive as
// `LinkpointBase` or `linkpoint_base`) and correct, in
// this file only:
//   * the `import` below and every `LinkpointBase.`
//     qualification;
//   * `ViewerSession.startAnimation(animId:)` and
//     `.stopAnimation(animId:)` — public funs
//     (ViewerSession.kt:2803 / :2810, read at base
//     remote main f251ca87, blob 1188ea69…): one
//     AgentAnimation toggle out each, remembered in the
//     core's `ownAnimations` so `stopAllAnimations`
//     can stop them later. These two are ALREADY called
//     by `TextModeSessionAdapter` — the spelling there
//     is the precedent, not this file's guess;
//   * `Uuid.fromString(_:)` — the strict-canonical
//     parse (base docs/UUID-DECISION.md); the
//     `AreaSearchSessionAdapter` precedent uses the
//     static `LinkpointBase.Uuid.fromString` returning
//     an optional — confirm the same shape holds here.
// Do NOT work around a mismatch by re-implementing the
// send: the batched `sendAnimations` surface is a BASE
// FOLLOW-UP (see below), not a shell re-implementation.

import LinkpointBase

// MARK: - Client-side AO session adapter (D261) — macOS shell side
//
// The adapter owns the live half of the D261 client-side
// AO: it holds the `MacClientAoController`, evaluates the
// store's profile against locomotion snapshots, and
// applies the resulting `(assetId, start)` diffs to the
// session. It owns no profile itself — the pane edits
// the store, the world view (when it lands) feeds
// locomotion, and this adapter is the seam between them.
//
// LIVE-APPLY PATH (D-D261-6 — read at base remote main
// f251ca87, `ViewerSession.kt` blob 1188ea69…, 317,664
// B): the trunk's batched `ViewerSession.sendAnimations
// (updates)` (Android `ViewerSession.kt:3612`) does NOT
// exist in linkpoint-base — 0 hits at the remote head.
// What DOES exist, public and already called by the
// macOS shell (`TextModeSessionAdapter`), is the
// per-animation pair `startAnimation(animId:)` /
// `stopAnimation(animId:)` — one AgentAnimation toggle
// out each, via the core's own batched codec
// (`sendOwnAnimations`, `ViewerSession.kt:2256`, the
// Slipstream "one message" rule applied per toggle).
// The evaluate() diff is at most two toggles (stop the
// previous asset, start the new one), so the adapter
// applies it through those two proven calls: the
// behaviour is the trunk's, the wire shape differs only
// in that two AgentAnimation messages go out instead of
// one batched message.
//
// BASE FOLLOW-UP (specified, not faked): confirm the
// `sendOwnAnimations(toggles: List<AoToggle>)` Swift
// export shape (`AoToggle` construction from Swift) so
// a future cycle can send the ≤2-toggle diff as ONE
// batched AgentAnimation message, matching the trunk's
// `sendAnimations` exactly. That is a base-side
// confirmation, not shell code — this adapter must not
// re-implement the codec.
//
// CALL POINT (specified, not faked): no world view
// exists yet (D-JOY-6), so nothing calls `evaluate`
// on a tick today. The caller is the world view's
// locomotion tick (or the world input focus
// controller's motion change): it builds a
// `MacClientAoLocomotionState` from the held keys /
// game-control axes and calls `evaluate(profile:
// locomotion: nowMs:)`; the adapter remembers the last
// locomotion so the pane's Next Stand button and the
// profile-change re-evaluation have a snapshot to work
// from. Until then the controller is testable
// standalone and the pane edits the profile — neither
// is claimed as live.
//
// FEED (cycle 354, `MacLocomotionSnapshot.swift`):
// the world view's tick SHOULD call
// `evaluateFromCommand` instead of building the
// snapshot by hand — it publishes the snapshot from
// the resolved `MacMovementCommand` with the trunk's
// exact `setMovement` rules, and `updateSeated` keeps
// the stored snapshot's seated flag current from scene
// parenting (the trunk's `followOwnAvatar` latch).
// D-C354-2 states exactly which snapshot fields are
// feedable today and which stay specified-but-unfed;
// see `docs/MIRROR-CYCLE-354.md`.
//
// This adapter is NOT the U-52 animation-override
// adapter (`MacAnimationOverrideSessionAdapter`, the
// core's `AoEngine`): different model, different
// folder, different send path. Do not merge them.

/// The live half of the D261 client-side AO. The pane
/// reads `runtime` for the "Playing now" feedback; the
/// world view calls `evaluate` on its locomotion tick.
@MainActor
@Observable
final class MacClientAoSessionAdapter {
    /// Live UI telemetry for the pane: enabled, active
    /// set, detected slot, what is playing now. Empty
    /// (defaults) while no session is attached.
    private(set) var runtime: MacClientAoRuntimeState = MacClientAoRuntimeState()

    /// True while a live session is attached. The pane
    /// reads "Not connected" until the session cycle
    /// attaches one.
    private(set) var isConnected: Bool = false

    /// The last apply failure, in plain words, or nil
    /// when the last action succeeded. The pane shows
    /// this; it never shows a stack trace.
    private(set) var lastError: String?

    /// The last locomotion snapshot, for the pane's Next
    /// Stand button and profile-change re-evaluation.
    /// Neutral (standing) until the world view feeds
    /// real locomotion.
    private(set) var lastLocomotion: MacClientAoLocomotionState = MacClientAoLocomotionState()

    /// The seated tracker (cycle 354 feed): the
    /// `followOwnAvatar` pending-sit latch. The world
    /// view drives it from scene parenting via
    /// `updateSeated`; the sit-request path drives it
    /// via `noteSitRequested` / `noteStandRequested`.
    /// No scene exists yet, so it sits neutral until
    /// the world view lands — never fed from a guess.
    @ObservationIgnored private var seatedTracker = MacSeatedStateTracker()

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?
    @ObservationIgnored private let controller = MacClientAoController()

    // MARK: - Session cycle

    /// Attach the live session. The session cycle calls
    /// this once a `ViewerSession` exists. The
    /// controller resets so the first post-login
    /// evaluate starts clean — a stale "playing" asset
    /// from the previous login must never suppress the
    /// first start (the controller only sends diffs).
    func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        if !isConnected { isConnected = true }
        _ = controller.reset()
        seatedTracker.reset()
        if runtime != MacClientAoRuntimeState() {
            runtime = MacClientAoRuntimeState()
        }
        if lastError != nil { lastError = nil }
    }

    /// Detach on logout / teardown. The read-out clears
    /// with the session and the controller resets; the
    /// core's own animations are cleared by the
    /// disconnect itself (`ownAnimations` is cleared on
    /// disconnect), so no stop is sent here — the
    /// circuit is gone, and sending into it would be
    /// faked traffic.
    func detach() {
        session = nil
        if isConnected { isConnected = false }
        _ = controller.reset()
        seatedTracker.reset()
        if runtime != MacClientAoRuntimeState() {
            runtime = MacClientAoRuntimeState()
        }
        if lastLocomotion != MacClientAoLocomotionState() {
            lastLocomotion = MacClientAoLocomotionState()
        }
        if lastError != nil { lastError = nil }
    }

    /// Alias the session window's Log Out path uses,
    /// matching the other adapters'
    /// `resetOnDisconnected` spelling.
    func resetOnDisconnected() {
        detach()
    }

    // MARK: - Evaluate + apply

    /// Evaluate `profile` against `locomotion` at
    /// `nowMs` (milliseconds) and apply the diff to the
    /// attached session. Returns the diff (empty when
    /// nothing changed). With no session attached the
    /// controller still evaluates — the pane's runtime
    /// read-out stays truthful — but nothing is sent.
    /// The caller is the world view's locomotion tick.
    @discardableResult
    func evaluate(
        profile: MacClientAoProfile,
        locomotion: MacClientAoLocomotionState,
        nowMs: Int64,
        forceNextStand: Bool = false
    ) -> [(UUID, Bool)] {
        if lastLocomotion != locomotion {
            lastLocomotion = locomotion
        }
        let (updates, newRuntime) = controller.evaluate(
            profile: profile, locomotion: locomotion, nowMs: nowMs, forceNextStand: forceNextStand)
        if runtime != newRuntime { runtime = newRuntime }
        guard isConnected, let session else { return updates }
        apply(updates, via: session)
        return updates
    }

    // MARK: - Locomotion feed (cycle 354)

    /// Evaluate from a resolved movement command — the
    /// world view's tick calls THIS, not `evaluate`
    /// with a hand-built snapshot. The snapshot is
    /// published by `MacLocomotionFeed` with the
    /// trunk's exact `setMovement` rules (`isRunning =
    /// (fast || alwaysRun) && moving`); `alwaysRun`
    /// comes from the QuickPrefs adapter (staged — base
    /// has no `alwaysRun`, B344-1); `sitOnGround` is
    /// the shell's ground-sit request state (see
    /// D-C354-2: specified-but-unfed until the base
    /// publishes it); `isSeated` comes from the seated
    /// tracker, kept current by `updateSeated`.
    @discardableResult
    func evaluateFromCommand(
        profile: MacClientAoProfile,
        command: MacMovementCommand,
        alwaysRun: Bool,
        sitOnGround: Bool,
        nowMs: Int64,
        forceNextStand: Bool = false
    ) -> [(UUID, Bool)] {
        let snapshot = MacLocomotionFeed.publish(
            command: command,
            alwaysRun: alwaysRun,
            sitOnGround: sitOnGround,
            isSeated: seatedTracker.isSeated)
        return evaluate(
            profile: profile, locomotion: snapshot, nowMs: nowMs,
            forceNextStand: forceNextStand)
    }

    /// One scene update for the seated tracker — the
    /// trunk's `followOwnAvatar` call site
    /// (`ViewerSession.kt:5965–5990`). `parented` is
    /// true when the own avatar's scene object has a
    /// non-zero parent id. When the published seated
    /// value changes, the stored snapshot updates with
    /// it (the trunk's `_locomotion.update {
    /// it.copy(isSeated = ...) }`); the next
    /// `evaluateFromCommand` tick picks it up — this
    /// does NOT re-evaluate on its own, because the
    /// trunk's re-evaluation rides the locomotion flow
    /// and there is no flow here yet. No scene exists
    /// today, so nothing calls this yet — it is the
    /// seam the world view wires, not a live path.
    func updateSeated(parented: Bool, nowMs: Int64) {
        let seated = seatedTracker.observe(parented: parented, nowMs: nowMs)
        if lastLocomotion.isSeated != seated {
            lastLocomotion.isSeated = seated
        }
    }

    /// Note a sit request issued (the trunk's `sitOn`
    /// / RLVa `ForceSit` sites): arms the pending-sit
    /// expectation in the tracker. Called by the
    /// sit-request path when it lands, not by this
    /// adapter itself.
    func noteSitRequested(nowMs: Int64) {
        seatedTracker.noteSitRequested(nowMs: nowMs)
        if !lastLocomotion.isSeated {
            lastLocomotion.isSeated = true
        }
    }

    /// Note a stand request issued (the trunk's
    /// `standUp` / RLVa `ForceUnsit` sites): arms the
    /// pending-stand expectation and the 600 ms
    /// stand-up latch in the tracker.
    func noteStandRequested(nowMs: Int64) {
        seatedTracker.noteStandRequested(nowMs: nowMs)
        if lastLocomotion.isSeated {
            lastLocomotion.isSeated = false
        }
    }

    /// Re-evaluate after a profile change (master toggle,
    /// set switch, option change): the trunk's
    /// `ViewerHost` calls `evaluateAoNow()` on every
    /// profile mutation, so disabling the AO stops the
    /// playing animation at once instead of on the next
    /// locomotion tick. Uses the last locomotion
    /// snapshot; a no-op when nothing is attached.
    func reevaluate(profile: MacClientAoProfile) {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1_000)
        evaluate(profile: profile, locomotion: lastLocomotion, nowMs: nowMs)
    }

    /// Advance to the next stand animation now (the
    /// pane's Next Stand button): the trunk's
    /// `cycleAoStandNow` → `evaluateAoNow(forceNextStand:
    /// true)`. Only has an effect while standing with
    /// more than one stand animation in the active set.
    func cycleStandNow(profile: MacClientAoProfile) {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1_000)
        evaluate(profile: profile, locomotion: lastLocomotion, nowMs: nowMs, forceNextStand: true)
    }

    /// Apply one evaluate() diff through the proven
    /// per-animation send pair. A toggle whose asset id
    /// will not parse is skipped and reported — never
    /// sent as a zero id, never crashed on.
    private func apply(_ updates: [(UUID, Bool)], via session: LinkpointBase.ViewerSession) {
        for (assetId, start) in updates {
            guard let uuid = LinkpointBase.Uuid.fromString(assetId.uuidString.lowercased()) else {
                let line = "Could not send an AO animation (bad asset id \(assetId.uuidString))."
                if lastError != line { lastError = line }
                continue
            }
            if start {
                session.startAnimation(animId: uuid)
            } else {
                session.stopAnimation(animId: uuid)
            }
        }
    }
}
