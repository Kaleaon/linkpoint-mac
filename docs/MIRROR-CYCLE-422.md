# Mirror cycle 422 (macOS) — AgentWearablesUpdate / COF sync

Target: Android `16c129fbc5417c03ff814d7e8562abf64309d16b`
(PR #69 merge, "Wire AgentWearablesUpdate and Current Outfit
Folder sync"; parents 9038f39c + e9a431ae; ViewerSession.kt
+110/-50, AisClient.kt +38, InventoryRepository.kt +13,
UdpInventoryDataSource.kt +30, Models.kt +11/-1, Messages.kt
+3/-2, tests +487 — read exactly via PAT gh.py, STATUS 200)
onto cycle 421 (remote 95b8a11e record). Disk 68 GB free.

PR #59 overlap: same title, merged earlier 2026-12-10
(46ea14d6). PR #69 is a distinct later delta on top of it,
not a superseding duplicate — this cycle mirrors the #69
delta only. ThemedToolChrome disabled-chip colour hunk is
Android UI chrome, out of this contract's scope.

## Delta (exact)

- Models: `WearableType.isMandatoryBodyPart` (SHAPE/SKIN/
  HAIR/EYES), `rlvaName` (lowercase enum name for
  `@addoutfit:`/`@remoutfit:`), `WornWearable.type` alias;
  worn mandatory now via the slot property.
- Wearable serial resets to 1 on login-state reset and on
  logout/disconnect teardown.
- `AgentWearablesUpdate` parse guards: missing count byte
  -> 0; entry needs 33 bytes, truncated tail stops parsing.
- `resolveLinkedItem`: unloaded AT_LINK target synthesizes
  unwrapped item (id = target; invType 18 body-part code
  -> 13 else 5 — SHAPE code 0 reads 13 here; invType 6 ->
  6; else link's assetType; assetId from worn match).
- COF sync serialized on one mutex: sync-links whole op,
  take-off stale set recomputed inside the lock, empty
  remove returns before locking.
- `createLink` via repository: AISv3 POST
  `category/<folderId>` `{"links":[{linked_id,type,
  inv_type,name,desc}]}` (untruncated), UDP
  `LinkInventoryItem` fallback returning target id;
  defaults assetType 24 / invType 18; session parses
  returned UUID else random.
- `detachInventoryItem`: worn wearable (direct or via COF
  link target) routes to take-off (mandatory + RLVa
  `@remoutfit` guards); else RLVa `@detach` refusal, detach
  COF-link target, stale COF links removed under mutex.
- `removeWearable` alias for `takeOffWearable`.
- Saved outfit: worn wearables not yet linked get AT_LINK
  links (invType 18, worn name else slot label, empty
  desc; null-UUID skipped, deduped).

## What landed (macOS)

- `Linkpoint/MacInventory.swift` only (no new file, no
  pbxproj change — shared fileRef ...12E defect untouched):
  `isMandatoryBodyPart`/`rlvaName`/`type`,
  `resolveLinkedItemSession`, `MacAgentWearablesCofSync`
  (serial reset, parse guard, COF mutex plan + stale ids,
  create-link plan + returned-id policy, detach routing,
  saved-outfit worn link plan), 28 pinned cycle-422 vectors
  (420/421 vectors unchanged).
- Live wiring unchanged: filter tabs consume effective type
  (cycle 420); wear/take-off/detach/outfit actions remain
  base-verb-gated, policy ready, not faked live. macOS
  parameters only; no iOS shell copy. Base untouched (U-67).

## Verification

- swift_balance (vectors.py import) `([], 0)`; independent
  Python goldens for parse/synthesis logic pass.
- No Xcode — Apple proof pending, UNVERIFIED-ON-APPLE;
  vectors pinned, not executed.

## Catch-up

- Base session verbs: AgentWearablesUpdate send/parse,
  wear/take-off/detach, AISv3 + UDP link creation, COF
  mutation under one lock — to live-wire outfit window /
  menu-bar actions.
- Base `InventoryItem.flags` exposure + adapter pass-through.
- RLVa `@addoutfit`/`@remoutfit`/`@detach` live guards.
- Texture-upload half of d9639795 (separate cycle).

Landed: remote `0726016e6d4365497d3a78c51ba19f9f63b3b63d`
(parent `95b8a11e`, tree `21c7f833dc6165a8cbb8d757c655b27d1af32d1c`),
verified by fresh head + commit readback (2 files).
