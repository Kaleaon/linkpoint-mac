import Foundation

// Mirror cycle 485 pinned vectors: inline chat links +
// read-cursor unread badges (Android PR #276). Pure
// Foundation; verified on this VM by the python mirror in
// docs/MIRROR-CYCLE-485.md (no Xcode — UNVERIFIED-ON-APPLE).
// Values mirror ChatLinkParserTest / ChatReadCursorTest.

enum MacChatLinkUnreadPolicy485TestVectors {
    static func pinnedVectors485() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias Parser = MacChatLinkParser485

        // secondlife://, sl:// (%20 region), hop:// (grid host).
        let schemes = Parser.parse(
            "Meet at secondlife://Ahern/128/128/30 or "
            + "sl://Sandbox%20Cordova/64/64/25 or "
            + "hop://hg.osgrid.org:80/Wright%20Plaza/128/128/23")
        out["slurlSchemes"] = schemes.count == 3
            && schemes.allSatisfy { $0.kind == .slurl && $0.tag == "slurl" }
            && schemes[0].destination?.region == "Ahern"
            && schemes[0].destination?.x == 128
            && schemes[0].destination?.z == 30
            && schemes[1].destination?.region == "Sandbox Cordova"
            && schemes[2].destination?.region == "Wright Plaza"
            && schemes[2].destination?.gridHost == "hg.osgrid.org:80"

        // Web-map SLURLs with and without scheme; bare form
        // normalizes to https://, rawText stays as typed.
        let webMaps = Parser.parse(
            "Links: https://maps.secondlife.com/secondlife/Ahern/10/20/30, "
            + "http://slurl.com/secondlife/Morris/40/50/60, and "
            + "maps.secondlife.com/secondlife/Dore/12/34/56.")
        out["webMapSlurls"] = webMaps.count == 3
            && webMaps.allSatisfy { $0.kind == .slurl }
            && webMaps.map { $0.destination?.region }
                == ["Ahern", "Morris", "Dore"]
            && webMaps[2].url
                == "https://maps.secondlife.com/secondlife/Dore/12/34/56"
            && webMaps[2].rawText
                == "maps.secondlife.com/secondlife/Dore/12/34/56"

        // Plain web links stay WEB; query/fragment kept,
        // trailing "!" trimmed.
        let web = Parser.parse(
            "Docs at https://community.secondlife.com/forums/ and "
            + "http://example.org/guide?page=2#top!")
        out["webLinks"] = web.count == 2
            && web.allSatisfy { $0.kind == .web && $0.destination == nil }
            && web[0].url == "https://community.secondlife.com/forums/"
            && web[1].url == "http://example.org/guide?page=2#top"

        // Trailing punctuation; balanced parens survive.
        let punct = Parser.parse(
            "See (secondlife://Ahern/128/128/30), "
            + "[https://example.com/path], "
            + "https://en.wikipedia.org/wiki/Second_Life_(game)!, "
            + "and https://example.org/faq?a=1?")
        out["trailingPunctuation"] = punct.count == 4
            && punct[0].rawText == "secondlife://Ahern/128/128/30"
            && punct[1].rawText == "https://example.com/path"
            && punct[2].rawText
                == "https://en.wikipedia.org/wiki/Second_Life_(game)"
            && punct[3].rawText == "https://example.org/faq?a=1"

        // Plain text, malformed schemes, other schemes: none.
        // Mid-word scheme (Android links it) is refused here.
        out["plainAndMalformed"] = Parser.parse("").isEmpty
            && Parser.parse("Just normal chat with Ahern/128/128/30.").isEmpty
            && Parser.parse("Broken secondlife:// and https:// alone").isEmpty
            && Parser.parse("javascript:alert(1) mailto:test@example.com").isEmpty
            && Parser.parse("xhttps://example.com").isEmpty

        // Segments cover the message exactly; ranges index it.
        let mixed = "Meet at secondlife://Ahern/128/128/30! "
            + "Guide: https://community.secondlife.com."
        let segs = Parser.segments(mixed)
        out["segmentsCoverText"] =
            segs.map { $0.text }.joined() == mixed
            && segs.filter { $0.link != nil }.count == 2
            && Parser.parse(mixed).allSatisfy {
                (mixed as NSString).substring(
                    with: NSRange(location: $0.start,
                                  length: $0.endExclusive - $0.start))
                    == $0.rawText
            }

        // Routing: SLURL -> confirm, web -> caution with
        // host + trimmed sender, invalid web -> refuse
        // (never Android's raw-URL fallback).
        let slurlSpan = Parser.parse("secondlife://Ahern/128/128/30")[0]
        let webSpan = Parser.parse("https://example.com/x")[0]
        let badSpan = MacChatLinkSpan485(
            start: 0, endExclusive: 16, rawText: "https://",
            url: "https://", kind: .web, destination: nil)
        out["routing"] =
            MacChatLinkRouter485.activate(slurlSpan)
                == .teleportConfirm(
                    url: "secondlife://Ahern/128/128/30",
                    destination: slurlSpan.destination!)
            && MacChatLinkRouter485.activate(
                webSpan, senderName: "  Elena ", body: "hi")
                == .webCaution(url: "https://example.com/x",
                               host: "example.com",
                               senderName: "Elena", body: "hi")
            && MacChatLinkRouter485.activate(badSpan)
                == .refuse(reason: "Invalid web link")
            && MacChatLinkRouter485.contextMenuTitles(slurlSpan)
                == ["Teleport…", "Copy Link", "Copy Destination"]
            && slurlSpan.tooltip == "Teleport to Ahern (128, 128, 30)"

        // Read cursors: local 1 / Alice IM 2 / Bob IM 1 /
        // group 2 = 6; outgoing, self-echo, muted, system
        // excluded (ChatReadCursorTest shape).
        let selfId = UUID()
        let alice = UUID(), bob = UUID(), muted = UUID()
        let aliceIm = UUID(), bobIm = UUID(), mutedIm = UUID()
        let group = UUID()
        func entry(_ id: Int64, _ channel: MacChatChannel485,
                   _ sender: UUID?, outgoing: Bool = false,
                   tracks: Bool = true) -> MacChatEntry485 {
            MacChatEntry485(id: id, channel: channel, senderId: sender,
                            outgoing: outgoing, tracksUnread: tracks)
        }
        let entries = [
            entry(1, .local, nil, tracks: false),
            entry(2, .local, alice),
            entry(3, .local, selfId),
            entry(4, .local, muted),
            entry(5, .im(aliceIm), alice),
            entry(6, .im(aliceIm), alice),
            entry(7, .im(bobIm), bob),
            entry(8, .im(bobIm), selfId, outgoing: true),
            entry(9, .im(mutedIm), muted),
            entry(10, .group(group), alice),
            entry(11, .group(group), alice),
        ]
        var cursors = MacChatReadCursors485()
        let before = cursors.unreadState(
            entries: entries, selfId: selfId, mutedIds: [muted])
        out["unreadCounts"] = before.localCount == 1
            && before.imCounts == [aliceIm: 2, bobIm: 1]
            && before.imTotal == 3 && before.groupTotal == 2
            && before.totalCount == 6 && before.dockBadgeText == "6"

        // Marking Alice read leaves the rest; muting Bob
        // retroactively drops his count; cursors never
        // move backwards; reset clears.
        cursors.markRead(.im(aliceIm), entries: entries)
        let afterAlice = cursors.unreadState(
            entries: entries, selfId: selfId, mutedIds: [muted])
        let afterMuteBob = cursors.unreadState(
            entries: entries, selfId: selfId, mutedIds: [muted, bob])
        cursors.markRead(.im(aliceIm), entries: Array(entries.prefix(5)))
        let cursorHeld = cursors.cursor(for: .im(aliceIm)) == 6
        cursors.markAllImsRead(entries: entries)
        cursors.markAllGroupsRead(entries: entries)
        cursors.markRead(.local, entries: entries)
        let allRead = cursors.unreadState(
            entries: entries, selfId: selfId, mutedIds: [muted])
        cursors.reset()
        out["markReadAndMute"] = afterAlice.totalCount == 4
            && afterAlice.imCounts == [bobIm: 1]
            && afterMuteBob.totalCount == 3
            && cursorHeld && allRead.totalCount == 0
            && allRead.dockBadgeText == nil
            && cursors.cursor(for: .local) == 0

        // Badge text + auto-read window policy.
        out["badgeAndAutoRead"] =
            MacChatUnreadState485.badgeText(0) == nil
            && MacChatUnreadState485.badgeText(99) == "99"
            && MacChatUnreadState485.badgeText(100) == "99+"
            && MacChatReadCursors485.shouldAutoMarkRead(
                appActive: true, chatWindowKey: true, channelVisible: true)
            && !MacChatReadCursors485.shouldAutoMarkRead(
                appActive: true, chatWindowKey: false, channelVisible: true)
            && !MacChatReadCursors485.shouldAutoMarkRead(
                appActive: false, chatWindowKey: true, channelVisible: true)

        return out
    }
}
