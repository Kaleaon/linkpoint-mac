# Mirror cycle 420 (macOS) — wearable type/slot resolution

Target: Android `d963979582da3db4f4eee7eecc40802a5ce8138e`
(parent `5959400e1f409846bf418f3b11eb1c38b9743f84`)
"refactor(viewer): improve wearable resolution and texture
uploads" (4 files; core ViewerSession.kt +174/-46, read via PAT
route). Texture-upload half NOT this cycle; teleport-history
hunks in the same commit out of scope. Remote macOS head at
cycle start: `9c02ad161d1f4851d95ae17508ef29380c7d4cc0`, tree
`c8561ebc4c344c72b368855e6c465e32f6031f27` = local HEAD tree —
sync gate passed. Disk 68 GB free.

## Android contract (exact)

- `WearableType` codes 0-16: Shape/Skin/Hair/Eyes (body parts),
  Shirt/Pants/Shoes/Socks/Jacket/Gloves/Undershirt/Underpants/
  Skirt/Alpha Mask/Tattoo/Physics/Universal BoM. BoM layer =
  Alpha/Tattoo/Universal (not Physics). Slot = `flags & 0xFF`
  for clothing (5) / body part (13).
- State helpers: `resolveItem` follows AT_LINK (24) while target
  loaded, cycle-safe; `linkTargetId` returns unloaded target id;
  `effectiveAssetType` falls back on unresolved link invType
  (0/15→0, 1→1, 2→2, 3→3, 6/17→6, 7→7, 10→10, 18→13 iff
  body-part code ≠0 else 5, 19→20, 20→21, 22→49, 25→56, 26→57,
  else 24); `resolveWearableType` = resolved slot, else
  unresolved invType-18 link code in 1..16.
- Quirks preserved: unresolved SHAPE link (code 0) reads
  effective 5 and no state slot, yet session fallback returns
  SHAPE; body-part code on clothing → SHIRT, clothing code on
  body part → SHAPE.
- `resolveWearableSlot` order: live worn match (item id or link
  target) → state type → resolved fallback (13/5/AT_LINK-18).
- `isWearableItem` = effective 5/13 or worn match;
  `isBodyPartItem` = effective 13 or worn body-part match.
- Outfit/COF: link invType 18 for effective 5/13; already-linked
  by target id; folder class slot→wearable, effective 6/49→
  attachment (attach point 0x80, was 0); replace sweep keeps
  body parts + carried-over links, stales folder links/clothing,
  detaches+stales objects/mesh; take-off unwraps links, body
  part refused ("Cannot remove required body part (<label>)
  without a replacement"), non-wearable detaches target;
  saved-outfit plan skips folder links, dedupes by target,
  then links worn slots (invType 18, null UUID skipped).

## What landed (macOS)

- `Linkpoint/MacInventory.swift`: `MacWearableType`,
  `MacWornWearable`, `flags` on `MacInventoryItem` (default 0 —
  base item does not expose flags yet), state helpers +
  session resolution + `MacWearableResolution` decisions,
  22-check pinned vectors. No new Swift file/pbxproj change.
- Live wiring: inventory filter tabs now match on effective
  (link-resolved) asset type, so COF/outfit links file under
  Wearables/Objects/etc. in the desktop inventory window.
  Wear/take-off/outfit actions remain base-verb-gated (policy
  ready, honestly not faked live).

## Verification

- swift_balance (vectors.py import) `([], 0)`; Python goldens
  for effective-type quirks pass.
- No Xcode — Apple proof pending, UNVERIFIED-ON-APPLE;
  vectors pinned, not executed.

## Catch-up

- Base `InventoryItem.flags` exposure + adapter pass-through
  (until then flags=0: clothing reads SHIRT fallback, body
  part SHAPE — safe defaults, wrong specific slot).
- Base wear/take-off/attach/detach + COF verbs to live-wire
  outfit window/menu actions; RLVa outfit guards.
- Texture-upload half of d9639795 (separate cycle).

Landed: remote `fd460965c75d7e444e70aaa5cb45307990d6b017`
(parent `9c02ad16`, tree `4b02154e729f3d1d58d59bb3a1d5042f0b365d13`),
verified by fresh gh_commit.py readback (2 files).
