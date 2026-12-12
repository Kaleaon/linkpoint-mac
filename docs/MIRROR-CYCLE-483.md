# Mirror cycle 483 (macOS): inventory parent-batch sort

Android PR #197 (head `75b2f526`, rulesets/Dependabot) is
tooling-only. This leg mirrored PR #194 (merge
`c47f9d334563624a5cbebebb3e553052fe1aa066`, parents
`7ba8e83b`/`ee0b345c`; 4 files: ViewerSession +165/-69,
CofSyncCoordinator +15/-4, SharedTextureStreamer +7,
InventoryLiveMergeTest +275), read exactly via the PAT
route (merge commit + base/head file diff).

## Semantics (exact)

- `itemParentIndex: HashMap<UUID,UUID>` + `inventoryLock`;
  every inventory mutation now runs inside
  `updateInventoryState` (synchronized), maintaining the
  index on add/move/copy/link/delete/purge/fetch-replace/
  COF add-remove/login-clear.
- Live merge (`mergeLiveInventoryUpdate`, now internal,
  gains `replaceItemIds`): prior folder resolved O(1) via
  index; same-parent item replaced in place, moved/new
  appended; each destination folder sorted ONCE after the
  batch (`foldersToSort`), key `name.lowercase()` only, no
  tie-break, Kotlin-stable (equal names keep pre-sort
  order). No batch limit (test: 100 items vs 20k inventory).
  Null item/parent skipped; crc filled when 0; folder
  fields preserved (type -1, parent nil, name blank,
  version 0, descendents <0); delivery event touched =
  merged folders + effective parents + item destinations
  (move source NOT touched) + replace-removal folders.

## Landed

- `Linkpoint/MacInventoryParentBatchPolicy483.swift` —
  `MacInventoryParentIndex483` (build/record/remove/
  guarded-remove/removeContents/replaceFetched/clear) +
  `mergeLiveBatch` returning state+index+event+
  sortedFolderIds; stable sort pinned by offset tie-break.
  Credited, not duplicated: cycle-461 streaming merge,
  cycle-473 tabs/crawler, MacInventoryState/Item/Folder.
- `Linkpoint/MacInventoryParentBatchPolicy483TestVectors.swift`
  — 9 pinned vector groups (empty, sort-once-per-folder,
  stability, move+second hop, duplicate/multi-hop/nulls,
  replace-only, index-miss fallback, folder preservation,
  index maintenance).
- pbxproj IDs 246/247. UNVERIFIED-ON-APPLE (no Xcode);
  swift_balance `([],0)` x2 via vectors.py import form;
  python mirror of the vector logic PASS.

## Defects recorded, not copied

1. Index trusted absolutely: an un-indexed item in state
   duplicates on move. Mac: index-miss scan fallback.
2. Empty folders+items returns before `replaceItemIds`:
   replace-only call no-ops. Mac: processes.
3. Delivery event emitted even if all records null-skipped
   (empty touched). Preserved; base session to decide.
4. CofSync callbacks fire inside the state transform,
   before assignment. Mac: pure value update.
5. `MacInventoryFolder` has no `descendents` field, so
   Android's descendents preservation has no mac home yet.

## Catch-up

Base session owns state+index under its serial queue/actor
(Android inventoryLock equivalent), wires mergeLiveBatch
in place of the cycle-461 per-item scan/sort, descendents
field, Xcode vector run.
