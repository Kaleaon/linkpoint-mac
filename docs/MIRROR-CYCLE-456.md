# Mirror cycle 456 (macOS) — RLVa #RLV / gates / camera / vision sphere

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE.

## Target

Android PR #114 merge `ed89d920`, feature `ec4793eb` on
`abbdd3dd` (17 files +1417/-74, read exactly via PAT):
`#RLV` shared folders (resolve/dot-folder exclusion,
`@getinv`/`@getinvworn` 2-digit worn masks, `@findfolder`
`&&` BFS, attach/detach/attachover/attachall(+over)
effects + folder/ancestor locks via `attach`/`sharedwear`/
`detach`/`sharedunwear`), UI/session gates (showinv,
showworldmap, showloc, shownames, setenv, tplure with
per-sender `=add` exception, fartouch + HUD exemption,
teleport-home tploc+tplm), camera clamp (`camdistmin/max`,
`camzoommin/max`, min-of-max / max-of-min, 0 allowed,
mouselook entry/exit rules), `@setsphere` vision sphere
(params, tint, mode 0–2, overlay alpha [0,0.94], gradient
stops), `AttachmentPoints.isHud` 31–38, worn-id snapshot
(wearables + attachments + COF links), locked placeholders
with emergency release always reachable, status chips.
HEAD form at Android `5cec0993`: RlvaEngine.kt untouched
since the feature; later CameraRig touches (`052ce1a2`
bookmark codec, `4bb38177` FOV clamp) do not alter the
RLVa clamp.

## macOS audit (remote head 7ed59e4e = local record)

- No RLVa engine/session dispatch in the shell; only flat
  restriction-set outfit guards (MacInventory.swift,
  PR #59). Camera rig is base-owned. No live caller feeds
  restrictions yet — honest contract + vectors, with a
  restriction-key bridge into the existing outfit guards.

## Fix

- `MacRlvaPolicy.swift` (new): `MacRlvaEngine` (full
  command parser/effects/gates/folder locks/camera +
  fartouch limits/vision-sphere aggregate — deterministic
  sorted-object aggregation where Android's map order is
  unspecified), `#RLV` tree over `MacInventoryState`
  (resolve, worn masks, findfolder, collect), 
  `MacRlvaCameraClamp` (rig 1.2/64/7.5 m, zoom/mouselook
  decisions), `MacRlvaUiGates` (locked titles/messages,
  name/coordinate hiding, chips, touch decision, HUD
  points, attach point 0/0x80, worn snapshot).
- `MacRlvaPolicyTestVectors.swift` (new):
  `pinnedVectors456()`, 31 vectors. pbxproj IDs …202/…203;
  next …204. Audit: 303 Swift = 303 buildFiles.

## Verification

- Python mirror of alpha/mask/clamp/getstatus math: PASS.
- `swift_balance` (vectors.py import) `([], 0)` x2.
- No live-socket tests; no protocol behaviour invented.

## Gaps

- G-456-1: live wiring — owner-say intake into the engine,
  channel replies, shared attach/detach dispatch against
  the base session, viewport vision-sphere vignette, and
  base CameraRig distance limits (U-67/WORK-QUEUE claim by
  coordinator); until then the policy is contract-only.
- G-456-2: first Xcode run must execute
  `pinnedVectors456()` — Apple proof pending.

Remote: af0ead7e335c41aec87dac7cfa4264cb64670ecd, tree a1df63c10ac0977f497722a55ceb3d42afec1aa5 (verified equal local/remote, parent 7ed59e4e, 4 files read back). Vectors 31 python-mirror PASS; swift_balance ([],0) x2. Apple proof pending — UNVERIFIED-ON-APPLE.
