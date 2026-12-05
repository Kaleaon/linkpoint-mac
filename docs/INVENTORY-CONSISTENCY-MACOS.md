# Inventory consistency — macOS

Cycle 179, 2026-12-05. Target: Android PR #22 ("Fix inventory
consistency and mutations", `b8257bad` + merge `e70ddb41`,
v2.0.0.96 LIVE; CI #77 + #78 + Publish #96 SUCCESS). Read in
full from the s462 audit
(`hidden_files/s462-pr22-inventory-audit.md` in the Android
goal) and the per-file patches
(`s462-pr22-patch-*.txt`) — 7 files, +392/−102.

## What PR #22 is

The trunk stops inventing inventory ids and stops silently
swallowing malformed inventory replies:

- `ViewerSession.kt` `fetchInventoryFolder` FAILS LOUDLY on a
  malformed `FetchInventoryDescendents2` response instead of
  silently skipping records (missing/invalid folder, folder
  list, categories, items, IDs, or a child under the wrong
  parent all throw `IOException`). Type fields accept numeric
  or string form (`parseInventoryType` + Aurora-style name
  tables, with a `defaultInventoryType` fallback).
- Refresh now PURGES stale descendants: folders present
  locally under a refreshed parent but absent from the server
  reply are removed with their whole subtree (`subtreeFolderIds`)
  — cached items and `loaded` entries go too.
- `createInventoryFolder` / `createInventoryFolderAsync` no
  longer fall back to a locally-generated UUID when the service
  returns garbage: they `UUID.fromString` (throws) and
  `require(newId != parentId)`.
- `UdpInventoryDataSource.copyFolder` throws
  `AisCapabilityUnavailableException` 501 instead of sending a
  move and returning a fabricated `"udp-copy-..."` ID (UDP has
  no folder copy). `deleteFolder` purges descendants first.
  All UUID parsing is strict (`parseUuid` throws with the bad
  value); `renameFolder` no longer defaults a bad parent to the
  zero UUID.
- `AisClient.createFolder` requires a non-blank
  server-assigned ID different from the parent, else
  `AisHttpException`.
- `InfoScreens.kt`: inventory load failures get a Retry button
  (`inventoryLoadAttempt` re-triggers the fetch effect);
  `CancellationException` is rethrown, not swallowed.
- Outfit save switched to `createInventoryFolderAsync`
  (server-assigned folder ID) and no longer fabricates linked
  items with random UUIDs in local state; it clears the new
  folder from local items/loaded so the next open re-fetches
  from the server.

## Decisions

- **D179-1 — stale-descendant purge as a pure transition.**
  `MacInventoryState.refreshingFolder(_:folders:items:)` in
  `Linkpoint/MacInventory.swift` is the trunk's fetch-filing
  rule on the shell's own state: given the server's child
  folders + items for a refreshed folder, local folders
  directly under it that the server did not return go with
  their whole subtree (via the existing `subtreeFolderIds`),
  cached items and `loaded` entries go too, and the returned
  records replace the folder's contents (items sorted by name,
  the trunk's `.sortedBy { it.name.lowercase() }`).
- **D179-2 — fail loudly, validate before touching state.**
  `refreshingFolder` validates every returned record before
  any state changes: a bad folder id, bad item id, child under
  the wrong parent, or a refresh of a folder the state does
  not know all throw `MacInventoryRefreshError` and leave the
  state untouched. A nil child-folder parent defaults to the
  refreshed folder (the trunk's `(cm["parent_id"] as? UUID) ?:
  fid`); an item's parent must be the refreshed folder
  exactly. This is the trunk's deliberate tradeoff (s462
  finding 2): a region with a quirky-but-tolerable response
  shape now reads as a hard inventory failure — the retry UI
  (D179-8) mitigates it.
- **D179-3 — strict UUID gate at the shell layer.** Every id
  in the refresh is checked with `UUID(uuidString:)`; the
  adapter already refused on unparseable ids via base
  `Uuid.parse` everywhere it sends, and `fetchFolderIfNeeded`
  now records a load failure instead of silently returning on
  a bad folder id (it previously `guard ... else { return }`
  with no trace).
- **D179-4 — Aurora type-name tables ported.**
  `macParseInventoryTypeValue`, `macInventoryAssetType(named:)`,
  `macInventoryType(named:)`, `macDefaultInventoryType` are
  verbatim ports of the trunk's `parseInventoryType` /
  `inventoryAssetType` / `inventoryType` /
  `defaultInventoryType` (e70ddb41). The shell never receives
  these values today (the base parses types); the tables pin
  the rule the base follow-up (F179-B3) will use, and the
  vectors check them against the trunk's goldens.
- **D179-5 — system `typeDefault` preservation on merge.**
  When a returned folder reports `typeDefault == -1` and a
  prior record for the same id carries a system type, the
  prior type wins (the trunk's skeleton preservation in the
  same patch).
- **D179-6 — createFolder's returned id is checked in the
  adapter.** `MacInventorySessionAdapter.createFolder` throws
  `MacInventoryCreateFolderError.noFolderIdReturned` when the
  base hands back nothing (session detached mid-flight) and
  `.returnedParentId` when the returned id equals the parent
  (case-insensitive, the trunk AisClient check). The check
  runs inside the mutation so a bad answer lands on the error
  line, never in local state. The base AisClient already
  throws when no id comes back; the parent-equality half is a
  base follow-up (F179-B2).
- **D179-7 — UDP folder copy fails 501: verified-already, no
  code.** The base `UdpInventoryDataSource` has NO `copyFolder`
  verb at all — its class doc says so outright ("no UDP
  message copies a folder… route category copy through
  [AisOperations] or not at all") — and the mac shell exposes
  no copy-folder call site. The 501 rule is satisfied by
  absence: there is no path that could return a fabricated
  copy id. Category copy routes through AIS COPY in the base
  `InventoryRepository`, as before.
- **D179-8 — retry UI: sticky failure + Retry button.**
  The adapter gains `loadError` / `failedFolderId`, sticky
  until a fetch succeeds or the user retries — the 1 s poll
  clears `lastError` on every snapshot (F179-6), so a load
  failure needs its own line or the Retry button would flash
  away within a second. The view's error line prefers
  `loadError` and shows a Retry button (⌘R) while one is set;
  `retryFolderLoad()` re-runs `fetchFolderIfNeeded` for the
  failed folder (falling back to the selected folder). A
  failed folder is never in `loaded`, so the fetch guard
  passes on retry. macOS parameters: a button beside the
  error, ⌘R, not a phone-style retry banner; the Compose
  `inventoryLoadAttempt` effect is translated, not copied.
- **D179-9 — mapping misses are counted, not silently
  dropped.** `refreshFromCore`'s base→shell mapping now
  counts records skipped as malformed and appends the count
  to the status line (the poll cannot throw, so the count
  rides the status line — the fail-loudly rule at the shell's
  mapping layer).
- **D179-10 — outfit save: recorded, not copied.** The trunk's
  outfit-save change (Async + clear the new folder from
  items/loaded) has no macOS shell surface — the adapter has
  no outfit verb — so the rule is recorded as open O179-3 for
  when an outfit surface lands. No fabricated linked items
  exist anywhere in the shell to remove.
- **D179-11 — RESIDUAL, NOT copied.** The trunk's
  `UdpInventoryDataSource.createFolder` still returns a
  fabricated `"udp-folder-<name>-<parentId>"` string when
  `packetSender == null` (s462 finding 1). The base has no
  such path (its `createFolder` generates a real random `Uuid`
  — the UDP contract, a client-generated id carried on the
  wire) and the shell never fabricates an id anywhere. No
  caller may treat a locally-made string as server-assigned.

## Vectors

- **V179-1 — purge.** Refreshing a folder drops a stale child
  folder with its subtree (grandchild folder + cached items +
  `loaded` entries), keeps returned children and unrelated
  folders, replaces the folder's items sorted by name, and
  marks the folder loaded.
- **V179-2 — fail loudly.** A bad folder id, bad item id,
  child folder under the wrong parent, item under the wrong
  parent, and a refresh of an unknown folder all throw, and
  the state is unchanged after each throw.
- **V179-3 — type tables.** Goldens: asset names
  (`texture`→0, `callcard`→2, `lsltext`→10, `mesh`→49,
  `material`→57, unknown→-1); inventory names
  (`root`→9, `script`→10, `wearable`→18, `mesh`→22,
  unknown→-1); defaults (0→0, 5→18, 49→22, 57→26,
  unknown→-1); numeric values pass through; numeric strings
  parse; name strings resolve.
- **V179-4 — typeDefault preservation.** A returned folder
  with `typeDefault == -1` keeps the prior system's 14; a
  returned non-(-1) value replaces it.
- **V179-5 — adapter pins.** `loadError` / `failedFolderId`
  published, `retryFolderLoad` defined, `createFolder` throws
  the new error cases, `fetchFolderIfNeeded` records a loud
  failure on a bad id, `refreshFromCore` counts skipped
  records into the status line.
- **V179-6 — view pins.** The error line prefers `loadError`,
  shows a Retry button with ⌘R while one is set, and clears
  the local action error on retry.
- **V179-7 — balance.** Swift brace/paren balance clean on
  all three touched Swift files.
- **V179-8 — spec/record/README pins.** This doc carries
  D179-1..11, V179-1..8, F179-1..8, O179-1..4 and the base
  follow-ups; the cycle record and README name the target.

## Findings

- **F179-1 — UDP copy 501 is absence, not a throw site.**
  Base `UdpInventoryDataSource` (base-seed read, HEAD
  `c7a163f`) defines `createFolder` / `deleteFolder` /
  `deleteItem` / `moveFolder` / `moveItem` / `copyItem` /
  `createItem` — no `copyFolder`. The trunk's 501 is the
  trunk's own invented-id removal; the base never had the
  verb to misuse.
- **F179-2 — base AIS createFolder is half the rule.** Base
  `AisClient.createFolder` (`:227`) returns
  `extractLlsdCreatedId(...) ?: throw AisHttpException(...
  "returned no category id")` — the missing-id half is
  already there; the `createdId == parentId` half is not
  (F179-B2).
- **F179-3 — base fetch is still lenient.** Base
  `ViewerSession.fetchInventoryFolder` (`:3993`) parses with
  `mapNotNull` skips and `applyFetchReply` replaces folder
  contents wholesale with no stale-descendant purge (no
  `removedFolders` / `subtreeFolderIds` in the file). Both
  halves are F179-B1.
- **F179-4 — base types are numeric-only.** Base
  `parseFetchedItem` reads `(im["type"] as? Number)?.toInt()
  ?: -1` — an Aurora-style string type name becomes -1
  (F179-B3).
- **F179-5 — base createInventoryFolder returns the id
  unchecked.** Base `ViewerSession.createInventoryFolder`
  (`:4374`) returns `inventoryRepository().createFolder(...)`
  straight into local state with no `!= parentId` check —
  which is why the shell checks the id it was handed (D179-6).
- **F179-6 — the poll eats errors.** `refreshFromCore` ends
  with `lastError = nil` and runs every second, so a fetch
  failure shown only in `lastError` would vanish within a
  second. The sticky `loadError` split exists because of
  this; `lastError`'s clearing is pre-existing behaviour and
  is left alone.
- **F179-7 — the trunk's residual is trunk-only.** The
  `"udp-folder-..."` null-sender path (s462 finding 1) has no
  base or shell analogue; recorded in D179-11, not copied.
- **F179-8 — the trunk's deliberate tradeoff, inherited.**
  A malformed reply now fails the whole folder load (D179-2).
  The retry UI (D179-8) is the mitigation; a region with a
  quirky-but-tolerable response shape will read as a hard
  inventory failure where it previously half-worked.

## Base follow-ups (NOT claimed — U-67 in flight, base-seed read-only)

- **F179-B1** — base `ViewerSession.fetchInventoryFolder`:
  fail-loudly parse (throw on a malformed record instead of
  `mapNotNull` skips) + stale-descendant purge on refresh
  (trunk `e70ddb41`).
- **F179-B2** — base `AisClient.createFolder`: reject a
  created id equal to the parent id.
- **F179-B3** — base `parseFetchedItem`: accept Aurora-style
  string type names via the PR #22 tables (numeric first,
  then name, then `defaultInventoryType` fallback).
- F83-B2 (purge verb) is unchanged: the trunk's
  `deleteFolder` purges descendants first, but the base
  `deleteFolder` still sends only `RemoveInventoryFolder` —
  Empty Trash stays disabled in the view until it lands.

## Open items

- **O179-1 — Apple proof.** No Xcode compile here; the first
  Xcode build of the touched files is the next loop session's
  proof. The new code is pure Foundation/SwiftUI against the
  existing adapter pins.
- **O179-2 — live inventory leg.** Base landing F179-B1/B2/B3,
  then the adapter's refresh path filing through
  `refreshingFolder`; needs a live session + a grid offering
  InventoryAPIv3 or UDP inventory (Joe-gated). Until then
  `refreshingFolder` is the rule the refresh will file
  through, not a wired-in call site (the cycle-178
  `recomputeNormals` pattern).
- **O179-3 — outfit save.** No shell outfit surface; the
  trunk's Async + clear-folder rule is recorded for when one
  lands.
- **O179-4 — UDP delete purge-first.** The trunk's
  `deleteFolder` purges descendants before removing; the base
  has no purge verb (F83-B2), so the shell's delete path is
  unchanged until it lands.
