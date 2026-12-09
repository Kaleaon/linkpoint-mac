# Inventory shopping tools — macOS parity spec (mirror cycle 342)

The Quick Unpacker for boxed items + shopping tools UI half
of Android `a60b1d1c` ("feat(viewer): add new UI layout packs
and movement preferences", v2.0.0.106 "Linkpoint 2.0.4").
Cycle 337 mirrored its theme data, 338 its movement half,
339 its D261 AO half, 340 its ChatLogStore half, 341 its
SavedAccountProfiles half; this cycle takes the
`InventoryShoppingToolsUi.kt` half only. The rest of
`a60b1d1c` (QuickPrefsDrawer, `PresenceAndLogsUi` Alt
Switcher, login changes beyond saved accounts, WorldScreen
rework, core ViewerSession presence/AO changes) is NOT
mirrored here — queued follow-ups for later cycles. The
movement enums in the same Android files were already
mirrored in cycle 338 and are NOT re-done; `wearFolderOutfitItems`
and `AddAnimationToAoDialog` (same commit, different surfaces)
are NOT this cycle.

## Android source (verified this cycle, not trusted from the brief)

- `app/.../ui/InventoryShoppingToolsUi.kt`, blob
  `e9572564b1394f1b530199c857d08d0042772a71`
  (609 lines, 25,891 B) — fetched fresh from the
  `a60b1d1c` tree (`ac97d8af`) via the GitHub API this
  cycle and read in full: `NotecardEditMode`,
  `textureDataToImageBitmap`, `InventoryTexturePreviewDialog`,
  `NotecardEditorDialog`, `InventoryUnpackStatusBanner`.
- `app/.../ui/InventoryActionLogic.kt`, blob
  `0f92479c3d5cf3204428bf1b49edf6e235543d9a`
  (156 lines, 5,802 B) — fetched fresh; the commit's delta
  is `OPEN_TEXTURE_PREVIEW` (texture tap opens the preview
  instead of the action sheet) plus the named constants
  `ASSET_TEXTURE = 0` and `ASSET_ANIMATION = 20`.
- `app/.../ui/InfoScreens.kt` diff (from the commit patch):
  the call sites — texture-preview + editor state in
  `InventoryScreen`, the banner under the search field,
  "New Notecard" toolbar button, "New Notecard Here" +
  "Unpack Box (Rez & Copy Contents)" (object items only)
  in the action sheet, "Edit" in the notecard reader.
- `app/.../viewer/ViewerHost.kt` diff (from the commit
  patch): the unpack engine — `UnpackProgressState`
  (Idle / Working / Done / Error), `unpackBoxItem` (rez
  in front of avatar → wait for the new object → inspect
  + task inventory → create matching folder → copy
  contents → delete temp box), `dismissUnpackProgress`.
  The engine's session calls (`rezInventoryItem`,
  `requestTaskInventory`, `inspectObject`,
  `deleteObject`) pre-date this commit in the trunk's
  core; `copyTaskInventoryToFolder`,
  `createNotecardAsync`, `saveNotecardText` are NEW in
  this commit's core half.
- The Android leg's parity spec
  (`mirror-inventoryshopping-parity-spec.md`) did NOT
  exist when this leg started — worked from the Android
  blobs directly, per the brief.

## What the trunk does (contract)

- Primary tap: landmark → teleport confirm, notecard →
  reader, texture (0) → zoomable preview, anything else →
  action sheet. (`InventoryActionLogicTest` delta pins
  the texture item → preview and the object item → sheet.)
- Texture preview: J2K decode via `host.textures.awaitTexture`,
  bottom-up RGBA8 flipped upright, 1x / 2x / 4x presets,
  pinch/pan zoom clamped to [1, 4] / [-360, 360], alpha
  checkerboard toggle, "W × Hpx · RGBA (alpha) / RGB
  opaque" line, asset UUID + Copy UUID, Retry on error.
- Notecard editor: Create (folder + title + body) or Edit
  (item + initial text); byte count is UTF-8 bytes;
  dirty = Create, or body != initial; Create needs a
  non-blank title; save via `createNotecardAsync` /
  `saveNotecardText` (two-step
  `UpdateNotecardAgentInventory` capability upload).
- Unpack banner: Idle renders nothing; Working shows
  "Unpacking \<name\>" + step label with a spinner;
  Done shows "Unpacked \<name\>" + summary; Error shows
  "Could not unpack \<name\>" + reason; dismiss only
  once not Working.
- Unpack engine steps (for the base claim): rez box in
  front of avatar → wait for the new scene object →
  inspect + request task inventory → create a folder
  named after the box → copy each entry via
  `MoveTaskInventory` → delete the temp box → Done with
  "Copied N item(s) into \"\<name\>\"." Empty contents →
  delete box + Error ("No copyable items … it may use a
  touch-to-unpack script"). Box never rezzes → Error
  ("Box did not rez here. Check that this parcel allows
  building/rezzing, or move to a sandbox.").

## macOS translation

- `Linkpoint/MacInventoryShoppingTools.swift` (new):
  `MacNotecardEditMode`, `MacUnpackProgressState`
  (verbatim cases), `macTextureDataToCGImage` (the flip
  loop, verbatim; `CGImageAlphaInfo.last` — the trunk's
  ARGB_8888 copy is likewise not premultiplied),
  `MacInventoryUnpackBanner`, `MacInventoryTexturePreview`
  (trackpad pinch + drag pan instead of phone pinch;
  `NSPasteboard` instead of `LocalClipboardManager`),
  `MacInventoryNotecardEditor` (Save takes an optional
  `onSave` seam — nil until the base lands C342-B2).
- `MacInventory.swift`: `MacInventoryPrimaryTapDecision`
  gains `.openTexturePreview`; texture (0) maps to it.
  (`ASSET_TEXTURE` / `ASSET_ANIMATION` constants already
  existed here; the label table is unchanged.)
- `MacInventorySessionAdapter.swift`: `unpackProgress`
  state + `dismissUnpackProgress()`; texture-preview
  state (`previewingTexture` / image / dimensions /
  loading / error) + `requestTexturePreview` /
  `retryTexturePreview` / `closeTexturePreview`;
  `notecardEditorMode` + open/close.
- `MacInventoryView.swift`: banner under the search
  field; "New Notecard" header button; texture tap →
  preview; menu rows "Preview Texture" (texture),
  "Edit Notecard" (notecard), "New Notecard Here"
  (folder), "Unpack Box" (object, DISABLED — C342-B1);
  preview + editor sheets; "Edit" in the notecard
  reader (captures the body BEFORE closing the reader).
- `Linkpoint.xcodeproj/project.pbxproj`: one new file
  (IDs `...155`, next after the `...154` max).

## Base follow-ups (not landed, not worked around)

- C342-B1 — the Quick Unpacker engine: base has no
  rez-to-ground verb, no task-inventory fetch, and no
  `MoveTaskInventory` sender. Banner + state land;
  "Unpack Box" is disabled with this reason (D83-5).
- C342-B2 — the notecard editor's save path: base has no
  `createNotecardAsync` / `saveNotecardText`. Editor
  dialog + model land; Save stays disabled with this
  reason. The notecard READ path is the older F83-B3
  gap, unchanged.
- O185-2 (pre-existing) — the texture preview's fetch:
  macOS has no texture fetcher (no GetTexture client,
  no J2K decoder). The preview sheet opens and reports
  that reason with Retry, the same open-and-report
  pattern as the notecard reader (F83-B3).

## Out of scope (not this cycle)

- `QuickPrefsDrawer.kt`, `PresenceAndLogsUi.kt` (Alt
  Switcher list), `wearFolderOutfitItems`,
  `AddAnimationToAoDialog` — same commit, later cycles.
- The `...12E` pbxproj id collision — coordinator's
  call, not fixed here.
- Base-seed untouched (U-67 in flight) — read-only
  verification only. No WORK-QUEUE claim by this leg;
  C342-B1/B2 are recorded here + in the adapter header
  + in `docs/INVENTORY-MUTATIONS-ACTIONS-MACOS.md` for
  the coordinator / base loop to claim.
