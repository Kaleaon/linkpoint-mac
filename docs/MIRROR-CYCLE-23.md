# Mirror cycle 23 — macOS: U-68 movement prediction + remote interpolation

**Date:** 2026-12-01 ~03:55–04:10 CST
**Target:** U-68 movement prediction + remote interpolation (design
§14, ABSENT, Medium), mirroring the Windows session-179 spec
(`u68-motion-interpolation-spec.md`, §§0–14) + design §14 U-68
(:2284) + the session-340 survey.
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha below).

## Shared-core result

NO base work — U-68 has no base-side landing (no U-68 surface in
base commonMain, no queue home G-U68-9). base-seed NOT touched
(U-63 in flight there; Windows-loop Session 2 flag blocks
base-seed ops). No WORK-QUEUE claim.

## Lock

Apple session 362 COMPLETE ~03:42 CST (U-46 survey, design-only)
— clear. Shared Apple STATE.md NOT edited (the iOS subagent owns
that edit this cycle); this note is the macOS cycle record.

## What landed

- `Linkpoint/MotionInterpolation.swift` (new, framework-free
  except Foundation + simd + SwiftUI):
  `MacMotionInterpolationSettings` (the five settings under
  their viewer names, shipped defaults 1 / 0 / 3 / 1 / 1,
  finite-non-negative validation, the INTENDED phase mapping
  — full 0–1 s, tapering 1–3 s, hard stop > 3 s — the
  `predict` formula with the `0.5·(dt − 1/45)` half-step term,
  the PingInterpolate advance formula, omega rotation, the
  dilation-scaled frame dt, and the v1 file format);
  `MacExtrapolationPhase` (.full / .tapering / .stopped — no
  strength value on `.tapering`, O-U68-4); the scope guards as
  one pure predicate (`MacMotionExtrapolationGuards`);
  `MacMotionInterpolationSettingsStore` (M3 per-account store
  shape — NEVER instantiated in M2, no file written);
  `MacMotionFrameDriver` (the frame-contract seam — counts
  rendered frames from the world view's CVDisplayLink
  callback, sends NOTHING, `ticksSent` stays 0);
  `MotionInterpolationSettingsView` (GRAPHICS pane MOTION
  SMOOTHING sub-section: all five rows VISIBLE and DISABLED
  in M2, shipped defaults as display values only, the honest
  line, the toggle help line verbatim, no store, no onChange);
  `macMotionInterpolationAvailable = false` (M2),
  `macOwnAvatarPositionPredicted = false` (always),
  `macPhysicsTimestep = 1/45 s`.
- `Linkpoint/LinkpointApp.swift`: GRAPHICS pane added as the
  Settings window's sixth tab (after Privacy).
- `Linkpoint.xcodeproj/project.pbxproj`: MotionInterpolation.swift
  wired in (PBXBuildFile `...0000002E`, PBXFileReference
  `...0000002F` — both above the verified section maxima, zero
  prior occurrences).
- `docs/MOTION-INTERPOLATION-MACOS.md`: the macOS landing doc.

## What was NOT built (by design)

- No engine-side prediction, no `MotionState`, no base half —
  the base claim is a future chunk (spec §8 names are
  proposed-only; freeze 152 stands).
- No sim-side toggle message send: gated on packet-capture
  verification (G-U68-5, O-U68-5). The toggle drives the
  client-side static only until then — said, never pretended.
- No snapshot interpolation, no own-movement prediction, no
  live tick (no world view exists yet — the driver counts
  frames and sends nothing).
- No settings file written in M2; no SAVE CHANGES claim (the
  macOS Settings window has no save button; the disabled rows
  persist nothing).
- No Diagnostics TIME DILATION wiring (§7 — pointer only).
  No extrapolation-state readout (D-U68-9). No camera
  smoothing controls (D-U68-10). No §12 open item decided.
  No iOS code.

## Verification

- Test vectors: `hidden_files/test-vectors/cycle23-macos-u68-vectors.py`
  (Apple goal) — spec T1–T20 translated + file-level honesty
  checks: **114/114 PASS**. One script-caught REAL BUG fixed
  in-session: `phase()` returned `.full` at t == 3.0 when the
  taper start was clamped to the interpolation time
  (phaseOut 5 > time 3) — the stopped check now comes first,
  so t ≥ `interpolationTime` always stops; plus one harness
  fix (the store-construction count — the class declaration
  carries no paren, so the count is 0 by construction).
- Balance + pbxproj: `hidden_files/test-vectors/cycle23-macos-check.py`
  — proper mode-stack scanner over all 41 Swift files, **0
  errors**; pbxproj **102 definitions / 102 unique ids, 0
  duplicated, 0 dangling references**; 82 Sources entries,
  every file on disk has a Sources entry and vice versa.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening) — liveness check only. No live login leg
  (Joe-gated). No live interpolation leg claimed.
- No Xcode compile here — Apple proof pending.

## Push

- Local commit: "Mirror cycle 23: U-68 movement prediction + remote interpolation (macOS)".
- Remote head re-read into a variable immediately before pushing:
  `6c2b7360a2ed06eb7e8a526ee8378e55607cfaf6` (main), tree `9c6c1647`
  == local parent tree — no clobber.
- Pushed via PAT + Git Database API (`api_push_generic.py`): 6 blobs,
  remote tree `d959581a` == local tree, ref PATCHed (no 422).
- Remote main re-verified after: head `a027f998d0f7a1a2ac6e2cee6a581b207ec1b333`,
  tree `d959581a` == local, parent `6c2b7360` correct.
- Record commit (this note's sha lines) pushed the same way: remote
  head `1f190f96cf1a2439a0ba9cb57b0dc61fb3f40a98`, tree `8d1c024e` == local. Gate note for the 20-min loop: remote head is now
  `1f190f96` (re-created commit; local HEAD `83e0e3d` has the same
  tree) — next session must re-read remote head before any push,
  per the push-race rule.

## Not verified (needs real Apple tooling)

- No Xcode compile here — the Settings pane + app-level wiring are
  structurally valid by the checks above, but Xcode itself has not
  loaded them. Proof pending first Xcode build. Apple-side status
  UNVERIFIED-ON-APPLE.

## Notes

- Base-seed untouched (U-63 in flight, flag-blocked) — read-only
  reference only. No WORK-QUEUE edit (no U-68 queue item exists).
- Disk: 54 GB free at start and end (BELOW the 55 GB floor; no
  downloads — source-only work).
- Drift found: none in the macOS tree this cycle. One spec-level
  note carried, not decided: the six renderer rows the Windows
  spec puts above MOTION SMOOTHING (Draw Distance / Quality /
  Framerate / Complexity / Shadows / Battery) do not exist on
  macOS yet — the sub-section is the GRAPHICS pane's first
  content, and sits below them when they land (M3).
- Catch-up: none for macOS this cycle — the U-68 piece landed.
  Next mirror target: whatever cycle 24 picks (U-69 in rank
  order, or the next newest landing).
