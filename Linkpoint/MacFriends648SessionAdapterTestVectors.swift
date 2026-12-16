import Foundation

// Mirror cycle 648 test vectors: base Friend -> Friends
// row mapping (pending names withheld, unknown presence
// never faked offline, duplicates collapsed) and the
// c647 core sort with unknown presence. No session.

enum MacFriends648SessionAdapterTestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func entry(
            _ id: String, _ name: String?, _ online: Bool?
        ) -> MacFriends648FeedEntry {
            MacFriends648FeedEntry(
                id: id, name: name, online: online)
        }

        let mapped = MacFriends648Mapper.map([
            entry("1", "Alpha", true),
            entry("2", nil, nil),
            entry("3", "   ", false),
            entry("4", " beta ", nil),
            entry("5", "Gamma", false),
            entry("1", "Alpha Prime", false),
        ])
        check("pending-names-withheld",
              mapped.pendingNameCount == 2
              && mapped.rows.map(\.id) == ["1", "4", "5"])
        check("duplicate-last-wins",
              mapped.duplicateCount == 1
              && mapped.rows.first?.displayName
                  == "Alpha Prime")
        check("name-trimmed",
              mapped.rows[1].displayName == "beta")
        check("unknown-presence-not-offline",
              mapped.rows[1].isOnline == false
              && mapped.rows[1].isOnlineKnown == false)
        check("known-presence",
              mapped.rows[0].isOnlineKnown
              && mapped.rows[2].isOnlineKnown)

        let empty = MacFriends648Mapper.map([])
        check("empty-feed", empty.rows.isEmpty
              && empty.pendingNameCount == 0
              && empty.duplicateCount == 0)

        // Sort: online first, known-offline before
        // unknown, then name; online tab/ count only
        // count known-online.
        let core = MacFriends647Core()
        core.ingest(selfName: "Me", rows: [
            MacFriends647Row(
                id: "u", displayName: "aaa",
                isOnline: false, isOnlineKnown: false),
            MacFriends647Row(
                id: "o", displayName: "zzz",
                isOnline: true),
            MacFriends647Row(
                id: "f", displayName: "mmm",
                isOnline: false),
        ])
        check("sort-online-offline-unknown",
              core.rows.map(\.id) == ["o", "f", "u"])
        check("online-tab-known-only",
              core.onlineCount == 1
              && core.visibleRows(tab: .online)
                  .map(\.id) == ["o"])

        return failures
    }
}
