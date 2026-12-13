import Foundation

// Mirror cycle 532 (macOS): pinned vectors for
// MacDirectReplyPolicy532 (Android PR #381 direct
// reply). UNVERIFIED-ON-APPLE (no Xcode); first Xcode
// run executes pinnedVectors532().

enum MacDirectReplyPolicy532TestVectors {

    static func pinnedVectors532() -> [String: Bool] {
        typealias P = MacDirectReplyPolicy532
        var out: [String: Bool] = [:]
        let peer = UUID(
            uuidString: "11111111-2222-3333-4444-555555555555")!
        let session = UUID(
            uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!
        let group = UUID(
            uuidString: "99999999-8888-7777-6666-555555555555")!
        let im = P.Target.privateIm(
            peerId: peer, sessionId: session, peerName: "Ada")
        let grp = P.Target.groupChat(
            groupId: group, groupName: "Builders")

        out["titles"] = im.conversationTitle == "Ada"
            && grp.conversationTitle == "Builders"
            && P.Target.privateIm(peerId: peer,
                                  sessionId: nil,
                                  peerName: "  ")
                .conversationTitle == "Resident"
            && P.Target.groupChat(groupId: group,
                                  groupName: "")
                .conversationTitle == "Group"
        out["categories"] =
            im.categoryIdentifier == "private_im"
            && grp.categoryIdentifier == "group_chat"
        out["threads"] =
            im.threadIdentifier
                == "im:11111111-2222-3333-4444-555555555555"
            && grp.threadIdentifier
                == "group:99999999-8888-7777-6666-555555555555"
            && P.Target.privateIm(peerId: nil,
                                  sessionId: session,
                                  peerName: "Ada")
                .threadIdentifier
                == "im:aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
            && P.Target.privateIm(peerId: nil,
                                  sessionId: nil,
                                  peerName: "Ada")
                .threadIdentifier == nil
        out["sanitize"] = P.sanitize("  hi there \n") == "hi there"
            && P.sanitize("   ") == nil
            && P.sanitize(nil) == nil

        let imInfo = P.userInfo(for: im)
        let parsedIm = P.parse(userInfo: imInfo,
                               replyText: "  on my way ")
        out["roundTripIm"] = parsedIm?.target == im
            && parsedIm?.replyText == "on my way"
        let parsedGrp = P.parse(
            userInfo: P.userInfo(for: grp),
            replyText: "ship it")
        out["roundTripGroup"] = parsedGrp?.target == grp
            && parsedGrp?.replyText == "ship it"
        out["parseRejects"] =
            P.parse(userInfo: imInfo, replyText: " ") == nil
            && P.parse(userInfo: [:],
                       replyText: "hi") == nil
            && P.parse(userInfo: [
                P.keyTargetType: P.typePrivateIm],
                replyText: "hi") == nil
            && P.parse(userInfo: [
                P.keyTargetType: P.typeGroupChat,
                P.keyGroupId: "not-a-uuid"],
                replyText: "hi") == nil
            && P.parse(userInfo: [
                P.keyTargetType: "local_chat",
                P.keyGroupId: group.uuidString],
                replyText: "hi") == nil

        let spec = P.actionSpec(for: im,
                                destinationIsGroup: false)
        out["actionSpec"] = spec?.identifier
                == "linkpoint.directReply"
            && spec?.title == "Reply"
            && spec?.textInputButtonTitle == "Reply"
            && spec?.requiresForeground == false
            && spec?.requiresAuthentication == true
            && spec?.categoryIdentifier == "private_im"
        out["actionSpecMismatch"] =
            P.actionSpec(for: grp,
                         destinationIsGroup: false) == nil
            && P.actionSpec(
                for: .privateIm(peerId: nil,
                                sessionId: nil,
                                peerName: "Ada"),
                destinationIsGroup: false) == nil

        var sent: [String] = []
        var updates: [String] = []
        func run(_ req: P.Request?, connected: Bool = true,
                 sender: Bool = true,
                 resolve: (UUID) -> UUID? = { _ in nil },
                 failSend: Bool = false) -> P.Outcome {
            P.dispatch(
                req, connected: connected,
                senderAvailable: sender,
                resolvePeer: resolve,
                sendPrivate: { id, text, _ in
                    if failSend {
                        throw P.SendFailure.notConnected
                    }
                    sent.append("im:\(id):\(text)")
                },
                sendGroup: { id, text in
                    if failSend {
                        throw P.SendFailure.notConnected
                    }
                    sent.append("group:\(id):\(text)")
                },
                onSent: { _ in updates.append("sent") },
                onDisconnected: { _ in
                    updates.append("disconnected")
                })
        }
        out["dispatchIm"] =
            run(parsedIm) == .sent && sent.count == 1
            && updates == ["sent"]
        out["dispatchGroup"] = run(parsedGrp) == .sent
            && sent.count == 2
        let sessionOnly = P.Request(
            target: .privateIm(peerId: nil,
                               sessionId: session,
                               peerName: "Ada"),
            replyText: "yo")
        out["dispatchSessionResolve"] =
            run(sessionOnly, resolve: { _ in peer }) == .sent
        updates = []
        out["dispatchUnresolvedFails"] =
            run(sessionOnly) == .disconnected
            && updates == ["disconnected"]
        out["dispatchDisconnected"] =
            run(parsedIm, connected: false) == .disconnected
        out["dispatchNoSender"] =
            run(parsedIm, sender: false) == .disconnected
        out["dispatchThrowingSend"] =
            run(parsedGrp, failSend: true) == .disconnected
        out["dispatchNilIgnored"] = run(nil) == .ignored

        var convo = P.Conversation(unreadCount: 3, lines: [
            P.Line(text: "hello", senderName: "Ada",
                   outgoing: false, timestampMs: 1),
        ])
        out["recordOutgoing"] = convo.recordOutgoingReply(
                senderName: "", text: "  hi back ",
                timestampMs: 2, maxLines: 8)
            && convo.unreadCount == 3
            && convo.lines.count == 2
            && convo.lines[1].outgoing
            && convo.lines[1].senderName == "You"
            && convo.inboxLines == ["hello", "You: hi back"]
        out["recordBlankRejected"] =
            !convo.recordOutgoingReply(
                senderName: "You", text: " ",
                timestampMs: 3, maxLines: 8)
            && convo.lines.count == 2
        var capped = P.Conversation(unreadCount: 0, lines: [])
        _ = capped.recordOutgoingReply(
            senderName: "You", text: "one",
            timestampMs: 1, maxLines: 2)
        _ = capped.recordOutgoingReply(
            senderName: "You", text: "two",
            timestampMs: 2, maxLines: 2)
        _ = capped.recordOutgoingReply(
            senderName: "You", text: "three",
            timestampMs: 3, maxLines: 2)
        out["recordCapEvictsOldest"] =
            capped.lines.map(\.text) == ["two", "three"]

        let sentPlan = P.sentPlan(parsedGrp!,
                                  history: ["Ada: hi"])
        out["sentPlan"] = sentPlan.title == "Builders"
            && sentPlan.body == "ship it"
            && sentPlan.onlyAlertOnce
            && sentPlan.offersReplyAction
            && !sentPlan.offersReconnect
            && sentPlan.historyLines == ["Ada: hi"]
        let failPlan = P.disconnectedPlan(parsedIm!)
        out["disconnectedPlan"] = failPlan.title == "Ada"
            && failPlan.body == P.disconnectedText
            && failPlan.offersReconnect
            && failPlan.reconnectDeepLink
            && !failPlan.offersReplyAction
        out["reconnectDecision"] =
            P.reconnectDecision(connectionState: "RECONNECTING")
                == .retryRecovery
            && P.reconnectDecision(
                connectionState: "DISCONNECTED")
                == .scheduleAutoReconnect
            && P.reconnectDecision(connectionState: "CONNECTED")
                == .none
        return out
    }
}
