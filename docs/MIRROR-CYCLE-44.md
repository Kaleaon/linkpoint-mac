# Mirror cycle 44 — macOS leg: U-79 live minimap + waypoints

## What landed

U-79 live minimap + waypoint slot, translated to macOS
parameters (spec in `docs/MINIMAP-MACOS.md`, §§0–17):

- `Linkpoint/Minimap.swift` (new) — pure model, Foundation
  only: `MacMinimapZoom` (CLOSE/MEDIUM/FAR 64/128/256 m,
  default MEDIUM), `MinimapGeometry` (north-up mapping,
  tap inverse, bearing `atan2(dx,dy)`, direction words,
  edge-circle clamp, M3-only rotate math, region-handle
  math), marker kinds with shapes-never-colour-only
  (self/friend/other/party/ping-pin/waypoint-flag/edge-arrow),
  altitude marks (10 m proposed), the one-slot
  `MacWaypointStore` (set/replace/clear, arrival < 4 m),
  and `MacWaypointFile` — the pinned per-account persistence
  (`~/Library/Application Support/Linkpoint/Waypoints/
  <account>/waypoint-v1.json`, versioned JSON, atomic write,
  fail-safe parse).
- `Linkpoint/MinimapSessionAdapter.swift` (new) — the
  per-session adapter: owns the waypoint store + zoom +
  derived marker snapshot; feeds are plain-Swift seams
  (`MacMinimapFeed`: self position, region, nearby, pings,
  party-elsewhere names); refresh on events + 1 s poll
  (`refreshTick`: ping expiry, arrival, edge labels);
  party gating `rightsHas 3 → located` (party kind wins
  over friend); ROTATE always disabled with the honest line;
  no teleport call anywhere (code-verified); map-tap /
  full-map-tap / chat-link / promoted-ping set paths.
- `Linkpoint/MinimapView.swift` (new) — the resizable
  minimap window (SwiftUI `Canvas`: vector background,
  shapes per kind, bearing lines, edge triangles +
  distance labels, altitude marks, marker list with
  keyboard selection), zoom picker, disabled ROTATE toggle
  + honest line, WAYPOINT row + CLEAR WAYPOINT (no
  TELEPORT button — it does not exist until the verb
  lands), status line, 1 s poll timer, Escape to close;
  plus `MinimapMarkersSectionView` (the text-mode MARKERS
  section, §10).
- Wiring: `LinkpointApp.swift` (minimap adapter at app
  level, `WindowGroup(id: "minimap")`, Window-menu Minimap
  Ctrl+⌘+N, `setAccount` on login change, adapter passed
  to SessionView + TextModeView), `SessionView.swift`
  (Minimap button + logout reset),
  `TextModeView.swift` (optional adapter param + MARKERS
  section after "Nearby objects"), pbxproj (3 new files in
  Sources + group).
- `docs/MINIMAP-MACOS.md` (new) — the parity spec
  (§§0–17, macOS decisions D-U79-M1–M8, corrections
  K-U79-M1–M3, gaps G-U79-M1–M4).

## Verification (actually run)

- Vectors `cycle44-macos-u79-vectors.py` 102/102 (script at
  `~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/`):
  T1–T7 carried survey vectors, T8–T16 shell vectors,
  direction words, region bearing/distance, tap inverse,
  waypoint-file round-trip + fail-safe parse, sanitiser,
  source-level checks (no `teleport(` call in the minimap
  files, no `lp_` name minted, ROTATE disabled, party
  gating, 1 s poll wiring).
- Swift: all 81 files brace/paren/bracket-balanced by a
  proper scanner (`/tmp/swift_scan.py` — strings with
  interpolation + comments + `#""#` raw strings handled;
  the naive first pass flagged `Diagnostics.swift` on a
  raw-string `]`; the fixed scanner clears it).
- pbxproj structurally checked: 185 unique ids; Sources
  phase 81 == disk 81; all three new files in Sources +
  group.
- Base pins re-read live at base-seed HEAD `9ab9dd4`
  (Messages/MapTiles/ViewerSession/Models lines as in the
  spec §0); zero waypoint/marker/ping/beacon types in
  `commonMain`. Base-seed untouched.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP
  404 = grid listening). No live-socket MockGrid tests; no
  live login leg (the live leg belongs to the session cycle
  once `ViewerSession.connect` is wired).
- Disk 52 GB at start and end (below the 55 GB floor;
  source-only, no downloads).

## Honest limits (not faked)

- No Xcode compile here — Apple proof pending (first Xcode
  build). FIRST XCODE BUILD items: framework module name,
  the session-cycle feed points (`refresh(feed:)`, the
  chat-link resolved-values seam), the MAP-tab tile fetch.
- No live session yet in the macOS shell: the adapter's
  feeds are seams; the window reads "Not connected" until
  the session cycle attaches the live `ViewerSession`.
- No U-75 ping surface and no U-78 party surface in the
  macOS shell yet — ping pins, promote-to-waypoint, party
  snapshot, and the share action are seams (G-U79-M1–M2).
- No MAP tab yet — the minimap window is the M2 host
  (D-U79-M1); tile fetch lands with the MAP tab (G-U79-8,
  D-U79-M4).
- No SLURL resolver yet in the macOS shell — the chat-link
  path takes resolved values (G-U79-M3).
- M3 specified-not-built: ROTATE + self arrow/wedge +
  beacon + corner overlay (no verified heading source).
- TELEPORT TO WAYPOINT does not exist (no direct-handle
  verb — G-U79-9); double-click sets the waypoint only.
- The waypoint file is the shell's proposed persistence
  (O353.5/G-U79-4 — the claim decides; session-only is the
  fallback).

## Lock / push notes

- Shared Apple STATE.md: session 402 COMPLETE ~19:05 CST
  (verify-only), session 404 landed 19:30–19:50 CST — no
  loop session in flight at this leg's start. The shared
  STATE.md was NOT edited by this leg (per the brief —
  avoids an append race with the iOS leg); this record is
  the cycle's macOS account.
- Apple loop session 404 landed on linkpoint-mac main at
  remote `4e661385c` DURING this leg (docs-only F391.3/
  F391.4 close, local `67a7712`). This leg's parent is that
  head: remote head re-read fresh before pushing, remote
  tree `006b2528` == local HEAD tree — no push race,
  nothing reverted. (The brief's `54f84e2b` was the head at
  cycle start; session 404 moved it mid-leg.)
- Tracking entry logged on goal_a00b6e7ea298; run note in
  `~/memory/2026-12-01.md`.

## Next macOS chunk

The session cycle's feed wiring (`refresh(feed:)` from the
live `ViewerSession`'s `nearby` / region flows + the U-75
ping feed + the U-78 party snapshot once those land), then
the MAP tab (tile fetch, full-map canvas, minimap strip
docking), then M3 (heading + ROTATE + arrow/wedge + beacon
+ corner overlay).
