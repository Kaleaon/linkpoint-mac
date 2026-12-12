# Mirror cycle 480 — macOS leg

Android PR #259 "Batch AISv3 link creation and bounded-parallel
COF sync" (merge d92d55df7a0a33e9bc695bebff4e8322c852df00,
feature 43d196df, 9 files +1130/-213; HEAD form read at Android
main bc68a81bfa829d4cb06cd6b3ecc72247fec2cce3 — post-259 bursts
extracted CofSyncCoordinator, added *WithVersions folder-version
carrying, and broadened repository fallback with session-wide
aisDisabled; mirrored as the HEAD contract and credited as such).

## Semantics mirrored

- AisLinkRequest (targetId, assetType 24, invType 18, name,
  desc ""); default AisOperations.createLinks throws capability
  501; AisClient.createLinks chunks at MAX_LINKS_PER_BATCH 50,
  one sequential POST category/{folderId}?tid={uuid} per chunk,
  LLSD-XML {"links":[{linked_id,type,inv_type,name,desc}]};
  empty input = no POST, empty result.
- Response ids: JSON/LLSD _embedded.links (array or UUID-keyed
  map; item_id else id else map key; target_id else linked_id),
  matched pass 1 by target (case-insensitive, single-use), pass 2
  positional/next-unused; blank/folder-equal/target-equal ids are
  nil, never the target id; single-request root-id fallback only.
  Single createLink with no usable id throws AisHttpException
  "AIS link creation response did not include a new link ID".
- Repository: createLinks/deleteItems(maxConcurrency 6) via
  withFallback; AIS deletes bounded-parallel (semaphore, results
  in input order), UDP linkItem/deleteItem fallback strictly
  sequential with folder-mutated notices. HEAD fallback: capability
  / HTTP 400/404/405/415/501/5xx / IOException disables AIS for the
  session (resetAisFallback re-arms), other HTTP rethrows.
- COF (CofSyncCoordinator): all under one mutex, fetch unloaded
  COF first; syncAddItems removes stale replaced + old
  AT_LINK_FOLDER links (distinct), dedupes pending targets against
  post-removal COF and within the batch, invType 18 for clothing/
  body-part else resolved invType, appends base-outfit
  AT_LINK_FOLDER (invType 8) into the same batch; blank/null/
  target/COF-equal returned ids trigger COF refresh (never a
  fabricated UUID), unparseable ids fail with stale marking;
  2xx batch errors refresh only, cancellation rethrows.
  removeLinksByIds server-deletes only true links, local-only for
  missing/non-link/self-links; server failure keeps entries,
  marks stale, reports verbatim.
- wearOutfitFolder fetches outfit+COF together when both unloaded
  and distinct (COF failure never blocks wearing; outfit retry
  alone), detachInventoryItem(syncCof:) — replace-outfit passes
  false so stale links go in one bounded-parallel batch with no
  duplicate background deletes. Round trips 2+D+N+1 -> 1+ceil(D/6)+1.

## macOS translation

`Linkpoint/MacAisCofBatchPolicy.swift` +
`MacAisCofBatchPolicyTestVectors.swift` (pbxproj IDs …240/…241).
Desktop parameters: outfit window / menu-bar Wear-Replace,
multi-window, mouse/keyboard, Return/Escape; no iOS copy.
Transport verbs (AIS POST, UDP, folder fetch, bake) base-owned
(U-67); LLSD bodies arrive pre-parsed (cycle 453 hardening),
JSON parses in-policy. Credited prior macOS: 420 wearable
resolution/COF sweep, 422 createLink/detach, 423 COF foundation
(superseded on pending dedupe + batching), 461 metadata, 479
shape-save COF link.

## Defects / divergences recorded

- Positional fallback can mis-bind target-less entries returned
  out of order — kept as HEAD behaviour, pinned in vectors.
- Partial batch: earlier chunks created server-side, later chunk
  fails; HEAD reconciles via COF stale + refresh, no local entries
  for the created links until refresh.
- Foundation JSON objects lose document order; mac sorts map keys
  (only affects target-less positional fallback in map form).
- HEAD session-wide aisDisabled is broader than PR #259 per-call
  fallback — pinned as HEAD form, not silently narrowed.

## Verification

swift_balance ([], 0) x2 via fixed vectors.py import; python
mirror of chunking/matching/round-trips PASS; pbxproj IDs
240/241 unique. No Xcode on this VM — UNVERIFIED-ON-APPLE,
vectors pinned not executed.

Landed: remote e6e051b58f931e92514a640a42117ad15cd64fc9 (parent 2c1d1bac, tree 182b8921 == local, PATCH 200, readback 5 files incl. cycle-479 record-fill, tmp ref deleted 404).

## Catch-up

- G-480-1: base AIS/UDP transport + CofSyncCoordinator host
  wiring (mutex, fetch, bake) behind the macOS outfit window.
- G-480-2: first Xcode run executes pinnedVectors480().
