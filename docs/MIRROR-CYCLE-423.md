# Mirror cycle 423 (macOS) — PR #59 AgentWearablesUpdate/COF foundation

Target: Android `46ea14d6dba81f3f0d77d3616222c9c693d20d64`
(PR #59 merge, "Wire AgentWearablesUpdate and Current Outfit
Folder sync", +1346/-100: ViewerSession +480/-41, Messages
+45, Wire +1, Models +11, RlvaEngine +5/-1, UI +188/-51,
tests +603 — read exactly via PAT gh.py, STATUS 200) onto
cycle 422 (remote 77c55b5d record). Disk 68 GB free.

PR #59 is the distinct foundation PR #69 (cycle 422) built
on, not superseded by it. Cycles 420-422 carried wearable
resolution, the d5c reconciliation and the #69 delta; the
foundation below was still missing on macOS.
ThemedToolChrome hunk is Android UI chrome, out of scope.

## Foundation delta (exact)

- Wire: `AgentWearablesUpdate` Low 382 (request 381,
  is-now-wearing 383); encode truncates to 255 entries,
  u32 serial + u8 count + (item, asset, slot code) entries;
  decode skips unknown slot codes, blank names.
- Worn map: server update accepted only for self/null agent,
  serial advances to max(current, incoming+1), null items
  skipped, duplicate slot last-wins, wholesale replace,
  name = entry / loaded item / previous same slot+item /
  slot label. Request-once on connect (flag set before send,
  so a missing circuit consumes it). Reset empties worn +
  clears synced (serial reset is PR #69, cycle 422).
  Transmit sorts by slot code, serial then increments,
  AgentIsNowWearing follows with the same list.
- `FT_CURRENT_OUTFIT = 46` COF lookup; `AT_LINK = 24`,
  `AT_LINK_FOLDER = 25` constants.
- Foundation resolution: single-step link resolve (unloaded
  target returns the link — distinct from cycle-420 chain
  and cycle-422 synthesis, all three kept named); slot
  resolve 13->body-part else SHAPE, 5->non-body-part else
  SHIRT, unresolved link/other -> nil.
- RLVa: layer-specific `canAddOutfit`/`canRemoveOutfit`
  (blanket or `addoutfit:<layer>`), `canModifyOutfit` =
  blanket add AND remove.
- `wearItem` (slot + layer guards, replaced-id reporting,
  object/mesh 6/49 attach route, unsupported refusal),
  `takeOffWearable` (mandatory notice, layer guard, stale
  COF links), `takeOffWearableItem` (worn hit delegates;
  COF-only entry removed alone), `attachInventoryItem`
  routing (5/13 -> wear, else blanket-add-gated rez).
- `syncCofAddItems`: replaced stale links first,
  already-linked skip, link invType 18 for 5/13 else own
  invType, base-outfit AT_LINK_FOLDER (invType 8) replacing
  old folder links. Foundation `createInventoryLink`: AIS
  name/desc truncated to 254, any AIS failure falls to UDP,
  UDP returns a random UUID (both changed by PR #69 —
  cycle-422 plan governs the later form).
- `wearOutfitFolder(replace)`: replace needs blanket
  modify, add-only blanket add; mandatory preserved unless
  replaced; COF folder/non-body links stale, attachments
  detached; per-slot RLVa skips; transmit only on change;
  base-folder link only in replace. `wearFolderOutfitItems`
  count plan with blanket-add gate.
- UI: worn list sorted by slot code, name fallback to slot
  label, mandatory take-off disabled, BoM flag; worn
  attachments = COF items neither worn nor linking to worn.

## What landed (macOS)

- `Linkpoint/MacInventory.swift` only (no new file, no
  pbxproj change — shared fileRef ...12E defect untouched):
  `MacAgentWearablesFoundation` (wire codec plan, worn-map
  apply/request/reset/transmit, foundation resolution, RLVa
  layer guards, wear/take-off/attach decisions, COF add
  plan, create-link foundation plan, outfit-folder plans,
  display entries), 32 pinned cycle-423 vectors
  (420/421/422 vectors unchanged).
- Live wiring unchanged: wear/take-off/outfit actions remain
  base-verb-gated, policy ready for the desktop outfit
  window / context menus / menu bar, not faked live.
  macOS parameters only; no iOS shell copy. Base untouched
  (U-67).

## Verification

- swift_balance (vectors.py import) `([], 0)`.
- No Xcode/swiftc — Apple proof pending,
  UNVERIFIED-ON-APPLE; vectors pinned, not executed.

## Catch-up

- Base session verbs: AgentWearablesUpdate send/parse,
  AgentWearablesRequest, wear/take-off/detach, AISv3 + UDP
  link creation, COF mutation — to live-wire outfit window /
  menu-bar actions (same base gap as cycle 422).
- Base `InventoryItem.flags` exposure + adapter pass-through.
- RLVa restriction source feeding the layer guards live.

Landed: remote `dcc4301b408d5f96a26187734109322cff13e618`
(parent `77c55b5d`, tree `28f64897084578e73f7d59902edf03653d4bc5aa`),
verified by fresh commit readback (2 files).
