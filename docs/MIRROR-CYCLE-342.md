# Mirror cycle 342 — InventoryShoppingToolsUi (macOS)

The Quick Unpacker + shopping tools half of Android
`a60b1d1c` ("feat(viewer): add new UI layout packs and
movement preferences", v2.0.0.106 "Linkpoint 2.0.4").
Cycle 337 mirrored its theme data, cycle 338 its movement
half, cycle 339 its D261 AO half, cycle 340 its
ChatLogStore half, cycle 341 its SavedAccountProfiles
half; this cycle takes the `InventoryShoppingToolsUi.kt`
half only — the zoomable texture preview, the create/edit
notecard dialog, and the unpack progress banner, plus the
`OPEN_TEXTURE_PREVIEW` action-logic delta. The rest of
`a60b1d1c` (QuickPrefsDrawer, `PresenceAndLogsUi` Alt
Switcher, `wearFolderOutfitItems`, `AddAnimationToAoDialog`,
login changes beyond saved accounts, WorldScreen rework,
core presence/AO changes) is NOT mirrored here — queued
follow-ups for later cycles. The movement enums were
already mirrored in cycle 338 and are NOT re-done.

## Android source (verified this cycle, not trusted from the brief)

- `app/.../ui/InventoryShoppingToolsUi.kt`, blob
  `e9572564b1394f1b530199c857d08d0042772a71`
  (609 lines, 25,891 B) — fetched fresh from the
  `a60b1d1c` tree (`ac97d8af`) via the GitHub API
  this cycle and read in full: `NotecardEditMode`,
  `textureDataToImageBitmap`, `InventoryTexturePreviewDialog`,
  `NotecardEditorDialog`, `InventoryUnpackStatusBanner`.
- `app/.../ui/InventoryActionLogic.kt`, blob
  `0f92479c3d5cf3204428bf1b49edf6e235543d9a`
  (156 lines, 5,802 B) — fetched fresh; the commit's
  delta is `OPEN_TEXTURE_PREVIEW` + the named constants
  `ASSET_TEXTURE = 0`, `ASSET_ANIMATION = 20`.
- `InfoScreens.kt` + `ViewerHost.kt` diffs read from the
  commit patch (`/tmp/c342-commit2.json`, 46 files):
  call sites (preview/editor state, banner under search,
  "New Notecard" button, "Unpack Box" object-only sheet
  row) and the unpack engine (`UnpackProgressState`,
  `unpackBoxItem` rez → inspect → task inventory →
  folder → copy → delete).
- Base-seed read-only check: local base-seed has NO
  `rezInventoryItem`, `requestTaskInventory`,
  `inspectObject`, `deleteObject`,
  `createInventoryFolderAsync`, `createNotecardAsync`,
  `saveNotecardText`, or `copyTaskInventoryToFolder`
  (only the wire `Messages.createInventoryFolder` and
  attachment rez exist) — so the unpack engine and the
  editor save path CANNOT be built in the shell this
  cycle. They are recorded as C342-B1 / C342-B2, not
  worked around.
- The Android leg's parity spec
  (`mirror-inventoryshopping-parity-spec.md`) did NOT
  exist when this leg started — worked from the
  Android blobs directly, per the brief.

## What landed

- `Linkpoint/MacInventoryShoppingTools.swift` (new):
  `MacNotecardEditMode` (create / edit),
  `MacUnpackProgressState` (idle / working / done /
  error, verbatim cases), `macTextureDataToCGImage`
  (bottom-up RGBA8 flip loop, verbatim),
  `macCopyToClipboard` (NSPasteboard),
  `MacInventoryUnpackBanner` (Working / Done / Error
  copy verbatim; Idle renders nothing),
  `MacInventoryTexturePreview` (1x / 2x / 4x presets,
  trackpad pinch + drag pan clamped [1,4] / [-360,360],
  checkerboard toggle, dimensions + alpha line, UUID
  copy, Retry), `MacInventoryNotecardEditor` (title on
  Create, UTF-8 byte count, dirty line, Save disabled
  via the nil `onSave` seam while C342-B2 is open).
- `Linkpoint/MacInventory.swift`: `MacInventoryPrimaryTapDecision`
  gains `.openTexturePreview`; texture (0) maps to it.
- `Linkpoint/MacInventorySessionAdapter.swift`:
  `unpackProgress` + `dismissUnpackProgress()`;
  texture-preview state + `requestTexturePreview` /
  `retryTexturePreview` / `closeTexturePreview` (fetch
  reports O185-2, open-and-report pattern); `notecardEditorMode`
  + open/close; C342-B1/B2 added to the header BASE GAPS.
- `Linkpoint/MacInventoryView.swift`: banner under the
  search field; "New Notecard" header button; texture tap
  → preview; menu rows "Preview Texture" (texture),
  "Edit Notecard" (notecard), "New Notecard Here"
  (folder), "Unpack Box (Rez & Copy Contents)" (object,
  DISABLED with the C342-B1 reason, D83-5); preview +
  editor sheets; "Edit" in the notecard reader. One
  real defect was caught by hand-trace before
  committing: the reader's onEdit called
  `closeNotecard()` BEFORE reading `notecardBody`, which
  would have zeroed the editor's initial text — the body
  is now captured first.
- `Linkpoint.xcodeproj/project.pbxproj`: one new file
  (IDs `...155`, next after the `...154` max): PBXBuildFile
  + PBXFileReference + group child + Sources phase entry.
- This record (`docs/MIRROR-CYCLE-342.md`) and the parity
  spec (`docs/INVENTORY-SHOPPING-TOOLS-MACOS.md`); C342-B1/B2
  also recorded in `docs/INVENTORY-MUTATIONS-ACTIONS-MACOS.md`.

## Verification

- Android source re-read in full this cycle from fresh
  `a60b1d1c`-tree blobs (`InventoryShoppingToolsUi.kt`,
  `InventoryActionLogic.kt`) + the commit's
  `InfoScreens.kt` / `ViewerHost.kt` / core
  `ViewerSession.kt` patch hunks; the action-logic delta,
  banner copy, editor rules, flip loop, and zoom/pan
  clamps were transcribed against those sources.
- `swift_balance` (fixed Apple `vectors.py`, cycle-73
  stack machine) BALANCED on all four touched Swift
  files (`MacInventoryShoppingTools.swift`,
  `MacInventory.swift`, `MacInventorySessionAdapter.swift`,
  `MacInventoryView.swift`).
- Test vectors: an independent Python re-implementation
  of the KOTLIN logic (`/tmp/c342-shopping-vectors.py`,
  written from the Kotlin source, not from the Swift) —
  ALL 41 PASS: tap decisions (incl. the
  `InventoryActionLogicTest` delta expectations), asset
  labels, RGBA flip (2x2 / 1x1 / 1x3 + guards), editor
  byte-count / dirty / canSave (incl. multi-byte UTF-8),
  banner copy per state + dismiss rule, zoom/pan clamps.
  The Swift was traced against the vector battery by
  hand (no Swift compiler on this VM): tap switch,
  flip index math, `utf8.count`, `isDirty` / `canSave`,
  banner titles, zoom clamp + pan clamp. One trace note:
  V28 (saving blocks Save) has no Swift counterpart by
  design — there is no async save until C342-B2 lands,
  so there is no `saving` state to block on; and the
  macOS pinch value is absolute-from-gesture-start where
  Android multiplies increments — the [1,4] clamp rule
  itself is identical.
- pbxproj referential validation: parens/braces/
  brackets balanced (0/0/0); new IDs `...155`
  present in all four places (5 occurrences — the def
  line carries the id twice); buildfile defs 246→247,
  in-Sources 243→244, fileRef defs 247→248, Sources
  phase entries 243→244, referenced fileRefs 242→243
  (+1 each — the `...12E` collision still accounts for
  the 242-vs-243 gap), unreferenced defs 5→5 unchanged.
  The `...12E` lines were NOT touched (0 lines in the
  diff) — the pre-existing id collision stands exactly
  as before; coordinator's call, out of this chunk's
  scope.
- Push gate, verified fresh before pushing: remote head
  `5c4aed28` (cycle-341 record fill), tree
  `6f34d361` == local HEAD tree — local parent tree ==
  remote tree. No Xcode on this VM — Apple proof
  pending, as in prior cycles. No live-socket tests; no
  OpenSim leg needed (no new grid call exists in this
  chunk — the unpack engine and the texture/notecard
  fetches are the pending base surfaces). No downloads.
  Disk: 55 GB free at cycle start — AT the 55 GB floor.
  Source-only, nothing to clean from this leg's side.
- Base-seed untouched (U-67 in flight) — read-only
  verification only. No WORK-QUEUE claim. No iOS code
  written or copied. Lock: Apple session 897 COMPLETE
  ~23:05 CST — the shared Apple STATE.md was NOT edited
  by this leg (per convention) and the iOS checkout was
  not touched; all work is confined to mac-seed.

## Pending / not claimed

- C342-B1 — the Quick Unpacker engine (base rez-to-ground
  + task-inventory fetch + `MoveTaskInventory` sender):
  banner + state land, "Unpack Box" disabled until it
  lands. For the coordinator / base loop to claim.
- C342-B2 — the notecard editor's save path (base
  `createNotecardAsync` / `saveNotecardText`): editor
  dialog + model land, Save disabled until they land.
- O185-2 — the texture preview's fetch (GetTexture +
  J2K decoder): the sheet opens and reports it with
  Retry; the RGBA8 → CGImage conversion is built and
  vector-tested, ready for the fetcher.
- The rest of `a60b1d1c` — QuickPrefsDrawer,
  `PresenceAndLogsUi` Alt Switcher, `wearFolderOutfitItems`,
  `AddAnimationToAoDialog`, login changes beyond saved
  accounts, WorldScreen rework, core presence/AO changes.
- Xcode compile + on-device run — Apple proof pending
  (no Xcode on this VM). First-Xcode-build items carry
  over; this chunk adds: `CGImage` from raw RGBA8
  (`CGImageAlphaInfo.last` + `.byteOrder32Big`),
  `Image(decorative: CGImage, scale:)` resizable use,
  `MagnificationGesture.simultaneously(with:)` combined
  gesture, `Canvas` checkerboard fill.
- D243 NOT landed — untouched, as directed.
- The pre-existing `...12E` pbxproj id collision —
  coordinator's call, not fixed here.
- Base-seed untouched (U-67 in flight).

## Landing

- Local commit: `b7312f38eaddd16811a59673b62320e98abd7c0b`
  (tree `a2e39237e92d1d19b5fd46e8a269d9e0b60ea507`)
- Remote commit: `f380fb50c87014ab825c4011a704a4ae9430758f`
  (tree `a2e39237e92d1d19b5fd46e8a269d9e0b60ea507` == local tree; parent exactly
  `5c4aed2837221c64ffe02b84ee6833a0e977be24`; branch main
  now at `f380fb50` — verified by fresh readback).
- Remote head before push: `5c4aed2837221c64ffe02b84ee6833a0e977be24` (tree
  `6f34d361053878aecfe42b39d40ba4ad14831356` == local parent tree — push gate satisfied, re-read
  fresh immediately before pushing).
