# Mirror cycle 357 (macOS) — Root dispatcher + radar / More / shells mount

Target: the Apple mount decision (coordinator cycle 357,
D-MOUNT-1..4) — author the macOS dispatcher mirroring
Android's `activeContent`, and mount through it the radar
scope (D-C351-11), the More hub (D-C352-11), and the
design-pack shells + dispatch host (D-C353-11). All three
mount gaps CLOSE this cycle.

Remote macOS sha: `491db64d30096d446b3ad68337f51499d3caaaa7`
(local twin `ca3d6e6325daa7f9b31c70b67b2a6c264604ecfd`;
remote head verified fresh after the PATCH — tree
`9752c7306c7288138c79f06268416de14ca2dc44` == local
target tree, parent
`4b291aaa0ff3c23c47c84b1061d11350c56d6155`).

## Android source (verified this cycle, not trusted from the brief)

- `Root.kt` at pinned rev `a60b1d1c` (full
  `a60b1d1ce7477f1946cd67cc0c63a1fc678f0500`), blob
  `18fa1635f1171abffbc2b5e452f6180025ac969a`
  (110,022 B, 2,401 lines — SHA recomputed locally,
  `hidden_files/c357/Root.kt`): `Tab` enum (`:62–:69`,
  six cases in order CHAT / PEOPLE / RADAR / MAP / WORLD /
  MORE); `activeContent` (`:222–:286`, `movableContentOf`,
  banners unless zen, split cockpit at 840.dp,
  `keepWorldReady`, the six-arm `when`); shell dispatch
  (`:307–:510`, `when (layout.navChrome)` with TWELVE
  arms — eight legacy shells + four new; no default arm
  on Android; `isWide = maxWidth >= 680.dp` at `:302`).
- `PeopleScreens.kt` at the same rev, blob
  `4f540701fcd24eb4fc0d0ec661bd0d05b0dad377`
  (61,276 B, 1,182 lines — SHA recomputed locally,
  `hidden_files/c357/PeopleScreens.kt`): `RadarScreen`
  (`:462–:1010`) — tap-to-teleport default true, hit
  radius 24, safeZ 30, first-nearby default, frame
  shape/surface/border per pack, dot geometry,
  primary action row Teleport / Offer / Request /
  Follow, secondary row (NOT mounted, D-C357-12).

## Files

- `Linkpoint/MacRootDispatcher.swift` (new):
  `MacRootDispatcher` (the dispatcher: selectedTab
  starting at `.world`, `isWide` = window width >=
  680pt, `MacDesignPackShellView` framing the content
  slot, legacy tab strip on the eight legacy chromes,
  Cmd+1..6 tab switching, diagnostics sheet) +
  `MacMoreDestinationResolution` (17-destination table:
  windows / panels / diagnostics) + `MacRootTabStrip`
  + `MacRadarScreenView` (the NEW RadarScreen host:
  header row with the tap-mode chip, per-pack scope
  frame, scope + avatar dots + self dot canvas with
  `MacRadarMap.resolveTap` handling, selected-avatar
  bar with the primary action row gated on the
  outbound sink, Auto-Pilot line, no-session line).
  MOUNTED — D-C351-11, D-C352-11, D-C353-11 close.
- `Linkpoint/SessionView.swift`: the docked branch now
  renders `MacRootDispatcher` (WORLD arm = the docked
  root on one line, V-O2-2 pin preserved; CHAT arm =
  docked local chat, PEOPLE arm = groups view, MAP arm
  = minimap view); the Account Hub popover attaches to
  the dispatcher view. Scaffold branch untouched.
- `Linkpoint/MacRadarSessionAdapter.swift`: now
  `ObservableObject` with `@Published` history /
  autoPilot / teleportRequests (first owner: the
  dispatcher, D-C357-8) + `import Combine`.
- `Linkpoint/MinimapSessionAdapter.swift`: new public
  `nearbyAvatars` accessor (D-C357-7).
- `Linkpoint/MacAccountHub.swift`: Teleport History
  comment updated — the adapter's first instance now
  exists (dispatcher-owned); hoisting to App level is
  the follow-up.
- `Linkpoint.xcodeproj/project.pbxproj`: new file, IDs
  `…167` (next after cycle 354's `…166`), all four places.
- `docs/ROOT-DISPATCHER-MACOS.md` (new): parity spec
  (D-C357-1..D-C357-29, §2 decisions, §3 dispatcher
  contract, §4 RadarScreen host, §5 destination table,
  §6 consumption verdicts, §7 open mounts).
- `docs/O2-DOCKED-SESSION-WINDOW-MACOS.md`: V-O2-2
  updated — the flag-on root is now the dispatcher
  (WORLD arm = docked root); the docked root itself
  still has no tab strip.
- `docs/MIRROR-CYCLE-357.md` (this file).

## Decisions (D-C357-*) — full text in ROOT-DISPATCHER-MACOS.md

- D-C357-1 Reuse `MacDesignPackTab` as the dispatcher
  tab — no second enum. D-C357-2 NEW `MacRadarScreenView`
  host, not a MinimapView reconciliation. D-C357-3 More
  hub = MORE arm. D-C357-4 Shells frame the slot;
  legacy chromes render content bare + the dispatcher
  strip. D-C357-5 WORLD arm = the O2 docked root
  (App-owned store survives tab switches =
  `movableContentOf`). D-C357-6 CHAT/PEOPLE/MAP arms
  are host closures. D-C357-7 Radar feed from the
  MINIMAP adapter (nearby / self / bearing). D-C357-8
  Dispatcher is the radar adapter's first owner.
  D-C357-9 Tap-to-teleport default true, safeZ 30.
  D-C357-10 Selected avatar defaults to first nearby.
  D-C357-11 Dots friend → ok else primary; muted arm
  omitted (no muted flag in the feed). D-C357-12
  Primary action row only; secondary row NOT mounted.
  D-C357-13 Action buttons gated on the outbound sink
  (SessionView passes nil this cycle). D-C357-14 Offer
  message = the adapter's verbatim string. D-C357-15
  Destination table (windows real today, panels
  placeholder until O4). D-C357-16 Cmd+1..6 switch
  tabs; Escape never swallowed. D-C357-17 `isWide` >=
  680pt from the dispatcher's GeometryReader. D-C357-18
  Map Backdrop chip omitted (no layer yet). D-C357-19
  Hub popover anchors to the dispatcher view.
  D-C357-20 Header feeds (title / subtitle / balance /
  presence).

## New gaps (D-C357-x)

- D-C357-21 (MOUNT, session cycle): the radar outbound
  sink — SessionView passes nil; the session cycle
  wires a sender once a live `ViewerSession` exists.
- D-C357-22 (MOUNT, session cycle): hoist the radar
  adapter to App level (hub Teleport History + menu
  bar + minimap window).
- D-C357-23..D-C357-29: secondary action row; Map
  Backdrop chip + layer; muted-dot arm; Friends view
  for PEOPLE; hub popover anchor; first-Xcode-build
  items (Cmd+1..6, SF Symbols, `showSettingsWindow:`,
  agent-id UUID parse); legacy-strip retirement when a
  legacy pack's shell lands.

## Forward/back — the answer to Joe's bug report

Joe's report is Android forward/back buttons only
turning. This leg changes NO forward/back behaviour on
macOS: it adds a dispatcher, a radar host, and a
destination table; there is no live forward/back path
on macOS today (no viewport, no dispatch loop, no
prior `setMovement` call site), and none is added.
When the world view lands, forward/back will MOVE via
the cycle-346 dispatch adapter.

## Stale stick

This leg adds no joystick state and no style-change
call site, so no new reset is owed. The cycle-347 pad
model (`MacWorldMovementPadModel`) already resets
joystick state to NEUTRAL on EVERY movement-style
change from any path; a tab switch is not a
movement-style change and does not alter the stick's
meaning. The dispatcher and the radar screen mount no
pad.

## V-910.1 — not regressed

The LCARS chat-bar inputShape 20/10/20/10 and feed shape
16/8/8/8 live in `MacNavChromeGeometry.swift`
(`chatBarInputShape` / `chatBarFeedShape`), untouched by
this leg; vectors Part D re-asserts both values still hold.

## Base gaps

None new (pure UI mounting + reconciliations;
base-seed untouched by this leg — head `c7a163f2` at
cycle time, moved on from `f251ca87` by the base
sessions' Accept-In landing).

## Verification

- Android source re-verified from SHA-matched `a60b1d1c`
  blobs (line pins in the spec §1).
- Independent Python re-implementation
  (`hidden_files/c357/c357-vectors.py`, log
  `hidden_files/c357/c357-vectors.log`) — **124/124 PASS**
  (Part A Android numbers: blob SHAs, Tab enum, six
  activeContent arms, split breakpoint, shell dispatch,
  RadarScreen defaults + geometry + action row; Part B
  structure: dispatcher arms + shell wrap + strip +
  radar mount + destination table with every window /
  panel id existing + SessionView mount + balance on
  all touched Swift files; Part C pbxproj: IDs `…167`
  in all four places, 0 missing fileRef, sole duplicate
  the pre-existing `…12E` collision; Part D scope
  negatives + V-910.1 + neighbours).
- `vectors.py` `swift_balance` on all touched Swift
  files (module import): all balanced, 0 errors.
- pbxproj referential validation: new IDs `…167`
  present in all four places; 0 missing fileRef; the
  `…12E` collision untouched (10 occurrences).
- Base-seed untouched (U-67 in flight). No WORK-QUEUE
  claim. No iOS code. Shared Apple STATE.md NOT edited
  (per brief — session 926 in flight).
- No Xcode compile — Apple proof pending. No Swift test
  file (no test target exists — established precedent).
- Disk 55 GB free at start — AT the floor (source-only,
  no downloads). Disk at end: 56 GB — above the floor.
- Lock: Apple session 926 START ~07:50 CST, IN PROGRESS
  (cycle-356 iOS leg independent verification, read-only)
  — macOS lands normally; this leg works in mac-seed,
  a separate repo/tree; STATE.md not edited.
- Push: remote head re-read fresh immediately before
  pushing (`4b291aaa0ff3c23c47c84b1061d11350c56d6155`);
  its tree `e07845d843040225603c12ae22cfdbfcad6ba565` ==
  local parent tree — sync gate holds. Pushed via
  `push/api_push_linkpoint_mac.py` +
  `patch_ref_linkpoint_mac.py` (literal shas, no
  substitution, no chaining). Remote commit
  `491db64d30096d446b3ad68337f51499d3caaaa7`
  (tree verified == local target tree). Record-fill
  commit below is the second push of this leg.
