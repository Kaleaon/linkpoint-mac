# Mirror cycle 57 — macOS E-6 remainder: analytic amblit term (Dec 2, 2026)

Mirror target: **E-6 REMAINDER — the analytic `amblit` term for
lit materials: pure resolver + Filament-expression decision** —
CORE LANDED in Android (Kaleaon/Linkpoint-Android remote main
`36412dcf`, local `2fd1b7d`, session 260 COMPLETE; capture note
in the Android goal's `hidden_files/amblit-term-s260.md`). The
viewer MIXES amblit and probe irradiance — diffuse IBL =
`(1-s)·amblit + s²·probe`, s = `reflection_probe_ambiance`
(1.0 auto-adjust for legacy skies) — and the Filament
expression is DECIDED (IndirectLight carries the s² probe
weight; the amblit term enters `prim_lit.mat` + masked sibling
as a `postLightingColor` additive, accumulating, never
overwriting the projector term). Read from the local Android
tree at `2fd1b7d` (the s260 commit; remote `36412dcf` is its
recreation — same content, tree-verified by the session-260
capture). The material wiring is Android session 262, in
flight in the trunk's local tree only — NOT on remote main and
NOT this cycle's target.

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`8eb62fd91267d7f71efb37496d93c24541ccbf0b`**
  (local `cf407db582a9aa0c946ddceb303e6c320ee5a997`, tree
  `91797268082ed5e20d9ba3c2330744d9bd4039a4` == remote, parent
  `707b7337` re-read fresh immediately before pushing),
  message "Mirror cycle 57: E-6 remainder — amblit resolver (macOS shell)".
- This record (`docs/MIRROR-CYCLE-57.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45, 50,
  51, 52, 53, 54, 55 and 56.
- Lock: shared Apple STATE.md session lock — per the brief, the
  shared Apple STATE.md is NOT edited (an iOS subagent may be
  writing it concurrently); this file is the record.
- The session-407 execution-risk flag is an iOS-tree matter —
  it does NOT block mac-seed landings; landed normally in the
  macOS repo. The iOS tree was not touched.
- Disk: 52 GB free at start, BELOW the 55 GB floor — no
  downloads, source-only (API + local reads).

## What landed (8 files)

- `Linkpoint/Amblit.swift` (new) — the Swift mirror of the
  whole `Amblit.kt` resolver, function for function:
  `tmpAmbient` / `amblitRaw` / `ambientLightingFactor` /
  `amblitGreyPerFrame` / `amblitClassicPerFrame` /
  `probeMixWeights` / `mixAmblitProbe` / `probeScaleForAsset`
  / `resolveBind` (+ `AmblitBind` / `ProbeMixWeights`), with
  the six constants verbatim. Double precision throughout,
  matching the trunk (`Double`/`DoubleArray`) — the vectors
  are pinned to 1e-12 and a Float resolver could not hold
  them; the Filament-facing values leave as Float only at the
  adapter boundary. The sRGB→linear decode reuses
  `macSrgbToLinear` (`WaterFog.swift`) — one decode in the
  module, not a second copy. Classic RGB path kept for the
  record / mirror shells, as in the trunk.
- `Linkpoint/AmblitSessionAdapter.swift` (new) — the
  per-session adapter over the live environment:
  `syncAmblit(environment:cloudShadow:probeScaleAssetValue:)`
  resolves the probe scale, the bind, and returns a
  `MacAmblitApply` (grey / amblitWeight / probeWeight as Float
  + `lightDirection` as `SIMD3<Float>`) ONLY when it differs
  from the last applied bind — nil means "nothing to apply
  this cadence" (~1/s environment cadence, the trunk's
  `syncEnvironment` / `reamblit` shape). `indirectLightProbeWeight`
  exposes the s² weight for the IndirectLight intensity
  alongside the bind; `reset()` clears the applied state on
  logout / teardown. FIRST XCODE BUILD banner pins the
  framework spellings the world view must confirm
  (`Sky.reflectionProbeAmbiance`, the three uniforms,
  IndirectLight intensity application, `postLightingColor`
  `+=` order, noon brightness re-check).
- `Linkpoint/EnvironmentLight.swift` — the integration:
  `amblitBind(cloudShadow:probeScale:)` resolves the bind
  from this state, with `sceneAmbient` as the ambient input
  (the trunk's `EnvSample.ambientColor`: raw sky ambient by
  day, moon ambient by night — the cloud-shadow raise is
  re-applied inside the resolver, so the raised `sunAmbient`
  must NOT be passed here). FIRST XCODE BUILD banner gains
  the amblit adapter pin.
- `Linkpoint.xcodeproj/project.pbxproj` — the two new Swift
  files in the group and the Sources phase (ids `AF`/`B0`,
  `B1`/`B2`, the next pairs after GameControl `AD`/`AE`).
- `docs/AMBLIT-MACOS.md` (new) — the parity spec: the viewer
  decision + pins, the Android surface table with file:line
  pins, the macOS surface, macOS parameters, the 20 test
  vectors, the must-not-copy list, verification, and the
  follow-up (material wiring after Android session 262).
- `docs/E6-SH-AMBIENT-MACOS.md` — the remainder section now
  records the resolver as LANDED (this cycle); the stale
  `uAmblitProbeScale` uniform name in its remainder item 2 is
  corrected to `uAmblitWeight` (the settled name per
  `Amblit.kt`'s `resolveBind` KDoc — the probe scale never
  rides as a uniform; the CPU resolver owns the mix).
- `README.md` — the cycle-57 entry.
- `docs/MIRROR-CYCLE-57.md` — this cycle record (second commit).

## Verification

Vectors `hidden_files/cycle57-macos-amblit-vectors.py` (Apple
goal) — **73 passed, 0 failed** (run before the push; first run
69/73 — four harness nits fixed in-session, sources right in
all four: the T2 Double check tripped on KDoc prose mentioning
Float, two T3 doc-string checks missed a backtick / line-indent,
and the T6 build-file check yielded the loop variable instead
of the file name; second run 73/73).
T1 trunk-surface pins vs local Android `2fd1b7d` (constants,
the nine functions, both structs, the 16-test file — the
capture note says 13/13 but the file carries 16 `@Test`
functions; the script counts 16 and recomputes every pinned
value); T2 goldens recomputed in Python (every `AmblitTest`
value to 1e-12: tmpAmbient 0.4375/0.625/per-channel, amblitRaw
0.2708663822776884/0.16368951558707745, ambientLightingFactor
1.0/0.75/0.9375, grey 0.034345707433052874/0.08944999032424292/
0.1724679879013701, classic 0.4062995734165326, mix weights
s=0/0.5/1/1.5/−0.5, mix (0.15, 0.225, 0.30), asset scale
nil→1.0, default-sky bind grey 0.06071076308473411 weights
0/1) + the Swift source pins for the same rules; T3 adapter
wiring (gating, s² weight, Float boundary,
sceneAmbient-not-sunAmbient input, reset, the
postLightingColor / not-emissive / not-occlusion spec); T4
scope (no iOS code, no material wiring — no `.mat` touched,
no `setParameter`/`MaterialInstance` in Swift, base-seed
untouched); T5 Swift balance with the proper mode-stack
scanner over all Swift files; T6 pbxproj (ids resolve, disk
== project, the two new files in Sources + group, next id
pairs); T7 spec + record + README, diff is only this cycle's
files, no iOS code, base-seed untouched; T8 OpenSim HTTP 404
= grid listening (no new grid call in this chunk). No live leg
— no live `ViewerSession` in the shell yet; the bind is live
only after the session attach. No Xcode compile here — Apple
proof pending.

## What remains

- Material wiring (follow-up 1): the trunk's session-262
  work — `uAmblitGrey` / `uAmblitLightDir` / `uAmblitWeight`
  in `prim_lit.mat` + masked sibling, accumulating into
  `postLightingColor` (`+=`) after the projector block;
  `EnvironmentRenderer` bind via `Materials.reamblit`;
  `DynamicSH.iblIntensity(ambient, probeScale)`; `Sky`
  gains `reflectionProbeAmbiance`. The macOS mirror follows
  after it lands on the trunk — this cycle records the
  contract, it does not implement it.
- Base `Sky.reflectionProbeAmbiance` landing (follow-up 2):
  until the base framework exports it, the adapter takes the
  asset value as a fed parameter (nil → 1.0 auto-adjust).
- Noon brightness calibration re-check on device (follow-up
  3) after the wiring — the `iblIntensity` rule changes; not
  assumed.
- First Xcode build (follow-up 4): the adapter banner pins
  (`Sky.reflectionProbeAmbiance` export spelling, the three
  uniform spellings, the IndirectLight intensity application,
  the `postLightingColor` accumulation order), plus the
  cycle-1/2 items.
- No live session yet (follow-up 5): `ViewerSession.connect`
  is the session cycle's work; until it lands, no
  environment sync reaches the shell and the amblit bind
  stays a shape + spec.
- Base E-6 + E-1 landings are still the blocker for the
  renderer chunk — the macOS renderer cannot consume a
  `lightDiffuse` / raw ambient / probe scale the framework
  does not yet export.
