# Mirror cycle 145 — macOS record (O4 panel migrations + PANELS launcher, slice 7)

Target: linkpoint-pc remote main `be19cf5b` (local twin
`c257520` in `~/workspace/linkpoint-repos-work/pc-seed` —
READ-ONLY reference), "Modernization pass 2: O7-a slice 1",
slice 7 — the LAST slice of the bundle (slices 1–6 mirrored
in cycles 138–144). Spec: `docs/O4-PANELS-LAUNCHER-MACOS.md`
(decisions D145-1..6, vectors V-P145-1..8, findings F145-1..4,
open items O145-1..4). Vectors: R54 in the Apple goal
`hidden_files/vectors.py`.

## Lock + environment

- Lock: the shared Apple STATE.md's last marker is Session
  621 COMPLETE ~18:57 CST — the lock did not apply; no
  20-min Apple loop session in flight at cycle start.
  mac-seed was clean at cycle-144 close except the known
  untracked old `MIRROR-CYCLE-*.md` docs. Per the brief,
  the shared Apple STATE.md was NOT edited (the iOS leg
  owns that edit to avoid an append race) — this record
  doc is the cycle record instead. Base-seed untouched
  (U-67 in flight; no WORK-QUEUE claim). No downloads.
- Remote mac head entering the work: `6a7b5373` (tree
  `842c7225`), re-read fresh via the fixed-name `heads.py`
  at cycle start; local HEAD `b279b88` tree `842c7225` ==
  remote head tree. Disk 62 GB free — above the 55 GB
  floor. OpenSim up (HTTP 404 probe on 127.0.0.1:9000).
- No Xcode compile here — Apple proof pending (O145-1).

## What landed (macOS parameters throughout)

**LANDED — the O4 pass-2 migrations + PANELS launcher:**

- `migratedPanelIds` gains the 14 pass-2 panels (profile,
  groups, transactions, search, inventory, mute_list,
  area_search, blacklist, animation_override, poser,
  photo_tools, material_editor, automation, text_mode),
  in the pc's order — still the ONE source for the legacy
  strip + the launcher (D145-1). The strip now holds
  exactly `asset_upload`; the other 14 left it.
- `panelLauncherEntries()` — every migrated panel the
  provider serves, registry order, bridge extras last
  (`chat.im` only, in O2 tab order): 24 entries with the
  default provider (D145-2). `isLauncherOpen` /
  `launcherTitle` ("Close \<title\>" / title, "Messages"
  for `chat.im`) / `togglePanelFromLauncher` (open closes,
  closed raises; `chat.im` toggles IM mode).
- `MacDockedPanelHome.launcher` + the `homeFor` arm
  (D145-3): a closed migrated panel whose default slot is
  NOT floating and which is NOT in the strip has its home
  in the launcher. Floating-default migrated panels keep
  `.floating`; closed groups / inventory / friends / radar
  move from `.nowhere` to `.launcher`.
- The launcher surface (D145-4): a header-row
  `Menu("Panels")` in the docked root's `headerControls`
  + a menu-bar `CommandMenu("Panels")` in `LinkpointApp`
  (reads the app's `dockedLayoutStore` directly, gated on
  a live session). Both built live from
  `panelLauncherEntries()` + `launcherTitle(for:)`; no
  per-panel chord (24 entries, no chord space — the pc
  has none either). Not a Swing JButton copy, not an iOS
  copy.
- `mute_list` defaults to FLOATING in `LayoutModel.swift`
  (D145-5) — the pc's `PcLayoutModel.kt:188` change,
  comment carried verbatim.
- Guarded-builder once-only, translated (D145-6): the
  store's `panelView` consults the provider once per id
  per provider; a nil answer is cached as the honest
  placeholder (`placeholderIds`, cleared when the provider
  is replaced). The root view's `panelView` delegates to
  the store's, so the cache covers the render path. Safe
  because the host provider is a pure switch on id.

## Files changed this cycle

- `Linkpoint/LayoutModel.swift` — `mute_list` default
  FLOATING.
- `Linkpoint/DockedSessionWindow.swift` — migrated set,
  `.launcher` home + arm, launcher methods, once-only
  cache, header Panels menu, root `panelView` delegation.
- `Linkpoint/LinkpointApp.swift` — menu-bar Panels menu.
- `docs/O4-PANELS-LAUNCHER-MACOS.md` (new) — parity spec
  (D145-1..6, V-P145-1..8, F145-1..4, O145-1..4).
- `docs/MIRROR-CYCLE-145.md` (new) — this record doc.
- `README.md` — cycle-145 status line + strip-of-15
  corrected to strip-of-1.
- `~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/vectors.py`
  (outside the repo) — R54 tree + R54L landed + dispatch
  + summary label. Shared file: the parallel cycle-145
  iOS leg owns R54i in the same file (its functions
  intact, no name collided; F144.2 pattern).

No new Swift file, no pbxproj change (next claim stays
`0x132`). O144-1 (pbxproj `...12E` collision) untouched.

## Verification

- R54 tree-mode run: **24/0/0** (targeted re-run after
  three fixes to the R54 function itself — the `o2TabIds`
  anchor containing a `]`, the `JButton(` comment pin, the
  O7 scope-guard counts, the meta-count; the fixes touch
  only the vectors, not the tree). Full suite at the same
  run: 2611 passed / 30 failed / 2 pending — of the 30,
  6 were the R54 failures above (fixed, re-verified
  24/0/0), 1 is R54iT.specDoc (the iOS leg's own check,
  its to fix), and the remaining 23 are the iOS-tree
  in-flight noise (R3/R4/R43/R45T/R47T — the parallel iOS
  leg's cycle-145 work in `~/workspace/linkpoint-apple`,
  same pattern as cycle 144); zero macOS failures outside
  R54; R51 + R52 still green.
- Swift balance clean on all three touched Swift files
  (fixed scanner, depth 0) — via R54.
- OpenSim probe: HTTP 404 (grid listening,
  127.0.0.1:9000).
- Disk: 62 GB free — above the 55 GB floor. No downloads.
- No Xcode compile — Apple proof pending (O145-1).
- No live session — no live login claimed.

## Apple proof pending (first Xcode build items)

- Module: the `Linkpoint` app target (SwiftUI + AppKit).
  New symbols: `MacDockedPanelHome.launcher`,
  `MacDockedSessionStore.panelLauncherEntries()` /
  `isLauncherOpen(_:)` / `launcherTitle(for:)` /
  `togglePanelFromLauncher(_:)`, the store's
  `placeholderIds` + `didSet` on `panelContent`.
- Export shapes: none new outside the module — all new
  members are on the store / in-module views.
- First-build watch items: `Menu` in `headerControls`
  with a `ForEach` over the store; `CommandMenu` +
  `ForEach` over `dockedLayoutStore` in `LinkpointApp`
  (the `@StateObject` read inside `.commands`); the
  `didSet` on the store's `panelContent` firing from the
  root view's `onAppear`; the root view's `panelView`
  delegating to `store.panelView(id)` (MainActor store
  from a view body).

## Push verification (filled after push)

- Remote head re-read immediately before pushing:
  `6a7b5373a2cf6331168208a8742ac4b493fd4705`, tree
  `842c7225b55e400827a3367c37de6aa3d00e0c37` — identical to
  the cycle-start pin; local parent tree == remote head
  tree, so the gate held. Local code commit `14523a6`
  recreated remotely as
  `a2307ae798c514fe3a6a297a510a8deed5c2a891`
  (tree `caef565d21fcc6af971533bded4aa9248763d7b7` ==
  local tree; parent `6a7b5373`); ref PATCHed, read back:
  remote main `a2307ae7`.
- Code commit sha: `a2307ae798c514fe3a6a297a510a8deed5c2a891`
  (local twin `14523a65edeceb249b01f8ff52b58ebf972b6416`,
  tree `caef565d21fcc6af971533bded4aa9248763d7b7`).
- Record commit sha: `997e4f0194a6dac49f16306dc33e7969b3b7f000`
  (local twin `e385f861111ad20b632aa19e1331dad40da0ecd8`,
  tree `cd869ae2f534988d04c69c77aa6720e9ab53c0b7`,
  parent `a2307ae7`).
- Fill commit sha: this commit (below).
