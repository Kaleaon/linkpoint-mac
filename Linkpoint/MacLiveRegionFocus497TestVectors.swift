import Foundation

// Mirror cycle 497 pinned vectors: PR #268 live regions +
// non-modal panel focus (defects not copied). Pure
// Foundation; UNVERIFIED-ON-APPLE (no Xcode).

enum MacLiveRegionFocus497TestVectors {
    static func pinnedVectors497() -> [String: Bool] {
        var out: [String: Bool] = [:]
        func chat(_ id: Int64, _ name: String = "Ada",
                  _ text: String = "hi", outgoing: Bool = false,
                  kind: MacChatAnnouncementKind = .local,
                  chatType: Int = 1) -> MacChatLine497 {
            MacChatLine497(id: id, fromName: name, fromId: "u\(id)",
                           text: text, outgoing: outgoing,
                           kind: kind, chatType: chatType)
        }
        func grp(_ id: Int64, _ gid: String = "g1",
                 _ name: String = "Bo", _ text: String = "yo")
            -> MacGroupLine497 {
            MacGroupLine497(id: id, groupId: gid, fromName: name,
                            fromId: "u\(id)", text: text, outgoing: false)
        }

        // Group formatting exact.
        out["groupSingleNamed"] = MacLiveCoalescer497.formatGroup(
            [grp(1)], names: ["g1": "Builders"])
            == "Incoming in Builders from Bo: yo"
        out["groupSingleUnnamed"] = MacLiveCoalescer497.formatGroup([grp(1)])
            == "Incoming group message from Bo: yo"
        out["groupMulti"] = MacLiveCoalescer497.formatGroup(
            [grp(1), grp(2, "g1", "", "last")], names: ["g1": "Builders"])
            == "2 new group messages. Latest in Builders from Unknown: last"
        out["groupEmpty"] = MacLiveCoalescer497.formatGroup([]) == ""

        // Baseline, queue, throttle, force.
        let c = MacLiveCoalescer497()
        out["chatBaseline"] = !c.ingestChat([chat(1), chat(2)])
        out["chatQueue"] = c.ingestChat([chat(1), chat(3, "Ada", "new")])
        out["chatFlush"] = c.flush(nowMs: 10_000)
            == "Incoming from Ada: new"
        _ = c.ingestChat([chat(4, "Ada", "burst")])
        out["throttled"] = c.flush(nowMs: 10_500) == nil
            && c.remainingDelayMs(nowMs: 10_500) == 1_000
        out["forceFlush"] = c.flush(nowMs: 10_600, force: true)
            == "Incoming from Ada: burst"
        // Outgoing/muted/blank filtered; whisper/shout body.
        _ = c.ingestChat([chat(5, "Me", "mine", outgoing: true),
                          chat(6, "Ada", "  "),
                          chat(7, "Ada", "psst", chatType: 0)],
                         mutedIds: [])
        out["filteredWhisper"] = c.flush(nowMs: 20_000, force: true)
            == "Incoming from Ada: (whispers) psst"

        // Suppress: advances mark, no stale replay, and does
        // NOT clear the other channel (defect 1).
        let s = MacLiveCoalescer497()
        _ = s.ingestChat([chat(1)]); _ = s.ingestGroup([grp(1)])
        _ = s.ingestGroup([grp(2, "g1", "Bo", "kept")],
                          groupNames: ["g1": "Builders"])
        out["suppressChat"] = !s.ingestChat([chat(2, "Ada", "hidden")],
                                            suppress: true)
        out["suppressKeepsGroup"] = s.flush(nowMs: 0, force: true)
            == "Incoming in Builders from Bo: kept"
        out["suppressedNotReplayed"] = !s.ingestChat([chat(2, "Ada", "hidden")])
            && !s.hasPending
        _ = s.ingestChat([chat(3, "Ada", "queued")])
        s.discardPending()
        out["discardPending"] = !s.hasPending && s.flush(nowMs: 0, force: true) == nil

        // Out-of-order snapshot cannot re-queue (defect 2).
        let o = MacLiveCoalescer497()
        _ = o.ingestChat([chat(10)])
        _ = o.ingestChat([chat(12, "Ada", "b"), chat(11, "Ada", "a")])
        out["outOfOrderSorted"] = o.flush(nowMs: 0, force: true)
            == "2 new messages. Latest from Ada: b"
        out["outOfOrderNoRequeue"] = !o.ingestChat([chat(11), chat(12)])

        // Mixed flush keeps group label (defect 3).
        let m = MacLiveCoalescer497()
        _ = m.ingestChat([chat(1)]); _ = m.ingestGroup([grp(1)])
        _ = m.ingestChat([chat(2, "Ada", "local")])
        _ = m.ingestGroup([grp(2, "g1", "Bo", "grouped")],
                          groupNames: ["g1": "Builders"])
        out["mixedKeepsLabel"] = m.flush(nowMs: 0, force: true)
            == "2 new messages. Latest in Builders from Bo: grouped"
        // Per-group marks independent.
        let g = MacLiveCoalescer497()
        _ = g.ingestGroup([grp(5, "g1"), grp(1, "g2")])
        out["perGroupMarks"] = g.ingestGroup(
            [grp(5, "g1"), grp(2, "g2", "Cy", "two")])
            && g.flush(nowMs: 0, force: true)
                == "Incoming group message from Cy: two"

        // Slash results.
        out["slashIgnored"] = !MacSlashResult497.ignored.clearInput
            && MacSlashResult497.ignored.announcement == nil
        out["slashChatSent"] = MacSlashResult497.chatSent.clearInput
        out["slashCoordsTrunc"] = MacSlashResult497.teleportCoords(
            x: 128.9, y: -3.9, z: 30.1)
            == .status("Teleporting to 128, -3, 30")
        out["slashRegionFail"] = MacSlashResult497.teleportRegion(
            "Haven", started: false)
            == .error("Teleport to \"Haven\" could not be started",
                      clearInput: true)
        out["slashLandmark"] = MacSlashResult497.landmark(" Home ")
            == .status("Landmark \" Home \" created")
            && MacSlashResult497.landmark(nil) == .status("Landmark created")
        out["slashFollowMiss"] = MacSlashResult497.follow(
            matchName: nil, query: "Zed")
            == .error("No nearby resident matching \"Zed\"", clearInput: false)
        out["slashBlankName"] = MacSlashResult497.lookAt(
            matchName: " ", query: "Zed") == .status("Looking at Unknown")
        out["slashFailureFallback"] = MacSlashResult497.failure(" ")
            == .error("Command failed", clearInput: false)
        out["slashPriorities"] = MacSlashResult497.status("x").announcement?.0 == .polite
            && MacSlashResult497.error("x", clearInput: false).announcement?.0 == .assertive

        // MCP.
        out["mcpRequest"] = MacMcpAnnounce497.approvalRequest(
            client: "Agent", tool: "Teleport", category: "Movement",
            remainingSec: -2)
            == "Agent action request: Agent wants to run Teleport (Movement). Expires in 0 seconds."
        var expiry = MacMcpExpiryTracker497()
        out["mcpExpiryOnce"] = expiry.onTick(remainingSec: 11, tool: "T") == nil
            && expiry.onTick(remainingSec: 10, tool: "T")
                == "10 seconds remaining to approve or deny T."
            && expiry.onTick(remainingSec: 9, tool: "T") == nil
        var expiry0 = MacMcpExpiryTracker497()
        out["mcpExpiryZeroSilent"] = expiry0.onTick(remainingSec: 0, tool: "T") == nil
        out["mcpPending"] = MacMcpAnnounce497.pendingCount(-1)
                == "No pending MCP approvals."
            && MacMcpAnnounce497.pendingCount(1) == "1 pending MCP approval."
            && MacMcpAnnounce497.pendingCount(3) == "3 pending MCP approvals."
        out["mcpPendingGate"] = MacMcpAnnounce497.shouldPostPending(
                previous: 0, current: 0, killEngaged: false) == false
            && MacMcpAnnounce497.shouldPostPending(
                previous: 2, current: 2, killEngaged: false)
            && !MacMcpAnnounce497.shouldPostPending(
                previous: 0, current: 1, killEngaged: true)

        // Auto-Pilot / waypoint transitions; ticks silent.
        var t = MacTransitionTracker497()
        out["apIdleSilent"] = t.onTransition(.snapshot(.idle)) == nil
        let walk = MacTransition497.snapshot(
            .walkingTo(label: "Plaza", x: 127.5, y: 63.4))
        out["apWalkKey"] = walk.key == "autopilot:walking:Plaza:128:63"
        out["apWalkAnnounce"] = t.onTransition(walk) == "Walking to Plaza"
        out["apTickSilent"] = t.onTransition(walk) == nil
        out["apArrived"] = t.onTransition(.snapshot(.idle)) == "Arrived at Plaza"
        out["apFollowBlank"] = MacTransition497.snapshot(
            .following(targetId: "a1", targetName: " ")).activeAnnouncement
            == "Following Unknown"
        let wp = MacTransition497.waypoint(label: nil, x: 10.5, y: 20.4,
                                           fallback: .idle)
        out["waypointCoords"] = wp.activeAnnouncement
            == "Walking to waypoint (11, 20)"
            && wp.stoppedAnnouncement == "Waypoint navigation ended"

        // Panel focus: restore only same window + still inside.
        var f = MacPanelFocus497()
        out["focusOpen"] = f.open(panel: "minimap", window: "w1",
                                  trigger: "toolsMenu")
            == .focusHeader(panel: "minimap", window: "w1")
        out["focusRestore"] = f.close(focusStillInsidePanel: true,
                                      currentWindow: "w1")
            == .restoreTrigger("toolsMenu", window: "w1")
        _ = f.open(panel: "hover", window: "w1", trigger: "hoverBtn")
        out["focusNoSteal"] = f.close(focusStillInsidePanel: false,
                                      currentWindow: "w2") == .none
        out["paneNested"] = !MacPanelDescriptor497.themedPanel(
            title: "Inventory", nested: true).headerFocusable
            && MacPanelDescriptor497.themedPanel(
                title: "Inventory", nested: false).paneTitle == "Inventory"
        out["paneCatalog"] = MacPanelDescriptor497.minimap.paneTitle == "Mini-Map"
            && MacPanelDescriptor497.scriptDialog(objectName: "").paneTitle
                == "Script dialog from Object"
            && MacPanelDescriptor497.teleportBanner(failed: true).paneTitle
                == "Teleport failed"

        // Per-window visibility refcount.
        var v = MacChatVisibility497()
        v.setVisible(true, window: "w1"); v.setVisible(true, window: "w1")
        v.setVisible(false, window: "w1")
        out["visibilityRefcount"] = v.isVisible(window: "w1")
            && !v.isVisible(window: "w2")
            && v.suppressChatSpeech(window: "w1", inputFocused: false)
            && !v.suppressChatSpeech(window: "w2", inputFocused: false)
        v.setVisible(false, window: "w1"); v.setVisible(false, window: "w1")
        out["visibilityFloor"] = !v.isVisible(window: "w1")

        // Surface catalog.
        out["crashAssertive"] = MacSurfaceAnnounce497.postCrash(title: "SIGSEGV").0
            == .assertive
        out["localRegion"] = MacSurfaceAnnounce497.localRegionTransition(
                previous: nil, current: .hosting, shareable: true) == nil
            && MacSurfaceAnnounce497.localRegionTransition(
                previous: .starting, current: .hosting, shareable: true)
                == "Local region running and shared on Wi-Fi or LAN"
            && MacSurfaceAnnounce497.localRegionTransition(
                previous: .hosting, current: .failed, shareable: false) == nil
        out["clipboard"] = MacSurfaceAnnounce497.clipboard(copiedInviteCode: true)
            == "Copied local region invite code to clipboard"
        out["silentLocal"] = MacSurfaceAnnounce497.silentLocal(
                phase: .completed, silentLocal: true, regionName: nil,
                destination: "", statusText: "") == "Arrived at current region"
            && MacSurfaceAnnounce497.silentLocal(
                phase: .failed, silentLocal: true, regionName: "Haven",
                destination: "", statusText: "") == nil
            && MacSurfaceAnnounce497.silentLocal(
                phase: .completed, silentLocal: false, regionName: "Haven",
                destination: "", statusText: "") == nil
        out["scriptDialogText"] = MacSurfaceAnnounce497.scriptDialog(
            objectName: "Vendor", message: "Pick one")
            == "Script dialog from Vendor: Pick one"

        // Repeat announcements are distinct postings.
        var seq = MacAnnouncementSequencer497()
        let a = seq.post(.polite, "Same", "world_chat_live_region")
        let b = seq.post(.polite, "Same", "world_chat_live_region")
        out["repeatDistinct"] = a?.sequence == 1 && b?.sequence == 2
            && seq.post(.polite, " ", "x") == nil
        return out
    }
}
