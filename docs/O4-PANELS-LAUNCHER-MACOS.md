# O4 panel migrations + PANELS launcher — macOS parity spec

Target: linkpoint-pc remote main `be19cf5b` (local twin
`c257520` in `~/workspace/linkpoint-repos-work/pc-seed` —
READ-ONLY reference), "Modernization pass 2: O7-a slice 1",
slice 7 — the LAST slice of the bundle (slices 1–6 mirrored
in cycles 138–144). This cycle: mirror cycle 145, macOS leg.
Record: `docs/MIRROR-CYCLE-145.md`. Vectors: R54 in the Apple
goal `hidden_files/vectors.py`.

Trunk sources (all read from the `c257520` twin, blob SHAs
verified against the git tree endpoint):

- `app/src/main/kotlin/app/linkpoint/pc/layout/swing/PcDockedWindow.kt`
  blob `1ba203f60e2bb85911f1962d84becb7d672ac0b4`
- `app/src/main/kotlin/app/linkpoint/pc/layout/PcLayoutModel.kt`
  blob `53aab12905e21fd96f8595eb48eed15c7c8f9697`
- `app/src/main/kotlin/app/linkpoint/pc/SelfTest.kt`
  blob `c9952df60cae521681befe0f62d297da9821dd13`

NOT slice 7 (already mirrored cycle 138, NOT re-mirrored
here): the `PcLayoutModel` viewport-save keys +
atomic-save/viewport-load hunks (O7 slice-1 material in the
same files — `layout.viewportWidthDp` / `layout.viewportHeightDp`
save + load, `AtomicFiles.write` in the save path). No
viewport or atomic-save code is touched this cycle.

## 1. What slice 7 does on the trunk

1. **`migratedPanelIds()`** (`PcDockedWindow.kt:381`) — ONE
   source for the legacy strip + the launcher: the O2 set
   (`world_3d`, `chat`, `chat.im`, `friends`, `radar`, `map`,
   `offers`, `settings`, `camera`, `voice`) + the O4 pass-2
   set (`profile`, `groups`, `transactions`, `search`,
   `inventory`, `mute_list`, `area_search`, `blacklist`,
   `animation_override`, `poser`, `photo_tools`,
   `material_editor`, `automation`, `text_mode`).
2. **PANELS launcher** (`PcDockedWindow.kt:406`): a
   `JButton "PANELS ▾"` top-left of the docked root (6,6,
   110,26), `POPUP_LAYER`; the menu is built on click from
   LIVE state; each entry reads "Close \<title\>" if open,
   else the bare title; `togglePanelFromLauncher` (`:484`) —
   open panels close, closed panels raise.
   `panelLauncherEntries()` (`:476`): every migrated panel
   with a builder in this window, registry order, bridge
   extras last; pure bookkeeping, selftest-pinned.
3. **`mute_list` default slot FLOATING, not HIDDEN**
   (`PcLayoutModel.kt:188`) — HIDDEN as a default made
   `openPanel` a no-op (it restores `prevSlot ?:
   defaultSlot`), so the panel could never be raised from
   the launcher.
4. **O4 pass 2**: Groups migrated out of the strip; a
   closed migrated panel's home is the PANELS launcher
   (raises on click). Inventory is a launcher panel, not a
   strip slot (guarded builder: a throwing inventory
   builder yields the honest placeholder, window still
   opens, builder runs exactly once — cached placeholder,
   no re-log). `asset_upload` stays in the strip.
5. **SelfTest vectors**: the V-P2 launcher vector
   (`SelfTest.kt:17759` — migrated panels are launcher
   entries and leave the strip; `asset_upload` stays in
   the strip; `mute_list` default FLOATING), the O4
   pass-2 groups migration (`:17286` — Groups is a
   launcher panel, not in the strip; Asset Upload still
   lives in the legacy strip), the guarded-builder
   once-only vector (`:17449`).

## 2. Decisions (macOS parameters throughout)

- **D145-1 — one migrated set, two consumers.** The mac
  `MacDockedSessionStore.migratedPanelIds` (the O2 set from
  cycle 125) gains exactly the 14 pass-2 ids, in the pc's
  order. It stays the ONE source for the legacy strip
  (`legacyStripIds` filters on it) + the launcher
  (`panelLauncherEntries()` reads it) — the pc's
  `migratedPanelIds()` shape, translated to a `Set<String>`
  constant. `asset_upload` is NOT added: it has no
  registry entry, is not in the set, and stays in the
  strip by the same filter that kept it there in O2.
  After pass 2 the strip holds exactly one id,
  `asset_upload` — the pc's slice-7 pin, verbatim.
- **D145-2 — launcher entries + toggle semantics.**
  `panelLauncherEntries()`: every migrated panel the
  provider serves, in registry order, bridge extras last —
  the pc's `:476`, with `panelIds` in place of the pc's
  `panelBuilders` map (the macOS provider is a closure +
  an id set, not a builder map). Extras are the migrated
  ids with no registry entry — `chat.im` only (the IM
  mode of the Chat panel) — in O2 tab order, so the order
  is deterministic (the pc's extras ride map-key order;
  macOS pins `o2TabIds` order instead). 24 entries with
  the default provider: the 23 migrated registry ids +
  `chat.im`. `isLauncherOpen(_:)` is the model's open
  flag, except `chat.im`, which is open when the Chat
  panel is open in IM mode. `launcherTitle(for:)` is
  "Close \<title\>" when open, the bare title when
  closed — the pc's menu text, verbatim; `chat.im`
  titles as "Messages" (the cycle-125 convention).
  `togglePanelFromLauncher(_:)`: open panels close,
  closed panels raise (the pc's `:484`); `chat.im`
  toggles the Chat panel's IM mode — closing it closes
  Chat, opening it shows IM mode (which opens Chat
  first when closed, via `showChatMode`).
- **D145-3 — a closed migrated panel's home is the
  launcher.** `MacDockedPanelHome` gains `.launcher`, and
  `homeFor` gains the arm after the strip check and before
  the floating-default arm: a closed migrated panel whose
  default slot is NOT floating and which is NOT in the
  strip returns `.launcher`. The arm placement keeps the
  O2 homes intact: a migrated panel whose def floats
  (offers / settings / camera / voice / profile /
  transactions / search / mute_list / the bridge extras)
  keeps its `.floating` home; a migrated panel still
  tabbed would keep the strip (none after pass 2).
  Closed groups / inventory / friends / radar now map
  to `.launcher` (previously `.nowhere` — the launcher
  IS their home now, since they are launcher entries).
  The `homeFor` doc's stale "unmigrated floating panels
  (profile/transactions) map to the strip" line is
  corrected to `asset_upload`.
- **D145-4 — the launcher surface is macOS-native, not a
  Swing copy and not an iOS copy.** Two surfaces, one
  source (`panelLauncherEntries()` + `launcherTitle(for:)`):
  (a) a header-row `Menu("Panels")` in the docked root's
  `headerControls` (leading end of the header cluster,
  beside the pack quick-switcher) — the pc's top-left
  button translated to the header row, since the mac
  header row is the window's control cluster and the
  top-left of the root is the BASE; (b) a menu-bar
  `CommandMenu("Panels")` in `LinkpointApp` — the native
  macOS home for "open or close any panel", and the
  primary keyboard surface (standard macOS menu keyboard
  navigation; the header Menu is arrow-key navigable once
  open). No per-panel chord on either surface: 24 entries,
  no chord space — the pc has none either. The menu-bar
  menu is disabled before login (the docked store has no
  session to raise panels in); the header Menu stays
  enabled in Zen (D-O5-9's reason, verbatim: it is a way
  back to a panel, like the pack switcher is a way back
  out of Zen). The menu-bar menu reads the app's
  `dockedLayoutStore` directly — no notification bridge
  (unlike the HUD toggle, which needed one because the
  menu lives in `LinkpointApp` while the store lives in
  the session window; here the app OWNS the store as a
  `@StateObject`).
- **D145-5 — `mute_list` defaults to FLOATING.**
  `LayoutModel.swift` registry: `mute_list` defaultSlot
  `.hidden` → `.floating`, with the pc's
  `PcLayoutModel.kt:184` comment carried verbatim
  (HIDDEN as a default made `openPanel` a no-op). FLOATING
  is in its allowed set. `homeFor("mute_list")` when closed
  stays `.floating` (the D145-3 arm skips floating-default
  panels) — raisable from the launcher, as the pc pins.
- **D145-6 — the guarded-builder once-only rule,
  translated.** The pc's rule is two halves: guarded (a
  throwing builder yields the honest placeholder, the
  window still opens) + once-only (the builder runs
  exactly once — cached placeholder, no re-log). On macOS
  the provider returns view VALUES, never throws and logs
  nothing (D-O2-9), so the guarded half is already the
  V-O2-10 drill ("nil yields the placeholder, the window
  still opens") and there is no throwing builder to re-run
  and no re-log. The once-only half translates to a
  nil-result cache on the store: `panelView(_:)` consults
  the provider once per id per provider, and a nil answer
  is cached as the placeholder (`placeholderIds`). Safe
  because the host provider is a pure switch on id
  (`SessionView.dockedPanelContent` — chat / map /
  teleport-when-logged-in, nil for everything else): a nil
  answer can only turn into content across a session
  change, and a session change re-assigns the provider
  (the root view's `onAppear`), whose `didSet` clears the
  cache. The root view's private `panelView` now delegates
  to the store's `panelView`, so the cache covers the
  render path (docks + strip + minimap corner); the
  floating-window view still reads `store.panelContent`
  directly (it re-renders only on `floatingIds` change).
  The BASE's "could not start" note is untouched (a
  different view, not a placeholder).

## 3. Vectors (R54)

- **V-P145-1 (trunk pins).** `migratedPanelIds()` at
  `PcDockedWindow.kt:381` holds the O2 + pass-2 sets;
  `renderPanelsLauncher` at `:406` builds the menu from
  LIVE state with "Close \<title\>" / title entries;
  `panelLauncherEntries()` at `:476` is registry order +
  extras last, filtered to builders;
  `togglePanelFromLauncher` at `:484` closes open /
  raises closed; `mute_list` default FLOATING at
  `PcLayoutModel.kt:188`; the V-P2 launcher vector at
  `SelfTest.kt:17759`; the guarded-builder vector at
  `:17449`; the groups-migration vector at `:17286`.
- **V-P145-2 (mac goldens — the launcher set).** With the
  default provider (`panelIds` = all 25 O2 tab ids):
  `panelLauncherEntries()` is exactly the 23 migrated
  registry ids in registry order + `chat.im` last (24
  total); `profile`, `groups`, `transactions`, `search`,
  `inventory`, `mute_list`, `text_mode` are all in it;
  `asset_upload` is NOT in it; `legacyStripIds` is exactly
  `["asset_upload"]`; `MacLayoutModel.def("mute_list")?
  .defaultSlot == .floating`. (Python mirror of the
  set logic: registry order + extras-last + provider
  filter, over the mac registry as read from the tree.)
- **V-P145-3 (toggle semantics).** Open → "Close \<title\>",
  closed → bare title (`launcherTitle`); `chat.im`
  titles as "Messages" and is open exactly when Chat is
  open in IM mode (`isLauncherOpen`); toggle closes an
  open panel and raises a closed one (Python mirror of
  the toggle state machine over a model-shaped state).
- **V-P145-4 (homes).** Closed groups / inventory → `.launcher`;
  closed profile / mute_list (floating-default) → `.floating`;
  closed friends → `.launcher` (was `.nowhere`); closed
  offers / settings → `.floating` (unchanged); closed
  asset_upload → `.strip`; closed teleport → `.floating`
  (unchanged); closed cache → `.nowhere` (unchanged).
  (Python mirror of `homeFor` over the migrated set +
  the registry defaults.)
- **V-P145-5 (once-only).** A nil provider answer is cached:
  the provider is called once per id per provider (call
  counting in the Python mirror); a second render of the
  same id does not re-invoke the provider; replacing the
  provider clears the cache and the next render consults
  the new provider; a non-nil answer is never cached (the
  provider is consulted on every render for served ids).
- **V-P145-6 (surface pins).** The header-row `Menu("Panels")`
  lives in `headerControls`, built from
  `panelLauncherEntries()` + `launcherTitle(for:)` +
  `togglePanelFromLauncher`; the menu-bar
  `CommandMenu("Panels")` lives in `LinkpointApp.swift`,
  reads `dockedLayoutStore`, and is gated on a live session;
  neither surface is a `JButton` copy and neither is iOS
  code (no UIKit import, no iOS file touched).
- **V-P145-7 (balance + scope guard).** Swift balance clean
  on all four touched Swift files; no pbxproj change (no
  new file — the next claim stays `0x132`); no base code,
  no iOS code; the O7 slice-1 material (viewport-save keys,
  atomic save) untouched in both pc-mirrored files.
- **V-P145-8 (meta-check).** This leg runs 24 vectors
  (count pinned in the R54 function).

## 4. Findings

- **F145-1 — the strip pin moves, not breaks.** The cycle-125
  O2 doc pins the strip at "exactly the 15 ids in order"
  (V-O2-4). After pass 2 the strip is exactly
  `["asset_upload"]` — that is the migration working, not a
  regression: the 14 pass-2 ids left the strip for the
  launcher, and the pc's slice-7 vector pins the same
  outcome (`asset_upload` stays, everything migrated
  leaves). The V-O2-4 home table gains the `.launcher`
  arm (D145-3); the O2 doc itself is not rewritten this
  cycle (bounded chunk — the O2 doc is the cycle-125
  record; this spec is the pass-2 record).
- **F145-2 — `homeFor` for closed O2 panels changes.**
  Closed friends / radar (O2 set, non-floating defaults)
  move from `.nowhere` to `.launcher`. That is the pc's
  rule applied uniformly ("a closed migrated panel's home
  is the PANELS launcher") — the O2 set is migrated too,
  and the launcher lists it. No vector pinned `.nowhere`
  for them (no `homeFor` pins exist in `vectors.py`).
- **F145-3 — the pc's extras order is map-key order.**
  `panelLauncherEntries()` on the pc takes bridge extras
  from `panelBuilders.keys` (unspecified order). macOS
  pins `o2TabIds` order for the extras instead — the only
  extra is `chat.im`, so the orders coincide today; the
  pin is the determinism, not the coincidence.
- **F145-4 — O144-1 still open.** The pbxproj id collision
  (`...12E` shared by `AdaptiveQuality.swift` and
  `ChatModernisationSessionAdapter.swift`) is untouched —
  this cycle adds no file and no pbxproj change, so it
  neither fixes nor worsens it. Still the Apple loop's.

## 5. Open items

- **O145-1:** first Xcode build (module name, export
  shapes, `Menu` in `headerControls`, `CommandMenu` +
  `ForEach` over the store in `LinkpointApp`, the
  `didSet` on the store's `panelContent`, the
  `store.panelView` delegation from the root view).
- **O145-2:** live leg (real session + docked window on
  Joe's Mac) — watch the launcher open a closed floating
  panel's window on first raise (the V-O2-11 re-read),
  and the menu-bar Panels menu listing live state.
- **O145-3:** O144-1 (pbxproj `...12E` collision) — Apple
  loop's repair cycle.
- **O145-4:** the O2 doc's V-O2-4 table (strip of 15) is
  superseded by this spec's strip of 1 — a doc-sync pass
  may fold it in when the O2 doc is next revised.

## 6. Scope guard — NOT folded in

- The O7 slice-1 material in the same pc files
  (viewport-save keys, atomic save / viewport load) —
  already mirrored cycle 138, untouched here.
- Slices 1–6 of the bundle (chat modernisation, inventory
  favourites, minimap rings, adaptive quality, font
  scaling) — mirrored cycles 138–144, untouched here.
- No base work (U-67 in flight; base-seed untouched). No
  iOS code. No new Swift file, no pbxproj change.
