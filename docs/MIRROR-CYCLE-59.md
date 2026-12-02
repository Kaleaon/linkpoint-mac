# Mirror cycle 59 — macOS E-6 remainder: amblit material wiring (Dec 2, 2026)

Mirror target: **E-6 REMAINDER — the amblit material wiring**
— the trunk's session-262 work, LANDED on Linkpoint-Android
remote main `f2016b31` (local `4e0e4e8`, COMPLETE ~02:35 CST;
capture note in the Android goal's
`hidden_files/amblit-wiring-s262.md`). The resolver landed on
macOS in cycle 57; this cycle lands the wiring piece —
`resolveBind` + `uAmblit` uniforms + bind + `iblIntensity`
consequence + probe-scale-aware fingerprint. Read from the
local Android tree at `4e0e4e8` via `git show` (the working
tree is dirty with unrelated MaterialEditor work, so disk
reads do not pin the commit).

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`fe8267e075f33c8ded7e19bbd7d1ba440b5d397d`**
  (local `cfcc91f84c028ec07732174e0720098c37fe1adc`, tree
  `32416e2dbd1f730098c312ff7165edeb530e35ea` == remote,
  parent `80420cc6b878c36c87b2a5c78d690734fa2275c6` re-read fresh
  immediately before pushing), message "Mirror cycle 59: E-6
  remainder — amblit material wiring (macOS shell)".
- This record (`docs/MIRROR-CYCLE-59.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45, 50,
  51, 52, 53, 54, 55, 56, 57 and 58.
- Lock: shared Apple STATE.md session lock — per the brief, the
  shared Apple STATE.md is NOT edited (session 430, a gate
  re-verification, is COMPLETE ~03:40 CST; it does not touch
  mac-seed); this file is the record.
- The session-407 execution-risk flag is an iOS-tree matter —
  it does NOT block mac-seed landings; landed normally in the
  macOS repo. The iOS tree was not touched.
- Disk: 52 GB free at start, BELOW the 55 GB floor — no
  downloads, source-only (API + local reads).

## What landed (7 files)

- `Linkpoint/AmblitMaterial.swift` (new) — the Swift mirror of
  the whole session-262 wiring surface: `MacAmblitMaterialParams`
  (grey / lightDirection / weight) + `macAmblitMaterialParams(apply:)`
  (the one conversion from the adapter's `MacAmblitApply`;
  `probeWeight` is NOT a material uniform — it rides the
  IndirectLight intensity); `macAmblitFactor` /
  `macAmblitTerm` (the per-fragment term, verbatim shader math:
  grey × (1 − (min(|dot|, 1) × 0.5)²) × weight × baseColor/π,
  in Float precision); `MacAmblitMaterialBackend` protocol +
  `MacLitAmblitMaterials` (the `Materials.reamblit` half — one
  call pushes the three uniforms into every lit + lit-masked
  instance; `currentParams` / `isBound` / `reset()` mirror the
  projector holder; per-SESSION, unconditional on the IBL flag;
  new instances start with the material defaults until the next
  sync); `macIblIntensity(ambient:probeScale:)` (the
  `DynamicSH.iblIntensity` mirror — Lumiya luminance×4 base
  [0.05, 4.0] times the probe weight, result [0, 4.0], the old
  0.05 result floor GONE); `macIblFingerprint(sh:intensity:)`
  (the `DynamicSH.fingerprint` mirror — SH quantum 0.002,
  intensity quantum 0.01 absolute; wrapping `&*` / `&+`
  because Kotlin `Long` wraps and Swift traps; `macIblQuantize`
  spells out Kotlin `Math.round`, half-up — Swift `.rounded()`
  is half-away-from-zero and differs at exactly .5 on negative
  values).
- `Linkpoint/AmblitSessionAdapter.swift` — the FIRST XCODE
  BUILD banner updated: the wiring is no longer the "next
  chunk" (the cycle-57 banner said so); the three uniform
  spellings, the `postLightingColor` accumulation order, and
  the IndirectLight intensity application now point at
  `AmblitMaterial.swift`. The `Sky.reflectionProbeAmbiance`
  pin stays a base follow-up.
- `Linkpoint.xcodeproj/project.pbxproj` — `AmblitMaterial.swift`
  in the group and the Sources phase (ids `B3`/`B4`, the next
  pair after Amblit `AF`/`B0`, adapter `B1`/`B2`).
- `docs/AMBLIT-MACOS.md` — the wiring section (§Wiring: the
  verbatim parameter block + accumulation block from the
  trunk's `prim_lit.mat` / `prim_lit_mask.mat` at `4e0e4e8`),
  the cycle-59 landing section, vectors 21–31, follow-up 1
  closed.
- `docs/E6-SH-AMBIENT-MACOS.md` — the remainder now records
  the wiring as LANDED (items 1–3 closed); the split table
  row updated.
- `README.md` — the cycle-59 entry.
- `docs/MIRROR-CYCLE-59.md` — this cycle record (second commit).

## Verification

Vectors `hidden_files/cycle59-macos-amblit-wiring-vectors.py`
(Apple goal) — **71 passed, 0 failed** (run before the push;
first run 65/71 — all six failures were harness/doc nits,
sources right in all six: the fog-hook check anchored on the
parameter-block comment instead of the fragment hook, the SH
quantum vector sat exactly on a half-quantum boundary, the
−0.0 check used an ASCII minus against the doc's Unicode one,
the no-engine check scanned comments as code, and the doc
lacked the file:line pin list + used the lowercase
"Per-session" phrasing; fixed in the script / doc, re-run ALL
PASS).
T1 trunk-surface pins vs local Android `4e0e4e8` via `git show`
(`reamblit`, `iblIntensity`, fingerprint, `IndirectLightManager`
probeScale, `ReflectionsManager` probe-scale fingerprint,
`syncEnvironment` order, both `.mat` sources,
`AmblitMaterialTest` 5/5, the `iblIntensity` probe-scale test,
the three `resolveBind` tests, `Sky.reflectionProbeAmbiance`);
T2 goldens recomputed in Python (`iblIntensity` 1.5147 / 0.3787 /
0.0 / 3.0294 / 4.0 / 0.0222 + the 0.05 base floor at black ambient;
per-fragment term 0.009663 perp / 0.007247 parallel / exactly 0 at
weight 0; fingerprint determinism + probe-scale sensitivity +
0.01 intensity / 0.002 SH quanta; the 3 resolveBind vectors
re-confirmed — default sky grey 0.06071076308473411, weights
0/1, s = 0/0.5/2/−0.5, grey-is-per-frame-grey) + the Swift source
pins for the same rules; T3 wiring source pins (params struct +
conversion, term, backend + holder, intensity + fingerprint,
the −0.0 non-issue, the adapter banner no longer stale, the doc
§Wiring verbatim GLSL); T4 scope (no iOS code, no `.mat` files
in the mac-seed tree, `Amblit.swift` unchanged since cycle 57,
base-seed untouched); T5 Swift balance with the proper
mode-stack scanner over all Swift files; T6 pbxproj (ids
resolve, disk == project, the new file in Sources + group, next
id pair B3/B4); T7 spec + record + README, diff is only this
cycle's files; T8 OpenSim HTTP 404 = grid listening (no new
grid call in this chunk). No live leg — no live `ViewerSession`
in the shell yet; the bind is live only after the session
attach. No Xcode compile here — Apple proof pending.

## Traps held (from the brief + the capture note)

- **Negative-zero probeWeight (−0.0) is a non-issue in Swift:**
  the trunk's trap (Kotlin data-class `==` / `Double.equals`
  treats −0.0 ≠ 0.0) does not transfer — Swift `Float ==`
  treats −0.0 == 0.0, so the adapter's `apply != appliedBind`
  gating can never diverge on a −0.0 probe weight. Recorded
  in the doc so a future port does not re-introduce it.
- **Uniform is `uAmblitWeight` (precomputed 1 − s), NOT
  `uAmblitProbeScale`** — no probe-scale uniform exists in
  either lit material; the CPU resolver owns the mix.
- **Fog-hook ordering vs `postLightingColor` in the masked
  sibling is UNPINNED (s246 open flag, carried):** the trunk's
  masked `.mat` puts the amblit accumulation (:305) before the
  water-fog hook (:308), in the same slot as the projector
  term — no new question, but the first Xcode build must
  confirm the fog hook reads `postLightingColor` after both.
- **Noon brightness calibration re-check owed on device** —
  the `iblIntensity` rule changed; not assumed.

## What remains

- World-view chunk: the `.mat` sources themselves, the
  Filament `setParameter` calls, the IndirectLight intensity
  application (`macIblIntensity` + `macIblFingerprint`), and
  the live leg — all specified here, none executed (no
  Filament engine in the shell yet).
- Base `Sky.reflectionProbeAmbiance` landing (follow-up 2):
  until the base framework exports it, the adapter takes the
  asset value as a fed parameter (nil → 1.0 auto-adjust);
  probeScale defaults 1.0 until then. Recorded as a base
  follow-up, not faked.
- Noon brightness calibration re-check on device (follow-up 3)
  after the wiring — the `iblIntensity` rule changes; not
  assumed.
- First Xcode build (follow-up 4): the `AmblitMaterial.swift`
  banner pins (the three uniform spellings, the
  `postLightingColor` accumulation order, the IndirectLight
  intensity application, `Sky.reflectionProbeAmbiance` export
  spelling, the fog-hook ordering), plus the cycle-1/2 items.
- No live session yet (follow-up 5): `ViewerSession.connect`
  is the session cycle's work; until it lands, no environment
  sync reaches the shell and the amblit bind stays a shape +
  spec.
- Base E-6 + E-1 landings are still the blocker for the
  renderer chunk — the macOS renderer cannot consume a
  `lightDiffuse` / raw ambient / probe scale the framework
  does not yet export.
