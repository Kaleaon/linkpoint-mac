# Mirror cycle 83 — macOS — PR #15 (AISv3 inventory mutations + item actions)

Cycle 83, 2026-12-02 ~20:03–20:45 CST. Target: Android PR #15
("feat(inventory): wire AISv3 inventory mutations and item
actions in InventoryScreen"), merged on Linkpoint-Android main
as `e2a91ee2` (parents `03109733` + `8c7f03f7`, merged
2026-12-03T01:27:39Z; 20 files, +2961/−418). The file list was
verified against the merge diff e2a91ee2 vs first parent
03109733 via the GitHub API (compare endpoint, merge base =
03109733), never from the PR summary alone. RESTRICTION (s287):
PR #6's merge `9d206282` is a FLAGGED fetch — Joe's go-ahead
to process it is still pending. This cycle mirrors ONLY the PR
#15 branch changes; no PR #6 content was checked out, fetched,
built, or mirrored.

## Lock

Apple loop session 483 carries a completion line (~20:00 CST) —
the lock did not apply. Session 483 was verify-only (no repo
tree written, no push). The mac tree
(`~/workspace/linkpoint-repos-work/mac-seed`) was free to write.
The shared Apple STATE.md was NOT edited this cycle (the iOS leg
owns the STATE.md entry).

## Remote head

Re-read fresh at cycle start via the GitHub API
(`/repos/Kaleaon/linkpoint-mac/branches/main`): `c9994c47`,
tree `2820fd6e` — matches the local HEAD `9792496` (tree
`2820fd6e`). No sync commit needed. Re-read again fresh before
pushing (see below).

## What landed

PR #15's core half lives mostly in the ANDROID TRUNK core, and
the base ALREADY has most of it (verified read-only: Caps
WANTED already lists `InventoryAPIv3`, `Http.request`,
`HttpAisTransport` 405/501 mapping, `InventoryRepository`
routing, real-packet `UdpInventoryDataSource`, and the
`ViewerSession` mutation verbs — see the base-surface table in
`docs/INVENTORY-MUTATIONS-ACTIONS-MACOS.md`). NO base work
this cycle (U-67 in flight there; Session 2 flag blocks
base-seed ops). The macOS piece wires against the base surface
that already exists and ports the shell-side logic + the
trunk-core models the base never carried.

Files (9 new/modified + pbxproj, all in Kaleaon/linkpoint-mac only):

- `Linkpoint/MacInventory.swift` (new) — pure models + pure
  logic: caps/verb pins, asset-type labels (verbatim trunk
  table), `MacInventoryFolder` / `MacInventoryItem` /
  `MacInventoryState` + the ten `InventoryState` helpers,
  `MacInventoryTarget` / `MacInventoryActionLogic` /
  capabilities, `MacNotecardParser` (byte-level port),
  `macSlurls(in:)` (trunk regex verbatim + `MacSlurlParser`).
- `Linkpoint/MacInventorySessionAdapter.swift` (new) —
  `ObservableObject`, 1 s poll, `attach` / `detach` /
  `resetOnDisconnected`, navigation + fetch-on-open, all
  mutation verbs through the base session, unavailable stubs
  for the F83-B2–B6 verbs. FIRST XCODE BUILD banner lists
  every export spelling to confirm.
- `Linkpoint/MacInventoryView.swift` (new) —
  `MacInventoryView` (`NavigationSplitView` folder tree +
  contents detail + search), folder/item rows, shared action
  menu (context menu + row More menu), create/rename/move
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
- `docs/INVENTORY-MUTATIONS-ACTIONS-MACOS.md` (new) — the
  parity spec: base surface table, trunk-vs-base divergences,
  macOS translation table, base follow-ups F83-B1–F83-B6,
  open items O-83-1–O-83-6.
- `docs/MIRROR-CYCLE-83.md` (this file).

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part K (cycle 83) — no per-cycle vectors file
  created. Run: `python3 cycle74-macos-vectors.py` → **12938
  passed, 0 failed** (baseline: cycle-82 run 12820/0; Part K
  adds 118 PR #15 checks; K7 re-pinned F6 → F9, and the
  cycle-81/82 live-max pins I9i/J7b re-pinned the same way).
  Note: the cycle-80/81 /tmp refs had been cleared since
  cycle 82; Palettes.kt + LayoutPacks.kt were restored from
  the local Android tree at 9caf359c and
  MapRadarLogoAccessibilityTest.kt at ccfab4bf via `git show`
  (no download). Part K caught and fixed one real bug this
  cycle: the two trunk NotecardParser.kt files (inventory +
  tools) had collided under one filename in the refs dir —
  the tools copy is now kept as ToolsNotecardParser.kt.
- Balance: the 3 new + 3 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-strings
  scanner (K8a–c).
- pbxproj referentially validated: F7/F8/F9 in all four spots
  each, ids unique, Sources count == Swift files on disk (158).
- Android symbols read with file:line pins from the
  merge-commit files (durable copy in
  `hidden_files/c83-ref-android/`; all thirteen files fetched
  at ref `e2a91ee2` via the contents API and base64-decoded;
  blob SHAs on decode: AisClient.kt `37cb7bf3`,
  CachingHttp.kt `88b0bd44`, Caps.kt `7be92929`, Http.kt
  `dd8afede`, InfoScreens.kt `0e590f5a`,
  InventoryActionLogic.kt `fddd7cee`,
  InventoryRepository.kt `aa062e49`, Models.kt `46da44b2`,
  NotecardParser.kt `968344d0`, OkHttpViewerHttp.kt
  `5c4e6e28`, ToolsNotecardParser.kt `db236b41`
  (tools/NotecardParser.kt at e2a91ee2),
  UdpInventoryDataSource.kt `1c04e339`, ViewerSession.kt
  `6182b7c2`).
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O-83-1). No live
  inventory leg from this code (needs a live session + a grid
  offering InventoryAPIv3 or UDP inventory — Joe-gated, O-83-3).
- Disk 53 GB at start and end (below the 55 GB floor; source-only,
  no downloads; already reported once — do not re-report).

## Push

- Code commit: local `c2037b6`, remote `c4b71fe0` (parent
  `c9994c47` re-read fresh before pushing; tree `ab0d3727` ==
  local; ref PATCHed; head + tree re-verified after).
- Record commit (this file): local TBD, remote TBD.

## Base follow-ups recorded (not landed)

F83-B1 (base `InventoryState` has no Trash / protected /
subtree / breadcrumb / search / eligible-target helpers;
trunk's dedicated AIS rename/move/purge verbs + id-extraction
gains have no base equivalent), F83-B2 (base has no purge
verb), F83-B3 (base has no `fetchNotecardText` and no
NotecardParser), F83-B4 (base has no clothing/body wear verb),
F83-B5 (base has no object wear/attach verb; `agentId` is
private), F83-B6 (base has no gesture-activate verb). Full text
in `docs/INVENTORY-MUTATIONS-ACTIONS-MACOS.md`.

## Divergences found (recorded, not papered over)

- D83-1: two trunk label tables disagree on capitalisation
  ("Calling card" inventory vs "Calling Card" offers) — both
  spellings kept, each in its own surface.
- D83-2: teleport takes the item id in the base, the asset id
  in the trunk — the adapter passes the item id.
- D83-3: moves are always UDP in the base (rule 4); the trunk's
  AIS MOVE is trunk-only.
- D83-4: macOS needs no raw-socket WebDAV fallback —
  NSURLSession sends PATCH/MOVE/COPY natively.
- D83-5: uniform disabled-row rule for base-missing verbs
  (Wear / Attach, Wear, Activate Gesture, Empty Trash) —
  shown disabled with the follow-up reason, never omitted,
  never faked live.
- D83-6: the trunk's OkHttpViewerHttp is Android-only; macOS
  uses the base NSURLSession actual.

## Open items

- O-83-1 first Xcode build pins (adapter banner).
- O-83-2 session-cycle attach: nothing calls
  `inventoryAdapter.attach(session:)` yet — the session cycle
  is the caller.
- O-83-3 no live inventory leg (Joe-gated).
- O-83-4 trunk `type_default` on create + fetch-merge
  preservation have no base equivalent — watch for a system
  folder losing its type after a refetch.
- O-83-5 trunk group-chat self-echo tweak + append-before-send
  reorder are outside this cycle's target — note for a later
  cycle.
- O-83-6 `AreaSearchSessionAdapter`'s `Uuid.fromString` with
  `if let` looks wrong — carried from cycle 82.

## Run line

Vectors: `python3 cycle74-macos-vectors.py` →
**12938 passed, 0 failed** (baseline cycle 82: 12820/0; Part K
added 118 PR #15 checks; K7 re-pinned F6 → F9).
