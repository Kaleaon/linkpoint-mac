import Foundation

// Golden vectors for mirror cycle 577 (Android PR #540 remainder:
// transactions receipts, offline LocalGrid accounts + OAR,
// CACHE/NOTICES/PROFILE routes). Pure self-check; mirrored by the
// python replica run at landing time. UNVERIFIED-ON-APPLE.

enum MacTxOffline577TestVectors {
    static func selfCheck() -> [String] {
        var failed: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failed.append(name) }
        }
        typealias M = MacTxOffline577
        func notice(_ id: Int64, _ dir: M.Direction,
                    _ status: M.Status, _ amount: Int,
                    _ target: String, _ desc: String = "",
                    balance: Int? = nil) -> M.Notice {
            M.Notice(id: id, direction: dir, status: status,
                     amount: amount, targetName: target,
                     ownerName: nil, description: desc,
                     simulatorMessage: "", timestampMs: 0,
                     balanceAfter: balance)
        }
        // Origin SharedStateAndParityTest fixture shape.
        let notices = [
            notice(1, .outgoing, .completed, 150,
                   "Alice Resident", balance: 850),
            notice(2, .incoming, .completed, 400,
                   "Tip Jar", "tip jar payout"),
            notice(3, .outgoing, .failed, 999, "Bob Resident"),
            notice(4, .system, .completed, 50, ""),
        ]
        check("totals", M.totals(notices)
              == M.Totals(inflow: 400, outflow: 150))
        check("filter-all", M.filter(notices, tab: "all",
              query: "").count == 4)
        check("filter-payments", M.filter(notices,
              tab: "payments", query: "").map(\.id) == [1, 3])
        check("filter-receipts", M.filter(notices,
              tab: "receipts", query: "").map(\.id) == [2])
        check("filter-unknown-tab-is-all", M.filter(notices,
              tab: "bogus", query: "").count == 4)
        check("filter-search", M.filter(notices, tab: "all",
              query: "TIP JAR").map(\.id) == [2])
        check("filter-search-id", M.filter(notices, tab: "all",
              query: "3").map(\.id) == [3])
        check("tabs", M.transactionTabs
              == ["all", "payments", "receipts"])
        check("lindex", M.lindexBuyURL
              == "https://secondlife.com/my/lindex/buy.php")

        let utc = TimeZone(secondsFromGMT: 0)!
        let receipt = M.receiptText(notices[0], timeZone: utc)
        check("receipt-id", receipt.contains("Transaction ID: 1"))
        check("receipt-party",
              receipt.contains("Counterparty: Alice Resident"))
        check("receipt-amount", receipt.contains("Amount: -L$ 150"))
        check("receipt-balance",
              receipt.contains("Balance After: L$ 850"))
        check("receipt-time",
              receipt.contains("Timestamp: 1970-01-01 00:00:00"))
        let sysReceipt = M.receiptText(
            notice(9, .system, .completed, 0, ""), timeZone: utc)
        check("receipt-system-dash",
              sysReceipt.contains("Amount: L$ \u{2014}"))
        check("receipt-no-balance-line",
              !sysReceipt.contains("Balance After"))

        // Accounts: hash never surfaces, malformed quarantined.
        let id = "11111111-2222-3333-4444-555555555555"
        let root = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
        if case .parsed(let a) = M.parseAccountLine(
            "\(id)|\(root)|Joe|Resident|deadbeefhash") {
            check("account-parsed", a.fullName == "Joe Resident"
                  && a.hasCustomPassword)
        } else { check("account-parsed", false) }
        if case .parsed(let a) = M.parseAccountLine(
            "\(id)|\(root)|Joe|Resident") {
            check("account-legacy", !a.hasCustomPassword)
        } else { check("account-legacy", false) }
        if case .quarantined(let raw, let reason) =
            M.parseAccountLine("garbage|line") {
            check("account-quarantine", raw == "garbage|line"
                  && reason == "field-count-2")
        } else { check("account-quarantine", false) }
        if case .quarantined(_, let reason) = M.parseAccountLine(
            "nope|\(root)|Joe|Resident") {
            check("account-bad-uuid", reason == "bad-uuid")
        } else { check("account-bad-uuid", false) }
        check("normalize", M.normalizeName(" Jo e|X ", fallback: "R")
              == "Joe_X")
        check("normalize-fallback",
              M.normalizeName("  ", fallback: "Resident")
              == "Resident")
        check("key", M.accountKey(first: " Joe ", last: "RESIDENT")
              == "joe resident")
        check("create-ok", M.planCreate(
            first: "Joe", last: "Resident", existingKeys: [])
            == .create(key: "joe resident"))
        check("create-dupe", M.planCreate(
            first: "joe", last: "resident",
            existingKeys: ["joe resident"])
            == .rejected(reason: "already-exists"))
        check("reset-blank", M.planResetPassword(
            first: "Joe", last: "Resident", newPassword: " ",
            existingKeys: ["joe resident"])
            == .rejected(reason: "blank-password"))
        check("reset-missing", M.planResetPassword(
            first: "Joe", last: "Resident", newPassword: "pw",
            existingKeys: [])
            == .rejected(reason: "not-found"))

        // OAR entry classification + prim clamps.
        check("oar-archive", M.classifyOarEntry(
            name: "archive.xml", sizeBytes: 10) == .archive)
        check("oar-settings", M.classifyOarEntry(
            name: "settings/Home.xml", sizeBytes: 10) == .settings)
        check("oar-object", M.classifyOarEntry(
            name: "objects/Cube_1.xml", sizeBytes: 10) == .object)
        check("oar-asset", M.classifyOarEntry(
            name: "assets/texture", sizeBytes: 10) == .asset)
        check("oar-traversal", M.classifyOarEntry(
            name: "../evil.xml", sizeBytes: 10) == .rejected)
        check("oar-absolute", M.classifyOarEntry(
            name: "/etc/passwd", sizeBytes: 10) == .rejected)
        check("oar-oversize", M.classifyOarEntry(
            name: "objects/Big.xml",
            sizeBytes: M.oarMaxEntryBytes + 1) == .rejected)
        check("oar-ignored", M.classifyOarEntry(
            name: "readme.txt", sizeBytes: 10) == .ignored)
        let prim = M.prim(localId: M.oarFirstLocalId, name: "Cube",
                          position: (.nan, 300, nil),
                          scale: (0, .infinity, 2),
                          terrainHeight: 20)
        check("prim-nan-fallback", prim.x == 128 && prim.y == 256)
        check("prim-z-fallback", prim.z == 21)
        check("prim-scale", prim.sx == 0.05 && prim.sy == 1
              && prim.sz == 2)
        check("sanitize", M.sanitizeFileName("My Cube!")
              == "My_Cube_")
        check("sanitize-empty", M.sanitizeFileName(" ") == "object")
        check("export-entries", M.oarExportEntries(
            regionName: "Home", primNames: ["Cube", "Ball"]) == [
                "archive.xml", "settings/Home.xml",
                "objects/Cube_1.xml", "objects/Ball_2.xml"])
        check("offline-tabs", M.offlineTabs
              == ["account", "oar", "assets", "cache"])

        // Routes + notices + presentation.
        check("route-cache", M.resolveRoute(key: "CACHE") == .cache)
        check("route-notices",
              M.resolveRoute(key: "notices") == .notices)
        check("route-profile",
              M.resolveRoute(key: " PROFILE ") == .profile)
        check("route-unknown", M.resolveRoute(key: "bogus") == nil)
        check("route-subviews",
              M.Route.notices.subViews == ["im", "system"]
              && M.Route.profile.subViews == ["2nd_life", "picks"]
              && M.Route.transactions.defaultSubView == "all"
              && M.Route.offlineGrid.subViews == M.offlineTabs)
        check("notice-kinds-im", M.noticeKinds(tab: "im")
              == [.offer, .webLink])
        check("notice-kinds-system", M.noticeKinds(tab: "system")
              .contains(.groupNotice))
        let tx = M.presentation(route: .transactions)
        check("present-tx", tx.searchField && tx.copyReceiptCommand
              && tx.perWindowState && tx.pointerTargetPt == 28)
        let off = M.presentation(route: .offlineGrid)
        check("present-offline", off.filePanel == "oar-open-save"
              && off.windowTitle == "Offline Grid")
        return failed
    }
}
