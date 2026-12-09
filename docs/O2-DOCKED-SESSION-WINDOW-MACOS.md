# O2 docked session window — macOS parity spec

- **Mirror cycle:** 125 (macOS leg) + 126 (O-O2-2/3/4)
- **Date:** 2026-12-04 ~02:50–03:30 CST (125); ~03:45–04:30 CST (126)
- **Status:** LANDED — `Linkpoint/DockedSessionWindow.swift`
  (`MacDockedSessionStore`, `MacDockedSessionRootView`,
  `MacDockedChatPanelView`, `MacDockedFloatingPanelView`,
  `MacDockedPanelPlaceholderView`, `MacDockedLayoutProperties`),
  pbxproj claim `...127`, vectors Part AN in
  `cycle74-macos-vectors.py`. Cycle 126 LANDED O-O2-2 (floating
  frame via `MacFloatingWindowFrameView`), O-O2-3 (pack-switch
  re-geometry wiring), O-O2-4 (dock-width variants pinned +
  local-chat view in `Linkpoint/DockedLocalChatView.swift`,
  pbxproj claim `...128`, vectors Part AO).
- **Source (read-only):** `PcDockedWindow.kt` at linkpoint-pc remote
  main `ee11e998` (local `eb41fed`, committed 07:54:29 UTC Dec 4;
  blob `ffe637a5593286d0fe23cb833443954f3f8ff530`, verified
  byte-identical against the API) + `PcLayoutModel.kt` at the same
  commit (blob `bd5a5260632a29d5bdab96aefa2c4a0edf2f597e`) +
  `SelfTest.kt` `runO2DockedWindowChecks` (V-O2-1..V-O2-12) at the
  same commit (blob `cf102ba2abb7481ad9d2ad9507537da49344fdc9`) +
  `AppConfig.kt` at the same commit (blob
  `324331ed2a158e1fa99e68ae35937537bf4ffec5`). The O2 migration spec
  (`o2-session-window-migration-spec.md`, Windows goal
  `hidden_files/`, Session 352) governs the decisions D-O2-1..
  D-O2-12 cited below. Refs snapshotted in the Apple goal
  `hidden_files/c125-macos/` (`PcDockedWindow.kt`,
  `PcLayoutModel.kt`, `SelfTest.kt`, `AppConfig.kt`). The local
  pc-seed tree is at exactly `eb41fed` (remote `ee11e998`, tree
  `52115e43…` both sides).
- **No Xcode compile on this VM — Apple proof pending**, as for every
  macOS leg. Verified by the Part AN vectors (Python mirrors of the
  V-O2 goldens + the floating-window state machine + Swift surface
  pins + balance + pbxproj pins) and the local OpenSim leg.

## 1. What O2 is (Windows behaviour, translated — not copied)

A SwiftUI adapter over the cycle-122 O1 piece: the session
window's docked (docked-panels) shape behind a flag, instead of
the diagnostics scaffold. The adapter never constructs panels —
the session host hands it a provider (`id -> AnyView?`) and the
adapter only decides CONTAINERS: which panel lives in which dock,
which floats in its own window, which sits in the MORE · LEGACY
strip. Every gesture is a model transition; the model is the only
source of dock truth (D-O2-11).

macOS parameters that change the translation (DIFFERENT PARAMETERS
RULE) — decisions D125-O2-1..D125-O2-16:

- **D125-O2-1 flag.** `MacAppearanceSettings.dockedLayoutEnabled`
  (`Bool = false`, per-account appearance JSON) is the macOS home
  of the Windows `AppConfig.dockedLayoutEnabled` (key
  `layout.docked.enabled`). Default OFF (scope §9 safety rule).
  Read once, at session-window build time (`SessionView` captures
  it in `dockedLayoutAtBuild` on first appear); toggling takes
  effect at the next login, never mid-session (D-O2-1/D-O2-2).
  A missing key in an older appearance file decodes to false.
- **D125-O2-2 two builders, zero live swaps.** `SessionView` shows
  the scaffold (flag off) or the docked root (flag on), decided
  once per session-window build; no live container swap. A
  mid-session pack switch re-geometries the docked root in place
  (via `store.applyPack`, wired from the appearance `onChange`
  in cycle 126 — O-O2-3 landed, D126-O2-5), never converts a
  scaffold into a docked root.
- **D125-O2-3 container swap, not a panel rewrite.** The adapter
  hosts the shell's existing window views as-is (`MinimapView`,
  `TeleportProgressView`); panels with no embeddable view yet show
  the honest placeholder (D-O2-9) until O4 migrates them. No
  panel's internals are rewritten in O2.
- **D125-O2-4 legacy strip.** A SwiftUI `TabView` ("MORE · LEGACY")
  in the RIGHT stack, fixed 240-point band, with the RIGHT panels
  scaled into what is left (the Windows `JTabbedPane` +
  `STRIP_HEIGHT_DP` 240, translated). 15 ids: groups, mute_list,
  inventory, profile, transactions, search, area_search,
  blacklist, animation_override, poser, photo_tools,
  material_editor, automation, text_mode (registry order) +
  asset_upload (bridge extra, no registry entry). It shrinks panel
  by panel as O4 lands and disappears with the last panel.
  Nothing is ever hidden by the migration.
- **D125-O2-5 migration set.** Chat (BOTTOM, with IM mode),
  Friends (LEFT), Radar (RIGHT) migrate in O2; Map renders in the
  corner; Offers / Settings / Camera / Voice float. The docks
  render for all of them — where the shell has no view yet, the
  dock shows the honest placeholder, not a faked panel.
- **D125-O2-6 3D guard.** The BASE shows the honest "could not
  start" note while the Filament world view is unbuilt (the
  Windows M5.1 fallback wording, without the invented log path —
  the shell has no `linkpoint-pc.log` equivalent yet). The 3D view
  is never a tab in docked mode and never a panel in the registry.
- **D125-O2-7 chrome.** The session window has no Windows-style
  header/status line to preserve — the scaffold's Log Out row stays
  in the flag-off path. The docked root carries its own Zen button
  (top-right, 48-point hit target, Ctrl+Cmd+Z). The adapter never
  touches frame chrome.
- **D125-O2-8 teardown.** Log Out calls
  `dockedStore.disposeFloatingWindows()`; `setAccount(nil)` does
  the same. No second teardown path, no skipped stop.
- **D125-O2-9 guarded builds.** Swift has no exceptions across the
  view-builder boundary, so unavailability is `nil` from the
  provider — never a throw — and the adapter shows the honest
  placeholder in the slot. The provider returns view VALUES, so
  there is no expensive construction to cache the way Kotlin
  caches components; the V-O2-10 drill becomes "nil yields the
  placeholder, the window still opens".
- **D125-O2-10 floating panels are separate windows.**
  `WindowGroup(id: "docked-floating", for: String.self)` — one
  window per panel id, never a dialog inside the session window.
  Close-to-HIDDEN: `knownFloatingIds` is the handle map (every
  panel that has ever had a window, kept hidden-but-alive after
  close); reopening re-shows the SAME window value at its saved
  rect. `storeDismissedIds` marks store-driven dismissals (Zen,
  dispose, dock) so `onDisappear` knows a user close (red button)
  from a store close. The map is cleared only by
  `disposeFloatingWindows` at frame close. `WindowGroup` has no
  per-window frame API, so the model's float rect is kept as
  placement intent (persisted, clamped) and the window opens at
  the 480x360 default; exact frame placement is a
  first-Xcode-build AppKit follow-up (F125-6).
- **D125-O2-11 model is the only truth.** The store renders
  `MacLayoutState` and reports gestures as model transitions.
  `syncFloatingWindows` (the `syncDialogVisibility` mirror) runs
  on every transition: a floating window is live exactly when its
  panel is open, floating, and Zen is off. Known handles are
  re-shown here too.
- **D125-O2-12 flag-off path stays maintained.** The scaffold is
  untouched and exercised by default (flag defaults off). Removal
  of the scaffold is a Joe decision, never an O2 side effect.
- **D125-O2-13 Zen.** The Zen button toggles the model flag; the
  windows follow through `syncFloatingWindows` — no separate
  Zen-hidden set is needed, because `knownFloatingIds` IS the
  memory (F125-5). The system menu bar stays (D122-O1-4).
- **D125-O2-14 persistence.** Per-account `layout.properties`
  under `Application Support/Linkpoint/Layout/<account>/` (the O1
  §7 schema, byte-identical keys). Fail-open on garbage/corrupt
  files (V-O2-9). The writer emits sorted `key=value` lines and
  no escapes; the reader fails the whole file only on a malformed
  `\u` escape (the Java `Properties.load` behaviour).
- **D125-O2-15 strip selection.** `raisePanel` on a strip panel
  selects it in the `TabView` (the Main.kt `legacyStripTabIndex`
  call site, folded into the store).
- **D125-O2-16 chat modes.** A segmented LOCAL / IM / GROUP
  `Picker` in the chat bar header (G-O2-7 implementation choice);
  GROUP is the chip + GROUPS raise button.

## 2. Base / Windows surface table

| Windows (`PcDockedSessionWindow`) | macOS (`MacDockedSessionStore` + views) | Notes |
|---|---|---|
| `dockedLayoutEnabled`, key `layout.docked.enabled`, default false | `MacAppearanceSettings.dockedLayoutEnabled`, JSON field, default false | D125-O2-1; missing key decodes false |
| `dockedRoot: JLayeredPane` (CENTER) | `MacDockedSessionRootView` (ZStack, viewport-sized) | BASE + docks + corner + Zen button |
| `panelBuilders: Map<String, () -> JComponent>` (lazy, guarded, cached) | `panelContent: (String) -> AnyView?` (+ `panelIds`) | D125-O2-9: nil, not a throw; view values, no cache needed |
| `floating: Map<String, DialogHandle>` (handle map) | `knownFloatingIds: Set<String>` + `floatingIds: Set<String>` | D125-O2-10; same handle = same WindowGroup value |
| `SwingDialogHandle` (owned non-modal JDialog) | `WindowGroup(id: "docked-floating", for: String.self)` + `MacDockedFloatingPanelView` | Separate desktop windows, macOS convention |
| `buildLegacyStrip(): JTabbedPane` ("MORE · LEGACY") | `legacyStripView` (`TabView`, "MORE · LEGACY", 240 pt band) | D125-O2-4; 15 ids |
| `buildChatPanel()` (CardLayout LOCAL/IM/GROUP) | `MacDockedChatPanelView` (segmented Picker + GROUP chip + GROUPS button) | D125-O2-16 |
| `renderSideDock` (BoxLayout stack) | `leftDockView` / `rightDockView` (VStack stacks) | G-O2-6: no draggable dividers either side |
| `renderMinimapCorner` (Map compact form, empty when Map open) | `minimapCornerView` (chrome rects' minimap rect, empty when Map open) | Same rule |
| `STRIP_HEIGHT_DP` 240 | `legacyStripHeightPt` 240 | Adapter choice, model untouched |
| `HEADER_STRIP_DP` 48 | `headerStripPt` 48 (= `MacLayoutModel.headerStripDp`) | |
| `transition(next)` (persist + sync + render) | `transition(_:)` (state + `syncFloatingWindows` + save) | D-O2-11 |
| `syncDialogVisibility()` | `syncFloatingWindows()` | Same rule, incl. known-handle re-show |
| `openPanel / closePanel / floatPanel / dockPanel / toggleZen` | Same names (Swift camelCase) | All model transitions |
| `raisePanel` (re-read after open — V-O2-11 fix) | Same, incl. the re-read + strip selection | D125-O2-15 |
| `openFloating / closeFloating / disposeFloatingDialogs` | `openFloating / closeFloating / disposeFloatingWindows` (+ `noteFloatingWindowDisappeared`) | D-O2-10; the disappear hook is the macOS `windowClosing` |
| `showChatMode(modeId)` | `showChatMode(_ mode: MacDockedChatMode)` | Opens Chat first, then shows the mode |
| `legacyStripTabIndex(id)` | `legacyStripIndex(_ id: String)` | Same -1 contract |
| `floatingCount() / floatingHandle(id)` | `floatingCount()` (= known handles) / `isFloatingOpen(_:)` | Same count contract |
| `loadLayoutState / saveLayoutState` (`linkpoint-layout.properties` next to the app) | `MacDockedLayoutProperties.load / save` (`Layout/<account>/layout.properties` under Application Support) | D125-O2-14; same key schema |
| `applyZenToFrame()` | Zen follows via `syncFloatingWindows` on every transition | No separate apply step needed (F125-5) |
| `LpViewport(880, 560)` initial size | `defaultViewport` 880x560 | Spec §4 first-run size |

## 3. Test vectors (V-O2-1..V-O2-12, mapped to macOS)

Reference viewport 1920x1080 points, pack `polished`, unless noted.
Part AN mirrors each vector in Python against the Swift surface
(the Windows SelfTest goldens are pinned as source text from the
fetched `SelfTest.kt`) + a Python mirror of the store's
floating-window state machine (which is pure set logic — the
SwiftUI scene calls are the only unmirrored part, and they are
pinned as surface text).

- **V-O2-1** flag default + round-trip: fresh
  `MacAppearanceSettings` has `dockedLayoutEnabled` false; JSON
  round-trips false and true; a missing key decodes false.
- **V-O2-2** flag-on root: `SessionView` switches on the
  build-time flag; the docked root is a ZStack holding the BASE
  + side docks + bottom chat + minimap corner, no tab strip
  anywhere in the session window. SUPERSEDED in part by
  mirror cycle 357 (D-MOUNT-1 / D-C357-4): the session
  window's root is now the dispatcher, whose WORLD arm is
  the docked root — the docked root itself still has no tab
  strip, but the session window now has the dispatcher's
  tab strip on legacy chromes and the shell's own tab UI
  on the four new packs. The flag-on root is the
  dispatcher; the docked-root call site is kept on one
  line in `SessionView` (the WORLD arm) so the AN pin
  keeps matching it.
- **V-O2-3** default-open set through the adapter: chat BOTTOM,
  friends LEFT, radar RIGHT, map in the minimap corner;
  unobstructed fraction still 0.558 (G-O1-2 carried — the spec
  §7 V-O2-3 text says ≥0.85, but the implementation asserts
  0.558; F125-2); Groups and Asset Upload live in the legacy
  strip.
- **V-O2-4** tab-count parity: all 25 O2 tab slots have exactly
  one home (BASE / dock / corner / chat mode / floating /
  legacy strip); the four floating panels have no window until
  floated (`knownFloatingIds` empty at build); the strip is
  exactly the 15 ids in order.
- **V-O2-5** 3D guard: a nil `world_3d` provider yields the honest
  fallback note ("could not start") as the BASE and the window
  still builds.
- **V-O2-6** close/reopen round-trip through the adapter: friends
  closes to HIDDEN and leaves the dock, reopen restores LEFT at
  320 points with the same provider content.
- **V-O2-7** floating windows: offers/settings/camera/voice each
  open exactly one window; close hides it (same window value,
  saved rect); reopen re-shows the same window value; no
  duplicates.
- **V-O2-8** Zen round-trip through the adapter: Zen ON leaves
  only the BASE in the root and hides floating windows; Zen OFF
  restores the exact pre-Zen state and re-shows them.
- **V-O2-9** persistence round-trip through the adapter's file: a
  non-trivial state (inventory open, teleport floating, friends
  closed) saves and reloads equal — INCLUDING the O2 float-rect
  open gate (a closed floating-def panel loads NO float rect, so
  the round-trip is exact); garbage keys and a bad unicode escape
  both load defaults (fail-open).
- **V-O2-10** guarded-builder drill (the M5.1 lesson,
  adapter-side): a nil inventory provider yields the honest
  placeholder in its strip slot, the window still opens.
- **V-O2-11** raise from closed opens the floating window (the
  raisePanel stale-state fix): a closed offers panel raises to a
  visible window on first raise, close hides it, re-raise
  re-shows the SAME window value.
- **V-O2-12** the whole vector set ran (count check).

## 4. Findings

- **F125-1 (the O2 model fix, carried into the macOS model).**
  The macOS O1 `fromProperties` carried the pre-O2 float-rect
  bug: a closed panel whose def floats loaded a centred rect the
  default state does not have, breaking the persistence
  round-trip (the V-O2-9 garbage case). The O2 gate (`if open &&
  slotOk == .floating`) fixes it — one line in
  `LayoutModel.swift`, pinned by the Swift source text and by the
  AN mirror (the O1 loader loads a centred rect for a closed
  floating panel; the O2 loader loads none, and the round-trip is
  exact). The AL vectors are unaffected (no AL case loads a
  closed floating-def panel with float keys).
- **F125-2 (spec §7 V-O2-3 vs the implementation).** The O2 spec
  says the default-open set measures `unobstructedFraction ≥
  0.85` at 1920x1080, but the landed `SelfTest` asserts 0.558
  (the G-O1-2 correction carried). The macOS mirror asserts
  0.558 via the AL V-O1-1 pin; nothing fudges the geometry.
- **F125-3 (spec §2 vs the implementation, splitters).** The spec
  proposes `JSplitPane` per side; the implementation uses plain
  `BoxLayout` stacks (G-O2-6 invoked at implementation time —
  dividers would fight the model math). macOS uses `VStack`
  stacks for the same reason, recorded the same way.
- **F125-4 (spec §3 vs the implementation, the strip).** The spec
  table says Notices/Teleport/Objects/Parcel/Cache/Diagnostics
  are NOT in the strip, but the code's `buildLegacyStrip`
  iterates the FULL registry — the `id !in panelBuilders`
  check is what actually excludes them. The macOS strip applies
  the same rule via `panelIds` (only the 25 served ids), so the
  same 15 ids land in the strip.
- **F125-5 (Zen needs no hidden set).** The Windows adapter hides
  dialogs by setting visibility from the model; the macOS store
  needs no separate Zen-hidden set, because `knownFloatingIds`
  IS the memory — `syncFloatingWindows` re-shows known handles
  on Zen OFF. Same observable, one less set.
- **F125-6 (no per-window frame API).** SwiftUI `WindowGroup`
  cannot position a window from the model's float rect. The rect
  is kept as placement intent (persisted, clamped) and the window
  opens at 480x360; exact frame placement is a first-Xcode-build
  AppKit follow-up (O-O2-2), not silently dropped. SUPERSEDED
  cycle 126: the AppKit applier (`MacFloatingWindowFrameView`)
  now frames each floating window from its float rect
  (D126-O2-1..D126-O2-4) — the `WindowGroup` still has no frame
  API, so the applier reaches the window through its own
  `NSView.window` instead.
- **F125-7 (nil, not throw).** Swift has no exceptions across the
  view-builder boundary, so the guarded-builder rule translates
  to a nil provider (D-O2-9). The placeholder wording matches
  the Windows fallback shape ("not available in this build").
- **F125-8 (BASE wording).** The BASE fallback says the world
  view "is not built yet" — it does not invent a log path (the
  shell has no `linkpoint-pc.log` equivalent yet).
- **F125-9 (strip leak, caught by the vectors).** The first
  `legacyStripIds` draft let the non-registry fallback append
  `chat.im`: it is not in `MacLayoutModel.registry`, it IS in
  `o2TabIds`, and the fallback only checked the registry — so
  the strip held 16 tabs including a "Messages" tab that belongs
  to the chat mode, not the strip. The fallback now also excludes
  `migratedPanelIds`, and the V-O2-4 vector pins the strip at
  exactly the 15 ids in order. `homeFor` was already correct
  (chat mode is checked before the strip), so only the strip
  list was wrong.

## 5. Open items

- **O-O2-1:** first Xcode build (module name, export shapes,
  `dismissWindow(id:value:)` overload, `WindowGroup(id:for:)`
  value form, `TabView` string-selection binding).
- **O-O2-2:** LANDED cycle 126 (floating frame via AppKit,
  D126-O2-1..D126-O2-4).
- **O-O2-3:** LANDED cycle 126 (appearance `onChange` →
  `store.applyPack`, D126-O2-5).
- **O-O2-4:** PARTLY LANDED cycle 126 — the dock-width variants
  are pinned + the local-chat view sits in the bottom chat dock
  (D126-O2-6..D126-O2-11). REMAINING: dock-width variants of the
  Groups / Camera / Inventory window views (O4 migration order:
  inventory first, per Phase 3); Friends / Radar / Voice /
  Offers / Settings views.
- **O-O2-5:** live leg (real session + docked window on Joe's Mac).
- **O-O2-6:** quit-time dispose vs close (the `WindowGroup`
  `onDisappear` currently closes to HIDDEN on quit; Windows
  disposes without a model change — D-O2-8 divergence, needs a
  quit hook).
- **O-O2-7:** O4 migration of the strip panel by panel (the strip
  disappears with the last panel).
- **O-O2-8:** O-O1-2 view wiring follow-up continues (the docked
  root IS the O-O1-2 host now; the remaining wiring is the
  per-panel views in O-O2-4).

## 6. Cycle 126 — O-O2-2 / O-O2-3 / O-O2-4

Trunk source of truth unchanged: pc remote `35962aa1`
(2026-12-04T09:01:48Z, the cycle-123 gamepad commit) carries the
same five O2 blobs as `ee11e998` — `PcDockedWindow.kt`
`ffe637a5…`, `PcLayoutModel.kt` `bd5a5260…`, `SelfTest.kt`
`cf102ba2…`, `AppConfig.kt` `324331ed…`, `Main.kt` `1a194f49…`
(all five re-verified against the git tree endpoint, refs in
the Apple goal `hidden_files/c126-macos/`). The gamepad commit
touched none of them, so this cycle mirrors the same O2 trunk
the 125 leg did — the owed legs, not a new trunk.

- **D126-O2-1 frame source chain.** The trunk's `openFloating`
  rect chain, verbatim: the model's float rect, else the model's
  panel rect, else `LpRect(100, 100, 480, 360)`
  (`PcDockedWindow.kt:499-502`). macOS:
  `MacFloatingWindowFrame.resolveRect(for:in:)` returns the same
  chain with a source tag (`modelRect` / `panelRect` /
  `fallback`). For a floating panel the panel rect itself falls
  back to the centred floating default when no rect is stored,
  so the trunk fallback only fires when the panel rect is nil
  (hidden, Zen, or BASE) — exactly as on Windows.
- **D126-O2-2 screen placement.** The trunk's `setBoundsDp`
  takes Swing screen coords (top-left origin, absolute on the
  display). macOS AppKit screens are bottom-left origin, so the
  model rect is Y-flipped against the floating window's screen
  frame and clamped into that screen's visible frame (menu bar +
  Dock excluded). The screen is the window's own screen (the
  multi-display translation of the trunk's single display;
  `NSScreen.main` before the window has one). The rect is the
  window frame (outer bounds, title bar included), matching the
  trunk's outer-bounds `JDialog.setBounds`. The placement is
  absolute on the screen, NOT relative to the session window's
  frame — the trunk does not offset by the frame either.
- **D126-O2-3 never fight the user.** The applier sets the frame
  only when the model rect moved since the last apply (tracked
  per window in the coordinator). A user drag/resize changes the
  window frame, never the model rect, so the applier never snaps
  the window back. The trunk likewise never syncs dialog bounds
  back into the model (no `ComponentListener` in
  `PcDockedWindow.kt`) — user geometry is session-local on both
  shells. A pack switch or a narrow-rule re-float moves the
  model rect, so those re-frame; a drag does not.
- **D126-O2-4 pack-switch re-frame.** `applyPack` re-clamps
  floating rects in the model; the store bumps
  `floatingFrameRevision` whenever a transition moves a known
  floating panel's rect, and the floating views re-resolve their
  frames from the new model rects. Dock widths/heights re-derive
  live from state in the root views — no separate re-render call.
- **D126-O2-5 pack source + live wiring.** The trunk constructs
  its docked window once from `AppConfig.load().layoutKey`
  (Main.kt:2940) and has NO pack-switch call site — its adapter
  exposes no `applyPack`, and its Settings combo
  (`applyAppearanceFromUi`) applies theme live but never touches
  the docked layout. macOS keeps the construction rule (the
  appearance layoutKey is the default pack when no layout file
  exists — `setDefaultPackKey`, called on login before
  `setAccount`) and ADDS the live wiring the trunk lacks:
  Settings Appearance `onChange` → `store.applyPack`. The
  appearance key is only the default; a persisted layout file's
  packKey always wins (per-pack namespaced keys, O1 §7).
  Orbital/compact resolve to polished for layout (D122-O1-1) —
  a pack switch to either is a no-op in the docked root, the
  same as the model rule.
- **D126-O2-6 dock-width variants.** The per-pack dock width IS
  the pack variant — `dockWidth(state)` = clamp(rail, 240, 480):
  polished 320, terminal 300, lcars 76→240, metro 320,
  rule_rail 280, press 300; chat-bar heights 120/140/120/120/
  110/110. The root's side docks + strip already read
  `dockWidth(state)`; this cycle pins the table + the live
  re-geometry (a pack switch changes the rendered widths) rather
  than changing the render code. The lcars 76→240 clamp matches
  the trunk's identical clamp (`PcLayoutModel.kt:328-330` /
  `550-553`).
- **D126-O2-7 local-chat kinds.** LOCAL mode shows the core
  `chat` flow entries with kind LOCAL (nearby avatar chat),
  OBJECT_IM (object chat via `ChatFromSimulator` sourceType 2 —
  the official viewer shows object chat in nearby chat), and
  SYSTEM (the core's own `system()` lines — the official viewer
  shows system lines in local chat). IM entries (sessionId set)
  never appear here; they belong to IM/GROUP. The filter is
  display-only over the core's own kinds.
- **D126-O2-8 local-chat send.** The composer reuses the
  established pipeline — `MacChatComposer.classify` (trim +
  `/lua` prefix) then the core: chat lines → `ViewerSession.
  sendChatLine` (CmdLine word match + Say on channel 0);
  macro lines → `ViewerSession.runMacroCommand` with source
  `.chatLine` (the call the macro adapter's header reserves for
  the chat bar). The adapter owns the dispatch; the view only
  calls `send`.
- **D126-O2-9 local-chat merge.** `macDockedLocalChatMerge`
  mirrors `macGroupChatMerge` (dedup by id, id order, cap 1000
  — the core's `takeLast(1000)` bound on `_chat`).
- **D126-O2-10 local-chat attach.** The adapter follows the
  group-chat adapter's attach/detach + 1 s poll pattern; the
  session cycle calls `attach(session:)` when it lands. No call
  site for ANY adapter's attach exists in this tree yet — the
  same standing state as group chat. Until then the view shows
  the honest no-session state. The adapter holds no per-account
  state; Log Out detaches via `resetOnDisconnected`.
- **D126-O2-11 composer.** Whisper/say/shout picker (the core's
  chatType 0/1/2, default Say); Return submits (the TextField's
  `onSubmit`, the group-chat composer's shape — no
  `.defaultAction` shortcut, so Return cannot double-fire);
  Escape dismisses (the floating window's Close button already
  carries `.cancelAction`); a refused send keeps the draft so
  nothing typed is lost; whisper renders italic, shout
  semibold — the official viewer's nearby convention.

Findings (cycle 126):

- **F126-1 (trunk has no pack-switch call site).** The O-O2-3
  wiring is macOS-first, not a mirror of a trunk call site:
  `PcDockedWindow.kt` contains no `applyPack` at all and
  Main.kt's `applyAppearanceFromUi` never touches the docked
  window. The model function exists on both sides; only the
  call site is new. Recorded here so the next trunk read does
  not "find" a call site that was never there.
- **F126-2 (kind filter == sessionId-nil filter).** Every
  sessionId-nil `ChatEntry` construction site in
  ViewerSession.kt is LOCAL, OBJECT_IM, or SYSTEM (nearby
  1310, object-IM 1628, system 6057); every IM entry carries a
  sessionId. The kind filter and the sessionId-nil filter agree
  on every site — the vectors pin the kind filter and record
  the equivalence as a cross-check, not as the rule.
- **F126-3 (`ChatKind` export spellings).** No Swift file in
  this tree reads `ChatKind` yet, so the `.local` /
  `.objectIm` / `.system` spellings are the exporter's
  lower-camel-case expectation (the CmdLine adapter's header
  precedent), pinned by a TODO(first-Xcode-build) in
  `DockedLocalChatView.swift` and by the AO vectors' source
  pins — not by a compile.
- **F126-4 (SelfTest download truncated).** The 1.2 MB
  `SelfTest.kt` contents-API download truncated to a 0-byte
  file under the fetch limit; the tree endpoint proves the blob
  is `cf102ba2…`, identical to the cycle-125 copy, so the
  blob-verified c125 copy stands in `c126-macos/`. The other
  four files downloaded fresh and match.
