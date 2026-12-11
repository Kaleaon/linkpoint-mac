# Mirror cycle 447 (macOS) — 5959400e sub-chunk C (UI/data)

Target: Android `5959400e1f409846bf418f3b11eb1c38b9743f84`
sub-chunk C ONLY (McpControlCenterScreen +270/-36,
TeleportHistoryDropdown +408 new, TeleportModalSheet
+209/-27, Root +107/-52, Prefs +46, RecentTeleportCodec
+58, InventoryActionLogic +35/-3, LoginScreen +32/-3,
WorldScreen +38/-1, OutfitBomDialogs +28/-19, MoreScreens
+18, AutoBugReporter +4). Pulled-forward D contract
credited: TeleportHistoryEntry/Filter (MAX 32, 2 m same-spot)
landed here; InventoryState link resolution already landed
cycles 420/421. Sub-chunk A (445) + B (446) credited.
Extracted via PAT patch vs parent e3118ece.

## Landed
- `MacMcpUiDataPolicy.swift`: control center (4-scope picker
  order/icons/tags, per-scope display URL with example
  fallbacks, endpoint heading, loopback line, status summary
  incl. relay parenthetical, internet banner, public/relay
  field label/placeholder/support/apply via cycle-445
  validation, stored-input sync, client JSON relay vs
  streamable-http, permission-profile presets, audit empty
  text); teleport history (coordinates/display labels,
  matchesQuery, filter MAX 32 / 2 m same-spot / token AND,
  dropdown age format, trigger/search/empty/no-match texts,
  180/200/150/180 ms motion, 216 list, select clears +
  collapses); banner (200/260 ms, reduced-motion none,
  SILENT_LOCAL rule, 220 ms progress/snap, logo 38/4 +
  failed alphas, history toggle/tags); Root (pending-approval
  overlay suppression in own MCP card, 460 max width, tab/zen/
  more/world-tool nav matching + consume semantics, split
  >=840 at 0.64/0.36, banner/zen/radar rules, keep-world);
  Login MCP_AGENT overlay (titles, back targets incl.
  diagnostics origins, request resolution); Prefs recent-
  teleport per-grid key (sanitize, default) + pipe codec
  (esc \p, decode skip rules, ts default 0, merge-normalize);
  inventory asset types 24/25/49/56/57 labels, link-aware
  label/wearable/primary-tap; BoM wearable merge (seen ids,
  live-slot fill, bom count, summary/chip); World tools
  drawer (subtitle, 420 scroll, history tags, 96 ms stats);
  recentBreadcrumbs clamp 1...60 default 30.
- `MacMcpUiDataPolicyTestVectors.swift`: 156 pure checks.
  pbxproj IDs ...188/...189 unique (...12E untouched).
- Live-wired: MCP menu shows status summary + endpoint
  heading/display URL + 4-scope picker; lifecycle controller
  restores/persists scope (with legacy LAN flag) and stored
  public/relay URLs, valid-only apply with notices;
  MacInventory label table gains Link/Folder link;
  MacAutoBugReporter.recentBreadcrumbs under its lock.
  Transport/tool execution + Settings-window control center
  dormant — no MCP server/relay host in the mac shell yet
  (base U-67), honestly labelled, nothing auto-starts.

## Verification
- swift_balance ([],0) x6 via vectors.py import.
- Python mirror of codec escape + age format PASS.
- Apple proof pending — no Xcode compile on this VM.

## Catch-up
- G-447-1: Settings-window control center (URL fields,
  profile presets, audit trail) + base MCP host (U-67).
- G-447-2: teleport-history popover/banner views + per-grid
  persistence store wiring; approval overlay window.
- G-447-3: Xcode/device proof, XCTest target for vectors.
- G-447-4: sub-chunks D residual + E tests in later cycles.

Remote: 45c6b970190bb0ef90791a036056ca2bcdbd2080, tree bbef41d7d9a524ee7b0c3739f831019e8bcc8a6b (verified equal local/remote, parent d04db4a6).
