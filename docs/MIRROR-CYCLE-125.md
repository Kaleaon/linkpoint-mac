# Mirror cycle 125 — macOS — O2 docked session window

Cycle 125, 2026-12-04 ~02:50–03:30 CST. Target: the O2 docked
session window, LANDED on linkpoint-pc remote main `ee11e998`
("O2 docked session window — Swing adapter over the O1 layout
model + SelfTest vectors V-O2-1..V-O2-12", committed
2026-12-04T07:54:29Z, parent `2a4d10c`, tree `52115e43…`) — the
newest trunk landing, the cycle-124 close's next target
candidate.

State on arrival: local HEAD `417f671` (tree `7cb8fb4d…` ==
remote `a7bfe114`'s tree — the remote head re-read fresh at
cycle start via the fixed-name `heads.py`; the local pc-seed
tree is at exactly `eb41fed`, the local original of the remote
`ee11e998`). All four O2 files were read from pc-seed at
`eb41fed` and their blobs verified byte-identical against the
remote tree at `ee11e998`: `PcDockedWindow.kt`
`ffe637a5…`, `PcLayoutModel.kt` `bd5a5260…`, `SelfTest.kt`
`cf102ba2…`, `AppConfig.kt` `324331ed…`. Refs saved in
`hidden_files/c125-macos/`.

## 1. O2 docked session window adapter — LANDED

- `Linkpoint/DockedSessionWindow.swift` (new) — the adapter:
  `MacDockedSessionStore` (one `MacLayoutState` + the
  floating-window sets + chat mode + per-account
  `layout.properties` persistence; transitions open/close/
  float/dock/raise/Zen/pack-switch; `syncFloatingWindows` on
  every transition; the V-O2-11 raise re-read), the
  `MacDockedSessionRootView` docked root (BASE + side-dock
  VStacks + bottom Chat + minimap corner + MORE · LEGACY
  `TabView` + Zen button; drives the `docked-floating`
  WindowGroup scene from `floatingIds`),
  `MacDockedChatPanelView` (segmented LOCAL/IM/GROUP picker +
  GROUP chip + GROUPS raise), `MacDockedFloatingPanelView`
  (one window per panel id, Close-to-HIDDEN, `onDisappear`
  tells a user close from a store dismissal),
  `MacDockedPanelPlaceholderView` (the honest "not available"
  label), and `MacDockedLayoutProperties` (sorted `key=value`
  persistence; fail-open; only a malformed `\u` escape fails
  the whole file).
- `Linkpoint/LayoutModel.swift` — the O2 model fix: the
  float-rect open gate in `fromProperties` (`if open &&
  slotOk == .floating`, V-O2-9) + header note. One line; the
  AL vectors are unaffected (no AL case loads a closed
  floating-def panel with float keys).
- `Linkpoint/MacTheme.swift` — the flag:
  `MacAppearanceSettings.dockedLayoutEnabled` (`Bool = false`,
  per-account appearance JSON) + `setDockedLayoutEnabled(_:)`.
  A missing key in an older file decodes to false.
- `Linkpoint/AppearanceSettings.swift` — the Settings
  Appearance pane gains the "Docked layout (experimental)"
  toggle + footer (takes effect at next login).
- `Linkpoint/LinkpointApp.swift` — the app-level
  `dockedLayoutStore` (`@StateObject`, account follows the
  login), the `WindowGroup(id: "docked-floating", for:
  String.self)` scene, and `dockedStore:` passed to
  `SessionView`.
- `Linkpoint/SessionView.swift` — the session-window hook: the
  flag is captured once at build time (`dockedLayoutAtBuild`);
  flag-on shows the docked root with the `dockedPanelContent`
  provider (Map → `MinimapView`, Teleport →
  `TeleportProgressView`, everything else nil → placeholder);
  flag-off shows the untouched scaffold; Log Out disposes the
  floating windows (D-O2-8).
- `docs/O2-DOCKED-SESSION-WINDOW-MACOS.md` (new) — parity spec:
  Windows surface table, decisions D125-O2-1..16, vectors
  V-O2-1..12 mapped, findings F125-1..8, open items O-O2-1..8.
- `docs/MIRROR-CYCLE-125.md` (this record).
- pbxproj claim `...127` (DockedSessionWindow.swift), exactly 5
  mentions; `...128` still free; Sources 198 == Swift files on
  disk 198.
- README Status entry (O2 docked session window landing).

Not mirrored this cycle (recorded, not dropped): the
floating-window frame from the float rect (AppKit follow-up,
O-O2-2); the pack-switch re-geometry wiring (O-O2-3); the
dock-width variants of the Groups / Camera / Inventory window
views and the local-chat view (O-O2-4); the quit-time dispose
vs close divergence (O-O2-6). The stranded cycle-88 record
commit `c40ef47` was NOT touched and its recovery was NOT
attempted (needs Joe's go-ahead). The shared Apple STATE.md
was NOT edited (the iOS leg owns it this cycle).

## 2. Verification (actually run)

- **Part AN vectors: 35/36 GREEN** (combined AL+AN slice: 71
  passed, 2 failed) — appended to
  `cycle74-macos-vectors.py` as a new trailing script
  section (trunk pins against the `c125-macos` refs, Python
  mirrors of the V-O2 goldens + the floating-window state
  machine, Swift surface pins, balance + pbxproj pins, docs
  pins, and the OpenSim leg). Run by range like the AL slice
  (the file's plain run stops after Parts A–J; the AN driver
  execs the preamble + `_strip_swift` + the AL slice with its
  exit neutralized + AN, so the AL regression pins run too).
  The one AN failure is AN4m (the record pinning the pushed
  remote sha) — it passes on the re-run after the fill commit.
  The other combined failure is AL4c, a STALE cycle-122 pin:
  it asserts `...125` is free, but cycle 123 claimed `...125`
  for GamepadMapping.swift; the pin was left untouched.
- **Vector-found fix (F125-9):** the first V-O2-4 run caught
  `chat.im` leaking into the legacy strip — the non-registry
  fallback in `legacyStripIds` did not exclude migrated ids,
  so the strip held 16 tabs instead of 15. Fixed in
  DockedSessionWindow.swift (fallback now also excludes
  `migratedPanelIds`) and mirrored in the `_an_legacy_ids`
  helper; V-O2-4 now pins exactly the 15 ids in order.
  The vectors also caught two of my own pin errors (the
  Settings checkbox label lives in Main.kt, not AppConfig.kt;
  the O2 gate demo belongs on the garbage map, where a
  floating-def panel's slot falls back to floating while open
  stays false — the Kotlin O2 comment's case) and one
  comment-only `JTabbedPane` mention that the V-O2-2 check now
  reads through the comment-stripping scanner. All three fixed
  in the vectors file; Main.kt snapshotted into `c125-macos`
  (blob `1a194f49…`) for the label pin.
- **Swift balance check** (the vectors file's proper scanner,
  run standalone over the touched Swift files):
  DockedSessionWindow.swift braces/parens/brackets zero;
  LayoutModel.swift zero; MacTheme.swift zero;
  AppearanceSettings.swift zero; LinkpointApp.swift zero;
  SessionView.swift zero. No `#if`/`#endif` in the new file.
- **pbxproj referential validation:** `...127` exactly 5
  mentions, `...128` free, Sources count 198 == Swift files
  on disk 198.
- **OpenSim leg:** grid answering HTTP 404 on 127.0.0.1:9000.
- **No Xcode compile — Apple proof pending.** No live leg
  claimed.
- **Disk:** 53 GB free — BELOW the 55 GB floor (source-only,
  no downloads; already reported — do not re-report).

## 3. Push

- Parent: local `417f671` (remote `a7bfe114`, tree
  `7cb8fb4d…` == local parent tree — re-read fresh
  immediately before pushing).
- Code commit: local `38fd2dbbd346910db2c5f1078a4a167080f61c36`,
  remote `74c83877be5cb8d96b9c2c1b067548016aa03584` (tree
  `7cc8bdbe…` == local code tree; remote head + tree re-read
  fresh after the PATCH). This fill commit records the
  remote sha (same pattern as cycle 123).

## Open items

- O-O2-1: first Xcode build (module name, export shapes).
- O-O2-2: floating window frame from the float rect (AppKit).
- O-O2-3: pack switch re-geometry wiring.
- O-O2-4: dock-width variants + local-chat view (O4 order).
- O-O2-5: live leg (real session + docked window on Joe's Mac).
- O-O2-6: quit-time dispose vs close.
- O-O2-7: O4 migration of the strip panel by panel.
- O-O2-8: O-O1-2 view wiring continues (the docked root is the
  host now; the remaining wiring is the per-panel views).
- macOS cycle-88 record `c40ef47` still stranded locally,
  recovery conditional on Joe's go-ahead.
