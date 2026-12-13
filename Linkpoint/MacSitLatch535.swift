import Foundation

// Mirror cycle 535 (macOS): Android PR #373 part 1,
// the sit-latch monotonic-clock slice owed since cycle
// 533 landed parts 2+3 (MacPauseHandover533). Origin:
// PR #373 "Fix ViewerSession sit-latch clock, pause
// parity, and handover coalescing", merge ace173b6,
// 5 files +322/-62, shipped v2.0.0.433 / Linkpoint
// 2.0.331 (Android head aaf71c41). Spec read from the
// PR diff itself, cross-checked against the iOS part-1
// landing (SitLatchPauseHandoverPolicy, e839597e).
//
// Android semantics mirrored (part 1 only):
//  1. Every sit/stand deadline reads the MONOTONIC
//     clock, never wall clock: sit-on-ground latch
//     600 ms, stand-up latch 600 ms, pending sit/stand
//     transition grace 3,000 ms, pending sit-request
//     deadline (5,000 ms, or 15,000 ms while awaiting
//     autopilot arrival), and the followOwnAvatar
//     reconciliation instant. A wall-clock jump (NTP
//     step, manual date change, time-zone travel) can
//     neither expire nor extend any of them.
//  2. While either latch is live the AgentUpdate
//     cadence is the active 100 ms even when the agent
//     is pause-throttled; latch expiry returns to the
//     paused 2,000 ms / foreground-idle 1,000 ms
//     cadence.
//  3. Simulator confirmation clears the matching
//     latch; grace expiry WITHOUT confirmation reverts
//     the optimistic seated/ground state to simulator
//     truth and clears BOTH latches (the PR #373
//     ground-latch cleanup in followOwnAvatar).
//  4. A pending sit request past its deadline is
//     cancelled (autopilot stopped) on reconciliation.
//
// macOS translation (own parameters, never an iOS
// copy): sit/stand commands arrive by mouse (context
// menu / pie), keyboard shortcut, or the Avatar menu;
// the command SOURCE never changes the deadlines, and
// menu title/enablement is derived state, not a second
// machine. Multi-window: exactly one world window owns
// the session and schedules the single wakeup at
// nextDeadlineMs; key-window switches between windows
// are not visibility or lifecycle events and never
// touch this state. App hidden (Cmd-H), all windows
// minimized/occluded, or menu-bar-only operation does
// not pause, extend, or clear a latch: the monotonic
// source is mach_continuous_time (includes sleep),
// supplied by the host, so a latch that expires while
// the Mac sleeps or the app is hidden reconciles to
// simulator truth on the next follow() after wake.
// Date/wall clock and ProcessInfo.systemUptime (which
// pauses in sleep) are NOT equivalent sources. No
// entitlement or sandbox change: no new surface, the
// outgoing-network grant already covers AgentUpdate.
//
// Defects in PR #373 recorded, not copied:
//  (a) followOwnAvatar's no-pending branch clears the
//      ground-sit latch UNCONDITIONALLY
//      (`if (sitOnGroundLatchUntilMs != 0L)`), killing
//      a live 600 ms fast-update window on the first
//      reconciliation pass; the stand-up latch already
//      cleared only on confirmation. Here both latches
//      clear on confirmation or expiry only.
//  (b) The optimistic state flips before any simulator
//      answer and the grace revert is silent; here the
//      revert is an explicit effect
//      (.revertedToSimulatorTruth) so the host can
//      refresh the Avatar menu / sit indicator instead
//      of leaving stale chrome.
//
// Policy only: no session wiring faked. Live wiring
// (host monotonic clock, AgentUpdate timer, Avatar
// menu, context-menu/keyboard commands, follow() on
// own-avatar updates) is catch-up.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacSitLatch535 {

    static let standUpLatchMs: Int64 = 600
    static let sitOnGroundLatchMs: Int64 = 600
    static let sitTransitionGraceMs: Int64 = 3_000
    static let sitRequestTimeoutMs: Int64 = 5_000
    static let sitAutopilotTimeoutMs: Int64 = 15_000
    static let agentUpdateActiveMs: Int64 = 100
    static let foregroundIdleUpdateMs: Int64 = 1_000
    static let pausedIdleUpdateMs: Int64 = 2_000

    /// How the command reached the machine. Recorded
    /// for host diagnostics/menu state only; it never
    /// alters a deadline (macOS mouse/keyboard/menu
    /// parity).
    enum CommandSource: Equatable {
        case mouseContextMenu
        case keyboardShortcut
        case avatarMenu
        case programmatic
    }

    enum Effect: Equatable {
        case cancelPendingSitRequest
        case clearSitCamera
        case sendAgentUpdate
        /// Grace expired unconfirmed: optimistic state
        /// reverted to simulator truth; refresh chrome.
        case revertedToSimulatorTruth
    }

    struct State: Equatable {
        private(set) var pendingSeated: Bool?
        private(set) var pendingUntilMs: Int64 = 0
        private(set) var standUpLatchUntilMs: Int64 = 0
        private(set) var sitOnGroundLatchUntilMs: Int64 = 0
        private(set) var pendingRequestDeadlineMs: Int64?
        private(set) var isSeated = false
        private(set) var isGroundSitting = false
        private(set) var lastCommandSource: CommandSource?

        /// 0 is the "no latch" sentinel; a deadline
        /// landing exactly on 0 is nudged to 1 so it is
        /// not mistaken for no latch (Android exact).
        static func latchDeadline(
            now: Int64, durationMs: Int64
        ) -> Int64 {
            let deadline = now &+ durationMs
            return deadline == 0 ? 1 : deadline
        }

        var hasPendingTransition: Bool {
            pendingSeated != nil
        }

        func standUpLatchLive(now: Int64) -> Bool {
            standUpLatchUntilMs != 0
                && now < standUpLatchUntilMs
        }

        func sitOnGroundLatchLive(now: Int64) -> Bool {
            sitOnGroundLatchUntilMs != 0
                && now < sitOnGroundLatchUntilMs
        }

        func anyLatchLive(now: Int64) -> Bool {
            standUpLatchLive(now: now)
                || sitOnGroundLatchLive(now: now)
        }

        /// Earliest instant the owning world window must
        /// wake to reconcile (latch expiry, grace expiry,
        /// or request deadline), nil when nothing is
        /// pending. One timer per session, however many
        /// windows are open.
        func nextDeadlineMs(now: Int64) -> Int64? {
            var candidates: [Int64] = []
            if standUpLatchLive(now: now) {
                candidates.append(standUpLatchUntilMs)
            }
            if sitOnGroundLatchLive(now: now) {
                candidates.append(sitOnGroundLatchUntilMs)
            }
            if pendingSeated != nil {
                candidates.append(pendingUntilMs)
            }
            if let deadline = pendingRequestDeadlineMs {
                candidates.append(deadline)
            }
            return candidates.min()
        }

        /// Avatar-menu derivation: title flips with the
        /// optimistic state; the item stays enabled so
        /// the user can always reverse a pending sit
        /// from menu, keyboard, or mouse alike.
        var avatarMenuTitle: String {
            isSeated ? "Stand Up" : "Sit Down"
        }

        var avatarMenuEnabled: Bool { true }

        mutating func sitOnGround(
            now: Int64, source: CommandSource
        ) -> [Effect] {
            lastCommandSource = source
            pendingSeated = true
            pendingUntilMs = now &+ sitTransitionGraceMs
            standUpLatchUntilMs = 0
            sitOnGroundLatchUntilMs = Self.latchDeadline(
                now: now, durationMs: sitOnGroundLatchMs)
            pendingRequestDeadlineMs = nil
            isSeated = true
            isGroundSitting = true
            return [.clearSitCamera, .sendAgentUpdate]
        }

        mutating func standUp(
            now: Int64, source: CommandSource
        ) -> [Effect] {
            lastCommandSource = source
            pendingSeated = false
            pendingUntilMs = now &+ sitTransitionGraceMs
            sitOnGroundLatchUntilMs = 0
            standUpLatchUntilMs = Self.latchDeadline(
                now: now, durationMs: standUpLatchMs)
            pendingRequestDeadlineMs = nil
            isSeated = false
            isGroundSitting = false
            return [.clearSitCamera, .sendAgentUpdate]
        }

        /// Object sit confirmed by simulator response:
        /// pending seated, both latches cleared, grace
        /// re-armed, ground state cleared.
        mutating func confirmObjectSit(now: Int64) {
            pendingRequestDeadlineMs = nil
            standUpLatchUntilMs = 0
            sitOnGroundLatchUntilMs = 0
            pendingSeated = true
            pendingUntilMs = now &+ sitTransitionGraceMs
            isSeated = true
            isGroundSitting = false
        }

        /// Sit request awaiting autopilot arrival or
        /// simulator response; deadline on the monotonic
        /// clock (5 s, or 15 s awaiting arrival). The
        /// stand-up latch clears: a new sit supersedes
        /// a pending stand.
        mutating func requestSit(
            now: Int64, awaitingArrival: Bool,
            source: CommandSource
        ) {
            lastCommandSource = source
            standUpLatchUntilMs = 0
            pendingRequestDeadlineMs = now &+ (awaitingArrival
                ? sitAutopilotTimeoutMs
                : sitRequestTimeoutMs)
        }

        /// followOwnAvatar reconciliation at monotonic
        /// `now`. Confirmation clears the matching
        /// latch; grace expiry without confirmation
        /// reverts to simulator truth and clears BOTH
        /// latches; with nothing pending, latches clear
        /// on confirmation or expiry only (defect (a)
        /// fix — never unconditionally).
        mutating func follow(
            simSeated: Bool, simGroundSitting: Bool,
            parented: Bool, now: Int64
        ) -> [Effect] {
            var effects: [Effect] = []
            if let deadline = pendingRequestDeadlineMs,
                now >= deadline {
                pendingRequestDeadlineMs = nil
                effects.append(.cancelPendingSitRequest)
            }
            if let pending = pendingSeated {
                if simSeated == pending {
                    pendingSeated = nil
                    if !simSeated {
                        standUpLatchUntilMs = 0
                    }
                    if simGroundSitting {
                        sitOnGroundLatchUntilMs = 0
                    }
                    if !parented {
                        effects.append(.clearSitCamera)
                    }
                    isSeated = simSeated
                    isGroundSitting = simGroundSitting
                } else if now >= pendingUntilMs {
                    pendingSeated = nil
                    standUpLatchUntilMs = 0
                    sitOnGroundLatchUntilMs = 0
                    if !parented {
                        effects.append(.clearSitCamera)
                    }
                    effects.append(.revertedToSimulatorTruth)
                    isSeated = simSeated
                    isGroundSitting = simGroundSitting
                }
                // else: still inside the grace window;
                // optimistic state and latches stand.
            } else {
                if !simSeated
                    || now >= standUpLatchUntilMs {
                    standUpLatchUntilMs = 0
                }
                if simGroundSitting
                    || now >= sitOnGroundLatchUntilMs {
                    sitOnGroundLatchUntilMs = 0
                }
                if !parented {
                    effects.append(.clearSitCamera)
                }
                isSeated = simSeated
                isGroundSitting = simGroundSitting
            }
            return effects
        }

        /// AgentUpdate cadence: active 100 ms while a
        /// latch is live (even pause-throttled) or the
        /// user is actively controlling (mouse/keyboard)
        /// or autopilot is running; otherwise paused
        /// 2,000 ms / foreground-idle 1,000 ms.
        func agentUpdateDelayMs(
            now: Int64, controlActive: Bool,
            autopilotActive: Bool, agentPaused: Bool
        ) -> Int64 {
            if controlActive || autopilotActive
                || anyLatchLive(now: now) {
                return agentUpdateActiveMs
            }
            return agentPaused
                ? pausedIdleUpdateMs
                : foregroundIdleUpdateMs
        }
    }
}
