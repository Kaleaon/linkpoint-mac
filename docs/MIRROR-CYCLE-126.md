# Mirror cycle 126 — macOS — O-O2-2 / O-O2-3 / O-O2-4

Cycle 126, 2026-12-04 ~03:45–04:30 CST. Target: the owed
cycle-125 legs — the floating window frame from the float rect
(AppKit, O-O2-2), the pack-switch re-geometry wiring (O-O2-3),
and the dock-width variants + local-chat view (O-O2-4).

State on arrival: local HEAD `aa821a2` (tree `ccfd6f3a…` ==
remote `db3dc508`'s tree — the remote head re-read fresh at
cycle start via the fixed-name `heads.py`; the local pc-seed
tree is at `5f076b2`, behind remote `35962aa1`). All five O2
files were re-verified against pc remote `35962aa1` (tree
`845258d0…`, via the git tree endpoint): `PcDockedWindow.kt`
`ffe637a5…`, `PcLayoutModel.kt` `bd5a5260…`, `SelfTest.kt`
`cf102ba2…`, `AppConfig.kt` `324331ed…`, `Main.kt` `1a194f49…`
— byte-identical to the cycle-125 `ee11e998` refs; the gamepad
commit touched none of them. Refs saved in
`hidden_files/c126-macos/` (the two small files downloaded
fresh; `SelfTest.kt`/`Main.kt`/`AppConfig.kt` are the
blob-verified c125 copies — the 1.2 MB `SelfTest.kt`
contents-API download truncated to 0 bytes, F126-4). Base
refs (read-only, NOT touched): `ViewerSession.kt:110` (`chat`
flow), `:1310` (nearby → LOCAL, sessionId null), `:1612-1614`
(group IM), `:6057` (`system()`), `:5449`
(`runMacroCommand`), `model/Models.kt:6-9` (`ChatKind` +
`ChatEntry`).

## 1. O-O2-2 — floating window frame from the float rect — LANDED

- `Linkpoint/DockedSessionWindow.swift` — `MacFloatingWindowFrame`
  (pure resolver: `resolveRect` = model rect, else panel rect,
  else the trunk fallback `(100, 100, 480, 360)` — the
  `openFloating` chain, D126-O2-1; `screenRect` = Y-flip against
  the screen frame + clamp into the visible frame, D126-O2-2)
  + `MacFloatingWindowFrameView` (NSViewRepresentable applier:
  reaches the window through its own `NSView.window`, applies
  only when the model rect moved — D126-O2-3 — with a
  `viewDidMoveToWindow` hook so the frame lands on first open
  even if `updateNSView` ran before the view was installed).
  `MacDockedFloatingPanelView` installs the applier as its
  background. The store gains `floatingFrameRevision` (bumped
  when a transition moves a known floating rect, D126-O2-4) and
  `defaultPackKey` + `setDefaultPackKey` (D126-O2-5).
- The `WindowGroup` still has no frame API — the applier is the
  AppKit route around it (F125-6 superseded, not deleted: the
  finding now records the landing).

## 2. O-O2-3 — pack-switch re-geometry wiring — LANDED

- `Linkpoint/LinkpointApp.swift` — the Appearance pane now
  passes `onChange`: a layout-pack pick calls
  `dockedLayoutStore.applyPack(settings.layoutKey)` (live
  re-geometry: dock widths, chat-bar height, floating rects
  re-clamp + persist). The trunk has NO such call site (F126-1:
  `PcDockedWindow.kt` contains no `applyPack`; Main.kt's
  `applyAppearanceFromUi` never touches the docked window) —
  this wiring is macOS-first, D126-O2-5.
- The store's fresh-layout default is now the appearance
  layoutKey, not a hardcoded polished: on login the app calls
  `dockedLayoutStore.setDefaultPackKey(appearanceStore.settings.layoutKey)`
  before the unchanged `setAccount(newValue)` (a persisted
  layout file's packKey still wins). Orbital/compact resolve to
  polished for layout (D122-O1-1) — a switch to either is a
  no-op in the docked root.

## 3. O-O2-4 — dock-width variants + local-chat view — LANDED (partly)

- Dock-width variants: no render-code change — the root's side
  docks + strip already read `dockWidth(state)`. This cycle pins
  the per-pack table (polished 320, terminal 300, lcars 76→240,
  metro 320, rule_rail 280, press 300; chat heights 120/140/
  120/120/110/110) + the live re-geometry in the Part AO vectors
  (D126-O2-6). The lcars 76→240 clamp matches the trunk's
  identical clamp.
- `Linkpoint/DockedLocalChatView.swift` (new, pbxproj claim
  `...128`, exactly 5 mentions; `...129` still free; Sources 199
  == Swift files on disk 199) — the local-chat view in the
  bottom chat dock: `MacDockedLocalChatLine` + `macDockedLocalChatMerge`
  (dedup by id, cap 1000 — the core's `takeLast(1000)` bound,
  D126-O2-9), `MacDockedLocalChatAdapter` (attach/detach, 1 s
  poll, `session.chat.value` filtered to LOCAL/OBJECT_IM/SYSTEM
  — D126-O2-7 — plus `send` dispatching classify → `sendChatLine`
  / `runMacroCommand(.chatLine)`, D126-O2-8), and
  `MacDockedLocalChatView` (transcript + whisper/say/shout
  composer; Return submits, refusal keeps the draft,
  D126-O2-11).
- `Linkpoint/SessionView.swift` — the provider serves `"chat"`
  with the local-chat view; Log Out detaches the adapter.
  `Linkpoint/LinkpointApp.swift` — app-level
  `dockedLocalChatAdapter` passed into `SessionView`.
- NOT in this cycle (recorded, not dropped): the dock-width
  variants of the Groups / Camera / Inventory window views and
  the Friends / Radar / Voice / Offers / Settings views (O4
  order: inventory first); the session cycle's `attach(session:)`
  call (no adapter's attach has a call site in this tree yet —
  same standing state as group chat, D126-O2-10); the
  `ChatKind` case spellings (TODO(first-Xcode-build), F126-3).
  The stranded cycle-88 record commit `c40ef47` was NOT touched
  and its recovery was NOT attempted (needs Joe's go-ahead). The
  shared Apple STATE.md was NOT edited (the iOS leg owns it this
  cycle).

## 4. Verification (actually run)

- **Part AO vectors: 115 passed, 2 failed** (combined AL+AN+AO
  slice: AL 36/1, AN 71/2, AO 44/0 — the AO slice itself is
  44/44; final re-run after the record-fix push). Appended to `cycle74-macos-vectors.py` as a new
  trailing script section (trunk pins against the `c126-macos`
  refs, Python mirrors of the frame-resolver chain +
  screen flip/clamp, the per-pack dock-width table +
  pack-switch re-geometry, the local-chat kind filter + merge +
  classify dispatch, Swift surface pins, balance + pbxproj 128
  claim, docs pins, and the OpenSim leg). Run by range like the
  AN slice (the file's plain run stops after Parts A–J; the AO
  driver execs the preamble + `_strip_swift` + the AL slice +
  the AN slice with their exits neutralized + AO, so the AL/AN
  regression pins run too). The two failures are both
  expected, neither of them AO logic:
  - AL4c — the STALE cycle-122 pin asserting `...125` is free
    (cycle 123 claimed it); left untouched per the brief.
  - AN4j — the cycle-125 pin asserting `...128` is free; this
    cycle claimed `...128`, so the pin is now stale in exactly
    the AL4c way — left untouched, and AO5f pins the new
    next-free block `...129`.
  - AO5i — the record pinning the pushed remote sha; it FAILED
    on the first post-fill re-run because the fill commit had
    wrapped `remote \`4ec6964a…\`` across two lines (the pin's
    regex needs sha on the same line as `remote`), and PASSED
    on the re-run after the record-wrap-fix push (remote
    `7f94398a`, below).
  `cycle74-macos-vectors.py` as a new trailing script
  section: trunk pins against the `c126-macos` refs, Python
  mirrors of the frame-resolver chain + screen flip/clamp, the
  per-pack dock-width table + pack-switch re-geometry, the
  local-chat kind filter + merge + classify dispatch, Swift
  surface pins, balance + pbxproj 128 claim, docs pins, and
  the OpenSim leg). Run by range like the AN slice (the file's
  plain run stops after Parts A–J; the AO driver execs the
  preamble + `_strip_swift` + the AL slice + the AN slice with
  their exits neutralized + AO, so the AL/AN regression pins
  run too).
- **Swift balance check** (the vectors file's proper scanner,
  run standalone over the touched Swift files):
  DockedSessionWindow.swift braces/parens/brackets zero;
  DockedLocalChatView.swift zero; SessionView.swift zero;
  LinkpointApp.swift zero.
- **pbxproj referential validation:** `...128` exactly 5
  mentions, `...129` free, Sources count 199 == Swift files
  on disk 199.
- **OpenSim leg:** grid answering HTTP 404 on 127.0.0.1:9000.
- **No Xcode compile — Apple proof pending.** No live leg
  claimed.
- **Disk:** 53 GB free — BELOW the 55 GB floor (source-only,
  no downloads; already reported — do not re-report).

## 5. Push

- Parent: local `aa821a2` (remote `db3dc508`, tree
  `ccfd6f3a…` == local parent tree — re-read fresh
  immediately before pushing).
- Code commit: local `78a55f38098ea503e7bed9c855cab845a635339d`,
  remote `4ec6964a05870bb44abc16c6a7484a52832f8c93` (tree
  `4654f7cc50943f80a232e77398b4d8832a9f9c7e` == local code
  tree; remote head + tree re-read fresh after the PATCH).
  This fill commit records the remote sha (same pattern as
  cycle 125). A second record commit followed: local
  `b0a2ae2e5198fec5deabbd3d907d322742e1fdb1`, remote
  `7f94398a527ae4f963e903194025f244f0ee1bec` (tree
  `2c7bcef6f9ea74b1c4e97392cb7edf9ff6ddc6be`), re-wrapping
  the `remote \`4ec6964a…\`` line so the AO5i pin matches;
  remote main now stands at `7f94398a`.

## Open items

- O-O2-1: first Xcode build (module name, export shapes,
  `ChatKind` case spellings, `dismissWindow(id:value:)`
  overload, `WindowGroup(id:for:)` value form, `TabView`
  string-selection binding).
- O-O2-4 (remainder): Groups / Camera / Inventory dock-width
  variants (O4 order: inventory first); Friends / Radar /
  Voice / Offers / Settings views.
- O-O2-5: live leg (real session + docked window on Joe's Mac).
- O-O2-6: quit-time dispose vs close.
- O-O2-7: O4 migration of the strip panel by panel.
- O-O2-8: O-O1-2 view wiring continues (the docked root is the
  host now; the remaining wiring is the per-panel views).
- macOS cycle-88 record `c40ef47` still stranded locally,
  recovery conditional on Joe's go-ahead.
