import Foundation

// Mirror cycle 512 (macOS): vectors for the Android
// PR #382 background-notification consolidation policy.
// UNVERIFIED-ON-APPLE: no Xcode on this VM; checked by
// swift_balance + a Python replica of the same rules.

enum MacBackgroundNotification512TestVectors {
    static func pinnedVectors512() -> [String: Bool] {
        typealias P = MacBackgroundNotification512
        var out: [String: Bool] = [:]
        let g1 = UUID(uuidString:
            "11111111-1111-1111-1111-111111111111")!
        let g2 = UUID(uuidString:
            "22222222-2222-2222-2222-222222222222")!
        let n1 = UUID(uuidString:
            "33333333-3333-3333-3333-333333333333")!
        let n2 = UUID(uuidString:
            "44444444-4444-4444-4444-444444444444")!

        // Channels: four canonical, legacy retired after.
        let plan = P.registrationPlan()
        out["channels"] = plan.create == [
            "private_im", "group_chat",
            "local_chat", "world_alerts"]
            && plan.deleteLegacy == [
                "localChat", "groupChat", "privateIM"]
        // Defect (3): a legacy id colliding with a
        // canonical id is never deleted; dupes collapse.
        let overlap = P.registrationPlan(
            canonical: ["group_chat", "group_chat"],
            legacy: ["group_chat", "groupChat", "groupChat"])
        out["channelOverlap"] = overlap.create == ["group_chat"]
            && overlap.deleteLegacy == ["groupChat"]

        // Gate: DND now guards IM/group/notice/local,
        // matching world alerts (the #382 change).
        let quiet = P.Gate(appActive: false,
                           doNotDisturb: true, outgoing: false)
        out["dndGuardsAll"] = [
            P.Kind.privateIm, .groupChat, .groupNotice,
            .localChat, .worldAlert,
        ].allSatisfy {
            P.decide(kind: $0, gate: quiet, threadId: "t")
                == .suppress(reason: "doNotDisturb")
        }
        let active = P.Gate(appActive: true,
                            doNotDisturb: true, outgoing: true)
        out["foregroundFirst"] = P.decide(
            kind: .privateIm, gate: active, threadId: "t")
            == .suppress(reason: "foreground")
        let mine = P.Gate(appActive: false,
                          doNotDisturb: false, outgoing: true)
        out["outgoingSuppressed"] = P.decide(
            kind: .groupChat, gate: mine, threadId: "t")
            == .suppress(reason: "outgoing")
            && P.decide(kind: .worldAlert, gate: mine,
                        threadId: "t")
                == .deliver(channel: .worldAlerts, threadId: "t")
        var noGroup = P.Gate(appActive: false,
                             doNotDisturb: false, outgoing: false)
        noGroup.notifyGroupChat = false
        out["groupPreferenceCoversNotice"] = P.decide(
            kind: .groupNotice, gate: noGroup, threadId: "t")
            == .suppress(reason: "preference")
        let open = P.Gate(appActive: false,
                          doNotDisturb: false, outgoing: false)
        out["noticeRidesGroupChannel"] = P.decide(
            kind: .groupNotice, gate: open,
            threadId: P.groupNoticeThread(n1))
            == .deliver(channel: .groupChat,
                        threadId: "notice:\(n1.uuidString.lowercased())")
        out["threadIds"] = P.privateImThread(g1)
                .hasPrefix("im:11111111")
            && P.groupChatThread(g1).hasPrefix("group:11111111")

        // Group chat: baseline silent, then id-fresh only.
        var tracker = P.GroupChatTracker()
        out["groupBaselineSilent"] = tracker.ingest([
            g1: [.init(id: 1), .init(id: 2)],
        ]).isEmpty
        out["groupFreshById"] = tracker.ingest([
            g1: [.init(id: 2), .init(id: 3)],
        ])[g1]?.map(\.id) == [3]
        // New group after baseline: first entry notifies
        // (the dropped-first-message bug #382 fixes).
        out["newGroupFirstEntry"] = tracker.ingest([
            g2: [.init(id: 7)],
        ])[g2]?.map(\.id) == [7]
        // Cap eviction: list size flat, ids still advance.
        out["capEvictionStillFresh"] = tracker.ingest([
            g1: [.init(id: 3), .init(id: 4)],
        ])[g1]?.map(\.id) == [4]
        // Defect (1): empty emission / departed group
        // must not re-notify history on return.
        _ = tracker.ingest([:])
        _ = tracker.ingest([g2: [.init(id: 7)]])
        out["emptyKeepsTombstone"] = tracker.ingest([
            g1: [.init(id: 3), .init(id: 4)],
        ]).isEmpty
        out["noFreshNoNotify"] = tracker.ingest([
            g1: [.init(id: 4)],
        ]).isEmpty

        // Notices: baseline on first non-empty, dedupe,
        // empty never re-arms (defect (2)).
        var notices = P.GroupNoticeTracker()
        out["noticeEmptyFirst"] = notices.ingest([]).isEmpty
            && notices.ingest([n1]).isEmpty
        out["noticeFreshOnce"] = notices.ingest([n1, n2]) == [n2]
            && notices.ingest([n2]).isEmpty
        _ = notices.ingest([])
        out["noticeEmptyKeepsSeen"] =
            notices.ingest([n1, n2]).isEmpty

        // Deep links: flag parsing + routing fallbacks.
        out["flagParse"] = P.parseFlag(bool: true, string: nil)
            && P.parseFlag(bool: nil, string: "TRUE")
            && !P.parseFlag(bool: true, string: "yes")
            && !P.parseFlag(bool: nil, string: nil)
        let im = P.DeepLink(destination: .privateIm,
                            targetId: g1, displayName: "  ")
        out["routeImFallback"] = P.route(
            im, knownName: { _ in nil },
            knownGroupName: { _ in nil }, currentNavSeq: 5)
            == .openPrivateIm(id: g1, label: "Resident")
        let grp = P.DeepLink(destination: .groupChat,
                             targetId: g2, displayName: nil,
                             showNotices: true)
        out["routeGroupNotices"] = P.route(
            grp, knownName: { _ in nil },
            knownGroupName: { _ in "Builders" },
            currentNavSeq: 5)
            == .openGroupChat(id: g2, label: "Builders",
                              showNotices: true)
        let missing = P.DeepLink(destination: .groupChat,
                                 targetId: nil, displayName: nil)
        out["routeMissingTarget"] = P.route(
            missing, knownName: { _ in nil },
            knownGroupName: { _ in nil }, currentNavSeq: 5)
            == .openChatTab
        let local = P.DeepLink(destination: .localChat,
                               targetId: nil, displayName: nil)
        out["routeLocalChatTab"] = P.route(
            local, knownName: { _ in nil },
            knownGroupName: { _ in nil }, currentNavSeq: 5)
            == .openLocalChat(navSeq: 6, tabIndex: 0)
        let alerts = P.DeepLink(destination: .worldAlerts,
                                targetId: nil, displayName: nil)
        out["routeWorldAlerts"] = P.route(
            alerts, knownName: { _ in nil },
            knownGroupName: { _ in nil }, currentNavSeq: 5)
            == .openWorldAlerts
        return out
    }
}
