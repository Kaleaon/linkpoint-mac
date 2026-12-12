import Foundation

// MARK: - macOS MCP UI/data policy (mirror cycle 447, sub-chunk C)
//
// Android 5959400e1f409846bf418f3b11eb1c38b9743f84 sub-chunk C
// ONLY (UI/data): McpControlCenterScreen +270/-36,
// TeleportHistoryDropdown +408 new, TeleportModalSheet
// +209/-27, Root +107/-52, Prefs +46, SavedAccountProfiles
// RecentTeleportCodec +58, InventoryActionLogic +35/-3,
// LoginScreen +32/-3, WorldScreen +38/-1, OutfitBomDialogs
// +28/-19, MoreScreens +18, AutoBugReporter +4. Pulled-forward
// sub-chunk D contract credited here per coordinator brief:
// Models TeleportHistoryEntry/Filter + InventoryState link
// resolution (the link half already landed cycles 420/421 in
// MacInventory; only the C-facing label/tap wrappers are new).
// Sub-chunk A core (445, MacMcpCorePolicy: scope labels/
// summaries, McpRelayProtocol validation) and B app shell
// (446, MacMcpAppShellPolicy: prefs keys, relay state, running
// info, navigation telemetry) are credited, not re-mirrored.
//
// macOS translation — NOT a copy. Android's Compose control
// center becomes menu-bar/Settings-window state on the one
// lifecycle controller (scope picker + display URL live-wired
// in LinkpointApp's MCP menu); the searchable dropdown becomes
// a desktop popover/list contract (mouse + keyboard, no 48dp
// touch targets imposed on the shell — the Android constants
// are recorded as the contract values); the teleport banner
// is a top-of-window status strip honouring system reduced
// motion; Root's tab/zen/split rules map to window destinations
// and the >=840pt split cockpit. No MCP server, relay socket
// or session host exists in the mac shell yet (base U-67), so
// transport stays honestly dormant; every decision below is
// exact and live where a surface exists. Apple proof pending.

// MARK: - McpControlCenterScreen (+270/-36)

enum MacMcpRuntimeStatus447: Equatable {
    case stopped
    case starting
    case running(scope: MacMcpAccessScope)
    case failed(message: String)

    /// Android isRunning: Running or Starting.
    var isRunning: Bool {
        switch self {
        case .running, .starting: return true
        case .stopped, .failed: return false
        }
    }
}

enum MacMcpControlCenter447 {
    static let cardTitle = "MCP Server & Internet Bridge"
    static let enableTitle = "Enable MCP Server"
    // Android: "Runs in a foreground service so agents can
    // control & test the entire app (including before login)."
    // macOS has no foreground service; the menu bar is the
    // persistent surface (cycle 436), same meaning.
    static let enableSummary =
        "Runs from the menu bar so agents can control & test the entire app (including before login)."
    static let scopeHeading = "Network Access Scope"
    static let scopeChipMinHeight = 48 // Android dp contract
    static let scopeChipSpacing = 6
    static let scopeIconSize = 16
    static let internetSecurityBanner =
        "Internet security active: TLS (https:// or wss://), Keychain Bearer <redacted>, Host allowlist, and per-IP brute-force rate limiting (HTTP 429) are enforced."
    static let internetBannerAlpha = 0.45
    static let publicFieldLabel = "Public HTTPS URL (Tunnel / Reverse Proxy)"
    static let publicFieldPlaceholder = "https://linkpoint-mcp.example.com/mcp"
    static let publicFieldTag = "mcp_public_url_input"
    static let publicApplyTitle = "Apply Public URL"
    static let publicApplyTag = "mcp_apply_public_url_button"
    static let publicAppliedNotice = "Public HTTPS endpoint updated"
    static let relayFieldLabel = "Encrypted Relay WebSocket URL (wss://)"
    static let relayFieldPlaceholder = "wss://relay.example.com/mcp-relay"
    static let relayFieldTag = "mcp_relay_url_input"
    static let relayApplyTitle = "Apply Relay URL"
    static let relayApplyTag = "mcp_apply_relay_url_button"
    static let relayAppliedNotice = "WSS Relay URL updated"
    static let relayBlankSupport =
        "Connects outbound via TLS WebSocket to bypass carrier CGNAT/NAT."
    static let applyMinHeight = 48
    static let enableSwitchTag = "mcp_enable_switch"
    static let copyUrlTag = "mcp_copy_url_button"
    static let auditEmptyText =
        "No agent tool calls recorded yet. Once an external MCP client connects locally or via the internet, every read, prompt, and tool call appears here."
    static let profilesCardTitle = "Quick Permission Profiles"
    static let profilesCardSummary =
        "Switch quickly between locked-down read-only governance and unattended Full App Control & E2E Testing (World Building always stays Ask)."
    static let profilesSpacing = 8
    static let profileButtonMinHeight = 48

    /// 4-scope picker, Android enum order. SF Symbols are the
    /// macOS translation of Shield/Wifi/Public/Cloud.
    static func scopeIconName(_ scope: MacMcpAccessScope) -> String {
        switch scope {
        case .loopback: return "shield"
        case .lan: return "wifi"
        case .remotePublic: return "globe"
        case .internetRelay: return "cloud"
        }
    }

    static func scopeTag(_ scope: MacMcpAccessScope) -> String {
        "mcp_scope_\(scope.rawValue.lowercased())"
    }

    static func profileTag(_ profile: MacMcpPermissionProfile) -> String {
        "mcp_profile_\(profile.rawValue.lowercased())"
    }

    static func profileAppliedNotice(_ profile: MacMcpPermissionProfile) -> String {
        "Applied preset: \(profile.label)"
    }

    /// Internet banner + URL field show only for the two
    /// internet scopes; each field only for its own scope.
    static func showsInternetBanner(_ scope: MacMcpAccessScope) -> Bool {
        scope == .remotePublic || scope == .internetRelay
    }
    static func showsPublicField(_ scope: MacMcpAccessScope) -> Bool {
        scope == .remotePublic
    }
    static func showsRelayField(_ scope: MacMcpAccessScope) -> Bool {
        scope == .internetRelay
    }

    /// Per-scope display URL (Android primaryDisplayUrl):
    /// relay shows the stored relay URL or the example; public
    /// prefers the running public URL, then stored, then the
    /// example; LAN/loopback prefer the running endpoint, else
    /// 0.0.0.0 / 127.0.0.1 on the configured port.
    static func primaryDisplayUrl(scope: MacMcpAccessScope,
                                  running: MacMcpRunningInfo?,
                                  storedPublicUrl: String,
                                  storedRelayUrl: String,
                                  port: Int) -> String {
        switch scope {
        case .internetRelay:
            return storedRelayUrl.isEmpty
                ? "wss://your-relay.example.com/mcp-relay" : storedRelayUrl
        case .remotePublic:
            if let pub = running?.publicEndpointUrl, !pub.isEmpty { return pub }
            return storedPublicUrl.isEmpty
                ? "https://your-tunnel.example.com/mcp" : storedPublicUrl
        case .lan:
            return running?.endpointUrl ?? "http://0.0.0.0:\(port)/mcp"
        case .loopback:
            return running?.endpointUrl ?? "http://127.0.0.1:\(port)/mcp"
        }
    }

    static func endpointHeading(scope: MacMcpAccessScope) -> String {
        scope == .internetRelay ? "Relay Endpoint URL" : "MCP Endpoint URL"
    }

    /// The "Local loopback: …" second line shows only while
    /// running and only when it differs from the display URL.
    static func loopbackLine(running: MacMcpRunningInfo?,
                             primaryDisplayUrl: String) -> String? {
        guard let running, running.localLoopbackUrl != primaryDisplayUrl else {
            return nil
        }
        return "Local loopback: \(running.localLoopbackUrl)"
    }

    /// Status summary under the card title. Running relay
    /// appends the relay state text in parentheses.
    static func statusSummary(status: MacMcpRuntimeStatus447,
                              relayStatusText: String) -> String {
        switch status {
        case .running(let scope):
            if scope == .internetRelay {
                return "Running · \(scope.label) (\(relayStatusText))"
            }
            return "Running · \(scope.label)"
        case .starting:
            return "Starting MCP server..."
        case .failed(let message):
            return "Failed: \(message)"
        case .stopped:
            return "Stopped · Toggle on to control & test Linkpoint via MCP"
        }
    }

    /// Stored-URL sync (Android LaunchedEffect): when the
    /// stored value changes and differs from the field, the
    /// field adopts the stored value.
    static func syncedInput(current: String, stored: String) -> String {
        current != stored ? stored : current
    }

    /// Public field validation/support (cycle-445 validator).
    /// Error only when non-blank and invalid; Apply only when
    /// valid (blank is invalid, so Apply stays disabled).
    static func publicFieldState(input: String, port: Int)
        -> (isError: Bool, support: String, applyEnabled: Bool) {
        let validation = MacMcpRelayProtocol445.validatePublicEndpointUrl(input)
        let isError: Bool
        if case .invalid = validation, !input.isEmpty { isError = true } else { isError = false }
        let support: String
        switch validation {
        case .invalid(let reason):
            support = input.isEmpty
                ? "Point your reverse proxy/tunnel at 127.0.0.1:\(port)" : reason
        case .valid(let normalizedUrl, _, _, _):
            support = input.isEmpty
                ? "Point your reverse proxy/tunnel at 127.0.0.1:\(port)"
                : "Allowlisted host active: \(normalizedUrl)"
        }
        var applyEnabled = false
        if case .valid = validation { applyEnabled = true }
        return (isError, support, applyEnabled)
    }

    /// Relay field validation/support. Valid support is the
    /// live relay status, not the normalized URL.
    static func relayFieldState(input: String, relayStatusText: String)
        -> (isError: Bool, support: String, applyEnabled: Bool) {
        let validation = MacMcpRelayProtocol445.validateRelayUrl(input)
        let isError: Bool
        if case .invalid = validation, !input.isEmpty { isError = true } else { isError = false }
        let support: String
        if input.isEmpty {
            support = relayBlankSupport
        } else if case .invalid(let reason) = validation {
            support = reason
        } else {
            support = "Relay status: \(relayStatusText)"
        }
        var applyEnabled = false
        if case .valid = validation { applyEnabled = true }
        return (isError, support, applyEnabled)
    }

    /// Copyable client JSON: websocket-relay shape in relay
    /// scope, streamable-http otherwise. Token is the caller's
    /// Keychain bearer; never logged here.
    static func clientJsonSnippet(scope: MacMcpAccessScope,
                                  primaryDisplayUrl: String,
                                  bearerToken: String) -> String {
        if scope == .internetRelay {
            return """
            {
              "mcpServers": {
                "linkpoint": {
                  "type": "websocket-relay",
                  "relayUrl": "\(primaryDisplayUrl)",
                  "headers": {
                    "Authorization": "Bearer \(bearerToken)"
                  }
                }
              }
            }
            """
        }
        return """
        {
          "mcpServers": {
            "linkpoint": {
              "type": "streamable-http",
              "url": "\(primaryDisplayUrl)",
              "headers": {
                "Authorization": "Bearer \(bearerToken)"
              }
            }
          }
        }
        """
    }
}

// MARK: - TeleportHistoryEntry/Filter (Models, D credited) +
// TeleportHistoryDropdown (+408 new)

extension MacTeleportHistoryEntry {
    /// "(x, y, z)" with truncating Int conversion.
    var coordinatesLabel447: String {
        "(\(Int(x)), \(Int(y)), \(Int(z)))"
    }
    var displayLabel447: String { "\(regionName) \(coordinatesLabel447)" }

    /// Case-insensitive substring over region, "x, y, z",
    /// "x/y/z" and the SLURL-like "region/x/y/z". Blank query
    /// matches everything.
    func matchesQuery447(_ query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        if needle.isEmpty { return true }
        let xi = Int(x), yi = Int(y), zi = Int(z)
        let regionLower = regionName.lowercased()
        let coordsSlash = "\(xi)/\(yi)/\(zi)"
        let coordsComma = "\(xi), \(yi), \(zi)"
        let slurlLike = "\(regionLower)/\(coordsSlash)"
        return regionLower.contains(needle)
            || coordsComma.contains(needle)
            || coordsSlash.contains(needle)
            || slurlLike.contains(needle)
    }
}

enum MacTeleportHistoryFilter447 {
    static let defaultMaxRecent = 32
    /// 2 m radius, squared.
    static let sameSpotDistanceSq: Float = 4

    /// Same region (handle when both non-zero, else
    /// case-insensitive name) within 2 m in 3D.
    static func isSameSpot(_ a: MacTeleportHistoryEntry,
                           _ b: MacTeleportHistoryEntry) -> Bool {
        let sameRegion: Bool
        if a.regionHandle != 0 && b.regionHandle != 0 {
            sameRegion = a.regionHandle == b.regionHandle
        } else {
            sameRegion = a.regionName.lowercased() == b.regionName.lowercased()
        }
        guard sameRegion else { return false }
        let dx = a.x - b.x, dy = a.y - b.y, dz = a.z - b.z
        return (dx * dx + dy * dy + dz * dz) <= sameSpotDistanceSq
    }

    /// Newest first (incoming + existing, blank regions
    /// dropped, sorted by timestamp descending — stable for
    /// equal stamps), same-spot dedupe, capped.
    static func mergeRecent(incoming: [MacTeleportHistoryEntry],
                            existing: [MacTeleportHistoryEntry],
                            maxEntries: Int = defaultMaxRecent)
        -> [MacTeleportHistoryEntry] {
        let ordered = (incoming + existing)
            .filter { !$0.regionName.trimmingCharacters(in: .whitespaces).isEmpty }
            .enumerated()
            .sorted { lhs, rhs in
                if lhs.element.timestampMs != rhs.element.timestampMs {
                    return lhs.element.timestampMs > rhs.element.timestampMs
                }
                return lhs.offset < rhs.offset
            }
            .map { $0.element }
        var result: [MacTeleportHistoryEntry] = []
        for candidate in ordered {
            if result.contains(where: { isSameSpot($0, candidate) }) { continue }
            result.append(candidate)
            if result.count >= maxEntries { break }
        }
        return result
    }

    /// Whitespace-tokenised AND search; blank returns input
    /// unchanged (same order, no dedupe).
    static func filter(_ entries: [MacTeleportHistoryEntry],
                       query: String) -> [MacTeleportHistoryEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return entries }
        let tokens = trimmed.split(whereSeparator: { $0.isWhitespace })
            .map(String.init).filter { !$0.isEmpty }
        return entries.filter { entry in
            tokens.allSatisfy { entry.matchesQuery447($0) }
        }
    }
}

enum MacTeleportHistoryDropdown447 {
    static let defaultTriggerTag = "teleport_history_dropdown_trigger"
    static let defaultPanelTag = "teleport_history_dropdown_panel"
    static let defaultSearchTag = "teleport_history_search_input"
    static let defaultItemTagPrefix = "teleport_history_item"
    static let clearAllTag = "teleport_history_clear_all"
    static let closeTag = "teleport_history_close"
    static let triggerTitle = "Recent Teleports"
    static let triggerEmptySubtitle = "No locations visited yet"
    static let searchPlaceholder = "Search region or coords…"
    static let clearSearchDescription = "Clear teleport search"
    static let clearAllDescription = "Clear recent teleport history"
    static let closeDescription = "Close recent teleport history"
    static let emptyTitle = "No recent teleport locations yet"
    static let emptySubtitle =
        "Regions you teleport from or arrive in appear here."
    // Android dp/ms contract values.
    static let triggerMinHeight = 48
    static let chevronDegrees = 180.0
    static let chevronMs = 180
    static let enterFadeMs = 180
    static let enterExpandMs = 200
    static let exitFadeMs = 150
    static let exitShrinkMs = 180
    static let listMaxHeight = 216
    static let rowMinHeight = 48
    static let expandedTriggerAlpha = 0.55
    static let collapsedTriggerAlpha = 0.78
    static let expandedBorderAlpha = 0.65
    static let collapsedBorderAlpha = 0.65
    static let panelBorderAlpha = 0.7
    static let dividerAlpha = 0.4

    /// "Just now" / "Nm ago" / "Nh ago" / "Nd ago"; empty for
    /// non-positive stamps; future stamps clamp to Just now.
    static func formatRecentTeleportAge(timestampMs: Int64, nowMs: Int64) -> String {
        if timestampMs <= 0 { return "" }
        let deltaMs = max(0, nowMs - timestampMs)
        let mins = deltaMs / 60_000
        let hours = mins / 60
        let days = hours / 24
        if mins < 1 { return "Just now" }
        if mins < 60 { return "\(mins)m ago" }
        if hours < 24 { return "\(hours)h ago" }
        return "\(days)d ago"
    }

    static func triggerSubtitle(entries: [MacTeleportHistoryEntry]) -> String {
        guard let first = entries.first else { return triggerEmptySubtitle }
        return "\(entries.count) recent · \(first.displayLabel447)"
    }

    static func triggerDescription(expanded: Bool, count: Int) -> String {
        expanded
            ? "Collapse recent teleport locations dropdown"
            : "Open recent teleport locations dropdown (\(count) saved)"
    }

    static func noMatchTitle(query: String) -> String {
        "No locations match \"\(query)\""
    }

    static func showAllTitle(count: Int) -> String { "Show all (\(count))" }

    static func rowSubtitle(entry: MacTeleportHistoryEntry, ageLabel: String) -> String {
        ageLabel.isEmpty
            ? entry.coordinatesLabel447
            : "\(entry.coordinatesLabel447) · \(ageLabel)"
    }

    static func rowActionDescription(entry: MacTeleportHistoryEntry) -> String {
        "Teleport to \(entry.displayLabel447)"
    }

    /// Row selection clears the search and collapses before
    /// the teleport callback fires.
    static let selectClearsQuery = true
    static let selectCollapses = true
    /// Clear-all shows only with a handler and non-empty
    /// entries; close shows only without a trigger.
    static func showsClearAll(hasHandler: Bool, count: Int) -> Bool {
        hasHandler && count > 0
    }
    static func showsClose(showTrigger: Bool) -> Bool { !showTrigger }
}

// MARK: - TeleportModalSheet banner (+209/-27)

enum MacTeleportPresentation447: String, Equatable {
    case silentLocal = "SILENT_LOCAL"
    case bannerRemote = "BANNER_REMOTE"
}

enum MacTeleportBanner447 {
    static let enterFadeDurationMs = 200
    static let exitFadeDurationMs = 260
    static let progressTweenMs = 220
    static let historyToggleTag = "teleport_banner_history_toggle"
    static let historyPanelTag = "teleport_banner_history_dropdown"
    static let historySearchTag = "teleport_banner_history_search"
    static let historyItemTagPrefix = "teleport_banner_history_item"
    static let logoTag = "teleport_banner_pyramid_logo"
    static let logoBoxSize = 38
    static let logoPadding = 4
    static let failedLogoSurfaceAlpha = 0.14
    static let logoSurfaceAlpha = 0.72
    static let logoBorderAlpha = 0.28
    static let failedSecondaryAlpha = 0.78
    static let failedOutlineAlpha = 0.6
    static let rowSpacing = 10
    static let historySpacerHeight = 8
    static let cancelHorizontalPadding = 6
    static let toggleMinSize = 48

    /// Banner shows for any state except a non-failed
    /// same-region (SILENT_LOCAL) jump; nil never shows.
    static func shouldShowBanner(hasState: Bool,
                                 mode: MacTeleportPresentation447,
                                 failed: Bool) -> Bool {
        hasState && (mode != .silentLocal || failed)
    }

    /// Transition kind: reduced motion removes both; enter is
    /// slide-from-top (spring, no bounce, medium-low stiffness)
    /// + 200 ms fade; exit is a 260 ms fade only.
    static func enterKind(reducedMotion: Bool) -> String {
        reducedMotion ? "none" : "slideInVertically+fadeIn(200)"
    }
    static func exitKind(reducedMotion: Bool) -> String {
        reducedMotion ? "none" : "fadeOut(260)"
    }

    /// Progress fraction clamps 0...100 percent to 0...1;
    /// reduced motion snaps, otherwise 220 ms tween.
    static func progressFraction(percent: Int) -> Double {
        Double(min(max(percent, 0), 100)) / 100.0
    }
    static func progressKind(reducedMotion: Bool) -> String {
        reducedMotion ? "snap" : "tween(220)"
    }

    /// Logo animates unless failed; plate off, Mark variant.
    static func logoAnimated(failed: Bool) -> Bool { !failed }
    static let logoVariant = "Mark"
    static let logoPlate = false

    static func historyToggleDescription(expanded: Bool) -> String {
        expanded
            ? "Hide recent teleport locations"
            : "Search recent teleport locations"
    }

    static func cancelTitle(failed: Bool) -> String {
        failed ? "Dismiss" : "Cancel"
    }

    /// Selecting a recent entry collapses history first;
    /// history expansion is keyed per teleport attempt.
    static let selectCollapsesHistory = true
    static let historyKeyedByAttempt = true
    /// The last shown state is retained through the exit fade.
    static let retainsLastStateThroughExit = true
}

// MARK: - Root (+107/-52), MoreScreens (+18), WorldScreen
// tool nav, LoginScreen overlay nav

enum MacRootNav447 {
    static let approvalOverlayMaxWidth = 460
    static let approvalOverlayHorizontalPadding = 16
    static let approvalOverlayVerticalPadding = 12
    static let approvalKillSwitchSource = "Global App Overlay"
    static let splitMinWidth = 840.0
    static let splitWorldWeight = 0.64
    static let splitPaneWeight = 0.36
    static let splitExpandTag = "split_cockpit_expand"
    static let splitExpandDescription = "Open split-screen cockpit"
    static let splitExpandPadding = 8
    static let splitExpandMinSize = 48

    /// The global approval card hides when the user is already
    /// looking at MCP: pre-login MCP_AGENT overlay, in-world
    /// WORLD tab, or MORE > MCP_AGENT.
    static func inOwnMcpCard(connected: Bool, startupOverlay: String,
                             tab: String, moreSubscreen: String?) -> Bool {
        (!connected && startupOverlay == "MCP_AGENT")
            || (connected && tab == "WORLD")
            || (connected && tab == "MORE" && moreSubscreen == "MCP_AGENT")
    }

    static func showsApprovalOverlay(pendingCount: Int, inOwnMcpCard: Bool) -> Bool {
        pendingCount > 0 && !inOwnMcpCard
    }

    /// Case-insensitive destination match; unknown names match
    /// nothing (the request is still consumed by the caller).
    static func matchDestination(_ name: String, in options: [String]) -> String? {
        options.first { $0.lowercased() == name.lowercased() }
    }

    /// Tab request: match switches tab; any non-WORLD target
    /// also exits zen. Unmatched leaves both untouched.
    static func applyTabRequest(name: String, tabs: [String],
                                currentTab: String, zenMode: Bool)
        -> (tab: String, zenMode: Bool) {
        guard let target = matchDestination(name, in: tabs) else {
            return (currentTab, zenMode)
        }
        return (target, target == "WORLD" ? zenMode : false)
    }

    /// Zen request: turning zen on outside WORLD first moves
    /// to WORLD; zen then takes the requested value.
    static func applyZenRequest(requested: Bool, currentTab: String)
        -> (tab: String, zenMode: Bool) {
        (requested && currentTab != "WORLD" ? "WORLD" : currentTab, requested)
    }

    /// Tab change side-effect: leaving WORLD exits zen.
    static func zenAfterTabChange(tab: String, zenMode: Bool) -> Bool {
        (tab != "WORLD" && zenMode) ? false : zenMode
    }

    /// More request: nil clears return + screen; a match
    /// clears return and opens it; unmatched changes nothing.
    static func applyMoreRequest(name: String?, screens: [String],
                                 returnScreen: String?, screen: String?)
        -> (returnScreen: String?, screen: String?) {
        guard let name else { return (nil, nil) }
        guard let target = matchDestination(name, in: screens) else {
            return (returnScreen, screen)
        }
        return (nil, target)
    }

    /// Split cockpit: WORLD tab, not zen, width >= 840,
    /// enabled. Expand affordance: same minus enabled, and
    /// only while split is off.
    static func useSplitCockpit(tab: String, zenMode: Bool,
                                width: Double, enabled: Bool) -> Bool {
        tab == "WORLD" && !zenMode && width >= splitMinWidth && enabled
    }
    static func showsSplitExpand(tab: String, zenMode: Bool,
                                 width: Double, enabled: Bool) -> Bool {
        tab == "WORLD" && !zenMode && width >= splitMinWidth && !enabled
    }

    /// Banners (offers/autopilot/script) hide in zen;
    /// autopilot additionally hides on RADAR.
    static func showsBanners(zenMode: Bool) -> Bool { !zenMode }
    static func showsAutopilotBanner(zenMode: Bool, tab: String) -> Bool {
        !zenMode && tab != "RADAR"
    }

    /// Keep-world-ready: background flag + visited once.
    static func keepWorldReady(flag: Bool, visited: Bool) -> Bool {
        flag && visited
    }
}

enum MacLoginOverlay447: String, CaseIterable, Equatable {
    case none = "NONE"
    case settings = "SETTINGS"
    case controls = "CONTROLS"
    case developerSettings = "DEVELOPER_SETTINGS"
    case diagnostics = "DIAGNOSTICS"
    case mcpAgent = "MCP_AGENT"

    var title: String {
        switch self {
        case .settings: return "Settings & Appearance"
        case .controls: return "Controls & Keybindings"
        case .developerSettings: return "Developer Settings"
        case .diagnostics: return "Diagnostics & Bug Reports"
        case .mcpAgent: return "MCP Agent Server"
        case .none: return ""
        }
    }

    /// Back from an overlay. Diagnostics returns to NONE when
    /// opened directly (incl. MCP request), to
    /// DEVELOPER_SETTINGS when opened from there, else
    /// SETTINGS; CONTROLS/DEVELOPER_SETTINGS -> SETTINGS;
    /// SETTINGS/MCP_AGENT/NONE -> NONE. The caller clears the
    /// diagnostics origin flags on the first two paths.
    func backTarget(openedDiagnosticsDirectly: Bool,
                    openedFromDeveloperSettings: Bool) -> MacLoginOverlay447 {
        switch self {
        case .diagnostics:
            if openedDiagnosticsDirectly { return .none }
            if openedFromDeveloperSettings { return .developerSettings }
            return .settings
        case .controls, .developerSettings:
            return .settings
        case .settings, .mcpAgent, .none:
            return .none
        }
    }

    static let mcpButtonTag = "login_mcp_button"
    static let mcpButtonTitle = "MCP"
    static let mcpButtonDescription = "MCP Agent"
    static let mcpButtonMinHeight = 48
    static let mcpButtonIconSize = 18
    static let mcpButtonHorizontalPadding = 12
    static let mcpButtonVerticalPadding = 8

    /// MCP overlay request: case-insensitive match opens it;
    /// DIAGNOSTICS via request counts as opened directly.
    static func resolveRequest(_ name: String)
        -> (overlay: MacLoginOverlay447, diagnosticsDirect: Bool)? {
        guard let target = allCases.first(where: {
            $0.rawValue.lowercased() == name.lowercased()
        }) else { return nil }
        return (target, target == .diagnostics)
    }
}

// MARK: - Prefs (+46) + RecentTeleportCodec (+58)

enum MacPrefs447 {
    // Scope/URL keys + 512 cap are cycle 446 (MacMcpPrefs446);
    // C adds the per-grid recent-teleport store.
    static func recentTeleportsKey(gridKey: String) -> String {
        let safe = MacChatLogStore.sanitizeKey(
            gridKey.trimmingCharacters(in: .whitespaces).isEmpty
                ? "default" : gridKey)
        return "recent_teleports_\(safe)"
    }

    /// Save normalizes through mergeRecent before encoding;
    /// load decodes (which also normalizes); clear removes.
    static func encodeForSave(_ entries: [MacTeleportHistoryEntry]) -> String {
        MacRecentTeleportCodec447.encode(
            MacTeleportHistoryFilter447.mergeRecent(incoming: entries, existing: []))
    }
}

enum MacRecentTeleportCodec447 {
    /// Escape: backslash doubles, pipe becomes \p, newlines
    /// are stripped (order matters: backslash first).
    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "|", with: "\\p")
            .replacingOccurrences(of: "\n", with: "")
    }

    /// Unescape: \\ -> \, \p -> |, any other escaped char
    /// passes through as itself; a trailing lone backslash
    /// passes through.
    static func unesc(_ s: String) -> String {
        var out = ""
        var i = s.startIndex
        while i < s.endIndex {
            let ch = s[i]
            let next = s.index(after: i)
            if ch == "\\" && next < s.endIndex {
                let n = s[next]
                if n == "\\" { out.append("\\") }
                else if n == "p" { out.append("|") }
                else { out.append(n) }
                i = s.index(after: next)
            } else {
                out.append(ch)
                i = next
            }
        }
        return out
    }

    /// Pipe lines, capped at 32:
    /// region|handle|x|y|z|timestampMs (Kotlin Float text).
    static func encode(_ entries: [MacTeleportHistoryEntry]) -> String {
        entries.prefix(MacTeleportHistoryFilter447.defaultMaxRecent)
            .map { e in
                "\(esc(e.regionName))|\(e.regionHandle)|\(e.x)|\(e.y)|\(e.z)|\(e.timestampMs)"
            }
            .joined(separator: "\n")
    }

    /// Blank raw -> empty. Lines with <6 parts, unparseable
    /// handle/coords or blank region are skipped; a bad
    /// timestamp defaults to 0 (line kept). Result is
    /// mergeRecent-normalized (newest first, deduped, capped).
    static func decode(_ raw: String?) -> [MacTeleportHistoryEntry] {
        guard let raw,
              !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }
        var parsed: [MacTeleportHistoryEntry] = []
        for line in raw.components(separatedBy: "\n") {
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            let parts = line.components(separatedBy: "|")
            if parts.count < 6 { continue }
            let region = unesc(parts[0])
                .trimmingCharacters(in: .whitespaces)
            guard let handle = Int64(parts[1]),
                  let x = Float(parts[2]),
                  let y = Float(parts[3]),
                  let z = Float(parts[4]) else { continue }
            let ts = Int64(parts[5]) ?? 0
            if region.isEmpty { continue }
            parsed.append(MacTeleportHistoryEntry(
                regionName: region, regionHandle: handle,
                x: x, y: y, z: z, timestampMs: ts))
        }
        return MacTeleportHistoryFilter447.mergeRecent(
            incoming: parsed, existing: [])
    }
}

// MARK: - InventoryActionLogic (+35/-3) over D link resolution

enum MacInventoryAction447 {
    // Asset constants 24/25/49/56/57 already exist as
    // MacInventoryAssetType.link/linkFolder/mesh/settings/
    // material (cycle 420); C names them in the label table.
    static func assetTypeLabel(_ type: Int) -> String {
        switch type {
        case MacInventoryAssetType.link: return "Link"
        case MacInventoryAssetType.linkFolder: return "Folder link"
        case MacInventoryAssetType.mesh: return "Mesh"
        case MacInventoryAssetType.settings: return "Settings"
        case MacInventoryAssetType.material: return "Material"
        default: return macInventoryAssetTypeLabel(type)
        }
    }

    /// Link-aware label: a link reads "<effective> link"
    /// (bare "Link" when the effective type is still link);
    /// anything else labels its resolved target.
    static func assetTypeLabel(state: MacInventoryState,
                               item: MacInventoryItem) -> String {
        if item.assetType == MacInventoryAssetType.link {
            let eff = state.effectiveAssetType(item)
            return eff == MacInventoryAssetType.link
                ? "Link" : "\(assetTypeLabel(eff)) link"
        }
        return assetTypeLabel(state.resolveItem(item).assetType)
    }

    /// Wearable/attachable via effective type: clothing (5),
    /// body part (13), object (6) or mesh (49 — PR #149,
    /// cycle 493; mesh was missing here).
    static func isWearableOrAttachable(state: MacInventoryState,
                                       item: MacInventoryItem) -> Bool {
        let eff = state.effectiveAssetType(item)
        return eff == MacInventoryAssetType.clothing
            || eff == MacInventoryAssetType.bodyPart
            || eff == MacInventoryAssetType.object
            || eff == MacInventoryAssetType.mesh
    }

    /// Primary tap follows the resolved link target.
    static func primaryTapDecision(state: MacInventoryState,
                                   item: MacInventoryItem)
        -> MacInventoryPrimaryTapDecision {
        MacInventoryActionLogic.primaryTapDecision(
            item: state.resolveItem(item))
    }
}

// MARK: - OutfitBomDialogs (+28/-19)

struct MacBomWearableEntry447: Equatable {
    var slot: MacWearableType?
    var slotLabel: String
    var name: String
    var isBomLayer: Bool { slot?.isBomLayer == true }
    var chipLabel: String { "\(slotLabel): \(name)" }
}

enum MacOutfitBom447 {
    static let cardTitle = "Wearables & Bakes on Mesh"
    static let rebakeTitle = "Rebake"
    /// Self-attachment scan keys on scene version (was
    /// structuralVersion).
    static let attachmentScanKey = "scene.version"

    /// Merge worn inventory items with live worn wearables:
    /// wearable items first (link-resolved name, slot label
    /// falling back to Body Part/Clothing by effective type),
    /// then live slots whose item id was not already seen as
    /// either the item id or its link target. Live names come
    /// from inventory lookup, else the slot label.
    static func wearableEntries(wornItems: [MacInventoryItem],
                                state: MacInventoryState,
                                worn: [MacWornWearable])
        -> [MacBomWearableEntry447] {
        var entries: [MacBomWearableEntry447] = []
        var seenIds = Set<String>()
        for item in wornItems {
            if !state.isWearableItem(item, worn: worn) { continue }
            let resolved = state.resolveItem(item)
            seenIds.insert(item.id)
            seenIds.insert(state.linkTargetId(item))
            let slot = state.resolveWearableSlot(item, worn: worn)
            let slotLabel = slot?.label
                ?? (state.effectiveAssetType(item) == 13 ? "Body Part" : "Clothing")
            let name = resolved.name.isEmpty ? item.name : resolved.name
            entries.append(MacBomWearableEntry447(
                slot: slot, slotLabel: slotLabel, name: name))
        }
        for record in worn {
            if !seenIds.contains(record.itemId) {
                let lookedUp = state.findItem(record.itemId)?.name
                let itemName = (lookedUp?.isEmpty == false)
                    ? lookedUp! : record.wearableType.label
                entries.append(MacBomWearableEntry447(
                    slot: record.wearableType,
                    slotLabel: record.wearableType.label,
                    name: itemName))
            }
        }
        return entries
    }

    static func bomCount(_ entries: [MacBomWearableEntry447]) -> Int {
        entries.filter { $0.isBomLayer }.count
    }

    static func summary(entries: [MacBomWearableEntry447],
                        hiddenClassicSlots: Int) -> String {
        "\(entries.count) wearables (\(bomCount(entries)) BoM layers) · \(hiddenClassicSlots) classic slot(s) BoM-active"
    }
}

// MARK: - WorldScreen (+38/-1) + AutoBugReporter (+4)

enum MacWorldTools447 {
    static let drawerTitle = "World Tools"
    static let drawerSubtitle =
        "Photo, Stats, Teleports, Gestures, Search & Camera"
    static let drawerTag = "world_tools_drawer"
    static let drawerMaxHeight = 420
    static let drawerSpacing = 10
    static let dividerAlpha = 0.5
    static let historyTriggerTag = "world_tools_teleport_history_trigger"
    static let historyPanelTag = "world_tools_teleport_history_dropdown"
    static let historySearchTag = "world_tools_teleport_history_search"
    static let historyItemTagPrefix = "world_tools_teleport_history_item"
    /// Stats snapshot (and MCP latest-stats feed) refreshes
    /// on the 96 ms accumulator.
    static let statsRefreshMs: Int64 = 96
    /// Selecting a recent teleport closes the tools drawer
    /// before teleporting.
    static let selectClosesDrawer = true

    static func statsDue(accumulatedMs: Int64) -> Bool {
        accumulatedMs >= statsRefreshMs
    }
}

enum MacAutoBug447 {
    static let defaultRecentLimit = 30
    static let maxBreadcrumbs = 60 // Android MAX_BREADCRUMBS

    /// recentBreadcrumbs: last N, limit clamped 1...60.
    static func recent<T>(_ breadcrumbs: [T], limit: Int = defaultRecentLimit) -> [T] {
        let clamped = min(max(limit, 1), maxBreadcrumbs)
        return Array(breadcrumbs.suffix(clamped))
    }
}
