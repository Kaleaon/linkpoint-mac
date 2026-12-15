import Foundation

// Mirror cycle 612 (macOS): Android PR #851 (merge ae14ae9f)
// — teleport invalid_tport classification / localization /
// auto-report policy, plus the AgentUpdate snapshot ordering
// and attempt-guarded completion dismissal from the same PR.
//
// macOS translation, never an iOS copy: the classified
// failure drives the existing desktop teleport panel
// (auxiliary window + session-window section, mouse+keyboard,
// Escape dismisses) and its menu-bar status line; the raw
// simulator token never reaches the user or the auto-bug
// reporter. No protocol behaviour is invented: the canonical
// codes and aliases are Android TeleportMessages' exactly.
// UNVERIFIED-ON-APPLE (no Xcode here).

/// One classified teleport failure (Android
/// `TeleportMessages.ClassifiedFailure`).
struct MacTeleportClassifiedFailure612: Equatable {
    /// Friendly English message; never contains the raw
    /// simulator token for a canonical code.
    var message: String
    /// Canonical reason code, nil for unclassified prose.
    var reasonCode: String?
    /// Expected server-side rejection: shown to the user,
    /// never auto-reported as a bug.
    var expectedUserError: Bool
    /// Catalog key for the localized panel/menu text.
    var localizationKey: String? {
        reasonCode.map { "macos.teleport.error." + $0 }
    }
}

enum MacTeleportFailure612 {
    // Canonical codes (Android TeleportMessages CODE_*).
    static let codeNoHost = "no_host"
    static let codeInvalidTeleport = "invalid_tport"
    static let codeLandmarkNotFound = "landmark_not_found"
    static let codeRegionFull = "region_full"
    static let codeAccessDenied = "access_denied"
    static let codeMaturityRestricted = "maturity_restricted"
    static let codePaymentInfoRequired = "payment_info_required"
    static let codeInProgress = "in_progress"
    static let codeCancelled = "cancelled"
    static let codeNoResponse = "no_response"
    static let codeCouldntStart = "couldnt_start_teleport"
    static let codeTooManyRequests = "too_many_requests"
    static let codeNoHome = "no_home"

    static let allCodes: [String] = [
        codeNoHost, codeInvalidTeleport, codeLandmarkNotFound,
        codeRegionFull, codeAccessDenied, codeMaturityRestricted,
        codePaymentInfoRequired, codeInProgress, codeCancelled,
        codeNoResponse, codeCouldntStart, codeTooManyRequests,
        codeNoHome,
    ]

    /// Token normalization before matching: trim, lowercase,
    /// '-' and ' ' fold to '_' ("INVALID-TELEPORT" classifies
    /// as invalid_tport, per the Android regression test).
    static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: " ", with: "_")
    }

    /// Classify a raw TeleportFailed reason. Canonical codes
    /// and their Android aliases are expected user errors
    /// with friendly text; anything else passes through
    /// unclassified (prose preserved, not expected, so the
    /// auto-report policy below still sees it).
    static func classify(_ raw: String) -> MacTeleportClassifiedFailure612 {
        switch normalize(raw) {
        case codeNoHost:
            return expected(codeNoHost,
                "The teleport destination could not be found. "
                + "The region may be offline or no longer exist.")
        case codeInvalidTeleport, "invalid_teleport",
             "teleport_invalid":
            return expected(codeInvalidTeleport,
                "Problem encountered processing your teleport "
                + "request. Please try again, or log out and "
                + "back in if the issue persists.")
        case "could_not_find_landmark", "no_landmark",
             codeLandmarkNotFound:
            return expected(codeLandmarkNotFound,
                "The landmark destination could not be found.")
        case codeRegionFull:
            return expected(codeRegionFull,
                "The destination region is full.")
        case codeAccessDenied:
            return expected(codeAccessDenied,
                "Access to the teleport destination is restricted.")
        case codeMaturityRestricted:
            return expected(codeMaturityRestricted,
                "Your account maturity settings do not allow "
                + "access to this destination.")
        case codePaymentInfoRequired:
            return expected(codePaymentInfoRequired,
                "The destination requires payment information "
                + "on file.")
        case codeInProgress:
            return expected(codeInProgress,
                "Another teleport is already in progress.")
        case codeCancelled:
            return expected(codeCancelled,
                "The teleport was cancelled.")
        case codeNoResponse, "no_reply", "destination_no_response":
            return expected(codeNoResponse,
                "The destination region did not respond to the "
                + "teleport request.")
        case codeCouldntStart, "could_not_start_teleport",
             "failed_to_start_teleport":
            return expected(codeCouldntStart,
                "Unable to start teleport. Please try again "
                + "in a moment.")
        case codeTooManyRequests, "teleport_throttled",
             "rate_limited":
            return expected(codeTooManyRequests,
                "Too many teleport requests. Please wait a "
                + "moment and try again.")
        case codeNoHome, "home_not_set":
            return expected(codeNoHome,
                "You do not have a home location set.")
        default:
            return MacTeleportClassifiedFailure612(
                message: raw.trimmingCharacters(
                    in: .whitespacesAndNewlines),
                reasonCode: nil, expectedUserError: false)
        }
    }

    private static func expected(
        _ code: String, _ message: String
    ) -> MacTeleportClassifiedFailure612 {
        MacTeleportClassifiedFailure612(
            message: message, reasonCode: code,
            expectedUserError: true)
    }

    /// Auto-report policy (Android
    /// `shouldReportSessionErrorNotice`): an expected
    /// teleport rejection never files an auto-bug report,
    /// connected or not; an unclassified error reports only
    /// while connected (handover transients while
    /// reconnecting stay quiet).
    static func shouldAutoReport(
        connected: Bool,
        failure: MacTeleportClassifiedFailure612
    ) -> Bool {
        if failure.expectedUserError { return false }
        return connected
    }

    /// Catalog keys this cycle references; every one must
    /// exist in Localizable.xcstrings with en/fr/ja.
    static var referencedKeys: [String] {
        allCodes.map { "macos.teleport.error." + $0 }
    }
}

/// AgentUpdate snapshot ordering on simulator entry
/// (Android `enterSimulator`, PR #851 second commit): the
/// initial AgentUpdate is snapshotted and encoded BEFORE
/// CompleteAgentMovement is sent, so a fast
/// AgentMovementComplete reply cannot overwrite the arrival
/// position/heading before they are transmitted; the same
/// encoded update then goes to the fresh circuit and every
/// child circuit, and the coordinator records the snapshot
/// as sent. Pure ordering contract for the session cycle —
/// this shell sends nothing itself.
enum MacAgentUpdateSnapshot612 {
    enum Step: String, Equatable {
        case snapshotArrivalPose
        case encodeInitialAgentUpdate
        case encodeChildAgentUpdate
        case useCircuitCode
        case completeAgentMovement
        case sendInitialAgentUpdate
        case sendChildAgentUpdates
        case recordSnapshotSent
        case syncAlwaysRun
    }

    /// The ordered entry plan. `promoted` (neighbour
    /// handshake already processed) skips UseCircuitCode;
    /// child updates exist only with child circuits, encoded
    /// from the same snapshot with zero control flags.
    static func plan(promoted: Bool, childCount: Int) -> [Step] {
        var steps: [Step] = [.snapshotArrivalPose,
                             .encodeInitialAgentUpdate]
        if childCount > 0 { steps.append(.encodeChildAgentUpdate) }
        if !promoted { steps.append(.useCircuitCode) }
        steps.append(.completeAgentMovement)
        steps.append(.sendInitialAgentUpdate)
        if childCount > 0 { steps.append(.sendChildAgentUpdates) }
        steps.append(.recordSnapshotSent)
        steps.append(.syncAlwaysRun)
        return steps
    }

    /// Attempt-guarded completion dismissal (Android
    /// `completeTeleportSession`): the delayed clear fires
    /// only while the completed attempt is still current —
    /// a newer attempt started inside the dismiss window is
    /// never cleared by the older attempt's timer.
    static func shouldClearCompleted(
        currentAttemptId: Int64?, currentPhase: MacTeleportPhase?,
        completedAttemptId: Int64
    ) -> Bool {
        currentPhase == .completed
            && currentAttemptId == completedAttemptId
    }
}
