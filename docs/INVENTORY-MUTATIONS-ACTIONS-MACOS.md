# AISv3 inventory mutations + item actions — macOS

Cycle 83, 2026-12-02 ~20:03–20:45 CST. Target: Android PR #15
("feat(inventory): wire AISv3 inventory mutations and item
actions in InventoryScreen"), merged on Linkpoint-Android main
as `e2a91ee2` (parents `03109733` + `8c7f03f7`, merged
2026-12-03T01:27:39Z; 20 files, +2961/−418). The file list was
verified against the merge diff e2a91ee2 vs first parent
03109733 via the GitHub API (compare endpoint, merge base =
03109733), never from the PR summary alone. Durable trunk copies
at ref e2a91ee2 in
`hidden_files/c83-ref-android/` (blob SHAs: AisClient.kt
`37cb7bf3`, CachingHttp.kt `88b0bd44`, Caps.kt `7be92929`,
Http.kt `dd8afede`, InfoScreens.kt `0e590f5a`,
InventoryActionLogic.kt `fddd7cee`,
InventoryRepository.kt `aa062e49`, Models.kt `46da44b2`,
NotecardParser.kt `968344d0`, OkHttpViewerHttp.kt
`5c4e6e28`, tools/NotecardParser.kt `db236b41`,
UdpInventoryDataSource.kt `1c04e339`, ViewerSession.kt
`6182b7c2`).

RESTRICTION (s287): PR #6's merge `9d206282` is a FLAGGED fetch
— Joe's go-ahead to process it is still pending. This cycle
mirrors ONLY the PR #15 branch changes. No PR #6 content was
checked out, fetched, built, or mirrored.

## What PR #15 is

The trunk's InventoryScreen becomes a daily inventory
workspace: global search across loaded folders/items, folder
and item organization actions (create / rename / move / move
to Trash / delete permanently / empty Trash), primary-tap
routing (landmark → teleport confirm, notecard → UTF-8 reader
with SLurl chips, everything else → action sheet), and the
core half underneath it: `Caps.InventoryAPIv3` in WANTED,
`Http.request(method, …)` with WebDAV verbs + a TCP/TLS
fallback for verbs HttpURLConnection rejects,
`HttpAisTransport` (405/501 → `AisCapabilityUnavailableException`),
`AisClient` rename/move/purge verbs, a unified
`InventoryRepository.withFallback`, a real-packet
`UdpInventoryDataSource`, `InventoryState` helpers, and a
byte-accurate `NotecardParser`.

## Base surface (already there — verified read-only, NOT re-landed)

The trunk's core half mostly duplicates what linkpoint-base
already has (base-seed HEAD `9ab9dd4c`, local read; remote base
main `f251ca87` at cycle start, U-67 in flight). The macOS piece
wires against the base surface below; the adapter pins are in
`MacInventorySessionAdapter.swift`.

| Trunk PR #15 piece | Base equivalent (already landed) |
|---|---|
| Caps WANTED += `InventoryAPIv3` (Caps.kt:20) | Caps.kt:35 — WANTED already lists it |
| `Http.request(method, …)` default routing (Http.kt:34) | net/Http.kt:71 — `request` already exists (U-22), GET/POST default routing, `UnsupportedOperationException` for other verbs |
| `HttpAisTransport` 405/501 → unavailable (AisClient.kt:131) | inventory/AisClient.kt:154 — same mapping, same message; also maps `UnsupportedOperationException` → 501 |
| `AisClient` create/copy/move-category/delete (AisClient.kt:193) | inventory/AisClient.kt:193 — same verbs, plus generic `updateItem` (:309) / `updateCategory` (:319) PATCH and `createLink` (:285) |
| `InventoryRepository` AIS-first + UDP fallback (InventoryRepository.kt) | inventory/InventoryRepository.kt:48 — `routed` / `routedIdempotent`; rename via PATCH (:117/:124), move always UDP (:194/:198), copyCategory via AIS COPY (:228) |
| `UdpInventoryDataSource` real packets (UdpInventoryDataSource.kt) | inventory/UdpInventoryDataSource.kt:31 — real `Messages` dispatch, operation log kept |
| `ViewerSession` mutation verbs (ViewerSession.kt:2200–2560) | ViewerSession.kt — `inventory` flow (:147), `fetchInventoryFolder` (:3981), `createInventoryFolder` (:4362), `deleteInventoryItem` (:4382), `deleteInventoryFolder` (:4408), `renameInventoryItem` (:4434), `renameInventoryFolder` (:4449), `updateInventoryItem` (:4469), `updateInventoryFolder` (:4492), `moveInventoryItem` (:4518), `moveInventoryFolder` (:4531), `createInventoryLink` (:4550) |
| Landmark teleport + gesture play (InfoScreens.kt bottom sheet) | `teleportToLandmark(landmarkId:)` (:2780), `playGesture(itemId:)` (:2828) |
| `CachingHttp.request` (CachingHttp.kt:62) | No base equivalent file — the mac shell does not use CachingHttp (it has MacDiskCache / MacStreamingCacheController); not needed |

## Trunk-vs-base divergences (recorded, not papered over)

- D83-1: the trunk carries TWO asset-label tables that disagree
  on capitalisation — `InventoryActionLogic.assetTypeLabel`
  ("Calling card", "Body part", InventoryActionLogic.kt:60)
  and the offers table ("Calling Card", "Body Part", trunk
  Models.kt:201, ported in MacGroupChat.swift as
  `macAssetTypeLabelFor`). Inventory rows use the inventory
  table (`macInventoryAssetTypeLabel`); the offers table stays
  the offers table. Do not unify them — the trunk's own tests
  pin both spellings.
- D83-2: teleport takes different ids. The trunk calls
  `teleportToLandmark(assetId, name)` (ViewerSession.kt, the
  asset id); the base sends TeleportLandmarkRequest (Low 65)
  with the landmark's INVENTORY ITEM id
  (`teleportToLandmark(landmarkId:)`, base ViewerSession.kt:2780).
  The adapter passes the item id.
- D83-3: moves are always UDP in the base (rule 4 —
  `InventoryRepository.moveItem/moveFolder` are UDP-only, base
  InventoryRepository.kt:194-198), while the trunk's new
  `AisClient.moveItem` speaks AIS MOVE with UDP fallback. The
  adapter calls the base verbs, so macOS moves ride UDP even
  where the region offers AISv3 — same wire behaviour the base
  chose for every shell, not a macOS deviation.
- D83-4: the trunk's `UrlConnectionHttp` needs a raw TCP/TLS
  socket for PATCH/MOVE/COPY because HttpURLConnection rejects
  those verbs (Http.kt:107-110). macOS needs no such fallback:
  the NSURLSession actual sets `HTTPMethod = method` verbatim
  (base appleMain HttpNSURLSession.kt:95), so all five WebDAV
  verbs work natively. The mac shell carries no raw-socket code.
- D83-5 (this cycle's uniform rule): rows whose base verb
  exists are live; rows whose base verb is missing are shown
  DISABLED with the one-line base follow-up reason, never
  omitted and never faked live. (Cycle 82 omitted the Block
  button entirely; here the verbs are all in the trunk and the
  follow-ups are filed, so the disabled rows document the gap
  in the UI itself.)
- D83-6: the trunk's `OkHttpViewerHttp` (OkHttpViewerHttp.kt)
  is Android-only. macOS uses the base `NSURLSessionHttp`
  actual via `createHttp()` — the shell never constructs its
  own Http for inventory.

## macOS translation

| Trunk (Android/Compose) | macOS (Swift/SwiftUI) |
|---|---|
| `InventoryScreen` LazyColumn + bottom sheet | `MacInventoryView`: `NavigationSplitView` — folder tree sidebar + contents detail, resizable desktop window (1000×680), Window menu entry (Ctrl+Cmd+I), session-screen Inventory button |
| Bottom sheet (`InventoryActionBottomSheet`, InfoScreens.kt:811) | Right-click context menu + each row's More menu — same rows, same capability gating (`MacInventoryActionLogic.capabilitiesFor`) |
| Long-press opens actions | Right-click / More menu opens actions; primary tap on a plain item has nothing further to open (the menu IS the surface) |
| Search `OutlinedTextField` "Filter this folder…" → global | Search field in the detail header, ⌘F to focus; non-blank query searches all loaded folders/items, header shows "Search Results", search hits open via `navigationPathTo` + clear |
| Create / rename / move / delete dialogs (AlertDialog) | Sheets: create-folder sheet, rename sheet, move-destination picker sheet (searchable, breadcrumb per row, current parent marked unpickable); permanent-delete and landmark-teleport confirms are alerts |
| Notecard reader modal (AlertDialog + SelectionContainer) | `MacInventoryNotecardReader` sheet: selectable text, SLurl chips set `slurlDeepLink.pendingTeleportPrompt` (the app's existing confirm sheet asks first), Retry on error |
| `runMutation` busy spinner + error live region | Adapter `mutationBusy` (ProgressView) + `lastError` red error line with `.accessibilityLiveRegion(.polite)` |
| Folder/item rows with MoreVert menus | Folder/item rows with `ellipsis.circle` More menus + context menus; landmark/notecard leading icons (`mappin` / `doc.text`) |
| `InventoryActionLogic` (InventoryActionLogic.kt) | `MacInventoryActionLogic` in MacInventory.swift — verbatim port, checked against the trunk's InventoryActionLogicTest contract |
| `InventoryState` helpers (Models.kt:61-240) | `MacInventoryState` methods in MacInventory.swift — verbatim port (the base's `InventoryState` carries only `children`; F83-B1) |
| `NotecardParser` (inventory/NotecardParser.kt) | `MacNotecardParser` in MacInventory.swift — byte-level port on `[UInt8]` (BOM, brace-depth `Text length` scan, trailing-NUL strip, CRLF→LF), checked against the trunk's NotecardParserTest contract |
| `ToolsNotecardParser.extractSlurls` regex | `macSlurls(in:)` in MacInventory.swift — the trunk regex verbatim, each candidate parsed by the existing `MacSlurlParser.parse`, deduped first-seen |
| `ViewerHost` OkHttp switch (ViewerHost.kt) | Not applicable — macOS uses the base NSURLSession actual (D83-6) |
| `MockGrid` notecard over ViewerAsset (`?notecard_id=`) | No live-socket MockGrid tests on macOS; the local-OpenSim leg is the HTTP-404 probe only (vectors K9) |

## Files (linkpoint-mac only)

- `Linkpoint/MacInventory.swift` (new) — pure models + pure
  logic: caps/verb pins, asset-type table, `MacInventoryFolder`
  / `MacInventoryItem` / `MacInventoryState` + the ten
  `InventoryState` helpers, `MacInventoryTarget` /
  `MacInventoryActionLogic` / capabilities, `MacNotecardParser`,
  `macSlurls(in:)`.
- `Linkpoint/MacInventorySessionAdapter.swift` (new) —
  `ObservableObject`, 1 s poll, `attach` / `detach` /
  `resetOnDisconnected`, navigation + fetch-on-open, all
  mutation verbs through the base session, unavailable stubs
  for the F83-B2–B6 verbs. FIRST XCODE BUILD banner lists
  every export spelling to confirm.
- `Linkpoint/MacInventoryView.swift` (new) —
  `MacInventoryView` (`NavigationSplitView` tree + detail +
  search), folder/item rows, action menu, create/rename/move
  sheets, delete/landmark alerts, notecard reader sheet.
- `Linkpoint/LinkpointApp.swift` — `inventoryAdapter`
  `@StateObject`, `WindowGroup(id: "inventory")` (1000×680),
  Window menu `Inventory` entry (Ctrl+Cmd+I), SessionView
  parameter.
- `Linkpoint/SessionView.swift` — `inventoryAdapter`
  parameter, `Inventory` button, Log Out reset.
- `Linkpoint/ViewerMode.swift` — `MacViewerModeWindowEntry.inventory`
  case (hides in Simplified mode like Groups).
- `Linkpoint.xcodeproj/project.pbxproj` — the three new files,
  ids `…F7`/`…F8`/`…F9`; live max now F9, next claim from FA.
- `docs/INVENTORY-MUTATIONS-ACTIONS-MACOS.md` (this file).
- `docs/MIRROR-CYCLE-83.md` — the leg record.

## Base follow-ups recorded (not landed)

- F83-B1 — base `InventoryState` has no Trash / protected /
  subtree / breadcrumb / search / eligible-target helpers and
  `InventoryFolder` has no `isProtectedDefault` (base
  model/Models.kt:137-145, model/InventoryFolder.kt); the shell
  computes them in MacInventory.swift. Also the trunk's
  dedicated `AisOperations.renameFolder/renameItem/moveItem/
  purgeFolder` have no base equivalent — the base renames via
  generic PATCH (`updateItem`/`updateCategory`) and moves
  always over UDP (D83-3) — and the trunk's
  `extractIdFromResponse` gains (`category_id`, LLSD-XML
  branch, AisClient.kt:295-355) are not in the base client.
- F83-B2 — base has no purge verb: no `purgeInventoryFolder`,
  no `PurgeInventoryDescendents` sender in the session (the
  trunk's `purgeInventoryFolderAsync`, ViewerSession.kt:2478).
  Empty Trash is disabled in the view until it lands.
- F83-B3 — base has no `fetchNotecardText` (trunk
  ViewerSession.kt:2518, ViewerAsset `?notecard_id=` + disk
  cache) and no NotecardParser anywhere. The reader UI +
  parser are built; the fetch returns `.unavailable` until it
  lands.
- F83-B4 — base has no wear verb for clothing / body parts (no
  `attachInventoryItem` / `wearInventoryItem` anywhere in
  base). The Wear row is disabled until it lands.
- F83-B5 — base has no wear/attach verb for objects:
  `rezAttachment` (ViewerSession.kt:3571) needs the agent id as
  owner, and `ViewerSession.agentId` is private (:708). Either
  a dedicated base verb or a public agent id unblocks it.
- F83-B6 — base has no gesture-activate verb (only
  `playGesture`, :2828). Activate Gesture is disabled until it
  lands.
- C342-B1 (cycle 342) — base has no Quick Unpacker engine:
  no rez-to-ground verb (`rezInventoryItem` is trunk-only),
  no task-inventory fetch (`requestTaskInventory` /
  `inspectObject`), and no `MoveTaskInventory` sender
  (`copyTaskInventoryToFolder` is new in the trunk's own
  `a60b1d1c` core half and is not in linkpoint-base). The
  banner + `MacUnpackProgressState` land in the shell; the
  "Unpack Box" menu row is disabled until the base surface
  lands. See `docs/INVENTORY-SHOPPING-TOOLS-MACOS.md`.
- C342-B2 (cycle 342) — base has no notecard create/save
  verbs (`createNotecardAsync` / `saveNotecardText`, both
  new in the trunk's `a60b1d1c` core half, two-step
  `UpdateNotecardAgentInventory` capability upload). The
  editor dialog + model land in the shell; Save stays
  disabled until they land. The notecard READ path is the
  older F83-B3 gap, unchanged.

## Open items

- O-83-1 first Xcode build pins (adapter banner).
- O-83-2 session-cycle attach: nothing in the tree calls
  `inventoryAdapter.attach(session:)` yet (same as
  `groupChatAdapter` today) — the session cycle is the caller.
- O-83-3 no live inventory leg (Joe-gated): needs a live
  session + a grid offering InventoryAPIv3 or UDP inventory;
  the MockGrid notecard-over-ViewerAsset shape
  (`?notecard_id=`, trunk MockGrid.kt) is the live-leg target
  once the base lands F83-B3.
- O-83-4 the trunk's `createFolder` sends `type_default`
  (AisClient.kt:201) and the trunk preserves system-folder
  `typeDefault` across fetch merges (ViewerSession.kt fetch
  merge); the base does neither — watch for a system folder
  losing its type after a refetch (the base follow-up is
  F83-B1's tail).
- O-83-5 the trunk's self-echo dedup window tweak
  (`-2000..10000`, ViewerSession.kt group chat) and the
  `appendGroupChatEntry`-before-send reorder are trunk-only
  fixes outside this cycle's target — the iOS/macOS group-chat
  legs do not carry them; note for a later cycle.
- O-83-6 `AreaSearchSessionAdapter`'s `Uuid.fromString` with
  `if let` looks wrong (throwing, not failable) — carried from
  cycle 82; this cycle uses failable `parse`.
