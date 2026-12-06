# Mirror cycle 186 — macOS leg: d6a4cc1c normal-guard rename + circuit-sent timestamp (Android)

- **Target:** Android commit `d6a4cc1c6b3f7d47525147f05b93af5ae744a0e6`
  ("fix(ci): repair PR #24 merge — restore circuitSentAt +
  align normal-guard name", parent `12562dbd`, CI #92
  SUCCESS, v2.0.0.102 LIVE, published 2026-12-05 17:18:04
  CST). Two halves: (1) `GlesShaderLibrary.kt` +8/−8 —
  the shared `transformNormal` helper's local renamed
  `nrmLen` → `transformedLength` at all 4 sites (rule:
  inverse-transpose normal transform, 1e-5 zero-length
  guard, `GlesEngineTest` :165 pins
  "transformedLength > 1e-5"); (2)
  `LocalGridServerTest.kt` +1 — `var circuitSentAt =
  System.currentTimeMillis()` restored right after the
  first `useCircuitCode` send (declaration dropped when
  the PR #24 branch restructured the send order).
- **Result: LANDED** (alignment half) + **VERIFIED-ALREADY**
  (circuit half — no macOS counterpart exists, see below).
- **Date:** 2026-12-05.
- **STATE.md:** NOT edited — shared Apple STATE.md would
  race the iOS leg's appends; the macOS leg records the
  cycle here instead. Base-seed untouched (U-67 in flight;
  Session 2 flag blocks base-seed ops). No Xcode compile —
  Apple proof pending.

## Preliminary step: cycle-185 re-push — ALREADY LIVE

The brief asked this leg to re-push local cycle-185 commit
`2c4e6c1` ("Mirror cycle 185 (macOS): adaptive-optimization
pipeline remainder", parent `852520d`, tree
`2c8573a0c30d70aae9868e18b23fa3a9dd8f89f0`) onto remote head
`1685e579`. A fresh API read of the remote head BEFORE any
push showed it had already moved: remote head is now
`266b9d96da2a77bcffa5ca7919a7eb3c629b91fd`, parent
`1685e5798fd924d5983bdb6efbd8c6ae63041f44`, tree
`2c8573a0c30d70aae9868e18b23fa3a9dd8f89f0` — identical
message, identical tree to local `2c4e6c1`. Cycle 185 is
LIVE on `Kaleaon/linkpoint-mac` main; no re-push was
needed and none was attempted (pushing again would have
duplicated it).

## Files landed (this cycle)

- `Linkpoint/MacAuroraNormalTransform.swift` —
  `MacNormalTransform.transformNormal` local renamed
  `length` → `transformedLength` (declaration, 1e-5 guard,
  3 divisions — the exact macOS translation of the 4
  renamed GLSL sites). The `transformedLength(model:normal:)`
  API and `minimumTransformedLength = 1e-5` already existed
  from cycle 184; no `nrmLen` ever existed in macOS Swift
  code (grep clean). Header comment updated: the
  "QUEUED for cycle 185, NOT ported here" note was stale
  and now records the rename landing in cycle 186
  (d6a4cc1c, CI #92).
- `Linkpoint/MacSharedRenderResourcePool.swift` — comment
  only: the R185-6 normal-transform-rule note's "QUEUED
  separately and NOT ported here" line now records the
  cycle-186 landing (d6a4cc1c, in
  `MacAuroraNormalTransform.transformNormal`).
- `docs/MIRROR-CYCLE-186.md` (this file).

## Audit (no drift found)

- **Normal transform:** `MacSpatialOctree.swift`,
  `MacSceneIndex.swift`, `MacSharedRenderResourcePool.swift`
  (the cycle-185 files named in the brief) contain NO
  normal-transform implementation — only the R185-6 comment
  obligation in the pool file pointing at
  `MacAuroraNormalTransform.transformedLength`. The only
  live implementation is `MacNormalTransform.transformNormal`,
  already inverse-transpose + 1e-5 guard. No `.metal`
  lit/rigged shaders exist yet (O184-6), so there are no
  further GLSL sites to rename.
- **Circuit / sent timestamps:** the macOS shell has NO
  circuit send path at all — no `useCircuitCode` send, no
  `completeAgentMovement` send, no `circuitSentAt` /
  `movementSentAt` variable, no `LocalGridServerTest`
  equivalent (no test files exist in the mac-seed tree).
  `circuitCode` appears only in a `CoreLoginService.swift`
  comment (login-reply field list) and `CompleteAgentMovement`
  only in a `LocalRegion.swift` comment (spawn coordinates).
  The dropped-declaration shape from d6a4cc1c cannot occur
  here because there is no declaration site; nothing to
  restore. When the macOS login/session send path lands,
  it must carry a `circuitSentAt`-style timestamp
  declaration at the send site (O186-1).

## Verification

- Swift balance scan (vectors.py `_scan_swift_balance`,
  verbatim): both edited files balanced —
  `(0, 0, 0, 0, True, '')`.
- Behaviour mirror (same math as the R63 Python mirror):
  identity `(0,0,1)` → `(0,0,1)`; non-uniform scale
  diag(2,1,1) on `(0.7071,0.7071,0)` →
  `(0.4472,0.8944,0)` (inverse-transpose, not direct
  multiply); mirror `-x` keeps the normal outward
  `(-1,0,0)`; singular matrix and zero-scale matrix →
  `.zero`, never NaN.
- R63 vectors pins still hold textually
  (`minimumTransformedLength: Float = 1e-5`,
  `transformNormal(model: MacFloat3x3, normal: MacFloat3)`,
  `inverseTranspose` present); the rename touches only a
  local name, so no vector changes. R64 pins for this
  cycle were NOT appended to the shared `vectors.py`
  (the iOS leg edits it concurrently — append race);
  fold them in once the iOS leg's edit lands (O186-2).
- No Xcode compile on this VM — Apple proof pending.
  No live-socket tests run; no OpenSim contact needed
  (no send path touched).
- Disk: 57 GB free at cycle start (floor 55 GB) — no
  downloads this cycle.

## Pending

- O184-6: lit/rigged Metal shaders still do not exist;
  when they land, their normal transforms must use the
  `transformedLength > 1e-5` guard recorded in
  `MacAuroraNormalTransform.swift` (Metal spelling in the
  file header).
- O186-1: macOS login/session send path (useCircuitCode /
  completeAgentMovement) does not exist yet; when it
  lands, declare the sent timestamp at the send site so
  the d6a4cc1c dropped-declaration shape cannot recur.
- O186-2: fold cycle-186 R64 pins (rename presence +
  `nrmLen`-absence + circuit-path absence) into the
  shared `vectors.py` after the iOS leg's concurrent edit
  lands.
- O185-1 / O185-2 (carried): Metal world-view wiring +
  `MacTextureFetcher` binding wait on the first build.
