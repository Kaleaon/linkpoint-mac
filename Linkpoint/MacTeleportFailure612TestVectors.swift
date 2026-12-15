// Golden checks for mirror cycle 612 (Android PR #851
// teleport classification / auto-report + AgentUpdate
// snapshot ordering, macOS parameters). Pure logic;
// mirrored by the python replica run at landing time.
// UNVERIFIED-ON-APPLE.

import Foundation

enum MacTeleportFailure612TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }

        // The five PR #851 codes: canonical, expected, raw
        // token never in the friendly message, never
        // auto-reported while connected.
        let newCodes = [
            "invalid_tport", "no_response",
            "couldnt_start_teleport", "too_many_requests",
            "no_home",
        ]
        for token in newCodes {
            let c = MacTeleportFailure612.classify(token)
            check(c.reasonCode == token, "code-\(token)")
            check(c.expectedUserError, "expected-\(token)")
            check(!c.message.contains(token),
                  "no-raw-token-\(token)")
            check(!MacTeleportFailure612.shouldAutoReport(
                connected: true, failure: c),
                "no-autoreport-\(token)")
            check(c.localizationKey
                == "macos.teleport.error." + token,
                "key-\(token)")
        }

        // Aliases + normalization (Android regression:
        // "INVALID-TELEPORT" -> invalid_tport).
        check(MacTeleportFailure612.classify("INVALID-TELEPORT")
            .reasonCode == "invalid_tport", "alias-invalid")
        check(MacTeleportFailure612.classify(" teleport_invalid ")
            .reasonCode == "invalid_tport", "alias-trim")
        check(MacTeleportFailure612.classify("rate_limited")
            .reasonCode == "too_many_requests", "alias-rate")
        check(MacTeleportFailure612.classify("home_not_set")
            .reasonCode == "no_home", "alias-home")
        check(MacTeleportFailure612.classify("no_reply")
            .reasonCode == "no_response", "alias-reply")
        check(MacTeleportFailure612.classify(
            "failed_to_start_teleport").reasonCode
            == "couldnt_start_teleport", "alias-start")

        // Pre-existing canonical codes still classify.
        for token in ["no_host", "landmark_not_found",
                      "region_full", "access_denied",
                      "maturity_restricted",
                      "payment_info_required", "in_progress",
                      "cancelled"] {
            let c = MacTeleportFailure612.classify(token)
            check(c.reasonCode == token
                && c.expectedUserError, "old-\(token)")
        }
        check(MacTeleportFailure612.allCodes.count == 13,
              "thirteen-codes")
        check(MacTeleportFailure612.referencedKeys.count == 13,
              "thirteen-keys")

        // Unclassified prose: preserved, not expected,
        // reports only while connected.
        let unknown = MacTeleportFailure612.classify(
            "Unexpected internal sim failure 0x42")
        check(unknown.reasonCode == nil, "unknown-code")
        check(!unknown.expectedUserError, "unknown-expected")
        check(unknown.message
            == "Unexpected internal sim failure 0x42",
            "unknown-prose")
        check(MacTeleportFailure612.shouldAutoReport(
            connected: true, failure: unknown),
            "unknown-reports-connected")
        check(!MacTeleportFailure612.shouldAutoReport(
            connected: false, failure: unknown),
            "unknown-quiet-reconnecting")

        // AgentUpdate ordering: snapshot+encode strictly
        // before CompleteAgentMovement; initial send after
        // it; children from the same snapshot; promoted
        // skips UseCircuitCode.
        let fresh = MacAgentUpdateSnapshot612.plan(
            promoted: false, childCount: 2)
        func idx(_ s: MacAgentUpdateSnapshot612.Step,
                 _ plan: [MacAgentUpdateSnapshot612.Step]) -> Int {
            plan.firstIndex(of: s) ?? -1
        }
        check(idx(.snapshotArrivalPose, fresh)
            < idx(.completeAgentMovement, fresh),
            "snapshot-before-complete")
        check(idx(.encodeInitialAgentUpdate, fresh)
            < idx(.completeAgentMovement, fresh),
            "encode-before-complete")
        check(idx(.completeAgentMovement, fresh)
            < idx(.sendInitialAgentUpdate, fresh),
            "send-after-complete")
        check(idx(.sendChildAgentUpdates, fresh)
            > idx(.sendInitialAgentUpdate, fresh),
            "children-after-initial")
        check(idx(.recordSnapshotSent, fresh)
            > idx(.sendChildAgentUpdates, fresh),
            "record-after-sends")
        let promoted = MacAgentUpdateSnapshot612.plan(
            promoted: true, childCount: 0)
        check(!promoted.contains(.useCircuitCode),
              "promoted-no-circuit-code")
        check(!promoted.contains(.sendChildAgentUpdates),
              "no-children-no-child-send")
        check(promoted.first == .snapshotArrivalPose,
              "promoted-snapshot-first")

        // Attempt-guarded completion dismissal.
        check(MacAgentUpdateSnapshot612.shouldClearCompleted(
            currentAttemptId: 7, currentPhase: .completed,
            completedAttemptId: 7), "clear-same-attempt")
        check(!MacAgentUpdateSnapshot612.shouldClearCompleted(
            currentAttemptId: 8, currentPhase: .initiating,
            completedAttemptId: 7), "clear-newer-attempt-kept")
        check(!MacAgentUpdateSnapshot612.shouldClearCompleted(
            currentAttemptId: 7, currentPhase: .failed,
            completedAttemptId: 7), "clear-failed-kept")
        check(!MacAgentUpdateSnapshot612.shouldClearCompleted(
            currentAttemptId: nil, currentPhase: nil,
            completedAttemptId: 7), "clear-nil-kept")

        return failed
    }
}
