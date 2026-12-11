# Mirror cycle 432 (macOS) — skip ID-less inventory records

Target: Android `4c662201f22ef8ec7eb7eeae84860309bdd7b9d6`
fix(inventory): skip ID-less inventory records instead of failing
the fetch (parent `d51a1c1951203e99bb7db9a1a4cc79b89e9739df`,
3 files +101/-17, read exactly via PAT gh.py GH_LIMIT=1000000,
STATUS 200). Disk 67 GB free. Base untouched (U-67).

## Contract (Android 4c662201, exact)

- Parse-time skip in `fetchInventoryFolder`, aggregate
  `skippedRecords` counter; each case below previously threw
  IOException and killed the whole folder load (2.0.36 fatal,
  fingerprint 5f65089e):
  - top folder record non-map, or `folder_id` missing/non-UUID;
  - child folder non-map, `category_id` missing/non-UUID, or
    valid `parent_id` != enclosing `folder_id`;
  - item non-map, `item_id` missing/non-UUID, or valid
    `parent_id` != enclosing folder.
- Missing/non-UUID `parent_id` defaults to the enclosing folder
  (NOT a skip). `categories`/`items` missing or non-list become
  empty via `orEmpty()`, NOT counted — gap mirrored as-is: this
  silently clears/prunes. Partial defaults unchanged; missing/
  zero asset id => null, item kept.
- Still fatal (unchanged): no FetchInventoryDescendents2 cap,
  HTTP error, non-map response, `folders` absent, requested
  folder absent from the parsed set — including when its own
  record was skipped; the throw precedes any store update, so
  parsed siblings do not land either.
- Merge: items replace the folder list, folder marked loaded,
  unreturned known children pruned (a skipped known child is
  removed). No dedupe: duplicate folder record last-wins for
  items, duplicate category last-wins, duplicate items both
  kept. Zero UUID is NOT rejected as folder/category/item id
  (gap, mirrored); zero `parent_id` is a valid UUID != enclosing
  folder, so it skips as wrong-parent.
- Telemetry: exactly one call iff count > 0, before the
  requested-folder check —
  `logTelemetry("inventory", "INVENTORY_RECORD_SKIPPED",
  "Skipped N malformed inventory record(s) without a usable
  ID/parent")`. No UI notice; silent if recovery manager null.
- Second change, same commit (ViewerHost): active-error
  bug-report title normalized from
  `"[code] category: message.take(72)"` to `"[code] category"`
  only — the suffix split one failure into two fingerprints.
  Severity/message/details unchanged; untested on Android.
- Android test `malformedInventoryRecordsAreSkippedNotFatal`
  covers good folder/item landing + telemetry presence; its
  true skip count is 4 and is not asserted there.

## Landed (macOS translation)

- `Linkpoint/MacInventory.swift` (already in project, no
  pbxproj change; fileRef ...12E defect untouched):
  `MacInventoryRecordSkip432` — raw-record types, exact parse
  (skip/count, parent defaulting, orEmpty lists, lowercased-
  name item sort, telemetry tuple, requested-folder error),
  `activeErrorBugTitle(code:category:)` for the second change,
  16 pinned vectors incl. the Android scenario with the true
  count 4 asserted, zero-UUID and duplicate cases.
- macOS parameters: a skipped record never blanks the desktop
  inventory window and never raises a modal; telemetry only,
  menu-bar status stays clean. Nothing copied from iOS/Android
  shell code; own repo only.
- Wiring level (honest): contract + vectors only. The mac shell
  has no live FetchInventoryDescendents2 parser — that parse and
  the merge/prune live in base ViewerSession (U-67 in flight,
  not touched). No live surface exists to wire into; nothing
  faked.

## Verification

- swift_balance ([], 0) via vectors.py import, called directly
  (vectors.py ignores argv).
- No Xcode/swiftc — Apple proof pending, UNVERIFIED-ON-APPLE.

## Catch-up

- Base ViewerSession parse must adopt skip/count/telemetry +
  title normalization when U-67 lands; then wire the mac shell
  to it and compile + run vectors under Xcode on a Mac.

Landed: remote `12f9d900221fd205524f40a192160478eb749b46`
(parent `e5eae7360d45af66d064d4020e95057c3c9bcbd5`, tree
`e8fd3da0dcdfd6d3da79048765068c0d06ebc9a7` == local tree),
verified by fresh branch readback (2 files: MacInventory.swift
+342, this doc +83).
