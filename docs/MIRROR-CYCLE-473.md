# Mirror cycle 473 (macOS) — inventory tabs/filters/sharing/properties/crawler

Target: Android PR #190 merge `1878bf86`, read via PAT
gh.py GH_LIMIT=1000000, STATUS 200, 13 files. Disk 66 GB.
Base untouched (U-67 in flight).

## Contract (PR #190, exact)

- Tabs All/Recent/Worn/Inbox (Inbox badge), asset chips
  Clothing/Objects/Landmarks/Notecards/Textures/Animations,
  permission chips Transfer/Copy/Modify; Recent non-link
  newest-first, Worn = worn list + Current Outfit (46)
  deduped, Inbox = Received Items (50).
- Permission bits transfer 0x2000 / modify 0x4000 / copy
  0x8000 / move 0x80000; `effectiveAllowedMask = owner &
  base`; properties update clamps next-owner/group/everyone
  masks against it (never widen), name trim/63, description
  127, sale type 0...3, price >= 0.
- Sharing: items need owner transfer, non-link, not Trash;
  no-copy needs confirmation; protected system folders
  (`typeDefault != -1` or root) and Trash blocked; folder
  offer bucket AT_CATEGORY 8.
- Crawler: at most 2 concurrent batches of 8 folders,
  50 ms wave delay, Inbox > Current Outfit > ordinary >
  Trash priority, attempted set, stops on teardown /
  leaving Inventory.

## Landed (macOS translation)

- `MacInventoryTabsPolicy473.swift`: scope-tab + filter
  model and `resolveVisibleEntries` over existing
  MacInventoryState; permission helpers + summary + sale
  labels; sharing capabilities/decisions (intent only —
  INVENTORY_OFFERED send is session-owed); properties
  sanitize/clamp intent (AISv3 PATCH / UpdateInventoryItem
  send is base/session-owed); crawler bounds/wave/priority
  + per-window lifecycle (window close/leave stops its
  own crawl; desktop segmented/sidebar scope + Cmd-1..4,
  context-menu/menu-bar share/properties — no bottom sheet).
- `MacInventoryTabsPolicy473TestVectors.swift`:
  `pinnedVectors473()` — bits, clamp, tab ordering/dedupe,
  chips, sharing guards, properties validation, 2x8 wave,
  priority, lifecycle stop.
- pbxproj IDs …232/…233 (next free verified in file;
  …231 was cycle 472).

Credited overlap, not duplicated: MacInventoryItem
masks/sale fields (461), state search/trash/protected/
resolve helpers, cycle-140 asset-family filter tabs +
favourites (different axis, kept), organization
capabilities, worn/COF resolution (420).

## Verification

- swift_balance via vectors.py import on touched Swift:
  clean ([], 0) both files.
- Python mirror of clamp + 2x8 wave: pass.
- No Xcode on this VM — UNVERIFIED-ON-APPLE, Xcode proof
  pending; live window wiring (segmented scope, sheets,
  crawl fetch) is host/session-owed.

## Landing

- Remote feature commit `ba287b5d7db81878452b03e038e9eef0155faa9d`,
  tree `4f97d55004bfd00f6699ff35010cc225baaa36d5` (verified
  equal local/remote), parent `c5ae765b`, main PATCHed 200,
  read back.
