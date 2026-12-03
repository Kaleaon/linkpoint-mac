# Mirror cycle 86 — macOS — PR #18 group-owned payment owner resolution

Cycle 86, 2026-12-02 ~22:09 CST. Target: Android merge
`15ea10ce` ("fix(payments): resolve PR #3 post-merge
regressions cleanly against latest main", parents
`6f17fea9` + `663ab92c`, merged 2026-12-03T03:27:27Z;
diff `6f17fea9...15ea10ce`, 3 files, read in full from the
GitHub API by the macOS leg itself — never briefed from a
summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c86-ref-android/`):
`WorldActionSheet.kt` +1/−1 (blob
`6d20780b35513f5f4380aacfb16366509ee206fa`),
`ViewerSession.kt` +9/−4 (blob
`70819b6b305b5adb93a691b3861a1226d0b8de28`),
`LindenPaymentTest.kt` +65 (blob
`d05dd6ad90f8c865ef9aaf2353329c161667ff28`). Context refs
(not in the diff): `Messages.kt` (blob
`089b730a083c6c2ba34d8400d969e66d304333ef`),
`Wire.kt` (blob
`ba88bf43431c0c0da45017d366ccbf10d4dcfd32`).
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form;
PR #12 and PR #19 were NOT mirrored this cycle.

## Lock

Apple loop session 487 COMPLETE ~21:58 CST — clear. The
shared Apple STATE.md was NOT edited this cycle (the iOS
leg owns it this cycle). Remote mac head re-read fresh at
cycle start via the GitHub API
(`/repos/Kaleaon/linkpoint-mac/git/refs/heads/main`):
`a48f6884f1b4c6e6463735a5beb2e58536f630fe`, tree
`b77c52a965dcd6bf2150dc6144e6654ca58755e9` — identical to
the local HEAD `be5002a` tree `b77c52a9`, so no sync commit
was needed (the remote commit is itself a "fill landed
sha" record for cycle 85, changing only
`docs/MIRROR-CYCLE-85.md` 1/1 against its own parent).
Re-read again fresh before pushing (see below).

## What landed

The macOS shell-side PR #18 delta — group-owned object
owner resolution in the payment-confirmation path, the
zero-UUID owner fallback in pay-target construction, and
the group-name plumbing the shell can carry. Files
(0 new, 5 modified, 2 docs + README, all in
Kaleaon/linkpoint-mac only):

- `Linkpoint/MacPaymentModel.swift` — `MacGroupOwnerResolution`
  (pure Swift translation of the trunk's
  `knownObjectOwnerName` group branch +
  `resolveGroupNameOrNull` + the WorldActionSheet
  zero-UUID fallback) and the `MacPaymentTarget.payTarget`
  factory (pay targets are built through it from now on).
- `Linkpoint/MacPaymentSessionAdapter.swift` — group-owned
  object set + learned/membership group-name maps,
  `noteGroupOwnedObject` / `noteGroupName` seams,
  membership names seeded from `session.groups` at attach,
  `ownerDisplayName` resolving `"<Group> (Group)"` /
  `"Group-owned"` first; state cleared on detach /
  account change.
- `Linkpoint/AreaSearch.swift` — `MacAreaHit.ownerId` /
  `.groupId` (fetched-properties UUID strings, default
  nil) + `ownerIdUUID` / `groupIdUUID` / `isGroupOwned`.
- `Linkpoint/AreaSearchSessionAdapter.swift` —
  `fetchProperties` now stores `props.ownerId` /
  `props.groupId` on the hit (base `ObjectProperties`
  has both).
- `Linkpoint/AreaSearchView.swift` — the "Pay L$" button
  reports group-owned hits via `noteGroupOwnedObject`
  and builds the target through the `payTarget` factory.
- `docs/LINDEN-PAYMENT-MACOS.md` — cycle-86 section +
  base follow-up F86-B1 + two corrections (see below).
- `docs/MIRROR-CYCLE-86.md` (this file).
- `README.md` — cycle-86 sentence in the Status section.

No new files, so no pbxproj change; live max stays FE,
next claim from FF. No `MacVec3` claimant added (F85-1
still stands: `CameraPresets.swift:64` +
`Poser.swift:108` are the only two).

## Base-vs-trunk (verified, not claimed)

CORRECTION to the cycle-86 brief: its premise — "base
already has UUIDGroupNameRequest Low 237/238 per cycle
82 B82-4" — is WRONG for the base-seed checkout. The
cycle-82 record pins TRUNK blobs, and base-seed has NO
group-name surface at all: no `Msg.UUIDGroupNameRequest`
/ `Msg.UUIDGroupNameReply` (trunk `Wire.kt:151-152` are
`low(237)` / `low(238)`), no
`Messages.uuidGroupNameRequest` builder, no
`Incoming.UuidGroupNames` parse, no `requestGroupNames`,
no `resolveGroupNameOrNull`, no `_groupOwnedObjects`, no
`knownObjectOwnerName`. The whole PR #18 core half is
recorded as base follow-up F86-B1 in
`docs/LINDEN-PAYMENT-MACOS.md` (items 1–5, in trunk
order) — NOT landed, NOT claimed here. The
`requestGroupNames` call sites (ObjectProperties /
ObjectUpdate arms) live in the core and wait for F86-B1;
the shell never sends a group-name request itself.

What base DOES have (verified this cycle): 
`Msg.ObjectPropertiesFamily` Medium 10 (base `Wire.kt:60`,
agreeing with the trunk and with PR #18's Medium 9 →
Medium 10 doc correction), the
`Incoming.ObjectPropertiesFamily` parse storing ownerId +
groupId in the properties store (base
`ViewerSession.kt:1368`), `requestObjectProperties`
(`:2085`), `Messages.requestObjectPropertiesFamily`
(Medium 5), `session.groups` + `nameOf(id:)`. That is
what the shell reads. F77-B1 items 2–3 in
`docs/LINDEN-PAYMENT-MACOS.md` claiming base lacks the
ObjectPropertiesFamily half are STALE — corrected in
the cycle-86 section of that doc. Base still lacks the
pay-price half (`Messages.requestPayPrice` +
`Incoming.PayPriceReply` parse; only the Low 161/162
wire numbers exist).

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part N (cycle 86) — no per-cycle vectors file
  created. Run: `python3 cycle74-macos-vectors.py` →
  13256 passed, 0 failed (full file, all prior parts included).
- Trunk pins: merge-diff blobs re-verified by
  recomputation (`git hash-object` on the fetched
  merge-commit files matches the diff index hashes);
  wire numbers `low(237)` / `low(238)` and
  `medium(10)` pinned from the trunk `Wire.kt`;
  the new trunk test's exact strings pinned.
- Python mirrors of the pure Swift functions against the
  trunk test contract: zero-UUID fallback (6 combos),
  group-name precedence + blank/"—" rejection,
  owner-display resolution incl. the trunk scenario
  (OwnerID nil + GroupID set -> "Group-owned", then
  UUIDGroupNameReply "Creators Guild" ->
  "Creators Guild (Group)"), factory composition,
  `isGroupOwned` predicate (6 combos).
- Swift pins: resolver + factory + adapter state/seams +
  `ownerDisplayName` wiring + view wiring + hit fields +
  `fetchProperties` population; brace/paren/bracket
  balance over all 5 touched Swift files; pbxproj live
  max still FE; Sources count still 163.
- OpenSim leg: grid answering on 127.0.0.1:9000.
- NOT verified (no Xcode here — Apple proof pending):
  the generated-header spellings (`ObjectProperties.ownerId`
  / `.groupId` as `LinkpointBase.Uuid` with `.description`,
  `GroupInfo.id` / `.name`, `groups.value` as NSArray),
  the `payTarget` leading-dot call in the view, and any
  live L$ leg (Joe-gated; no live transfer exists yet).
  First-Xcode-build items are listed in the parity doc.

## Push

- Local commit `f856f27` ("Mirror cycle 86: PR #18
  group-owned payment owner resolution (macOS)") on parent
  `be5002a` (tree `b77c52a9` == remote head tree —
  verified before pushing).
- Remote head re-read fresh before pushing:
  `a48f6884f1b4c6e6463735a5beb2e58536f630fe`, tree
  `b77c52a9` (unchanged from cycle start).
- Pushed via `api_push_generic.py`
  (GH_REPO_NAME=linkpoint-mac, BARE name) with
  remote_parent = `a48f6884`; remote commit
  `14f8934af013816f17ff7b6f39d7e2573221822f`;
  remote tree `4d66cfee09d33ff7059b18053aa905b355fa3ed0`
  == local tree `4d66cfee` (verified after pushing by
  re-reading the ref + commit: head `14f8934a`, parent
  `a48f6884`, tree `4d66cfee`).
- Tracking entry logged on goal_a00b6e7ea298; run note
  appended to `~/memory/2026-12-02.md`.

## Open items

- **O86.1 — base PR #18 core half (F86-B1).** Land
  `UUIDGroupNameRequest`/`Reply` (Low 237/238),
  `requestGroupNames`, `resolveGroupNameOrNull`,
  `_groupOwnedObjects`, and the `knownObjectOwnerName`
  group branch in base commonMain; the shell's
  `noteGroupOwnedObject` / `noteGroupName` seams then
  close and the membership seeding becomes the fallback.
  Until then the shell resolves group owners only for
  objects whose properties Area Search fetched.
- **O86.2 — first Xcode build.** Confirm the generated
  header spellings listed above (`ObjectProperties`
  owner/group ids, `GroupInfo`, `groups.value`).
