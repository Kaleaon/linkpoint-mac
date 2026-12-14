import Foundation

// Mirror cycle 591 (macOS): RLVa run + sit locks.
// Origin: Android PR #796, merge 1eac544c (Android head
// 082c782e at brief time), 21 files: RlvaEngine gains
// canAlwaysRun/canTempRun/canSitGround/
// maxSitDistanceMeters (bare @sittp = 1.5 m, minimum
// across @sittp:<dist>), ViewerSession clears run state
// on owner-say, rejects enabling Always Run while
// locked, masks transient/persistent run independently
// in setMovement + autopilot, and gates sitOn (3D
// distance, 1 mm epsilon) / sitOnGround; Compose
// disables the Always Run toggles + ground-sit chip,
// gates the action-sheet Sit chip, and the RLVa audit
// sheet lists the new locks while emergency clear /
// disable stay enabled. @sit:<uuid>=force still
// bypasses @sit/@sittp.
//
// macOS audit at a1eaa7a8 (998 paths):
// MacRlvaPolicy.swift (cycle 456) already owns the
// engine, canSit/canUnsit, maxTouchDistanceMeters and
// the audit/emergency surface, but has no alwaysrun /
// temprun / sitground / sittp gate at all. Credited,
// not duplicated. This file is the contract those
// gates must satisfy when the base session bridge
// wires them; it takes the flattened active
// restriction keys (recomputed by the caller on
// attach/detach/release, exactly as the engine's
// per-object sets aggregate) and decides purely.
//
// Defects in the Android origin, not copied:
// - sitOn fails OPEN when the target or avatar
//   position is unknown (the distance check is
//   skipped). Here an unknown/invalid distance under
//   an active @sittp limit blocks the sit.
// - maxSitDistanceMeters ignores negative values, so
//   a lone @sittp:-2=n is unrestricted, and accepts
//   infinity. Here a malformed, negative or
//   non-finite numeric limit fails closed to 0 m.
// - Owner-say clears the user's Always Run preference
//   permanently, so lifting the restriction does not
//   restore it. Here the preference is preserved but
//   inert while locked; only the effective run state
//   is masked and re-synced to the simulator.
// - The Compose toggle is disabled outright while
//   locked, so it cannot even be switched off. Here
//   turning Always Run off is always allowed; only
//   turning it on is rejected while locked.
// - The action sheet gates on pick/hit distance while
//   the core gates on 3D avatar-to-target distance;
//   two distances can disagree. Here one 3D distance
//   feeds both the menu/context decision and the sit
//   decision.
//
// macOS parameters (translation, never an iOS copy):
// mouse + keyboard, resizable multi-window, menu bar.
// Restrictions are session-global: every window shows
// the same gate state, the Movement menu carries
// Always Run (checkmark = effective state, locked
// badge when @alwaysrun=n) and Sit on Ground, both
// present-but-disabled when locked rather than
// hidden; the object context menu's Sit item is
// disabled with the RLVa reason. A rejection notice
// surfaces once, in the key window only; sibling
// windows update state silently. Pointer target
// 28 pt, keyboard-focusable, Space/Return activates.
// Sandbox/entitlements unchanged: no new entitlement,
// no file access; the existing network.client covers
// the base circuit that carries SetAlwaysRun /
// AgentUpdate / sit requests.
//
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacRlvaSitKind591: String, Equatable, Sendable {
    case object
    case ground
}

enum MacRlvaSitDecision591: Equatable, Sendable {
    case allowed
    case blockedSitLocked
    case blockedGroundSitLocked
    case blockedUnsitLocked
    case blockedTooFar(limitMeters: Double,
                        distanceMeters: Double)
    case blockedDistanceUnknown(limitMeters: Double)
    case blockedInvalidDistance(limitMeters: Double)

    var isAllowed: Bool { self == .allowed }
}

enum MacRlvaAlwaysRunDecision591: Equatable, Sendable {
    case apply(Bool)
    case rejectedLocked
}

struct MacRlvaMovement591: Equatable, Sendable {
    var transientRunActive: Bool
    var fastRequested: Bool
    var isRunning: Bool
}

struct MacRlvaRunReconcile591: Equatable, Sendable {
    /// The stored user preference after reconciliation:
    /// never cleared by a restriction arriving.
    var preferencePreserved: Bool
    var effectiveRun: Bool
    var isRunning: Bool
    /// FAST_AT / FAST_LEFT / FAST_UP must be stripped
    /// from the pending AgentUpdate control flags.
    var stripFastFlags: Bool
    /// SetAlwaysRun value to send, nil when the
    /// simulator already holds the effective state or
    /// the session is not connected.
    var simulatorSyncTarget: Bool?
    var sendAgentUpdate: Bool
}

struct MacRlvaRunSitLocks591: Equatable, Sendable {
    var enabled: Bool
    /// Flattened active restriction keys, normalised
    /// to lowercase, e.g. "alwaysrun", "sittp:0.8".
    var restrictionKeys: Set<String>

    init(enabled: Bool, restrictionKeys: Set<String>) {
        self.enabled = enabled
        self.restrictionKeys = Set(
            restrictionKeys.map {
                $0.trimmingCharacters(
                    in: .whitespacesAndNewlines
                ).lowercased()
            }.filter { !$0.isEmpty })
    }

    static let bareSittpLimitMeters: Double = 1.5
    static let sitDistanceEpsilonMeters: Double = 0.001
    static let autopilotFastDistanceMeters: Double = 8
    static let pointerTargetPt: Double = 28
    static let alwaysRunMenuTitle = "Always Run"
    static let sitOnGroundMenuTitle = "Sit on Ground"
    static let localizationKeys = [
        "world_always_run_locked_cd",
        "world_always_run_state_locked",
        "world_rlva_locked_state",
        "world_action_sit_blocked_rlva",
        "world_action_sit_blocked_rlva_max",
    ]
    /// Emergency clear / disable RLVa are never gated
    /// by the restrictions they release.
    static let emergencyClearAlwaysEnabled = true
    static let disableRlvaAlwaysEnabled = true
    static let addsEntitlements = false

    func isRestricted(_ behaviour: String) -> Bool {
        enabled && restrictionKeys.contains(
            behaviour.lowercased())
    }

    func canSit() -> Bool { !isRestricted("sit") }
    func canUnsit() -> Bool { !isRestricted("unsit") }
    func canSitGround() -> Bool {
        !isRestricted("sitground")
    }
    func canAlwaysRun() -> Bool {
        !isRestricted("alwaysrun")
    }
    func canTempRun() -> Bool { !isRestricted("temprun") }

    /// Maximum sit-teleport distance in metres, or nil
    /// when unrestricted. Bare @sittp is 1.5 m; numeric
    /// limits take the minimum across all objects; a
    /// malformed / negative / non-finite numeric limit
    /// fails closed to 0 m instead of being ignored.
    func maxSitDistanceMeters() -> Double? {
        guard enabled else { return nil }
        var limit: Double? = nil
        for key in restrictionKeys.sorted() {
            let candidate: Double?
            if key == "sittp" {
                candidate = Self.bareSittpLimitMeters
            } else if key.hasPrefix("sittp:") {
                let raw = String(key.dropFirst(6))
                if let value = Double(raw),
                   value.isFinite, value >= 0 {
                    candidate = value
                } else {
                    candidate = 0
                }
            } else {
                candidate = nil
            }
            if let candidate {
                limit = min(limit ?? candidate, candidate)
            }
        }
        return limit
    }

    /// Effective run for SetAlwaysRun sync: persistent
    /// and transient run are masked independently, so
    /// @alwaysrun=n still permits a sprint and
    /// @temprun=n still permits Always Run.
    func effectiveRun(alwaysRunPreference: Bool,
                      transientFastRequested: Bool) -> Bool {
        (alwaysRunPreference && canAlwaysRun())
            || (transientFastRequested && canTempRun())
    }

    /// Turning Always Run off is always allowed;
    /// turning it on while @alwaysrun=n is rejected
    /// (the caller surfaces the locked notice).
    func setAlwaysRunDecision(
        requested: Bool
    ) -> MacRlvaAlwaysRunDecision591 {
        if requested && !canAlwaysRun() {
            return .rejectedLocked
        }
        return .apply(requested)
    }

    func movement(alwaysRunPreference: Bool,
                  transientFastRequested: Bool,
                  movingHorizontally: Bool
    ) -> MacRlvaMovement591 {
        let transient = transientFastRequested
            && canTempRun() && movingHorizontally
        let fast = (transientFastRequested && canTempRun())
            || (alwaysRunPreference && canAlwaysRun())
        return MacRlvaMovement591(
            transientRunActive: transient,
            fastRequested: fast,
            isRunning: fast && movingHorizontally)
    }

    /// Autopilot sprints only past 8 m and only while
    /// @temprun allows it; Always Run, when allowed,
    /// still applies through movement() above.
    func autopilotTransientFast(
        distanceMeters: Double
    ) -> Bool {
        distanceMeters.isFinite
            && distanceMeters
                > Self.autopilotFastDistanceMeters
            && canTempRun()
    }

    /// Reconcile run state when restrictions change
    /// (owner-say arrival / release): preference is
    /// preserved, effective state is masked, FAST_*
    /// flags are stripped when no run remains, and
    /// SetAlwaysRun is re-synced only on a real change
    /// while connected.
    func reconcile(alwaysRunPreference: Bool,
                   transientFastRequested: Bool,
                   movingHorizontally: Bool,
                   fastFlagsPresent: Bool,
                   lastSentAlwaysRun: Bool?,
                   connected: Bool
    ) -> MacRlvaRunReconcile591 {
        let effective = effectiveRun(
            alwaysRunPreference: alwaysRunPreference,
            transientFastRequested: transientFastRequested
                && movingHorizontally)
        let strip = !effective && fastFlagsPresent
        let sync: Bool? = connected
            && lastSentAlwaysRun != effective
            ? effective : nil
        return MacRlvaRunReconcile591(
            preferencePreserved: alwaysRunPreference,
            effectiveRun: effective,
            isRunning: effective && movingHorizontally,
            stripFastFlags: strip,
            simulatorSyncTarget: sync,
            sendAgentUpdate: connected && strip)
    }

    /// One sit decision for menu, context menu and the
    /// session request, all on the same 3D
    /// avatar-to-target distance. Ground sits ignore
    /// @sittp. A forced sit (@sit:<uuid>=force)
    /// bypasses @sit and @sittp only; @unsit still
    /// gates leaving a seat.
    func sitDecision(kind: MacRlvaSitKind591,
                     distanceMeters: Double?,
                     seated: Bool,
                     forceSit: Bool = false
    ) -> MacRlvaSitDecision591 {
        switch kind {
        case .ground:
            if !canSit() { return .blockedSitLocked }
            if !canSitGround() {
                return .blockedGroundSitLocked
            }
        case .object:
            if !forceSit {
                if !canSit() { return .blockedSitLocked }
                if let limit = maxSitDistanceMeters() {
                    guard let distance = distanceMeters
                    else {
                        return .blockedDistanceUnknown(
                            limitMeters: limit)
                    }
                    guard distance.isFinite, distance >= 0
                    else {
                        return .blockedInvalidDistance(
                            limitMeters: limit)
                    }
                    if distance > limit
                        + Self.sitDistanceEpsilonMeters {
                        return .blockedTooFar(
                            limitMeters: limit,
                            distanceMeters: distance)
                    }
                }
            }
        }
        if seated && !canUnsit() {
            return .blockedUnsitLocked
        }
        return .allowed
    }

    /// Audit-sheet labels in deterministic order,
    /// mirroring the Android RlvaAuditSheet additions.
    func auditLabels() -> [String] {
        guard enabled else { return [] }
        var labels: [String] = []
        if !canAlwaysRun() {
            labels.append("Always Run locked")
        }
        if !canTempRun() { labels.append("Sprint locked") }
        if !canSit() { labels.append("Sit locked") }
        if !canSitGround() {
            labels.append("Ground sit locked")
        }
        if let limit = maxSitDistanceMeters() {
            let tenths = Int((limit * 10).rounded())
            labels.append(
                "Sit \u{2264} \(tenths / 10).\(tenths % 10)m")
        }
        return labels
    }

    // MARK: macOS presentation decisions

    /// Movement > Always Run: present-but-disabled
    /// only when locked and currently off; a locked
    /// but-on preference can still be switched off.
    func alwaysRunMenuEnabled(
        alwaysRunPreference: Bool
    ) -> Bool {
        alwaysRunPreference || canAlwaysRun()
    }

    /// Menu checkmark shows the effective state, not
    /// the inert preference.
    func alwaysRunMenuChecked(
        alwaysRunPreference: Bool
    ) -> Bool {
        alwaysRunPreference && canAlwaysRun()
    }

    func sitOnGroundMenuEnabled() -> Bool {
        canSit() && canSitGround()
    }

    func objectSitMenuEnabled(
        distanceMeters: Double?,
        seated: Bool
    ) -> Bool {
        sitDecision(kind: .object,
                    distanceMeters: distanceMeters,
                    seated: seated).isAllowed
    }

    /// Rejection notices surface once, key window
    /// only; sibling windows never duplicate them.
    static func shouldShowNotice(
        isKeyWindow: Bool,
        alreadyShowing: Bool
    ) -> Bool {
        isKeyWindow && !alreadyShowing
    }
}
