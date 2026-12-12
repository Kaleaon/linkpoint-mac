# Mirror cycle 500 (macOS): PR #291 batched FetchInventoryDescendents2 + BFS

Android PR #291 "Batch FetchInventoryDescendents2
requests with level-order BFS" (merge 5bdff57c, head
db416028, base d92d55df, 13 files +796/-217), read
exactly via PAT gh.py (pulls/291 + pulls/291/files,
GH_LIMIT=1000000).

Origin semantics: INVENTORY_FETCH_BATCH_SIZE = 12;
fetchInventoryFolders dedupes order-preserving, chunks
into <=12-folder POSTs (LLSD folders[] folder_id /
owner_id=agent / fetch_folders / fetch_items /
sort_order 1, application/llsd+xml, 60 s);
fetchInventoryFolder is the single wrapper; subset
batch responses retry each omitted folder individually
and throw "Inventory service did not return the
requested folder." if still missing (single chunk
throws immediately); fetchInventoryFoldersBatch
requireAll delegates strict, otherwise best-effort
chunked; missing cap / HTTP errors named exactly;
returnedIds drive loaded/refreshedParents/recordKnown
(+ child categories + items); malformed records skipped
without discarding valid folders.
ensureInventoryFoldersLoaded (dedupe, drop loaded,
empty=true, disconnected/cap-missing=false, 3 s caps
wait, failure=false, cancellation rethrows);
hydrateSharedFolderPath level-order BFS waves with
re-scan frontier (50-folder depth-3 #RLV tree <= 5
POSTs); wearOutfitFolder outfit+COF in 1 POST with
best-effort COF retry routing; outfit-screen COF + My
Outfits in 1 POST (nil loaded = refresh all);
LocalGridServer/MockGrid multi-folder answers
(maxInventoryFoldersPerResponse single-folder sim).

Credited, not duplicated: MacInventory single-folder
fetch + malformed-record resilience, cycle-476
FetchInventory2 batches of 50, MacAisCofBatchPolicy
(480), MacInventorySessionAdapter call site.

## Landed (macOS translation)

- `MacInventoryBatchFetch500` + vectors 58 checks
  (pbxproj 278/279): dedupe/chunk/request plan, chunk
  outcome + subset fallback, worst-case POST bound,
  loaded/known transitions, ensure decision, BFS waves
  (known/revealed/cycle/no-descendants), wear plan +
  failure routing, outfit-screen plan, server answer.
- Desktop: one coalesced batch plan serves all
  inventory windows (multi-window), Cmd-R refresh-all,
  menu-bar/context-menu outfit wear, per-window loaded
  state never merged. No iOS copy, no phone waterfall.
  Wire send is base/session-owed.

## Defects not copied

1. Blank folder ids would be sent and fail the batch on
   the missing-folder throw — dropped, count surfaced.
2. Best-effort batch silently discarded missing folders
   — missing list reported in the outcome.
3. BFS hydration discarded ensure's false and reported
   success — wave toFetch vs fetched is explicit.
4. COF-only ensure result ignored — named best-effort
   warning plan.
5. Duplicate COF/My-Outfits ids relied on downstream
   dedupe — collapsed in the screen plan.
6. Empty fetch returned before connected/cap checks,
   indistinguishable from success — explicit no-op plan.

Catch-up: live session wiring (fetchInventoryFolders
over base, BFS hydration, outfit wear/screen call
sites), Xcode build / vector run.

UNVERIFIED-ON-APPLE (no Xcode); swift_balance ([],0)
x2 via vectors.py import; python mirrors PASS.
Disk 65 GB.

Remote: 5e87ae99cc375a4c55b2063e289509d10ca1171b, tree
997137cf5e2da0b6eb2101ef3fea107fe9b4d35e verified equal
to local 054fa27b tree, PATCH main 200, parent b52c160e,
tmp ref deleted 404.
