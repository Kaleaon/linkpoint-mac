# U-68 Movement prediction + remote interpolation — macOS shell piece

**Date:** 2026-12-01 ~03:55 CST (mirror cycle 23)
**Target:** U-68 movement prediction + remote interpolation (design
§14, ABSENT, Medium), mirroring the Windows session-179 spec
(`u68-motion-interpolation-spec.md`, §§0–14) + design §14 U-68
(:2284) + the session-340 survey
(`hidden_files/test-vectors/session340-u68-survey.md`).
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — macOS shell-side piece (model + Settings
GRAPHICS pane MOTION SMOOTHING sub-section, visible-but-disabled
in M2 + frame-contract seam). Pushed to remote main (sha in
`docs/MIRROR-CYCLE-23.md`).

## Shared-core result

NO base work — U-68 has no base-side landing: no U-68 surface in
base commonMain, no queue home (G-U68-9), no WORK-QUEUE claim.
base-seed NOT touched (U-63 in flight there; Windows-loop
Session 2 flag blocks base-seed ops). No WORK-QUEUE edit.

## What U-68 is (and is not)

Forward extrapolation (dead reckoning) from the last update,
with a phase-out — per frame, each non-static, unselected
object advances by `pos += (vel + 0.5*(dt−1/45)*accel)*dt` with
dt scaled by region time dilation; attachments get angular
velocity only. NO snapshot buffer, NO render delay, NO
client-side prediction of your own movement with server
reconciliation. The §14 entry's shooter model is wrong for SL
(K-U68-1); the survey passage corrects it and this piece builds
on the correction, not the entry. Own-avatar position stays
server-echo-only, ever (D-U68-8).

## The intended mapping (D-U68-1 — load-bearing)

Linden's code assigns the settings CROSSED
(`llviewerobjectlist.cpp:841-854`): phase-out gets
`InterpolationTime` (3) and max gets `InterpolationPhaseOut`
(1), violating the code's own invariant
("sMaxUpdateInterpolationTime must be greater than
sPhaseOutUpdateInterpolationTime", `llviewerobject.cpp:129`).
Shipped viewers extrapolate at full strength for 3 s then stop
dead; the gradual taper is dead code. Linkpoint implements the
INTENDED mapping, and this piece does too:

| t (s since last update) | Strength | Behaviour |
|---|---|---|
| 0 – 1 | Full (1.0) | `predict` formula, dt scaled by dilation |
| 1 – 3 | Tapering (1.0 → 0) | Boundaries asserted only; curve shape is O-U68-4 |
| > 3 | 0 — hard stop | No runaway (the 3 s runaway timer = `InterpolationTime`) |

`MacMotionInterpolationSettings.phase(atSecondsSinceUpdate:)`
returns `.full` / `.tapering` / `.stopped` on those boundaries;
`taperStartSeconds` is `min(phaseOut, interpolationTime)` (spec
§8) so a `phase_out` larger than `interpolation_time` does not
resurrect the swap. There is deliberately no strength value on
`.tapering` — the curve shape is the core claim's pin.

## Base surface table

There is NO base surface for U-68 yet. The spec's §8 names are
PROPOSED ONLY (freeze 152 stands until a claim lands one):

| Proposed name | Kind | Status |
|---|---|---|
| `lp_motion_settings_json` | getter | proposed-only |
| `lp_motion_capabilities_json` | getter | proposed-only |
| `lp_motion_set_velocity_interpolate` | action | proposed-only; sim-side send gated on packet capture (G-U68-5) |
| `lp_motion_set_ping_interpolate` | action | proposed-only |
| `lp_motion_set_interpolation_time` | action | proposed-only |
| `lp_motion_set_phase_out` | action | proposed-only |
| `lp_motion_set_region_crossing_time` | action | proposed-only |
| `lp_motion_tick` | action | proposed-only; NO `now` argument (D-U68-7) |

Nothing in this piece calls any of them. The settings JSON
field names (snake_case of the viewer names, `phase_out`
abbreviating `InterpolationPhaseOut`) and the capabilities key
(`motion_interpolation`, `false` in M2) are recorded here so the
M3 landing does not re-decide them.

## What landed

- `Linkpoint/MotionInterpolation.swift` (new, framework-free
  except Foundation + simd + SwiftUI):
  - `MacMotionInterpolationSettings` — the five settings under
    their viewer names, shipped defaults (1 / 0 / 3 / 1 / 1),
    shell-side validation (any finite, non-negative number —
    no invented max, G-U68-1), the intended-mapping phase
    table, the `predict` formula (survey F340.1, with the
    half-step `0.5·(dt − 1/45)` term), the PingInterpolate
    advance formula (`velocity × 0.5 × dilation × (ping +
    one frame)`), the omega rotation (`omega × dt`), the
    dilation-scaled frame dt, and the v1 file format
    (`# linkpoint-motion-interpolation-settings v1`,
    tolerant parse, fail-safe to shipped defaults).
  - `MacExtrapolationPhase` — `.full` / `.tapering` /
    `.stopped`; no strength value on `.tapering` (O-U68-4).
  - `MacMotionExtrapolationGuards.allowsExtrapolation` —
    the scope guards as one pure predicate: never a selected
    object, never a static object, stop dead when the
    circuit is dead/blocked, never past the 3 s cap, never
    through a region crossing longer than
    `RegionCrossingInterpolationTime`.
  - `MacMotionInterpolationSettingsStore` — the M3 per-account
    store shape (`~/Library/Application Support/Linkpoint/
    Motion/<account>/motion-interpolation-settings.txt`,
    shared account sanitiser, `setAccount` / `update` /
    `resetToViewerDefaults`). M3 SHAPE ONLY: never
    instantiated in M2, never writes a file in M2.
  - `MacMotionFrameDriver` — the frame-contract seam: counts
    rendered frames (`noteFrameRendered`, once per frame
    from the world view's CVDisplayLink callback) and sends
    NOTHING (`ticksSent` stays 0, `tickNotYetAvailable` true
    until `lp_motion_tick` exists). No Timer, no default dt,
    no live tick faked.
  - `MotionInterpolationSettingsView` — the Settings-window
    GRAPHICS pane MOTION SMOOTHING sub-section: all five rows
    VISIBLE and DISABLED in M2, shipped defaults as display
    values only, the honest line "Motion smoothing arrives
    with the 3D view (M3).", the toggle help line verbatim
    ("Turning this off also stops llTargetOmega wheels and
    spinners."), and the footer stating nothing is saved and
    the section reports `motion_interpolation` false. The
    view takes NO store and has NO onChange — nothing here
    can write a file or claim a save.
  - Constants: `macMotionInterpolationAvailable = false`
    (M2), `macOwnAvatarPositionPredicted = false` (always),
    `macPhysicsTimestep = 1/45 s`.
- `Linkpoint/LinkpointApp.swift`: the GRAPHICS pane added as
  the Settings window's sixth tab (after Privacy), hosting
  `MotionInterpolationSettingsView()`.
- `Linkpoint.xcodeproj/project.pbxproj`: MotionInterpolation.swift
  wired in (PBXBuildFile `...0000002E`, PBXFileReference
  `...0000002F` — both above the verified section maxima,
  zero prior occurrences).
- `docs/MOTION-INTERPOLATION-MACOS.md`: this parity spec.

## macOS parameters (translation, never an iOS copy)

- Mouse + keyboard input, multi-window resizable desktop UI,
  menu bar, macOS entitlements/sandbox and file-access
  conventions. The Settings surface is a pane of the menu-bar
  Settings window (⌘,) — the iOS app has no menu bar and no
  Settings window; its motion UI is a Preferences screen
  instead. No iOS code was copied; the piece was written from
  the spec in macOS parameters.
- Keyboard-first: Tab moves through the controls in order,
  Return commits a typed value, Escape closes the Settings
  window (standard macOS behaviour). Disabled rows are skipped
  by Tab; no touch targets, no safe areas, no sheets.
- Per-account files live in Application Support
  (`Linkpoint/Motion/<account>/`), created by the app itself
  — no new sandbox entitlement, no security-scoped bookmark.
  The account sanitiser is the same as the macro (U-59),
  text-mode (U-60), voice-processing (U-62) and
  recording-consent (U-67) stores.
- The frame callback is CVDisplayLink, not iOS's
  CADisplayLink (the fade piece's frame-interval shape in
  `LightFade.swift`, reused here for the tick seam).
- Types are the macOS tree's: `SIMD3<Float>` positions and
  `Float` scalars.
- GRAPHICS PANE NOTE: the six renderer rows the Windows spec
  puts above this sub-section (Draw Distance / Quality /
  Framerate / Complexity / Shadows / Battery) do not exist on
  macOS yet — this sub-section is the GRAPHICS pane's first
  content, not a claim that the renderer rows landed. They
  arrive with the renderer prefs (M3); this section sits below
  them when they do.

## Test vectors T1–T20 (translated)

Verified numerically by Python transliteration of the exact
Swift logic (`hidden_files/test-vectors/cycle23-macos-u68-vectors.py`):

- **T1** straight-line walk, no accel: vel (2,0,0), dt 0.5 →
  displacement (1.0, 0, 0), new vel (2,0,0).
- **T2** acceleration integration: vel (2,0,0), accel (1,0,0),
  dt 1.0 → displacement (2.488889, 0, 0), new vel (3,0,0).
  The half-step term is the discriminator (naive gives 2.5).
- **T3** two-axis: vel (1,2,0), accel (0.5,0,0), dt 2.0 →
  displacement (2.988889, 4.0, 0), new vel (2,2,0).
- **T4** at rest: vel 0, accel 0, dt 3.0 → displacement 0.
- **T5** deceleration: vel (3,0,0), accel (−1,0,0), dt 0.25 →
  displacement (0.721528, 0, 0), new vel (2.75,0,0).
- **T6** ping advance, defaults: vel 2, ping 100 ms, dilation
  1.0, frame 1/60 → delay 0.058333 s, advance 0.116667 m.
- **T7** ping advance, slow sim: vel 2, ping 200 ms, dilation
  0.5, frame 1/60 → delay 0.054167 s, advance 0.108333 m.
- **T8** ping advance, stationary: vel 0 → advance 0.
- **T9** omega wheel: 1.0 rad/s × 2.0 s → 2.0 rad;
  0.5 rad/s × 3.0 s → 1.5 rad.
- **T10** dilation-scaled frame dt: 1/60 s at dilation 0.5 →
  0.008333 s; at 1.0 → 0.016667 s.
- **T11** phase boundaries: strength 1.0 for t ≤ 1 s, 0.0 for
  t ≥ 3 s, strictly decreasing between (boundaries only —
  no curve asserted). Also: custom phaseOut 0.5 moves the
  taper start to 0.5; phaseOut 5 clamps the taper start to
  the 3 s interpolation time (no swap resurrection).
- **T12** late turn update: scenario — the rendered avatar
  snaps back, bounded inside the taper, never a teleport
  across the region. (Rule vector: the phase table bounds
  the correction; no code path teleports.)
- **T13** stop: a zero-velocity update halts extrapolation at
  once — `predict` with vel 0, accel 0 displaces 0 at any dt.
- **T14** 3 s silence: phase at t = 3 is `.stopped`; no
  runaway, no drift.
- **T15** region crossing: guard returns false once time
  since crossing exceeds `RegionCrossingInterpolationTime`
  (1 s), even while `InterpolationTime` would allow 3 s.
- **T16** omega wheel, translation stopped: omega rotation
  still computes after the translation phase-out; disabling
  `VelocityInterpolate` stops it (the toggle's help line).
- **T17** selected object: guard returns false at any t.
- **T18** static object: guard returns false at any t.
- **T19** dead circuit: guard returns false at once.
- **T20** own avatar: `macOwnAvatarPositionPredicted` is
  false; the agent position moves only on the sim echo
  (0.01 m threshold); body yaw still turns client-side.

File-level honesty checks (same script): the view never
instantiates the store and never calls `update`/`save`; the
capabilities constant is false; the help line is verbatim;
no `lp_motion_tick` call exists anywhere (mentions are
comments/docs only); no snapshot buffer, no render delay, no
own-movement prediction anywhere; the five viewer setting
names appear exactly; the account sanitiser agrees with the
voice-processing store on the probe inputs.

## What was NOT built (by design)

- No engine-side prediction, no `MotionState`, no `predict`
  in the core — the base half is a future claim (spec §8).
- No sim-side toggle message send (`VelocityInterpolateOn`/
  `Off`): gated on packet-capture verification (G-U68-5,
  O-U68-5). The toggle drives the client-side static only
  until then — said here, never pretended otherwise.
- No snapshot interpolation, no own-movement prediction, no
  live tick (no world view exists yet — the driver counts
  frames and sends nothing).
- No settings file written in M2 (the store is the M3 shape
  only). No SAVE CHANGES claim (the macOS Settings window
  has no save button; the disabled rows persist nothing).
- No Diagnostics TIME DILATION wiring (§7 — pointer only,
  SimStats chunk owns it). No extrapolation-state readout
  (D-U68-9). No camera smoothing controls (D-U68-10).
- No §12 open item decided (O-U68-1–O-U68-8 all carried).
  No iOS code.

## Honest gaps (spec §§11–12, carried — none decided here)

- **G-U68-1 / O-U68-1** — official ranges/steps unpinned;
  the shell accepts any finite non-negative number.
- **G-U68-2 / O-U68-6** — omega wire location + terse
  velocity unpacking unpinned (T9/T16 are core-test vectors
  until the claim pins them).
- **G-U68-4 / O-U68-4** — taper curve shape unpinned;
  boundaries only.
- **G-U68-5 / O-U68-5** — sim-side effect of the On/Off
  message unpinned; packet-capture verification owed.
- **G-U68-6** — dilation arrives late (SimStats/heartbeat
  path); the TIME DILATION card shows "—" before the first
  SimStats.
- **G-U68-7** — rotation margin (~15–20°) forum-reported,
  never quoted as a spec number.
- **G-U68-8** — Linden's intent for the swap unpinned.
- **G-U68-9** — no WORK-QUEUE home for U-68; the queue item
  is owed at the claim.
- **G-U68-10 / G-U68-11 / O-U68-7** — Z-clamp height source +
  "visible regions" clip definition unpinned.
- **G-U68-12 / O-U68-8** — camera smoothing has no core home
  (U-61 G4); companion follow-up.
- **O-U68-2** — tick vs predict-on-read (core claim's call).
- **O-U68-3** — public clock accessor (`animationNow()` is
  private); shared with U-58/U-61 — land once, use three times.

## Verification

- Test vectors: `hidden_files/test-vectors/cycle23-macos-u68-vectors.py`
  (Apple goal) — T1–T20 translated + file-level honesty
  checks (counts in `docs/MIRROR-CYCLE-23.md`).
- Balance + pbxproj: `hidden_files/test-vectors/cycle23-macos-check.py`
  — proper mode-stack scanner over all Swift files; pbxproj
  referential validation (definitions counted only when the
  object block contains an `isa` — the cycle-16 lesson).
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening) — liveness check only. No live login leg
  (Joe-gated). No live interpolation leg is claimed.
- No Xcode compile here — Apple proof pending.

## Not verified (needs real Apple tooling)

- No Xcode compile here — the Settings pane + app-level wiring
  are structurally valid by the checks above, but Xcode itself
  has not loaded them. Proof pending first Xcode build.
  Apple-side status UNVERIFIED-ON-APPLE. Module name, framework
  link, and every core-export spelling (`lp_motion_tick`, the
  §8 getters/actions) are TODO(first-Xcode-build) pins.
