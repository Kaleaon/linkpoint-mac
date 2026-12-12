import Foundation

// Mirror cycle 470 (macOS) pinned vectors: Android PR #236
// merge 5fd69719 — SystemDialogAndCsubTest translated
// (restart detector, queue priority + DND, CSUB registry)
// plus counter/chip/bar decisions. First Xcode run must
// execute pinnedVectors470(); UNVERIFIED-ON-APPLE.

public enum MacSystemDialogPolicyTestVectors470 {
    public static func pinnedVectors470() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias D = MacSystemDialog470

        func alert(_ id: String, _ body: String,
                   status: MacNotification434.Status = .unread,
                   kind: MacNotification434.Kind = .simulatorAlert)
            -> MacNotification434.Record {
            MacNotification434.Record(
                id: id, category: .alerts, kind: kind,
                title: "Simulator Alert", subtitle: "Estate",
                body: body, timestampMs: 1000, status: status,
                modal: true)
        }

        // Restart detector: exact Android test bodies.
        check("restart", D.isRegionRestartAlert(
            alert("a1", "Da Boom will restart in 2 minutes for maintenance."))
            && D.isRegionRestartAlert(
                alert("a2", "This region is restarting in 5 minutes."))
            && D.isRegionRestartAlert(
                alert("a3", "Simulator is shutting down for rolling restart."))
            && !D.isRegionRestartAlert(
                alert("a4", "Welcome to Da Boom! Enjoy your stay."))
            && !D.isRegionRestartAlert(
                alert("a5", "Region restart in 2 minutes",
                      kind: .scriptDialog))
            && D.restartPatterns.count == 12)
        check("restartActions",
              D.RestartAction.allCases.map { $0.rawValue }
                == ["TELEPORT HOME", "STAY", "DISMISS"]
              && D.RestartAction.teleportHome.teleportsHome
              && !D.RestartAction.stay.teleportsHome
              && D.RestartAction.allCases.allSatisfy { $0.dismissesRecord })

        // Full queue: 8 moments in exact priority order.
        let queue = D.buildQueue(
            cautionPermissionIds: ["caution"],
            normalPermissionIds: ["normal"],
            notifications: [
                alert("alert:info", "Parcel music stream updated."),
                alert("alert:old", "Region restart in 1 minute.",
                      status: .dismissed),
                alert("alert:restart",
                      "Da Boom will restart in 2 minutes for maintenance."),
            ],
            offers: [D.OfferInput(id: "inv", isTeleport: false),
                     D.OfferInput(id: "lure", isTeleport: true)],
            paymentPresent: true,
            dialogIds: ["dlg"],
            doNotDisturb: false)
        check("queueOrder", queue.count == 8
              && queue.map { $0.kind } == [
                .cautionScriptPermission, .regionRestartAlert,
                .teleportOffer, .paymentPrompt,
                .inventoryOrSocialOffer, .scriptPermission,
                .simulatorAlert, .scriptDialog])
        check("queueIds", queue.map { $0.id } == [
            "caution", "alert:restart", "lure", "payment",
            "inv", "normal", "alert:info", "dlg"])

        // DND (and zen alike): only caution, restart, payment.
        for zen in [false, true] {
            let suppressed = D.buildQueue(
                cautionPermissionIds: ["caution"],
                normalPermissionIds: ["normal"],
                notifications: [alert("alert:restart",
                                      "Region will restart in 2 minutes.")],
                offers: [D.OfferInput(id: "lure", isTeleport: true)],
                paymentPresent: true,
                dialogIds: ["dlg"],
                doNotDisturb: !zen, isZen: zen)
            check("dnd\(zen)", suppressed.map { $0.kind } == [
                .cautionScriptPermission, .regionRestartAlert,
                .paymentPrompt])
        }
        check("bypassFlags", D.MomentKind.allCases
            .filter { $0.bypassesDoNotDisturb }
            .map { $0.priority } == [0, 1, 3])
        check("urgent", D.MomentKind.cautionScriptPermission.isUrgent()
              && D.MomentKind.regionRestartAlert.isUrgent()
              && D.MomentKind.teleportOffer.isUrgent()
              && !D.MomentKind.simulatorAlert.isUrgent()
              && D.MomentKind.simulatorAlert.isUrgent(modal: true)
              && !D.MomentKind.scriptDialog.isUrgent(modal: true))
        check("counter", D.queueCounterLabel(queueSize: 0) == nil
              && D.queueCounterLabel(queueSize: 1) == nil
              && D.queueCounterLabel(queueSize: 8) == "1 OF 8")

        // Auto-Pilot chip: hidden idle, exact labels.
        check("chip", D.autoPilotChipLabel(.idle) == nil
              && D.autoPilotChipLabel(.following(
                    targetId: UUID(), targetName: "Alex",
                    distanceMeters: 3.24)) == "Following Alex · 3.2 m")
        check("chipWalk", D.autoPilotChipLabel(.walkingTo(
                label: "Plaza", targetX: 0, targetY: 0, targetZ: 0,
                distanceMeters: 12.0)) == "Walking to Plaza · 12.0 m")

        // CSUB registry: defaults, select, reject, reset.
        var registry = MacSubViewRegistry470()
        check("csubDefaults",
              registry.activeSubView("CHAT") == "local"
              && registry.activeSubView("PEOPLE") == "all"
              && registry.activeSubView("RADAR") == "nearby"
              && registry.activeSubView("MAP") == "region"
              && registry.activeSubView("WORLD") == "cam"
              && registry.activeSubView("OUTFITS") == "outfits"
              && registry.activeSubView("BUILD") == "create"
              && registry.activeSubView("chat") == "local"
              && registry.entriesFor("BUILD").count == 6
              && registry.entriesFor("NOPE").isEmpty
              && registry.activeSubView("NOPE") == "")
        registry.select(screenKey: "CHAT", subViewId: "group")
        registry.select(screenKey: "OUTFITS", subViewId: "shape")
        registry.select(screenKey: "WORLD", subViewId: "gfx")
        check("csubSelect", registry.activeSubViews["CHAT"] == "group"
              && registry.activeSubViews["OUTFITS"] == "shape"
              && registry.activeSubViews["WORLD"] == "gfx")
        registry.select(screenKey: "CHAT", subViewId: "nonexistent")
        check("csubReject", registry.activeSubView("CHAT") == "group")
        registry.reset()
        check("csubReset", registry.activeSubView("CHAT") == "local"
              && registry.activeSubView("OUTFITS") == "outfits"
              && registry.activeSubView("WORLD") == "cam")
        let worldCam = registry.entriesFor("WORLD")[0]
        check("csubTable", MacSubViewRegistry470.csub.count == 7
              && MacSubViewRegistry470.csub.map { $0.entries.count }
                == [3, 3, 2, 2, 2, 2, 6]
              && worldCam.shortLabel == "CAM" && worldCam.code == "01"
              && D.lcarsSegmentLabel(worldCam) == "CAM 01"
              && D.lcarsSegmentId(screenKey: "WORLD", entry: worldCam)
                == "lcars_subview_world_cam")

        // Segmented bar visibility / scroll threshold.
        check("bar", !D.subViewBarVisible(entryCount: 0, isLcars: false)
              && D.subViewBarVisible(entryCount: 3, isLcars: false)
              && !D.subViewBarVisible(entryCount: 3, isLcars: true)
              && D.subViewBarVisible(entryCount: 3, isLcars: true,
                                     hideOnLcars: false)
              && !D.subViewBarScrollable(entryCount: 3)
              && D.subViewBarScrollable(entryCount: 6))

        return failures
    }
}
