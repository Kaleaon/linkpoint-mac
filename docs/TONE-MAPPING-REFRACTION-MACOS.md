# Tone-mapping / refraction-pass post-processing fix — macOS

Mirror cycle 132, 2026-12-04. Target: the trunk's tone-mapping /
refraction-pass post-processing fix, landed on Linkpoint-Android
remote main `6d1e7a7f` ("fix(water): disable post-processing on the
refraction pass", parent `e5839404`, tree `2c6867fd`, committed
2026-12-04T11:59:21Z = 05:59:21 CST; 3 files +41/−9:
`app/src/main/kotlin/app/linkpoint/viewer/world/RefractionPass.kt`
+15, `app/src/test/kotlin/app/linkpoint/viewer/world/
WaterRefractionMaterialTest.kt` +19/−4, `materials/water.mat`
+7/−5), read in full from the GitHub API by the macOS leg itself
— never briefed from a summary alone.

## 0. What the trunk fixed

The refraction View ran Filament defaults (post-processing ON,
ACES_LEGACY tone mapping) while the main View runs post OFF
(LINEAR = no tone mapping when glow is on), so the sampled scene
carried a single misplaced ACES_LEGACY grade (+ FXAA on the
halved-resolution refraction target) that the directly-visible
scene never gets. One line in `RefractionPass.init`:
`view.isPostProcessingEnabled = false` (View.h sanctions
disabling post-processing for custom render targets; same trunk
convention as the main View and the HUD view). The trunk also
corrected the stale "double-tone-mapped" wording in
`WaterRefractionMaterialTest` KDoc + `water.mat`, and added a
source-text pin test (`refractionPassDisablesPostProcessing`).
Verified on the trunk: verify-plan.sh scoped, 238 tests green,
world compile OK; unverified on device until a device/CI run
proves it.

## 1. The contract on macOS

The macOS shell-side piece is the contract + numbered test
vectors in `Linkpoint/MacRefractionToneMapping.swift` — the seam
for the render-target pass. The shell HAS the refraction scaffold
(`MacRefractionPass`, cycle 117 — the second View + half-res
offscreen target, water layer deselected; `MacStereoRefractionPasses`,
cycle 119 — one pass per eye; the consumption seam, cycle 118)
but no live Filament View yet (no world view, O87-1; no `.mat` /
`.filamat` in mac-seed), so there is no View to grade and nothing
on screen changes. The contract records what the future Metal
backend must do when it creates each refraction View; it does not
fake a View.

- **Refraction View: post-processing OFF, unconditionally.**
  The backend applies `isPostProcessingEnabled = false` in
  `MacRefractionPassBackend.createRefractionView()`, beside the
  `setLayerEnabled(WATER_LAYER, false)` the scaffold already
  mirrors. The rule is per window (one refraction View per
  world-view window, the cycle-117 rule) — not once per session.
- **Effective operator LINEAR — no grade on the sample.** This
  is the consequence of post OFF, not a separate setting: with
  the post chain off, no operator runs at all, so the target
  holds the raw scene water.mat samples.
- **Main-view parity.** The main View is post OFF by default and,
  when glow turns its post chain on, LINEAR
  (`MacGlowSessionAdapter`: post on iff glow is on,
  `toneMappingIsLinear` exactly then) — so the main view never
  grades either, and the refraction sample and the
  directly-visible scene agree.
- **LINEAR alone is the wrong fix.** Setting the operator to
  LINEAR while leaving post-processing ON leaves FXAA, dithering,
  and gamma-encoding running on the target. The contract requires
  post OFF; the operator is recorded intent, not a substitute.
- **Per-eye parity.** Each eye's refraction View in
  `MacStereoRefractionPasses` is post OFF too — each eye backend
  is its own `MacRefractionPassBackend`
  (`MacStereoRefractionPassBackendFactory.makeEyeBackend`), so
  the rule is applied once per eye at that eye's
  `createRefractionView`. A mono-only fix would leave the
  split-screen halves graded while the mono sample is raw.
- **Sampled raw.** water.mat samples the target raw; the 360°
  cubemap capture has no pass of its own and samples the mono
  texture, so it inherits the fix without a rule of its own.

The contract is NOT a user setting: it has no Settings pane
entry and no menu-bar surface. Glow is per-session
(`MacGlowSessionAdapter`) and may turn the main View's post chain
on; it never turns the refraction View's post chain on — the
refraction rule must not be folded into the glow sync.

## 2. Test vectors (V-132-TM-1..7)

In `MacRefractionToneMapping` (`Linkpoint/
MacRefractionToneMapping.swift`), checked against the observed
state `MacRefractionViewPostState` the Metal backend reports at
View creation; `vectorResults(mono:leftEye:rightEye:)` runs all
seven in order. Every vector must pass; a single failure is the
fix not applied.

| Vector | What it pins | Passes when |
|---|---|---|
| V-132-TM-1 | Refraction View post OFF (the fix) | `refractionPostProcessingEnabled == false` |
| V-132-TM-2 | Main-view parity (no grade either side) | main post on iff glow is on, refraction post OFF |
| V-132-TM-3 | No ACES_LEGACY grade on the sample | effective operator LINEAR |
| V-132-TM-4 | No FXAA on the half-res target | post OFF (FXAA rides the post chain) |
| V-132-TM-5 | LINEAR alone is the wrong fix (negative pin) | post OFF — a LINEAR-with-post-ON state FAILS |
| V-132-TM-6 | Per-eye parity | both eyes' refraction Views post OFF + LINEAR |
| V-132-TM-7 | Sampled raw (mono + eyes + cubemap inherits) | mono post OFF + LINEAR |

Negative pins, in `MacRefractionViewPostState`: `preFixDefaults`
(Filament defaults — post ON, ACES_LEGACY — fails TM-1/3/4/5/7)
and `linearAloneWrongFix` (LINEAR with post ON — TM-3 passes,
TM-5 fails; the two vectors together distinguish the real fix
from the wrong one). `correct` is the state a correct world view
reports.

## 3. What is NOT done

- No Filament View exists on macOS yet (O87-1 world view
  pending), so no vector runs and no pixel changes until the
  world view lands. The backend hook is named
  (`createRefractionView`, mono + per-eye) and the check shape
  is written; the backend applies the rule there.
- No `.mat` / `.filamat` change on the macOS side (mac-seed
  holds none); the trunk's `water.mat` comment correction is a
  trunk-side file, not mirrored into mac-seed.
- No Xcode compile exists on this VM — Apple proof pending.
  The Swift file is pure Swift (no Filament imports, no
  AppKit/UIKit), written to the house style of the neighbouring
  contract files (`MacWaterRefractionContract.swift`,
  `MacRefractionPass.swift`).
- iOS is a separate leg with its own file and its own
  parameters (single-window phone/tablet surface); the macOS
  contract is per-window desktop and must not be copied across.

## 4. Verification

- Trunk commit `6d1e7a7f` read in full via the GitHub API
  (commit JSON + both patches — RefractionPass.kt hunk and
  WaterRefractionMaterialTest.kt hunk match the brief; the
  water.mat hunk is +7/−5 per the commit stats).
- The macOS contract cites the trunk's own commit message for
  the behaviour (grep, not assumption) and the existing macOS
  seams it hooks into (`MacRefractionPassBackend.
  createRefractionView`, `MacGlowSessionAdapter.
  postProcessingEnabled` / `toneMappingIsLinear`,
  `MacStereoRefractionPassBackendFactory.makeEyeBackend`).
- Swift syntax check: none available on this VM (no Xcode,
  no swiftc for Apple targets) — labelled Apple proof pending,
  as with every other macOS leg. The file follows the exact
  shape of the neighbouring contract files, which carry the
  same label.
- OpenSim at http://127.0.0.1:9000/ was unreachable at leg
  time (curl http=000) — no live leg was attempted or needed:
  this chunk is spec + seam only, no socket tests, no
  MockGrid.
