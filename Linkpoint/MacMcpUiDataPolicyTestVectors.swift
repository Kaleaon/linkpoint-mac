import Foundation

// Mirror cycle 447 vectors: Android 5959400e sub-chunk C cases
// (control center / teleport history dropdown + banner / Root
// nav / prefs codec / inventory links / login overlay / BoM
// merge / world tools / breadcrumbs, plus pulled-forward D
// TeleportHistoryFilter) as pure checks. No live sockets.
enum MacMcpUiDataPolicyTestVectors {
    static var checks: [Bool] {
        var out: [Bool] = []
        func check(_ value: Bool) { out.append(value) }
        typealias CC = MacMcpControlCenter447

        // Scope picker: 4 scopes, icons, tags
        check(MacMcpAccessScope.allCases.count == 4)
        check(CC.scopeIconName(.loopback) == "shield"
              && CC.scopeIconName(.lan) == "wifi"
              && CC.scopeIconName(.remotePublic) == "globe"
              && CC.scopeIconName(.internetRelay) == "cloud")
        check(CC.scopeTag(.internetRelay) == "mcp_scope_internet_relay")
        check(CC.scopeTag(.remotePublic) == "mcp_scope_remote_public")
        check(CC.showsInternetBanner(.remotePublic)
              && CC.showsInternetBanner(.internetRelay)
              && !CC.showsInternetBanner(.lan)
              && !CC.showsInternetBanner(.loopback))
        check(CC.showsPublicField(.remotePublic) && !CC.showsPublicField(.internetRelay))
        check(CC.showsRelayField(.internetRelay) && !CC.showsRelayField(.remotePublic))
        check(CC.profileTag(.fullAppTest) == "mcp_profile_full_app_test")
        check(CC.profileAppliedNotice(.safeDefault) == "Applied preset: Safe Default")

        // Display URL per scope
        let running = MacMcpRunningInfo(
            endpointUrl: "http://192.168.1.5:8765/mcp", lanEnabled: true,
            port: 8765, scope: .remotePublic,
            localLoopbackUrl: "http://127.0.0.1:8765/mcp",
            publicEndpointUrl: "https://tun.example.com/mcp",
            relayUrl: nil)
        check(CC.primaryDisplayUrl(scope: .internetRelay, running: running,
              storedPublicUrl: "", storedRelayUrl: "", port: 8765)
              == "wss://your-relay.example.com/mcp-relay")
        check(CC.primaryDisplayUrl(scope: .internetRelay, running: nil,
              storedPublicUrl: "", storedRelayUrl: "wss://r.example.com/ws", port: 8765)
              == "wss://r.example.com/ws")
        check(CC.primaryDisplayUrl(scope: .remotePublic, running: running,
              storedPublicUrl: "https://stored.example.com/mcp", storedRelayUrl: "", port: 8765)
              == "https://tun.example.com/mcp")
        check(CC.primaryDisplayUrl(scope: .remotePublic, running: nil,
              storedPublicUrl: "", storedRelayUrl: "", port: 8765)
              == "https://your-tunnel.example.com/mcp")
        check(CC.primaryDisplayUrl(scope: .lan, running: nil,
              storedPublicUrl: "", storedRelayUrl: "", port: 9000)
              == "http://0.0.0.0:9000/mcp")
        check(CC.primaryDisplayUrl(scope: .loopback, running: nil,
              storedPublicUrl: "", storedRelayUrl: "", port: 9000)
              == "http://127.0.0.1:9000/mcp")
        check(CC.primaryDisplayUrl(scope: .lan, running: running,
              storedPublicUrl: "", storedRelayUrl: "", port: 9000)
              == "http://192.168.1.5:8765/mcp")
        check(CC.endpointHeading(scope: .internetRelay) == "Relay Endpoint URL")
        check(CC.endpointHeading(scope: .lan) == "MCP Endpoint URL")
        check(CC.loopbackLine(running: running, primaryDisplayUrl: "https://tun.example.com/mcp")
              == "Local loopback: http://127.0.0.1:8765/mcp")
        check(CC.loopbackLine(running: running,
              primaryDisplayUrl: "http://127.0.0.1:8765/mcp") == nil)
        check(CC.loopbackLine(running: nil, primaryDisplayUrl: "x") == nil)

        // Status summary
        check(CC.statusSummary(status: .running(scope: .internetRelay),
              relayStatusText: "Connected via encrypted WSS relay")
              == "Running · Internet WSS Relay (Connected via encrypted WSS relay)")
        check(CC.statusSummary(status: .running(scope: .lan), relayStatusText: "Off")
              == "Running · Private Wi-Fi / LAN")
        check(CC.statusSummary(status: .starting, relayStatusText: "")
              == "Starting MCP server...")
        check(CC.statusSummary(status: .failed(message: "boom"), relayStatusText: "")
              == "Failed: boom")
        check(CC.statusSummary(status: .stopped, relayStatusText: "")
              == "Stopped · Toggle on to control & test Linkpoint via MCP")
        check(MacMcpRuntimeStatus447.starting.isRunning
              && MacMcpRuntimeStatus447.running(scope: .lan).isRunning
              && !MacMcpRuntimeStatus447.stopped.isRunning
              && !MacMcpRuntimeStatus447.failed(message: "x").isRunning)
        check(CC.syncedInput(current: "a", stored: "b") == "b")
        check(CC.syncedInput(current: "a", stored: "a") == "a")

        // URL fields via cycle-445 validation
        let pubBlank = CC.publicFieldState(input: "", port: 8765)
        check(!pubBlank.isError && !pubBlank.applyEnabled
              && pubBlank.support == "Point your reverse proxy/tunnel at 127.0.0.1:8765")
        let pubBad = CC.publicFieldState(input: "http://tun.example.com/mcp", port: 8765)
        check(pubBad.isError && !pubBad.applyEnabled && !pubBad.support.isEmpty)
        let pubGood = CC.publicFieldState(input: "https://tun.example.com/mcp", port: 8765)
        check(!pubGood.isError && pubGood.applyEnabled
              && pubGood.support.hasPrefix("Allowlisted host active: https://"))
        let relBlank = CC.relayFieldState(input: "", relayStatusText: "Off")
        check(!relBlank.isError && !relBlank.applyEnabled
              && relBlank.support == CC.relayBlankSupport)
        let relBad = CC.relayFieldState(input: "ws://r.example.com/ws", relayStatusText: "Off")
        check(relBad.isError && !relBad.applyEnabled)
        let relGood = CC.relayFieldState(input: "wss://r.example.com/ws",
                                         relayStatusText: "Connected via encrypted WSS relay")
        check(!relGood.isError && relGood.applyEnabled
              && relGood.support == "Relay status: Connected via encrypted WSS relay")

        // Client JSON shapes
        let relayJson = CC.clientJsonSnippet(scope: .internetRelay,
            primaryDisplayUrl: "wss://r/ws", bearerToken: "tok")
        check(relayJson.contains("\"type\": \"websocket-relay\"")
              && relayJson.contains("\"relayUrl\": \"wss://r/ws\"")
              && relayJson.contains("Bearer tok"))
        let httpJson = CC.clientJsonSnippet(scope: .lan,
            primaryDisplayUrl: "http://127.0.0.1:8765/mcp", bearerToken: "tok")
        check(httpJson.contains("\"type\": \"streamable-http\"")
              && httpJson.contains("\"url\": \"http://127.0.0.1:8765/mcp\""))

        // Teleport history entry/filter (D credited)
        func entry(_ name: String, _ handle: Int64, _ x: Float, _ y: Float,
                   _ z: Float, _ ts: Int64) -> MacTeleportHistoryEntry {
            MacTeleportHistoryEntry(regionName: name, regionHandle: handle,
                                    x: x, y: y, z: z, timestampMs: ts)
        }
        let a = entry("Ahern", 100, 128.9, 64.2, 30, 3000)
        check(a.coordinatesLabel447 == "(128, 64, 30)")
        check(a.displayLabel447 == "Ahern (128, 64, 30)")
        check(a.matchesQuery447(""))
        check(a.matchesQuery447("ahern"))
        check(a.matchesQuery447("128/64/30"))
        check(a.matchesQuery447("128, 64"))
        check(a.matchesQuery447("ahern/128"))
        check(!a.matchesQuery447("da-boom"))
        check(MacTeleportHistoryFilter447.defaultMaxRecent == 32)
        check(MacTeleportHistoryFilter447.isSameSpot(
            a, entry("Other", 100, 130, 64, 30, 1))) // dx 1.1, within 2m
        check(!MacTeleportHistoryFilter447.isSameSpot(
            a, entry("Other", 100, 131, 64, 30, 1)))
        check(MacTeleportHistoryFilter447.isSameSpot(
            entry("Ahern", 0, 128, 64, 30, 1),
            entry("AHERN", 0, 129, 64, 30, 1)))
        check(!MacTeleportHistoryFilter447.isSameSpot(
            entry("Ahern", 0, 128, 64, 30, 1),
            entry("Da Boom", 0, 128, 64, 30, 1)))
        let merged = MacTeleportHistoryFilter447.mergeRecent(
            incoming: [entry("New", 1, 10, 10, 10, 5000),
                       entry("  ", 2, 10, 10, 10, 6000)],
            existing: [entry("Old", 3, 10, 10, 10, 1000),
                       entry("New", 1, 11, 10, 10, 4000)])
        check(merged.map { $0.regionName } == ["New", "Old"])
        check(merged.first?.timestampMs == 5000)
        let many = (0..<40).map { entry("R\($0)", Int64($0 + 1), 10, 10, 10, Int64($0)) }
        check(MacTeleportHistoryFilter447.mergeRecent(
            incoming: many, existing: []).count == 32)
        check(MacTeleportHistoryFilter447.filter([a], query: "  ") == [a])
        check(MacTeleportHistoryFilter447.filter([a], query: "ahern 128").count == 1)
        check(MacTeleportHistoryFilter447.filter([a], query: "ahern 999").isEmpty)

        // Dropdown age + labels
        typealias DD = MacTeleportHistoryDropdown447
        check(DD.formatRecentTeleportAge(timestampMs: 0, nowMs: 999_999) == "")
        check(DD.formatRecentTeleportAge(timestampMs: 1000, nowMs: 1000) == "Just now")
        check(DD.formatRecentTeleportAge(timestampMs: 2000, nowMs: 1000) == "Just now")
        check(DD.formatRecentTeleportAge(timestampMs: 0 + 1, nowMs: 5 * 60_000 + 1) == "5m ago")
        check(DD.formatRecentTeleportAge(timestampMs: 1, nowMs: 3 * 3_600_000 + 1) == "3h ago")
        check(DD.formatRecentTeleportAge(timestampMs: 1, nowMs: 2 * 86_400_000 + 1) == "2d ago")
        check(DD.triggerSubtitle(entries: []) == "No locations visited yet")
        check(DD.triggerSubtitle(entries: [a]) == "1 recent · Ahern (128, 64, 30)")
        check(DD.triggerDescription(expanded: false, count: 3)
              == "Open recent teleport locations dropdown (3 saved)")
        check(DD.triggerDescription(expanded: true, count: 3)
              == "Collapse recent teleport locations dropdown")
        check(DD.noMatchTitle(query: "xyz") == "No locations match \"xyz\"")
        check(DD.showAllTitle(count: 7) == "Show all (7)")
        check(DD.rowSubtitle(entry: a, ageLabel: "5m ago") == "(128, 64, 30) · 5m ago")
        check(DD.rowSubtitle(entry: a, ageLabel: "") == "(128, 64, 30)")
        check(DD.showsClearAll(hasHandler: true, count: 1)
              && !DD.showsClearAll(hasHandler: true, count: 0)
              && !DD.showsClearAll(hasHandler: false, count: 1))
        check(DD.showsClose(showTrigger: false) && !DD.showsClose(showTrigger: true))

        // Banner
        typealias B = MacTeleportBanner447
        check(B.enterFadeDurationMs == 200 && B.exitFadeDurationMs == 260)
        check(!B.shouldShowBanner(hasState: false, mode: .bannerRemote, failed: false))
        check(!B.shouldShowBanner(hasState: true, mode: .silentLocal, failed: false))
        check(B.shouldShowBanner(hasState: true, mode: .silentLocal, failed: true))
        check(B.shouldShowBanner(hasState: true, mode: .bannerRemote, failed: false))
        check(B.enterKind(reducedMotion: true) == "none"
              && B.exitKind(reducedMotion: true) == "none")
        check(B.enterKind(reducedMotion: false).contains("200")
              && B.exitKind(reducedMotion: false) == "fadeOut(260)")
        check(B.progressFraction(percent: 50) == 0.5
              && B.progressFraction(percent: 150) == 1.0
              && B.progressFraction(percent: -5) == 0.0)
        check(B.progressKind(reducedMotion: true) == "snap"
              && B.progressKind(reducedMotion: false) == "tween(220)")
        check(B.cancelTitle(failed: true) == "Dismiss"
              && B.cancelTitle(failed: false) == "Cancel")
        check(B.logoAnimated(failed: false) && !B.logoAnimated(failed: true))

        // Root nav
        typealias R = MacRootNav447
        check(R.inOwnMcpCard(connected: false, startupOverlay: "MCP_AGENT",
              tab: "CHAT", moreSubscreen: nil))
        check(R.inOwnMcpCard(connected: true, startupOverlay: "NONE",
              tab: "WORLD", moreSubscreen: nil))
        check(R.inOwnMcpCard(connected: true, startupOverlay: "NONE",
              tab: "MORE", moreSubscreen: "MCP_AGENT"))
        check(!R.inOwnMcpCard(connected: true, startupOverlay: "MCP_AGENT",
              tab: "CHAT", moreSubscreen: nil))
        check(R.showsApprovalOverlay(pendingCount: 2, inOwnMcpCard: false)
              && !R.showsApprovalOverlay(pendingCount: 0, inOwnMcpCard: false)
              && !R.showsApprovalOverlay(pendingCount: 2, inOwnMcpCard: true))
        let tabs = ["CHAT", "PEOPLE", "RADAR", "MAP", "WORLD", "MORE"]
        let tabReq = R.applyTabRequest(name: "map", tabs: tabs,
                                       currentTab: "WORLD", zenMode: true)
        check(tabReq.tab == "MAP" && !tabReq.zenMode)
        let tabBad = R.applyTabRequest(name: "nope", tabs: tabs,
                                       currentTab: "WORLD", zenMode: true)
        check(tabBad.tab == "WORLD" && tabBad.zenMode)
        let zenReq = R.applyZenRequest(requested: true, currentTab: "CHAT")
        check(zenReq.tab == "WORLD" && zenReq.zenMode)
        let zenOff = R.applyZenRequest(requested: false, currentTab: "CHAT")
        check(zenOff.tab == "CHAT" && !zenOff.zenMode)
        check(!R.zenAfterTabChange(tab: "MAP", zenMode: true))
        check(R.zenAfterTabChange(tab: "WORLD", zenMode: true))
        let moreNil = R.applyMoreRequest(name: nil, screens: ["MCP_AGENT"],
                                         returnScreen: "X", screen: "Y")
        check(moreNil.returnScreen == nil && moreNil.screen == nil)
        let moreHit = R.applyMoreRequest(name: "mcp_agent", screens: ["MCP_AGENT"],
                                         returnScreen: "X", screen: nil)
        check(moreHit.returnScreen == nil && moreHit.screen == "MCP_AGENT")
        let moreMiss = R.applyMoreRequest(name: "zzz", screens: ["MCP_AGENT"],
                                          returnScreen: "X", screen: "Y")
        check(moreMiss.returnScreen == "X" && moreMiss.screen == "Y")
        check(R.useSplitCockpit(tab: "WORLD", zenMode: false, width: 840, enabled: true))
        check(!R.useSplitCockpit(tab: "WORLD", zenMode: false, width: 839, enabled: true))
        check(!R.useSplitCockpit(tab: "WORLD", zenMode: true, width: 1200, enabled: true))
        check(R.showsSplitExpand(tab: "WORLD", zenMode: false, width: 840, enabled: false))
        check(!R.showsSplitExpand(tab: "WORLD", zenMode: false, width: 840, enabled: true))
        check(R.splitWorldWeight == 0.64 && R.splitPaneWeight == 0.36)
        check(!R.showsBanners(zenMode: true) && R.showsBanners(zenMode: false))
        check(!R.showsAutopilotBanner(zenMode: false, tab: "RADAR"))
        check(R.showsAutopilotBanner(zenMode: false, tab: "WORLD"))
        check(R.keepWorldReady(flag: true, visited: true)
              && !R.keepWorldReady(flag: true, visited: false))

        // Login overlay
        check(MacLoginOverlay447.mcpAgent.title == "MCP Agent Server")
        check(MacLoginOverlay447.none.title == "")
        check(MacLoginOverlay447.mcpAgent.backTarget(
            openedDiagnosticsDirectly: false,
            openedFromDeveloperSettings: false) == .none)
        check(MacLoginOverlay447.controls.backTarget(
            openedDiagnosticsDirectly: false,
            openedFromDeveloperSettings: false) == .settings)
        check(MacLoginOverlay447.diagnostics.backTarget(
            openedDiagnosticsDirectly: true,
            openedFromDeveloperSettings: false) == .none)
        check(MacLoginOverlay447.diagnostics.backTarget(
            openedDiagnosticsDirectly: false,
            openedFromDeveloperSettings: true) == .developerSettings)
        check(MacLoginOverlay447.diagnostics.backTarget(
            openedDiagnosticsDirectly: false,
            openedFromDeveloperSettings: false) == .settings)
        check(MacLoginOverlay447.resolveRequest("mcp_agent")?.overlay == .mcpAgent)
        check(MacLoginOverlay447.resolveRequest("DIAGNOSTICS")?.diagnosticsDirect == true)
        check(MacLoginOverlay447.resolveRequest("nope") == nil)

        // Prefs key + codec round trip
        check(MacPrefs447.recentTeleportsKey(gridKey: "") == "recent_teleports_default")
        check(MacPrefs447.recentTeleportsKey(gridKey: "Second Life!")
              == "recent_teleports_second_life_")
        typealias Codec = MacRecentTeleportCodec447
        check(Codec.esc("a|b\\c\nd") == "a\\pb\\\\cd")
        check(Codec.unesc("a\\pb\\\\c\\q") == "a|b\\cq")
        check(Codec.unesc("trailing\\") == "trailing\\")
        let coded = Codec.encode([entry("A|hern", 100, 128, 64, 30, 5000)])
        check(coded == "A\\phern|100|128.0|64.0|30.0|5000")
        let decoded = Codec.decode(coded)
        check(decoded.count == 1 && decoded.first?.regionName == "A|hern"
              && decoded.first?.regionHandle == 100
              && decoded.first?.timestampMs == 5000)
        check(Codec.decode(nil).isEmpty && Codec.decode("  ").isEmpty)
        check(Codec.decode("bad|line\nOk|7|1|2|3|notime").first?.timestampMs == 0)
        check(Codec.decode("Ok|7|1|2|3|notime").count == 1)
        check(Codec.decode("|7|1|2|3|4").isEmpty)
        check(Codec.decode("Ok|x|1|2|3|4").isEmpty)
        check(Codec.encode(many).components(separatedBy: "\n").count == 32)

        // Inventory labels / wearable / tap through links
        func item(_ id: String, _ type: Int, inv: Int = 0,
                  asset: String? = nil, flags: Int = 0,
                  name: String = "n") -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: "root", name: name,
                             assetType: type, invType: inv,
                             description: "", assetId: asset, flags: flags)
        }
        check(MacInventoryAction447.assetTypeLabel(24) == "Link")
        check(MacInventoryAction447.assetTypeLabel(25) == "Folder link")
        check(MacInventoryAction447.assetTypeLabel(49) == "Mesh")
        check(MacInventoryAction447.assetTypeLabel(56) == "Settings")
        check(MacInventoryAction447.assetTypeLabel(57) == "Material")
        check(macInventoryAssetTypeLabel(24) == "Link")
        check(macInventoryAssetTypeLabel(25) == "Folder link")
        let cloth = item("cloth", 5, inv: 18, flags: 4, name: "Shirt")
        let linkCloth = item("link1", 24, inv: 18, asset: "cloth", flags: 4)
        let linkGone = item("link2", 24, inv: 99, asset: "gone")
        let landmark = item("lm", 3, inv: 3)
        let linkLm = item("link3", 24, inv: 3, asset: "lm")
        let state = MacInventoryState(items: ["root": [cloth, linkCloth, linkGone, landmark, linkLm]])
        check(MacInventoryAction447.assetTypeLabel(state: state, item: linkCloth)
              == "Clothing link")
        check(MacInventoryAction447.assetTypeLabel(state: state, item: linkGone)
              == "Link")
        check(MacInventoryAction447.assetTypeLabel(state: state, item: cloth)
              == "Clothing")
        check(MacInventoryAction447.isWearableOrAttachable(state: state, item: linkCloth))
        check(!MacInventoryAction447.isWearableOrAttachable(state: state, item: landmark))
        check(MacInventoryAction447.primaryTapDecision(state: state, item: linkLm)
              == .openLandmarkTeleportConfirm)
        check(MacInventoryAction447.primaryTapDecision(state: state, item: linkGone)
              == .openActionSheet)

        // BoM merge
        let wornRec = MacWornWearable(wearableType: .tattoo, itemId: "cloth")
        let liveOnly = MacWornWearable(wearableType: .alpha, itemId: "missing")
        let entries = MacOutfitBom447.wearableEntries(
            wornItems: [linkCloth, landmark], state: state,
            worn: [wornRec, liveOnly])
        check(entries.count == 2)
        check(entries.first?.name == "Shirt")
        check(entries.last?.slotLabel == "Alpha Mask"
              && entries.last?.name == "Alpha Mask")
        check(MacOutfitBom447.bomCount(entries) == 2) // tattoo (worn match) + alpha
        check(MacOutfitBom447.summary(entries: entries, hiddenClassicSlots: 2)
              == "2 wearables (2 BoM layers) · 2 classic slot(s) BoM-active")
        check(entries.last?.chipLabel == "Alpha Mask: Alpha Mask")

        // World tools + breadcrumbs
        check(MacWorldTools447.drawerSubtitle
              == "Photo, Stats, Teleports, Gestures, Search & Camera")
        check(MacWorldTools447.statsDue(accumulatedMs: 96)
              && !MacWorldTools447.statsDue(accumulatedMs: 95))
        check(MacAutoBug447.recent([1, 2, 3], limit: 2) == [2, 3])
        check(MacAutoBug447.recent([1, 2, 3], limit: 0) == [3])
        check(MacAutoBug447.recent(Array(1...100), limit: 999).count == 60)
        check(MacAutoBug447.recent(Array(1...100)).count == 30)

        return out
    }
}
