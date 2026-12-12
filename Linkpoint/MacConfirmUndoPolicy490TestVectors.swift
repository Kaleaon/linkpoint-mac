import Foundation

// Mirror cycle 490 pinned vectors: confirm-destructive +
// 5s Undo (Android PR #177(a)). Pure Foundation; verified
// on this VM by the python mirror in
// docs/MIRROR-CYCLE-490.md (no Xcode — UNVERIFIED-ON-APPLE).

enum MacConfirmUndoPolicy490TestVectors {
    static func pinnedVectors490() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias P = MacConfirmUndoPolicy490

        // Window + desktop parameters pinned.
        out["windowAndDesktop"] = P.undoWindowSeconds == 5.0
            && P.undoBannerMinButtonHeightPt == 28.0
            && !P.confirmIsDefaultAction
            && P.undoPlacement == "bottomTrailingOwningWindow"
            && P.undoShortcutScope == "owningWindowWhileLive"

        // Classification: every guarded action confirms,
        // every local reset offers Undo, unknown keys
        // fail safe to confirm.
        out["classification"] =
            MacGuardedAction490.allCases.allSatisfy {
                P.guardKind(for: $0) == .confirm
            }
            && MacUndoableReset490.allCases.allSatisfy {
                P.guardKind(for: $0) == .undoOffer
            }
            && MacGuardedAction490.allCases.count == 11
            && MacUndoableReset490.allCases.count == 6
            && P.guardKind(forActionKey: "deleteContact") == .undoOffer
            && P.guardKind(forActionKey: "logOut") == .confirm
            && P.guardKind(forActionKey: "somethingNew") == .confirm

        // Copy pins.
        out["copy"] = P.logOutTitle == "Log Out?"
            && P.logOutConfirmLabel == "Log Out"
            && P.cancelLabel == "Cancel"
            && P.undoLabel == "Undo"
            && P.removeSavedAccountTitle(name: "Ada Resident")
                == "Remove Ada Resident?"
            && P.clearCacheBucketTitle(label: "Sounds")
                == "Clear Sounds Cache?"
            && P.deletePoseFileTitle(name: "Wave")
                == "Delete pose \"Wave\"?"

        // Offer lifecycle: live inside the window, undo
        // consumes exactly once.
        var s = MacUndoOfferState490()
        let g1 = s.begin(message: "Reset", now: 100)
        out["offerLive"] = g1 == 1
            && s.isLive(now: 100)
            && s.isLive(now: 104.999)
            && !s.isLive(now: 105)
            && s.remainingSeconds(now: 102) == 3
            && s.remainingSeconds(now: 200) == 0
        out["undoConsumes"] = s.undo(now: 104)
            && s.offer == nil
            && !s.undo(now: 104)

        // At/past the deadline Undo is refused and the
        // offer clears (the reset stands).
        var late = MacUndoOfferState490()
        _ = late.begin(message: "Reset", now: 0)
        out["undoAtDeadlineRefused"] = !late.undo(now: 5)
            && late.offer == nil
        var later = MacUndoOfferState490()
        _ = later.begin(message: "Reset", now: 0)
        out["undoPastDeadlineRefused"] = !later.undo(now: 9)
            && later.offer == nil

        // Replacement: a new offer replaces the pending
        // one; generations increase monotonically.
        var rep = MacUndoOfferState490()
        let ga = rep.begin(message: "First", now: 0)
        let gb = rep.begin(message: "Second", now: 4)
        out["replacement"] = ga == 1 && gb == 2
            && rep.offer?.message == "Second"
            && rep.offer?.deadline == 9
            && rep.isLive(now: 8.5)

        // Stale timer: generation 1's expiry at t=5 must
        // not kill generation 2's offer (Android defect
        // not copied); its own timer expires it at t=9.
        out["staleTimerIgnored"] = !rep.expire(generation: ga, now: 5)
            && rep.offer != nil
            && !rep.expire(generation: gb, now: 8.999)
            && rep.expire(generation: gb, now: 9)
            && rep.offer == nil
            && !rep.expire(generation: gb, now: 10)

        // Dismiss + empty-state behaviour.
        var dis = MacUndoOfferState490()
        out["emptyState"] = dis.offer == nil
            && !dis.isLive(now: 0)
            && !dis.undo(now: 0)
            && !dis.expire(generation: 1, now: 100)
        _ = dis.begin(message: "Reset", now: 0)
        dis.dismiss()
        out["dismiss"] = dis.offer == nil && !dis.undo(now: 1)

        return out
    }
}
