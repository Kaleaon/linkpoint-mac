# Mirror cycle 16 — macOS: pbxproj duplicate-id cleanup

**Date:** 2026-12-01 ~00:42–00:55 CST
**Target:** Sibling audit of the iOS pbxproj duplicate-id cleanup — same defect class on macOS.
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** DUPLICATES FOUND AND FIXED — pushed to remote main `25c2eb78`.

## The defect (pre-existing)

The macOS `Linkpoint.xcodeproj/project.pbxproj` used the same hand-rolled id
scheme as iOS and carried the same defect class, though a different pair:

- `A1B2C3D40003000300000009` defined **twice** as `PBXFileReference`:
  - line 66: `AnimeshSettings.swift`
  - line 93: `Linkpoint.app` (product)
- Real Xcode requires globally unique object ids; the doubled id meant every
  reference to `...00000009` was ambiguous between the Swift source and the
  built product.

One scanner false positive, correctly excluded: `A1B2C3D40006000600000001`
(PBXNativeTarget) also appears as a `TargetAttributes` dictionary key and as
a `targets` list entry — those are references, not definitions. The verifier
counts a definition only when the object block contains an `isa`.

## The fix

Reassigned the **Linkpoint.app product side only** to fresh id
`A1B2C3D40003000300000022` — file-ref section 03, counter `0x22`, above the
section maximum `0x21`, zero prior occurrences in the file. Whole-file
rename, definition AND every reference (3 occurrences):

1. `Linkpoint.app` PBXFileReference definition (line 93)
2. Products-group child entry
3. `productReference` in the PBXNativeTarget

The AnimeshSettings.swift side (definition + PBXBuildFile `fileRef` + Linkpoint
group child) keeps `...00000009` untouched. No iOS code, settings, or pbxproj
content was copied — macOS parameters only (different parameters rule).

## Verification (all before pushing)

Checker: `/tmp/mac_pbxproj_check.py` (definitions require an `isa` in the
object block, so TargetAttributes keys are not miscounted).

- Before: 84 definitions / 82 unique ids — 2 doubled ids, 1 true duplicate.
- After: **83 definitions / 83 unique ids, 0 duplicated, 0 dangling refs**
  (202 id tokens, 83 distinct).
- All **31 Swift files on disk** have a PBXFileReference + PBXBuildFile and a
  Sources-phase entry; Sources phase intact (31 build files).
- `git diff` shows **only** `project.pbxproj` changed (3 insertions, 3 deletions).
- Cycle-15 piece stands: `git diff 376830a -- Linkpoint/TeleportSession.swift
  Linkpoint/MeshLod.swift` is empty — the retry-teleport epoch guard and the
  MeshLod floor-form (`floor(x + 0.5)`, half away from zero) rounding fix are
  unchanged since remote `22d562f0`.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404 = grid listening).
- No live login leg — Joe-gated.

## Push

- Local commit `a3893d4` ("Mirror cycle 16: pbxproj duplicate-id cleanup (macOS)"),
  parent local `7095cff`.
- Remote head re-read into a variable immediately before pushing:
  `22d562f0` (the re-created cycle-15 record commit; tree `f6936c3c` ==
  local parent tree — no clobber).
- Pushed via PAT + Git Database API (`api_push_generic.py`): 1 blob,
  remote tree `74fcf569` == local tree, ref PATCHed (no 422).
- Remote main re-verified after: head `25c2eb78`, tree `74fcf569` == local,
  parent `22d562f0` correct.

## Not verified (needs real Apple tooling)

- No Xcode compile here — the deduped pbxproj is structurally valid by the
  checks above, but Xcode itself has not loaded it. Proof pending first
  Xcode build. Apple-side status UNVERIFIED-ON-APPLE.

## Notes

- Apple STATE.md lock: Session 353 COMPLETE 00:22 CST, mirror cycle 15
  COMPLETE 00:32 CST — clear; no loop session in flight in the mac tree.
  Shared Apple STATE.md NOT edited (iOS subagent owns it this cycle).
- Base-seed untouched (U-62 in flight there, flag-blocked) — read-only reference only.
- Disk: 54 GB free at start and end (BELOW the 55 GB floor; no downloads —
  source-only work).
- Gate note for the 20-min loop: remote head is now `25c2eb78` (re-created
  commit; local HEAD `a3893d4` has the same tree) — next session must re-read
  remote head before any push, per the push-race rule.
