# Mirror cycle 609 — macOS leg

Target: Apple PR #167 capability-gated world tools,
owed on macOS (iOS origin merge `4a244ab3`, head
`ff8fbdc3`, base `14d840cc`, 19f +3107/-124; Linux
c607 `92606321`, Windows c608 local `f523b5eb`,
Android spec-only). No newest landing past Apple
`7cb45eae` / mac `47986a80`. Prior macOS
MacParcelAdminGate491 and MacAssetBlacklistPolicy529
credited, not re-landed.

## Landed (macOS parameters)

- `Linkpoint/MacWorldTools609.swift` — 12 runtime base
  capabilities gating slice 1 (objects / area search /
  inventory commerce), slice 2 (parcel admin), slice 3
  (mute list / asset blacklist); slice-1 unpack needs
  taskInventory AND deleteObject, slice-2 any-mutation
  is properties/access/return. Exact-verb probing only,
  derender requires the local store present, stale
  session-generation probes ignored. Absent capability
  = read-only panel naming the missing capability,
  unfinished probe = pending, never a fake success.
  Destructive verbs (delete, parcel return, unpack)
  require capability + window-attached sheet
  confirmation; unpack deletes the temp box only on
  copy confirmation != 0. Sale types 1 Original /
  2 Copy / 3 Contents; area search kind + for-sale +
  query over localId/UUID/name/creator/owner with
  whole-token kind words; mute types 0-4, 160-char
  names, no self-mute, dedup including flags,
  deterministic sort; parcel return kinds map to the
  c491 gate actions.
- `Linkpoint/MacWorldTools609TestVectors.swift` —
  golden checks for every rule above.
- pbxproj registration (ids 384/385), additions only.

macOS parameters, distinct from iOS — translation,
never a copy: mouse + keyboard, menu bar, multi-window
resizable desktop, macOS sandbox/entitlements. Tools
live in auxiliary windows beside the world window,
each holding its own generation-tagged capability
snapshot; only the key window drives the app-global
menu bar, whose absent-capability items are
present-but-disabled (c491 convention). Confirmation
sheets attach to their window, destructive button
never default (Return cannot confirm, Escape cancels).
Mute/blacklist persistence writes only inside the app
container, per account, with region-change
re-evaluation; no user-selected-file entitlement is
requested. Policy only; no live wiring faked.

## Defects not copied

Any-of selector probing crediting a readable property
("objectProperties") as a verb (exact verb only);
localAssetDerender hardcoded true (store must be
present); isForSale = saleType > 0 making invalid 4+
for-sale while labelled Not for Sale (only 1-3 sell);
reverse-substring area-kind matching ("a" matching
every avatar; whole tokens only); mute dedup ignoring
flags (flags in the dedup key).

## Verification

UNVERIFIED-ON-APPLE: no Xcode on this VM. Swift
balance via fixed Apple `vectors.py` import
(`swift_balance` ([],0) both files), Python replica
of the policy logic, pbxproj diff vs remote head
additions-only. Disk 43 GB, below the 55 GB floor —
source-only, no downloads.

## Gaps / catch-up

- G-609-mac-1: live wiring of the four tool windows +
  menu bar behind this contract against base
  macosArm64/macosX64 frameworks.
- G-609-mac-2: Xcode compile + vector run.
