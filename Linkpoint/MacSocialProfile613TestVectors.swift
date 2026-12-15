// Golden checks for mirror cycle 613 (Apple PR #207
// social/profile/contacts/llTextBox, macOS parameters).
// Pure logic; mirrored by the python replica at landing.
// UNVERIFIED-ON-APPLE.

import Foundation

enum MacSocialProfile613TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        let aliceId = UUID(
            uuidString: "11111111-1111-1111-1111-111111111111")!
        let bobId = UUID(
            uuidString: "22222222-2222-2222-2222-222222222222")!
        let caraId = UUID(
            uuidString: "33333333-3333-3333-3333-333333333333")!

        // Builder: full details, self/muted flags, nil image.
        let details = MacResidentProfileDetails613(
            bio: "Second Life builder",
            firstLifeBio: "Coffee enthusiast",
            bornOn: "2018-04-12", partnerId: bobId,
            profileUrl: "https://example.com/profile",
            imageId: MacResidentProfile613.nilUUID,
            picks: [MacResidentProfilePick613(
                id: caraId, name: "Home Sandbox",
                description: "Building space",
                simName: "Sandbox Island",
                snapshotId: bobId)],
            groups: [MacResidentProfileGroup613(
                id: caraId, name: "Builders United")],
            allowPublish: true)
        let profile = MacSocialProfile613.buildProfile(
            id: aliceId, fallbackName: "Alice Resident",
            friends: [], nearby: [], details: details,
            isMuted: true, isSelf: true, loadState: .loaded)
        check(profile.loadState == .loaded, "loaded")
        check(profile.bio == "Second Life builder", "bio")
        check(profile.firstLifeBio == "Coffee enthusiast",
              "fl-bio")
        check(profile.bornOn == "2018-04-12", "born")
        check(profile.partnerId == bobId, "partner")
        check(profile.imageId == nil, "nil-image-dropped")
        check(profile.allowPublish && profile.isMuted
              && profile.isSelf, "flags")
        check(profile.hasValidUUID, "valid-uuid")
        check(profile.picks.count == 1
              && profile.picks[0].snapshotId == bobId, "pick")
        check(profile.sharedGroups == ["Builders United"],
              "group-names")

        // Name resolution + unresolved identity.
        let named = MacSocialProfile613.buildProfile(
            id: aliceId, fallbackName: "Fallback",
            friends: [MacFriendEntry613(
                id: aliceId, name: "Friend Name",
                isOnline: true)],
            nearby: [MacNearbyEntry613(
                id: aliceId, name: "Nearby Name",
                distanceMeters: 12)])
        check(named.displayName == "Friend Name", "name-friend")
        check(named.isFriend && named.isOnline == true,
              "friend-online")
        let unresolved = MacSocialProfile613.buildProfile(
            id: MacResidentProfile613.nilUUID,
            fallbackName: "Unknown Person",
            friends: [], nearby: [])
        check(!unresolved.hasValidUUID, "nil-uuid-invalid")
        check(MacSocialProfile613.profileActions(unresolved)
              .isEmpty, "nil-uuid-no-actions")
        check(MacSocialProfile613.initialLoadState(
            id: MacResidentProfile613.nilUUID,
            hasSession: true, hasCachedDetails: false)
            == .unavailable(
                "Resident UUID is not available."),
            "nil-uuid-not-stuck-loading")
        check(MacSocialProfile613.initialLoadState(
            id: aliceId, hasSession: false,
            hasCachedDetails: true)
            == .unavailable("Not connected to Second Life."),
            "disconnected-unavailable")
        check(MacSocialProfile613.initialLoadState(
            id: aliceId, hasSession: true,
            hasCachedDetails: true) == .loaded, "cached-loaded")
        check(MacSocialProfile613.initialLoadState(
            id: aliceId, hasSession: true,
            hasCachedDetails: false) == .loading, "loading")

        // Refresh mapping + stale-fetch guard.
        check(MacSocialProfile613.loadStateAfterRefresh(
            kind: .unsupported, reason: "nope",
            gatewayPendingBase: true) == .pendingBaseVerb,
            "unsupported-pending")
        check(MacSocialProfile613.loadStateAfterRefresh(
            kind: .unsupported, reason: "nope",
            gatewayPendingBase: false)
            == .unavailable("nope"), "unsupported-unavailable")
        check(MacSocialProfile613.loadStateAfterRefresh(
            kind: .failed, reason: "boom",
            gatewayPendingBase: false)
            == .unavailable("boom"), "failed-unavailable")
        check(MacSocialProfile613.shouldApplyFetch(
            currentId: aliceId, fetchId: aliceId,
            currentGeneration: 2, fetchGeneration: 2),
            "fetch-current")
        check(!MacSocialProfile613.shouldApplyFetch(
            currentId: aliceId, fetchId: aliceId,
            currentGeneration: 3, fetchGeneration: 2),
            "fetch-stale-generation")
        check(!MacSocialProfile613.shouldApplyFetch(
            currentId: bobId, fetchId: aliceId,
            currentGeneration: 2, fetchGeneration: 2),
            "fetch-other-profile")

        // Actions: self vs friend vs stranger.
        check(MacSocialProfile613.profileActions(profile)
              == [.editProfile, .copyUUID], "self-actions")
        let stranger = MacSocialProfile613.buildProfile(
            id: bobId, fallbackName: "Bob",
            friends: [], nearby: [])
        check(MacSocialProfile613.profileActions(stranger)
              == [.message, .copyUUID, .addFriend, .pay,
                  .offerTeleport, .mute], "stranger-actions")

        // Gateway honesty: failed vs unsupported, no fake live.
        for verb in [MacSocialProfile613.SocialVerb
                        .fetchProfile, .updateOwnProfile,
                     .sendFriendRequest, .removeFriend,
                     .offerTeleport, .requestMuteList,
                     .muteResident, .unmuteResident] {
            let off = MacSocialProfile613
                .pendingGatewayDecision(
                    verb: verb, hasSession: false)
            check(off.kind == .failed
                  && off.message
                      == "Not connected to Second Life.",
                  "gateway-off-\(verb.rawValue)")
            let on = MacSocialProfile613
                .pendingGatewayDecision(
                    verb: verb, hasSession: true)
            check(on.kind == .unsupported
                  && !on.message.isEmpty,
                  "gateway-pending-\(verb.rawValue)")
        }
        check(MacSocialProfile613.shouldApplyLocalMutation(
            kind: .live), "mutate-live")
        check(!MacSocialProfile613.shouldApplyLocalMutation(
            kind: .unsupported), "mutate-unsupported-kept")
        check(!MacSocialProfile613.shouldApplyLocalMutation(
            kind: .failed), "mutate-failed-kept")

        // AgentProfile codec + capability URL.
        let xml = MacSocialProfile613
            .encodeAgentProfileUpdate(
                MacResidentProfileEditDraft613(
                    about: "Hi <world> & \"friends\" 'ok'",
                    firstLifeAbout: "RL > SL",
                    allowPublish: true))
        check(xml.contains(
            "<key>sl_about_text</key><string>Hi &lt;world&gt;"
            + " &amp; &quot;friends&quot; &apos;ok&apos;"
            + "</string>"), "codec-escape")
        check(xml.contains(
            "<key>fl_about_text</key>"
            + "<string>RL &gt; SL</string>"), "codec-fl")
        check(xml.contains(
            "<key>allow_publish</key><boolean>1</boolean>"),
            "codec-publish-1")
        check(MacSocialProfile613.encodeAgentProfileUpdate(
            MacResidentProfileEditDraft613(
                about: "", allowPublish: false)).contains(
            "<key>allow_publish</key><boolean>0</boolean>"),
            "codec-publish-0")
        check(MacSocialProfile613.agentProfileUpdateURL(
            capabilityBase: "https://cap.example/AgentProfile/",
            agentId: aliceId)
            == "https://cap.example/AgentProfile/"
                + "11111111-1111-1111-1111-111111111111",
            "cap-url")
        check(MacSocialProfile613.agentProfileUpdateURL(
            capabilityBase: "  ", agentId: aliceId) == nil,
            "cap-url-blank-unsupported")
        check(MacSocialProfile613.agentProfileUpdateURL(
            capabilityBase: nil, agentId: aliceId) == nil,
            "cap-url-missing-unsupported")
        check(MacSocialProfile613.allowPublish(flags: 0x01),
              "allow-publish-bit")
        check(!MacSocialProfile613.allowPublish(flags: 0x02),
              "allow-publish-other-bit")
        check(MacSocialProfile613.maxProfilePicks == 12,
              "picks-cap")

        // Contacts merger (origin test + name-match consume).
        let friends = [
            MacFriendRow613(id: bobId, name: "Bob Resident",
                            online: false),
            MacFriendRow613(id: aliceId,
                            name: "Alice Resident",
                            online: true),
        ]
        let locals = [
            MacLocalContact613(
                id: UUID(), name: "Alice Alias",
                residentUUID: aliceId.uuidString,
                notes: "Met at sandbox",
                slurl: "secondlife://Sandbox/128/128/25"),
            MacLocalContact613(
                id: UUID(), name: "Cara Local",
                residentUUID: caraId.uuidString,
                notes: "Shop owner"),
        ]
        let all = MacContactsDirectory613.merge(
            friends: friends, localContacts: locals)
        check(all.count == 3, "contacts-count")
        check(all[0].displayName == "Alice Resident"
              && all[0].isFriend && all[0].isOnline,
              "contacts-online-first")
        check(all[0].notes == "Met at sandbox"
              && all[0].slurl
                  == "secondlife://Sandbox/128/128/25",
              "contacts-local-fields")
        check(all[0].validSlurlURL != nil, "contacts-slurl")
        check(all[1].displayName == "Bob Resident"
              && all[1].localContact == nil,
              "contacts-offline-second")
        check(all[2].displayName == "Cara Local"
              && !all[2].isFriend
              && all[2].residentId == caraId,
              "contacts-local-last")
        check(MacContactsDirectory613.merge(
            friends: friends, localContacts: locals,
            query: "sandbox").map(\.displayName)
            == ["Alice Resident"], "contacts-query-notes")
        check(MacContactsDirectory613.merge(
            friends: friends, localContacts: locals,
            query: "CARA").map(\.displayName)
            == ["Cara Local"], "contacts-query-name")
        let nameMatched = MacContactsDirectory613.merge(
            friends: [MacFriendRow613(
                id: bobId, name: "Bob Resident",
                online: true)],
            localContacts: [MacLocalContact613(
                id: UUID(), name: "bob resident",
                residentUUID: nil, notes: "by name")])
        check(nameMatched.count == 1
              && nameMatched[0].notes == "by name",
              "contacts-name-match-consumed")
        let uuidMismatch = MacContactsDirectory613.merge(
            friends: [MacFriendRow613(
                id: bobId, name: "Bob Resident",
                online: true)],
            localContacts: [MacLocalContact613(
                id: UUID(), name: "Bob Resident",
                residentUUID: caraId.uuidString,
                notes: "wrong uuid")])
        check(uuidMismatch.count == 2,
              "contacts-uuid-mismatch-not-name-matched")

        // llTextBox: sent only on valid, dequeue only on sent.
        let buttons = ["!!llTextBox!!", "Ignore"]
        let sent = MacSocialProfile613.textBoxReply(
            buttons: buttons, text: "hello script")
        check(sent == .sent(MacSocialProfile613.TextBoxReply(
            buttonIndex: 0, buttonLabel: "hello script")),
            "textbox-sent")
        check(MacSocialProfile613.shouldDequeueTextBox(sent),
              "textbox-dequeue-sent")
        check(MacSocialProfile613.textBoxReply(
            buttons: ["Yes", "No"], text: "hi")
            == .refused(.notTextBox), "textbox-not-textbox")
        check(MacSocialProfile613.textBoxReply(
            buttons: buttons, text: "")
            == .refused(.empty), "textbox-empty")
        let tooLong = String(repeating: "a", count: 255)
        check(MacSocialProfile613.textBoxReply(
            buttons: buttons, text: tooLong)
            == .refused(.tooLong(byteCount: 255)),
            "textbox-too-long")
        let exact = String(repeating: "a", count: 254)
        check(MacSocialProfile613.shouldDequeueTextBox(
            MacSocialProfile613.textBoxReply(
                buttons: buttons, text: exact)),
            "textbox-254-ok")
        check(!MacSocialProfile613.shouldDequeueTextBox(
            .refused(.empty)), "textbox-refused-queued")
        if case .sent(let reply) = sent {
            check(MacSocialProfile613.substitutedButtons(
                buttons: buttons, reply: reply)
                == ["hello script", "Ignore"],
                "textbox-marker-substituted")
        } else {
            check(false, "textbox-marker-substituted")
        }
        check(MacSocialProfile613.substitutedButtons(
            buttons: buttons,
            reply: MacSocialProfile613.TextBoxReply(
                buttonIndex: 9, buttonLabel: "x")) == nil,
            "textbox-bad-index")

        return failed
    }
}
