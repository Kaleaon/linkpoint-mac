// Golden checks for mirror cycle 591 (Android PR #796
// RLVa run + sit locks). Pure data + self-check;
// mirrored by the python replica run at landing time.
// UNVERIFIED-ON-APPLE.

import Foundation

enum MacRlvaRunSitLocks591TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias L = MacRlvaRunSitLocks591

        // Disabled RLVa: commands ignored, all gates open.
        let off = L(enabled: false, restrictionKeys: [
            "alwaysrun", "temprun", "sitground", "sittp",
        ])
        check(off.canAlwaysRun(), "disabled-alwaysrun-open")
        check(off.canTempRun(), "disabled-temprun-open")
        check(off.canSitGround(), "disabled-sitground-open")
        check(off.maxSitDistanceMeters() == nil,
              "disabled-sittp-nil")
        check(off.auditLabels().isEmpty,
              "disabled-audit-empty")

        // Bare @sittp = 1.5 m; stricter numeric wins;
        // looser numeric does not weaken it.
        let locks = L(enabled: true, restrictionKeys: [
            "alwaysrun", "temprun", "sitground", "sittp",
            "sittp:0.8", "sittp:3.5",
        ])
        check(!locks.canAlwaysRun(), "alwaysrun-locked")
        check(!locks.canTempRun(), "temprun-locked")
        check(!locks.canSitGround(), "sitground-locked")
        check(locks.canSit(), "sit-itself-open")
        check(locks.maxSitDistanceMeters() == 0.8,
              "sittp-minimum-wins")
        check(L(enabled: true, restrictionKeys: ["sittp"])
            .maxSitDistanceMeters() == 1.5,
              "sittp-bare-default")
        check(L(enabled: true,
                restrictionKeys: ["sittp:0"])
            .maxSitDistanceMeters() == 0,
              "sittp-zero")
        // Defects not copied: negative / malformed /
        // non-finite numeric limits fail closed to 0,
        // never unrestricted.
        check(L(enabled: true,
                restrictionKeys: ["sittp:-2"])
            .maxSitDistanceMeters() == 0,
              "sittp-negative-fails-closed")
        check(L(enabled: true,
                restrictionKeys: ["sittp:abc"])
            .maxSitDistanceMeters() == 0,
              "sittp-malformed-fails-closed")
        check(L(enabled: true,
                restrictionKeys: ["sittp:inf"])
            .maxSitDistanceMeters() == 0,
              "sittp-infinite-fails-closed")

        // Run masking is per-source independent.
        let alwaysOnly = L(enabled: true,
                           restrictionKeys: ["alwaysrun"])
        check(!alwaysOnly.effectiveRun(
            alwaysRunPreference: true,
            transientFastRequested: false),
            "alwaysrun-lock-masks-preference")
        check(alwaysOnly.effectiveRun(
            alwaysRunPreference: true,
            transientFastRequested: true),
            "alwaysrun-lock-allows-sprint")
        let tempOnly = L(enabled: true,
                         restrictionKeys: ["temprun"])
        check(tempOnly.effectiveRun(
            alwaysRunPreference: true,
            transientFastRequested: true),
            "temprun-lock-allows-alwaysrun")
        check(!tempOnly.effectiveRun(
            alwaysRunPreference: false,
            transientFastRequested: true),
            "temprun-lock-masks-sprint")

        // Enabling while locked is rejected; disabling
        // is always allowed.
        check(alwaysOnly.setAlwaysRunDecision(
            requested: true) == .rejectedLocked,
            "enable-while-locked-rejected")
        check(alwaysOnly.setAlwaysRunDecision(
            requested: false) == .apply(false),
            "disable-while-locked-allowed")
        check(tempOnly.setAlwaysRunDecision(
            requested: true) == .apply(true),
            "enable-when-open-allowed")

        // Movement + autopilot.
        let walk = locks.movement(
            alwaysRunPreference: true,
            transientFastRequested: true,
            movingHorizontally: true)
        check(!walk.transientRunActive
              && !walk.fastRequested && !walk.isRunning,
              "both-locks-walk")
        let sprint = alwaysOnly.movement(
            alwaysRunPreference: true,
            transientFastRequested: true,
            movingHorizontally: true)
        check(sprint.transientRunActive && sprint.isRunning,
              "sprint-under-alwaysrun-lock")
        let still = tempOnly.movement(
            alwaysRunPreference: true,
            transientFastRequested: false,
            movingHorizontally: false)
        check(still.fastRequested && !still.isRunning,
              "alwaysrun-not-running-standing")
        check(tempOnly.autopilotTransientFast(
            distanceMeters: 22) == false,
            "autopilot-walks-under-temprun")
        check(alwaysOnly.autopilotTransientFast(
            distanceMeters: 22),
            "autopilot-sprints-when-temprun-open")
        check(!alwaysOnly.autopilotTransientFast(
            distanceMeters: 8),
            "autopilot-eight-metres-walks")
        check(!alwaysOnly.autopilotTransientFast(
            distanceMeters: .nan),
            "autopilot-nan-walks")

        // Reconcile: preference preserved, FAST flags
        // stripped, SetAlwaysRun re-synced once.
        let rec = locks.reconcile(
            alwaysRunPreference: true,
            transientFastRequested: true,
            movingHorizontally: true,
            fastFlagsPresent: true,
            lastSentAlwaysRun: true,
            connected: true)
        check(rec.preferencePreserved,
              "reconcile-preserves-preference")
        check(!rec.effectiveRun && !rec.isRunning,
              "reconcile-effective-off")
        check(rec.stripFastFlags, "reconcile-strips-fast")
        check(rec.simulatorSyncTarget == false,
              "reconcile-syncs-false")
        check(rec.sendAgentUpdate, "reconcile-agent-update")
        let recAgain = locks.reconcile(
            alwaysRunPreference: true,
            transientFastRequested: false,
            movingHorizontally: true,
            fastFlagsPresent: false,
            lastSentAlwaysRun: false,
            connected: true)
        check(recAgain.simulatorSyncTarget == nil
              && !recAgain.sendAgentUpdate,
              "reconcile-no-resync-spam")
        let recOffline = locks.reconcile(
            alwaysRunPreference: true,
            transientFastRequested: false,
            movingHorizontally: true,
            fastFlagsPresent: true,
            lastSentAlwaysRun: true,
            connected: false)
        check(recOffline.simulatorSyncTarget == nil
              && !recOffline.sendAgentUpdate
              && recOffline.stripFastFlags,
              "reconcile-offline-sends-nothing")

        // Sit decisions: ground, object distance,
        // epsilon boundary, unknown/invalid distance
        // fail closed, force bypass, unsit gate.
        check(locks.sitDecision(kind: .ground,
                                distanceMeters: nil,
                                seated: false)
              == .blockedGroundSitLocked,
              "ground-sit-locked")
        check(tempOnly.sitDecision(kind: .ground,
                                   distanceMeters: nil,
                                   seated: false) == .allowed,
              "ground-sit-open-ignores-sittp")
        let sittp = L(enabled: true,
                      restrictionKeys: ["sittp"])
        check(sittp.sitDecision(kind: .object,
                                distanceMeters: 1.0,
                                seated: false) == .allowed,
              "sittp-within-limit")
        check(sittp.sitDecision(kind: .object,
                                distanceMeters: 1.501,
                                seated: false) == .allowed,
              "sittp-epsilon-boundary")
        check(sittp.sitDecision(kind: .object,
                                distanceMeters: 5.0,
                                seated: false)
              == .blockedTooFar(limitMeters: 1.5,
                                 distanceMeters: 5.0),
              "sittp-too-far")
        check(sittp.sitDecision(kind: .object,
                                distanceMeters: nil,
                                seated: false)
              == .blockedDistanceUnknown(limitMeters: 1.5),
              "sittp-unknown-distance-fails-closed")
        check(sittp.sitDecision(kind: .object,
                                distanceMeters: .nan,
                                seated: false)
              == .blockedInvalidDistance(limitMeters: 1.5),
              "sittp-nan-distance-fails-closed")
        let sitLocked = L(enabled: true, restrictionKeys: [
            "sit", "sittp",
        ])
        check(sitLocked.sitDecision(kind: .object,
                                    distanceMeters: 5.0,
                                    seated: false)
              == .blockedSitLocked,
              "sit-locked")
        check(sitLocked.sitDecision(kind: .object,
                                    distanceMeters: 5.0,
                                    seated: false,
                                    forceSit: true) == .allowed,
              "force-sit-bypasses-sit-and-sittp")
        let unsitLocked = L(enabled: true,
                            restrictionKeys: ["unsit"])
        check(unsitLocked.sitDecision(kind: .object,
                                      distanceMeters: 1.0,
                                      seated: true)
              == .blockedUnsitLocked,
              "unsit-locked-while-seated")
        check(unsitLocked.sitDecision(kind: .object,
                                      distanceMeters: 1.0,
                                      seated: false) == .allowed,
              "unsit-open-standing")

        // Audit labels, deterministic order + format.
        check(locks.auditLabels() == [
            "Always Run locked",
            "Sprint locked",
            "Ground sit locked",
            "Sit \u{2264} 0.8m",
        ], "audit-labels")
        check(L.emergencyClearAlwaysEnabled
              && L.disableRlvaAlwaysEnabled,
              "emergency-always-enabled")
        check(L.localizationKeys.count == 5,
              "localization-keys-five")

        // macOS presentation: menu enable/checkmark,
        // ground-sit menu, key-window notice, 28 pt.
        check(!alwaysOnly.alwaysRunMenuEnabled(
            alwaysRunPreference: false),
              "menu-disabled-locked-off")
        check(alwaysOnly.alwaysRunMenuEnabled(
            alwaysRunPreference: true),
              "menu-enabled-locked-on-to-switch-off")
        check(!alwaysOnly.alwaysRunMenuChecked(
            alwaysRunPreference: true),
              "menu-checkmark-effective-not-preference")
        check(tempOnly.alwaysRunMenuChecked(
            alwaysRunPreference: true),
              "menu-checkmark-on-when-open")
        check(!locks.sitOnGroundMenuEnabled(),
              "ground-menu-disabled-locked")
        check(tempOnly.sitOnGroundMenuEnabled(),
              "ground-menu-enabled-open")
        check(!sittp.objectSitMenuEnabled(
            distanceMeters: 5.0, seated: false),
              "object-sit-menu-disabled-too-far")
        check(sittp.objectSitMenuEnabled(
            distanceMeters: 1.0, seated: false),
              "object-sit-menu-enabled-near")
        check(L.shouldShowNotice(isKeyWindow: true,
                                 alreadyShowing: false),
              "key-window-notice")
        check(!L.shouldShowNotice(isKeyWindow: false,
                                  alreadyShowing: false),
              "sibling-window-no-notice")
        check(!L.shouldShowNotice(isKeyWindow: true,
                                  alreadyShowing: true),
              "no-duplicate-notice")
        check(L.pointerTargetPt == 28, "pointer-28pt")
        check(!L.addsEntitlements, "no-new-entitlements")

        return failed
    }
}
