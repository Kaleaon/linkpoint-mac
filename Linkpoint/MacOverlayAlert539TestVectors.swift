// Mirror cycle 539 pinned vectors — MacOverlayAlert539.
// Android PR #358 OverlaySemanticsAndToastLiveRegionTest
// semantics pinned on macOS parameters (window-scoped
// VoiceOver, multi-window stacks). UNVERIFIED-ON-APPLE
// until the first Xcode run.

import Foundation

enum MacOverlayAlert539Vectors {
    static func pinnedVectors539() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        // Pane titles: localized wins, blank falls back.
        let places = MacOverlayPane539(kind: .places,
            localizedTitle: "Places", windowId: "w1")
        let snapshot = MacOverlayPane539(kind: .snapshotPreview,
            localizedTitle: "  ", windowId: "w1")
        let notes = MacOverlayPane539(kind: .notificationCenter,
            localizedTitle: nil, windowId: "w2")
        check("paneTitles", places.paneTitle == "Places"
            && snapshot.paneTitle == "Snapshot Preview"
            && notes.paneTitle == "Notifications")
        check("paneSemantics", places.isTraversalGroup
            && !places.clearsDescendants
            && places.heading == places.paneTitle
            && places.identifier == "places_drawer"
            && snapshot.identifier == "snapshot_preview_sheet"
            && notes.identifier == "notification_center_drawer")
        check("paneAnnounceKeyOnly",
            places.openAnnouncement(keyWindowId: "w1") == "Places"
            && places.openAnnouncement(keyWindowId: "w2") == nil
            && places.openAnnouncement(keyWindowId: nil) == nil)

        // Stack: duplicate re-focuses, windows independent,
        // Escape closes top of its window only, restore
        // gated on focus-inside + key window.
        var stack = MacOverlayStack539()
        check("openFocus", stack.open(places, trigger: "menuPlaces")
            == .focusHeading(pane: "places_drawer", window: "w1"))
        check("openDuplicate", stack.open(places, trigger: "other")
            == .focusHeading(pane: "places_drawer", window: "w1")
            && stack.panes(inWindow: "w1").count == 1)
        _ = stack.open(snapshot, trigger: "toolbarSnapshot")
        _ = stack.open(notes, trigger: "menuNotes")
        check("stackWindows", stack.top(inWindow: "w1") == snapshot
            && stack.top(inWindow: "w2") == notes)
        let closed = stack.closeTop(windowId: "w1",
            keyWindowId: "w1", focusStillInside: true)
        check("closeRestore", closed.closed == snapshot
            && closed.focus == .restoreTrigger("toolbarSnapshot",
                                               window: "w1")
            && stack.top(inWindow: "w1") == places
            && stack.top(inWindow: "w2") == notes)
        let closed2 = stack.closeTop(windowId: "w1",
            keyWindowId: "w2", focusStillInside: true)
        check("closeNoSteal", closed2.closed == places
            && closed2.focus == .none)
        let closed3 = stack.closeTop(windowId: "w1",
            keyWindowId: "w1", focusStillInside: true)
        check("closeEmpty", closed3.closed == nil
            && closed3.focus == .none)

        // Toast classification: Android test cases exact.
        func toast(_ id: String, title: String = "Simulator Alert",
                   body: String, kind: MacAlertKind539 = .simulatorAlert,
                   caution: Bool = false, modal: Bool = false,
                   window: String = "w1",
                   modalShown: Bool = false) -> MacAlertToast539 {
            MacAlertToast539(id: id, title: title, body: body,
                kind: kind, requiresCaution: caution, modal: modal,
                windowId: window, modalDialogPresented: modalShown)
        }
        let routine = toast("r1", body: "Parcel music stream updated.")
        let caution = toast("c1", title: "Security Warning",
            body: "Script requested debit permission.", caution: true)
        let restart = toast("s1",
            body: "This region will restart in 5 minutes.")
        let modal = toast("m1", title: "Estate Alert",
            body: "Urgent estate notice.", modal: true)
        check("toastPriorities", routine.livePriority == .polite
            && caution.livePriority == .assertive
            && restart.livePriority == .assertive
            && modal.livePriority == .assertive)
        check("restartKindGate",
            !toast("x1", body: "Region restart soon",
                   kind: .other).isRegionRestart
            && toast("x2", body: "REGION IS RESTARTING").isRegionRestart
            && MacAlertToast539.restartPatterns.count == 12)
        check("modalDoubleAnnounce",
            toast("m2", body: "Urgent", modal: true,
                  modalShown: true).livePriority == nil)
        check("toastText", routine.announcementText
                == "Simulator Alert: Parcel music stream updated."
            && toast("t1", title: "", body: "Body").announcementText
                == "Body"
            && routine.dismissActionLabel == "Dismiss alert")

        // Announcer: once per presentation, held for key
        // window, assertive-first flush, dismissal re-arms.
        var announcer = MacToastAnnouncer539()
        check("announceOnce",
            announcer.present(routine, keyWindowId: "w1")?.priority
                == .polite
            && announcer.present(routine, keyWindowId: "w1") == nil)
        announcer.dismiss(id: "r1", windowId: "w1")
        check("announceRearm",
            announcer.present(routine, keyWindowId: "w1") != nil)
        let heldPolite = toast("h1", body: "Welcome", window: "w2")
        let heldAssertive = toast("h2", body: "Debit", caution: true,
                                  window: "w2")
        check("announceHeld",
            announcer.present(heldPolite, keyWindowId: "w1") == nil
            && announcer.present(heldAssertive,
                                 keyWindowId: "w1") == nil)
        let flushed = announcer.windowBecameKey("w2")
        check("flushOrder", flushed.map(\.toastId) == ["h2", "h1"]
            && flushed.allSatisfy { $0.windowId == "w2" }
            && announcer.windowBecameKey("w2").isEmpty)
        check("announceSuppressed",
            announcer.present(toast("m3", body: "Urgent", modal: true,
                                    modalShown: true),
                              keyWindowId: "w1") == nil
            && announcer.present(toast("e1", title: "", body: " "),
                                 keyWindowId: "w1") == nil)

        return failures
    }
}
