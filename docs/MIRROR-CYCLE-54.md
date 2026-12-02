# Mirror cycle 54 — macOS E-6 SH ambient shell side (Dec 2, 2026)

Mirror target: **E-6 SH AMBIENT — scene ambient is the raw sky
ambient by day (design §6)** — landed on Linkpoint-Android
remote main `7e3addba` (local `6db0651`, session 259 COMPLETE;
capture note in the Android goal's
`hidden_files/sh-ambient-e6-s259.md`). Verified present on the
remote Android main this cycle via the GitHub API (head
`7e3addba`, message "E-6 SH ambient: scene ambient is the raw
sky ambient by day"). The local Android tree is AT `6db0651`,
so the cross-checks read the trunk diff directly. Remote heads
at cycle start (verified fresh via the GitHub API): mac
`3e45ddeb` (tree `d10bf4ef...` == local HEAD tree — twin
history, no sync commit needed), Android `7e3addba`. Base
`f251ca87` (U-67 in flight; Session 2 flag blocks base-seed
ops — read-only reference only, no WORK-QUEUE claim).

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`72a2446e41af309e9c5d9c7d72393527960683ca`** (local
  `d24c107b4f4537939c9e2085977de7001ae3a580`, tree
  `4ec19624ace0ae9c6335c696da11b59e988ddf3a` == remote, parent
  `3e45ddeb` re-read fresh immediately before pushing),
  message "Mirror cycle 54: E-6 SH ambient (macOS shell)".
- This record (`docs/MIRROR-CYCLE-54.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45, 50,
  51, 52 and 53.
- Lock: shared Apple STATE.md session 419 carries a completion
  line (~00:15 CST) — no loop session in flight. Per the brief,
  the shared Apple STATE.md is NOT edited (an iOS subagent may
  be writing it concurrently); this file is the record.
- The session-407 execution-risk flag is an iOS-tree matter —
  it does NOT block mac-seed landings; landed normally in the
  macOS repo.
- Disk: 52 GB free at start, BELOW the 55 GB floor — no
  downloads, source-only (API + local reads).

## What landed (5 files)

- `Linkpoint/EnvironmentLight.swift` — the E-6 split, in the
  type that already holds the E-1 light state: new `rawAmbient`
  stored field (the raw sky ambient, `Sky.ambient` — read from
  the framework directly, never re-derived from `sunAmbient`);
  new `sceneAmbient` computed property (`sunUp ? rawAmbient :
  moonAmbient` — the scene ambient the IBL sees, feeding
  `Lighting.ambient` → IndirectLight intensity + reflections
  fingerprint); `sunAmbient` KDoc narrowed to the water-ambient
  input only (C++ `mSunAmbient` raise, fixture-pinned);
  `waterAmbient` unchanged in value, doc corrected (E-6 CLOSED,
  water KEEPS the raised value; the stale "design decision is
  pending" line is gone); `resolve(...)` gains the `rawAmbient`
  parameter; FIRST XCODE BUILD banner gains the E-6 adapter pin
  (two separate framework values, never one derived from the
  other).
- `docs/E6-SH-AMBIENT-MACOS.md` (new) — the parity spec: the
  s225 framing correction (no SH irradiance builder; the C++
  raise is a dead end; the operative raise is shader-side
  `tmpAmbient → amblit`; the bound uniform is raw; the probe
  scale is unraised; water has no `ambient_color` uniform),
  the split table, the trunk mapping, macOS parameters, the
  must-not-copy list, the golden test vectors, and the remainder
  — including the session-260 DECISION (diffuse IBL =
  (1-s)·amblit + s²·probe, `Amblit.kt` core, material wiring
  next chunk) and the waterF cite correction (the s259
  `waterF.glsl:387/:526` cites are WRONG — the file is 347
  lines; session 260 pins `:213-217` / `:293` / `:299`).
- `docs/E1-SUN-MOON-LIGHT-MACOS.md` — the two stale E-6 lines
  corrected to the closed state (the raise reaches NEITHER the
  IBL NOR the SH colours; the IBL remainder item now feeds from
  `sceneAmbient` and carries the session-260 supersession note).
- `README.md` — the cycle-54 entry.
- `docs/MIRROR-CYCLE-54.md` — this cycle record (second commit).

## Verification

Vectors `hidden_files/cycle54-macos-e6-vectors.py` (Apple goal)
— **69 passed, 0 failed** (run before the push; first run
64/69 — five harness nits fixed in-session, sources right in
all five: the `git diff` check missed untracked new files
(switched to `git status --porcelain`), the `sunAmbient`
code-count missed the init line's key+value pair (4 → 5),
and two checks tripped on line-wrapped prose
(`never /// re-derive`, "IBL intensity").
T1 trunk cross-check vs the local Android tree at `6db0651`
(`ambientColor` raw day / moon night, `lighting.ambient`
from `ambientColor`, water `uSurfaceAmbient` from raised
`sunAmbient`, golden 0.4375/0.25/0.5); T2 golden recomputed +
Swift source pins; T3 branch table (day / night / neither-up /
both-up); T4 water-raised-vs-scene-raw separation (diff 0.1875
at the golden; coincidence at cloudShadow 0); T5 SH carries no
ambient term (no `DynamicSH` mirror, no ambient in
`LitMaterial`, no `shAmbient` symbol); T6 `sunAmbient` is
water-only (sole code read is `waterAmbient`); T7 Swift balance
with the proper mode-stack scanner over all Swift files; T8
pbxproj (ids resolve, disk == project, `EnvironmentLight.swift`
in Sources, pbxproj untouched — no new Swift file); T9 spec +
record + README + E-1 corrections, diff is only this cycle's
files, no iOS code, base-seed env dir clean; T10 OpenSim HTTP
404 = grid listening. No live leg — no live `ViewerSession` in
the shell yet; the ambient state arrives over the existing
environment sync once `connect` is wired. No Xcode compile here
— Apple proof pending.

## What remains

- First Xcode build: module name, `Sky.ambient` +
  `SkyState.sunAmbient` as two separate framework values,
  `SkyState.lightDiffuse` landing, export spellings, Z-up /
  Metal axis mapping.
- Base E-6 + E-1 landings (remainder item 4 in the spec): the
  base `ambientColor` getter still returns the raised value and
  base `SkyState` still has no `lightDiffuse`.
- Amblit material wiring (spec remainder items 1–3): the
  Filament expression is DECIDED (diffuse IBL = (1-s)·amblit +
  s²·probe; `uAmblitGrey` / `uAmblitLightDir` /
  `uAmblitProbeScale`; `postLightingColor` additive, NOT
  emissive); the trunk's material wiring is the next chunk and
  the macOS mirror follows after it lands. Do not wire it from
  the spec alone.
- Live session attach: the session cycle wires the environment
  sync to `resolve(...)` and feeds `sceneAmbient` into the
  IndirectLight + reflections fingerprint and `waterAmbient`
  into `uSurfaceAmbient` (surface + underwater variants).
- The `DynamicSH.iblIntensity` luminance×4 rule is SUPERSEDED
  by the probe-scale rule (intensity = s² at the IndirectLight;
  noon brightness calibration must be re-checked on device).
