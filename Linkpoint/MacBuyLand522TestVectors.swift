import Foundation

// Mirror cycle 522 (macOS): Android PR #366 Buy Land
// covenant timeout / retry / inline purchase error,
// translated to a per-sheet macOS state policy. Vectors pin
// the 8s timeout, generation guards, disconnected-fast-fail,
// typed failure keys, and error clear/set rules.
// UNVERIFIED-ON-APPLE (no Xcode).

enum MacBuyLand522TestVectors {
    static func pinnedVectors522() -> [String: Bool] {
        typealias P = MacBuyLand522
        var out: [String: Bool] = [:]

        out["timeoutIs8000"] = P.covenantReplyTimeoutMs == 8_000

        var s = P.State()
        s.beginCovenantRequest(connected: true)
        out["beginLoadsGen1"] = s.covenant == .loading(generation: 1)
        out["retryNotOfferedWhileLoading"] = !s.retryOffered
        s.covenantTimedOut(generation: 1)
        out["timeoutFails"] =
            s.covenant == .failed(.timeout, generation: 1)
        out["retryOfferedOnFailure"] = s.retryOffered

        // Retry bumps generation; stale reply/timeout ignored.
        s.beginCovenantRequest(connected: true)
        out["retryGen2"] = s.covenant == .loading(generation: 2)
        s.covenantReply(
            generation: 1, covenantId: "stale",
            requiresAcceptance: true)
        out["staleReplyIgnored"] = s.covenant == .loading(generation: 2)
        s.covenantTimedOut(generation: 1)
        out["staleTimeoutIgnored"] =
            s.covenant == .loading(generation: 2)
        s.covenantReply(
            generation: 2, covenantId: "cov-1",
            requiresAcceptance: true)
        out["replyLoads"] = s.covenantReady
        s.covenantTimedOut(generation: 2)
        out["loadedNeverTimesOut"] = s.covenantReady

        // Disconnected fails immediately, its own reason.
        var d = P.State()
        d.beginCovenantRequest(connected: false)
        out["disconnectedFastFail"] =
            d.covenant == .failed(.disconnected, generation: 1)

        // Request throw is typed, never raw message text.
        var t = P.State()
        t.beginCovenantRequest(connected: true)
        t.covenantRequestThrew(generation: 1)
        out["throwTyped"] =
            t.covenant == .failed(.requestFailed, generation: 1)
        out["failureKeys"] =
            P.CovenantFailure.timeout.localizationKey
                == "commerce_buy_land_covenant_timeout"
            && P.CovenantFailure.requestFailed.localizationKey
                == "commerce_buy_land_covenant_request_failed"
            && P.CovenantFailure.disconnected.localizationKey
                == "commerce_buy_land_disconnected"

        // Submission error: set on reject/disconnect, cleared
        // on edit, retry, and success; announcement owed.
        var e = P.State()
        e.submissionRejected(reason: "price changed")
        out["rejectSetsError"] =
            e.submissionError == .rejected(reason: "price changed")
            && e.pendingAnnouncement == "commerce_buy_land_rejected"
        e.inputEdited()
        out["editClearsError"] = e.submissionError == nil
        e.submissionDisconnected()
        out["disconnectSetsError"] =
            e.submissionError == .disconnected
        e.beginCovenantRequest(connected: true)
        out["retryClearsError"] = e.submissionError == nil
        e.submissionRejected(reason: "x")
        e.submissionSent()
        out["successClearsError"] = e.submissionError == nil

        return out
    }
}
