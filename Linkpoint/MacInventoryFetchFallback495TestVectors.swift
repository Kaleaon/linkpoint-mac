import Foundation

// Mirror cycle 495 pinned vectors: AIS -> UDP inventory
// fallback + circuit breaker (Android PR #159, defects not
// copied). Pure Foundation; UNVERIFIED-ON-APPLE (no Xcode).

enum MacInventoryFetchFallback495TestVectors {
    static func pinnedVectors495() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias P = MacInventoryFetchFallback495
        typealias R = MacInventoryFetchRequest495

        func req(_ folders: [String], owner: String = "owner-1",
                  sort: UInt32 = 7) -> R {
            R(ownerId: owner, folderIds: folders, sortOrder: sort,
              fetchFolders: true, fetchItems: false)
        }
        func isFallback(_ d: MacInventoryFetchDecision495) -> Bool {
            if case .fallbackUdp = d { return true }
            return false
        }

        // Closed breaker: AIS first; success closes + replay
        // guard suppresses an identical re-issue.
        var p = P()
        out["tryAisFirst"] = p.begin(req(["a"]), now: 0) == .tryAis
        out["successNoFallback"] =
            p.aisFinished(req(["a"]), outcome: .success, now: 1)
                == .noFetch
        out["replaySuppressed"] =
            p.begin(req(["a"]), now: 2) == .suppressReplay
        // Replay guard expires after its TTL (defect 1).
        out["replayExpires"] =
            p.begin(req(["a"]), now: 1 + P.replayTtlSeconds + 1)
                == .tryAis

        // AIS failure falls back; owner/sort pass through.
        var q = P()
        _ = q.begin(req(["a", "b"], owner: "owner-9", sort: 42),
                    now: 0)
        let fb = q.aisFinished(req(["a", "b"], owner: "owner-9",
                                   sort: 42),
                               outcome: .httpError(status: 503),
                               now: 1)
        if case .fallbackUdp(let batches) = fb {
            out["fallbackPassThrough"] = batches.count == 1
                && batches[0].ownerId == "owner-9"
                && batches[0].sortOrder == 42
                && batches[0].folderIds == ["a", "b"]
                && batches[0].fetchFolders
                && !batches[0].fetchItems
        } else { out["fallbackPassThrough"] = false }

        // In-flight dedupe (defect 3): twin joins, order-free.
        out["dedupeJoins"] =
            q.begin(req(["b", "a"], owner: "owner-9", sort: 42),
                    now: 2) == .joinInFlight
        // Different sort is a different request.
        out["sortDistinguishes"] =
            q.begin(req(["a", "b"], owner: "owner-9", sort: 1),
                    now: 2) == .tryAis
        // In-flight entry expires (defect 1).
        var r = P()
        _ = r.begin(req(["x"]), now: 0)
        out["inFlightExpires"] =
            r.begin(req(["x"]),
                    now: P.inFlightTtlSeconds + 1) == .tryAis

        // >255 folders batch, none dropped (defect 5);
        // duplicate folder ids fetched once.
        let many = (0..<600).map { "f\($0)" }
        let batches = P.batches(for: req(many + ["f0", "f599"]))
        out["batches255"] = batches.map(\.folderIds.count)
            == [255, 255, 90]
            && batches.flatMap(\.folderIds) == many
        out["emptyNoFetch"] = P().begin(req([]), now: 0) == .noFetch
            && P.batches(for: req([])).isEmpty

        // Breaker: 3 consecutive failures open it; open breaker
        // goes straight to UDP; cooldown -> half-open probe;
        // probe success closes, probe failure re-opens.
        var s = P()
        for i in 0..<P.breakerFailureThreshold {
            _ = s.begin(req(["f\(i)"]), now: Double(i))
            _ = s.aisFinished(req(["f\(i)"]), outcome: .timeout,
                              now: Double(i))
        }
        out["breakerOpens"] = isFallback(s.begin(req(["g"]), now: 10))
        let probeAt = 2 + P.breakerCooldownSeconds
        out["halfOpenProbe"] =
            s.begin(req(["h"]), now: probeAt) == .tryAis
        out["probeBusyFallsBack"] =
            isFallback(s.begin(req(["i"]), now: probeAt))
        _ = s.aisFinished(req(["h"]), outcome: .transportError,
                          now: probeAt + 1)
        out["probeFailureReopens"] =
            isFallback(s.begin(req(["j"]), now: probeAt + 2))
        let probe2At = probeAt + 1 + P.breakerCooldownSeconds
        _ = s.begin(req(["k"]), now: probe2At)
        _ = s.aisFinished(req(["k"]), outcome: .success,
                          now: probe2At + 1)
        out["probeSuccessCloses"] =
            s.begin(req(["l"]), now: probe2At + 2) == .tryAis

        // Cancelled never falls back and does not trip breaker;
        // cap-unavailable and malformed do fall back.
        var t = P()
        _ = t.begin(req(["a"]), now: 0)
        out["cancelNoFallback"] =
            t.aisFinished(req(["a"]), outcome: .cancelled, now: 1)
                == .noFetch
            && t.begin(req(["a"]), now: 2) == .tryAis
        out["capAndMalformedFallback"] =
            MacAisOutcome495.capUnavailable.warrantsFallback
            && MacAisOutcome495.malformedResponse.warrantsFallback
            && !MacAisOutcome495.success.warrantsFallback

        // UDP completion arms the same replay guard (defect 2).
        var u = P()
        _ = u.begin(req(["a"]), now: 0)
        _ = u.aisFinished(req(["a"]), outcome: .timeout, now: 1)
        u.udpFinished(req(["a"]), now: 2)
        out["udpReplaySuppressed"] =
            u.begin(req(["a"]), now: 3) == .suppressReplay

        return out
    }
}
