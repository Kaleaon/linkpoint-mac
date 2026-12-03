# Mirror cycle 81 — macOS: PR #7 + 1440e2c4 enforcement trio

**Target:** Android PR #7 (merge `ccfab4bf`, "Fix map tile grid
semantics, radar spatial summary, and logo 200% font scaling &
reduced motion") + the 1440e2c4 trio (commit `1440e2c4`, "Theme
compliance for Dec features"), both from Linkpoint-Android main.
**Result: LANDED** — remote `f0e68271` (local `95499dd`, tree
`ff9d711b`, parent `9a612060` re-read fresh before pushing; remote
head + tree re-verified after pushing). The record commit below
fills in this sha. The cycle-80 deferred delta is closed: status
tokens now hold ≥3.0:1 against surf2, and the matched on-colour
rule lands with the builder.

## What landed here (code commit)

- `Linkpoint/MacMapRadarLogoAccessibility.swift` (NEW, F3) —
  pure models + the logo lockup view:
  - `MacMapGridAccessibility`: 5x5 region grid, `formatMapGridDescription`
    (exact Android strings), `tilesAround`, `tileLabel` ("YOU —
    current region <name>" / "Region <x>, <y>"), `moveFocus`
    (arrow keys, clamped at the edges), `centerBadgeLabel = "YOU"`.
  - `MacRadarAccessibility`: 8-point `compassBearing` (same math),
    `summarizeRadar` (exact Android strings). Honest difference:
    Android prefers the avatar's stored `distance`; macOS stores
    no per-avatar distance, so the summary always computes the 3D
    distance from positions — the 3-avatar case therefore reads
    "nearest 11 meters North-East" on macOS vs Android's 12 (stored
    12.1). All other pinned cases match Android exactly.
  - `MacCrystalDefaults` + `MacReducedMotion`: the reduced-motion
    gate (`NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`,
    live) and the crystal static frame (convergence 1.0) with the
    three content descriptions.
  - `MacLinkpointLogoSpec`: `lockupFontSizes` (width-derived, never
    divided by any font scale), `scaledTextPx` (linear, doubles at
    200%), `resolveContentDescription` (Full upgrades to
    "Linkpoint, SecondLife Communicator"), `resolveLockupTextColours`
    (4.5:1 vs bg + surf).
  - `MacLinkpointLogoLockupView`: the Full lockup as composable Text
    nodes, wrapping never clipping, wired into `LoginView` above the
    grid picker.
- `Linkpoint/MacTheme.swift` — the 1440e2c4 trio: `statusToken`
  helper (enforce vs bg + surf, then vs surf2) for ok/warn/info/badge;
  `MacResolvedTheme.onColorFor(accent:)` (if-chain — a `switch` over
  an `Equatable` struct would bind, not compare); header note
  updated from the cycle-80 deferral to the landing. No palette
  token values changed.
- `Linkpoint/MinimapSessionAdapter.swift` — public `regionName` /
  `regionHandle` (from the last feed) + `radarSummary` (live).
- `Linkpoint/MinimapView.swift` — canvas is one VoiceOver stop with
  the grid summary; centre self marker gains the reticle ring +
  four ticks (Android's `map_center_reticle`, halo white / ink
  yellow); a real 5x5 region-grid section (25 focusable tile
  buttons, arrow keys move focus, Return/click selects to announce
  — never sets a waypoint); the radar summary line above the marker
  list and in the text-mode MARKERS section.
- `Linkpoint/LoginView.swift` — the lockup section at the top of
  the login form.
- `Linkpoint.xcodeproj/project.pbxproj` — F3 ids for the new file
  (buildFile + fileRef + group child + Sources); live max is now
  `...F3`, next claim block from `...F4`.
- No new files besides the one above; no base-seed touch; no iOS code.

## What was deliberately NOT landed (open items)

- **O81.1 — crystal mark + teleport hero not drawn.** There is no
  CrystalGeometry port on macOS, so the crystal mark
  (`LinkpointCrystal`), the loader (`CrystalLoader`), and the
  teleport hero (`TeleportCrystalHero`) have no view yet. Their
  pure spec (`MacCrystalDefaults`, reduced-motion gate, content
  descriptions) lands here so the views cannot be built without
  it; the TeleportProgressView panel itself has no animation to
  gate (it is static `ProgressView` + text). A future cycle ports
  the geometry or records the mark as a design asset.
- **O81.2 — `onColorFor` has no call sites yet.** macOS has no
  ThemedToolChrome port; the rule lands on the resolved theme so
  the chrome cannot be built without it. Call sites arrive with
  the HUD-chip / tool-panel chrome.
- **O81.3 — the marker-list rows are not Role.Button.** Android
  PR #7 adds `role = Role.Button` to the clickable resident rows;
  the macOS marker list rows are selection-only (no IM action on
  the row), so there is no button role to add. If row actions land,
  the role lands with them.

## Verification (cycle-81 vectors, fixed file)

`hidden_files/cycle74-macos-vectors.py` (Apple goal) — **12742
passed, 0 failed**, run against Android `ccfab4bf` blobs fetched
via the GitHub API (MapRadarLogoAccessibilityTest.kt, MapScreen.kt,
PeopleScreens.kt) and the cycle-80 theme blobs
(`/tmp/c80-ref/android/`):

- Parts A–C: 30×8 catalogue + WCAG matrix, unchanged (builder now
  carries statusToken — C25–C30 still pass).
- Part D / V4 (NEW enforcement): status vs surfaceContainerHigh
  0/240 below 2.95 for every token (cycle 80 measured ok 94/240,
  warn 31/240, info 24/240, badge 102/240 — all closed); chip
  90%-alpha pairings, translucent-surface text, void accents; raw
  aero pri vs bg 2.11 / solarpunk pri vs bg 2.49 stand.
- Part I (NEW): map-grid strings / tiles / focus movement /
  compass bearings (all 8 + 4 boundary cases) / radar summaries
  (empty, nearest, singular, overhead, unknown-self) / logo font
  sizes + 200% linearity + description resolution + lockup
  contrast across all 240 combinations / reduced-motion gates /
  view wiring / pbxproj F3 / brace-paren-bracket balance over the
  5 touched Swift files.
- Part G: OpenSim probe HTTP 404 (grid listening on 127.0.0.1:9000).
- Part H [c79]: unchanged, still passing.

## Honest limits

- No Xcode compile, no Mac run — Apple proof pending (first-build
  pins stand). The landing is source-verified only, like every
  macOS mirror landing before it.
- No live map/radar/logo leg (no device; the minimap has never
  been opened on a Mac; the login lockup has never been seen).
- Disk 53 GB, below the 55 GB floor — source-only work, no downloads.
- The pre-existing untracked `docs/MIRROR-CYCLE-*.md` files in
  mac-seed (38, 40, 41, 49, 65, 68, 79) are not this leg's; left
  alone.
