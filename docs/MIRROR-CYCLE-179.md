# Mirror cycle 179 — macOS leg: inventory consistency (Android PR #22)

- **Target:** Android PR #22, `b8257bad` + merge `e70ddb41`
  ("Fix inventory consistency and mutations", v2.0.0.96 LIVE,
  CI #77 + #78 + Publish #96 SUCCESS), 7 files +392/−102.
  Read from the s462 audit
  (`hidden_files/s462-pr22-inventory-audit.md`) and the
  per-file patches (`s462-pr22-patch-*.txt`); the compare
  `81ff505b...e70ddb41` was re-verified read-only this cycle
  (ahead_by 2, behind_by 0; `b8257bad` + merge `e70ddb41`).
- **Result: LANDED** (code + record; see push shas below).
- **Date:** 2026-12-05 ~13:44–14:05 CST.
- **STATE.md:** NOT edited — the shared Apple STATE.md's last
  marker is Session 667 START ~13:31 CST (Appetize verdict
  watch, IN FLIGHT at cycle start). Per the brief, the macOS
  leg does the parity/spec/test-vector part and records the
  cycle here instead; the loop session watches Appetize and
  does not write mac-seed files, so no locked file was
  touched. This file is the macOS leg's record. Base-seed
  untouched (no shared-core part — the fetch rules land in
  base as follow-ups, not here; no WORK-QUEUE claim). The
  stranded macOS cycle-88 record commit `c40ef47` was NOT
  pushed (needs Joe's go-ahead on the flagged fetch; not
  re-asked, not re-reported as new). PR #23 (`b9b7629c`) is
  NOT this cycle's target.

## Files landed

- `Linkpoint/MacInventory.swift` — `MacInventoryRefreshError`,
  `macParseInventoryTypeValue`, `macInventoryAssetType(named:)`,
  `macInventoryType(named:)`, `macDefaultInventoryType`, and
  `MacInventoryState.refreshingFolder` (D179-1..5): the trunk's
  strict fetch-filing rule as a pure transition — validate
  every record before touching state, purge stale descendants
  with their subtree + cached items + `loaded`, preserve a
  known system folder's `typeDefault`.
- `Linkpoint/MacInventorySessionAdapter.swift` — sticky
  `loadError` / `failedFolderId`, `retryFolderLoad()`, loud
  failure in `fetchFolderIfNeeded` on an unparseable id,
  `MacInventoryCreateFolderError` + the returned-id != parent
  check in `createFolder`, malformed-record counting in
  `refreshFromCore` (D179-3, D179-6, D179-8, D179-9).
- `Linkpoint/MacInventoryView.swift` — Retry button (⌘R) on
  the error line while a folder load has failed (D179-8).
- `docs/INVENTORY-CONSISTENCY-MACOS.md` (new) — parity spec
  (decisions D179-1..11, vectors V179-1..8, findings F179-1..8,
  base follow-ups F179-B1..B3, open items O179-1..4).
- `docs/MIRROR-CYCLE-179.md` (this file) — cycle record.
- `README.md` — cycle-179 status line.
- `~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/vectors.py`
  (outside the repo) — R61 tree + landed + dispatch +
  summary label. Shared file: the parallel cycle-179 iOS leg
  owns its own R61 section in the same file (its functions
  intact, no name collided; F144.2 pattern).

## Trunk source (re-read from the committed remote commits, not briefed)

- `ViewerSession.kt` (+163/−31, `b8257bad`): `fetchInventoryFolder`
  throws on a malformed response (invalid folder / folder
  list / categories / items / IDs / wrong-parent child);
  `parseInventoryType` + Aurora name tables +
  `defaultInventoryType`; `inventoryAssetId` resolves
  linked_id → asset_id → shadow_id XOR the SL link key;
  refresh purges stale descendants via `subtreeFolderIds`;
  `createInventoryFolder[Async]` `UUID.fromString` (throws)
  + `require(newId != parentId)`; outfit save uses Async and
  clears the new folder from items/loaded.
- `UdpInventoryDataSource.kt` (+23/−40): `copyFolder` throws
  501; `deleteFolder` purges descendants first; strict
  `parseUuid` everywhere; `renameFolder` no longer defaults a
  bad parent to the zero UUID. RESIDUAL: `createFolder` still
  returns a fabricated `"udp-folder-..."` ID on the
  null-sender path only — NOT copied (D179-11).
- `AisClient.kt` (+5/−1): `createFolder` requires a non-blank
  server-assigned ID different from the parent.
- `InfoScreens.kt` (+35/−13): inventory load failures get a
  Retry button; `CancellationException` rethrown.
- Tests: 4 new (`refreshingFolderRemovesStaleSubtreesAndTheirCachedContents`,
  `saveOutfitUsesTheServerAssignedFolderId`,
  `invalidUdpInventoryIdsFailInsteadOfSilentlySkippingThePacket`,
  `createFolderRejectsResponsesWithoutANewFolderId`).

## Base read (read-only — base-seed HEAD c7a163f)

- `UdpInventoryDataSource` has NO `copyFolder` verb at all
  (class doc: "no UDP message copies a folder… route category
  copy through [AisOperations] or not at all") — the 501 rule
  is satisfied by absence (F179-1, D179-7). The shell exposes
  no copy-folder call site.
- `AisClient.createFolder` (`:227`) throws when no id comes
  back, but never checks it against the parent (F179-2 →
  F179-B2).
- `ViewerSession.fetchInventoryFolder` (`:3993`) still parses
  leniently (`mapNotNull` skips) and never purges stale
  descendants (F179-3 → F179-B1). `parseFetchedItem` is
  numeric-only for types (F179-4 → F179-B3).
- `ViewerSession.createInventoryFolder` (`:4374`) returns the
  repository id unchecked — which is why the shell checks the
  id it was handed (F179-5, D179-6).

## Verification

- R61 tree-mode run: **15/0/0** (targeted run of the new
  function in the fixed `vectors.py`; the full-suite run
  follows the fill push — see below).
- Swift balance clean on all three touched Swift files (fixed
  scanner, depth 0) — via R61.
- Remote heads re-read fresh immediately before pushing
  (gh.py): mac `31247313` (tree `88fd12cf` == local parent
  tree) at push-gate time; Android `e70ddb41` confirmed as
  the target.
- Disk 59 GB free — above the 55 GB floor; no downloads,
  no localhost servers opened (nothing to bind; 18777 not
  needed this cycle). No live login; no OpenSim leg needed
  (no network leg in this chunk).

## What could NOT be verified

- No Xcode here — no Swift compile, no test run here.
  Apple proof pending (O179-1).
- No live inventory leg: `refreshingFolder` is the rule the
  refresh will file through, not a wired-in call site — the
  base must land F179-B1 first, and a live session + a grid
  offering InventoryAPIv3 or UDP inventory is Joe-gated
  (O179-2).
- No outfit surface exists in the shell, so the trunk's
  outfit-save rule is recorded, not wired (O179-3).

## Push

- Remote mac head re-read fresh immediately before pushing:
  `31247313` (tree `88fd12cf` == local parent tree
  `7d33f2e`, unchanged).
- Code commit: local `1963d1d79a4f56a05ab2a6efc5a37227ae3a192f` → remote `ad15b123c482149d2cea7ee66629cc473abdf3d5`
  (tree `3714a272627b246fb22a736e1f0c116e8205cf1e` == local tree, parent exactly `312473134d61b94e3902b8ef8f1af4805f21a8c7`,
  ref PATCH succeeded, readback confirms sha/tree/parent/message).
- Record commit: local `442d0fb7957de581cd626f62a97671cd9482ffb6` → remote `0b54cb7fa27daecf871578c3870dc72dc8364503`
  (tree `9353baee543283026696e1a9d297d01a923e2406` == local tree, parent exactly `ad15b123c482149d2cea7ee66629cc473abdf3d5`,
  ref PATCH succeeded, readback confirms sha/tree/parent/message).
- Fill commit: local TBD → remote TBD
  (tree TBD == local tree, parent exactly TBD,
  ref PATCH succeeded, readback confirms sha/tree/parent/message).
