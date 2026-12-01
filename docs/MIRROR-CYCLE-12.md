# Mirror cycle 12 — macOS E-3 punctual-light fade hysteresis (Nov 30, 2026)

Mirror target: **E-3 PUNCTUAL-LIGHT FADE HYSTERESIS
(`LIGHT_FADE_TIME` = 0.2 s)** — the shell-side remainder of E-3
on macOS, translated from the iOS cycle-6 pin (design §6).

## Result: LANDED — fade state machine over the nearby-set resolver

- Code pushed to remote main `c2eb165631a74828e7876da33b95dca55bc19c52`
  (local `a0ead9d`, tree `bf36f743bbd02421498c5a1de1a0e77e0f3b6a7c`,
  parent remote head `a7df80afb170140f0b561bb06be6a0032a31a716`
  read into a variable immediately before pushing — remote tree
  `76a7515a698ddcba41ac8d477b19cf9848002dc0` == local parent tree,
  no clobber; ref updated by the pusher, no 422; remote head
  re-verified after the push: head `c2eb1656`, tree `bf36f743`
  == local, parent `a7df80af` correct).
- Docs pushed to remote main `55cb8102de78afe9f4e8b937093e80c1f8407e1c`
  (local `d0ea127`, tree `772e633db9a4829d041b54b7a3ae74918f9fece8`;
  parent remote head `c2eb1656` re-read into a variable
  immediately before pushing, remote tree verified == local
  parent tree before pushing; ref updated by the pusher, no
  422; remote head re-verified after).

## What landed

- `Linkpoint/LightFade.swift` (new) — `macLightFadeTime` 0.2,
  `MacFadedNearbyLight` (colour / intensity already multiplied by
  visibility, `isSpotlight` from the projection texture), and
  `MacNearbyLightFader.update` (one call per rendered frame: the
  viewer's UPDATE / FIND / INSERT phases + the `setupHWLights`
  fade tick). Pure Swift, Foundation + simd only, no framework
  import. Translation, not a copy: `SIMD3<Float>` positions and
  `Float` scalars (iOS uses `[Double]`), and the image params
  arrive as a separate `[Int64: MacLightImageParams]` map because
  `MacLightCandidate` carries no image field.
- `Linkpoint/PunctualLightSessionAdapter.swift` — owns one
  `MacNearbyLightFader` per session; `updateFaded(objects:
  cameraPosition:farClip:deferred:frameInterval:)` is the
  per-frame seam (the world view's CVDisplayLink callback drives
  it once it lands; until then the caller drives it explicitly
  with the frame interval — no Timer, no default dt, no faked
  frame loop); `forgetLight` / `resetLightFades` /
  `lightFade(for:)`; the stale "keeps no frame state — fade is
  the next chunk" header corrected.
- `Linkpoint/PunctualLight.swift` — `macSelectNearbyLights` note
  now points at the fader instead of calling fade "the next
  chunk".
- `Linkpoint.xcodeproj/project.pbxproj` — 1 new source
  (`...0000001B`), 25 Swift files total.
- `docs/PUNCTUAL-LIGHTS-E3-MACOS.md` — fade section (model,
  macOS parameters, vectors F1–F9, cycle-12 verification,
  pending updated: fade hysteresis no longer a gap) + README
  status updated.

## The rule implemented (localLightCount < 1)

**CLEAR.** `localLightCount` below 1 clears the fader's entries
and returns [] — the same deliberate deviation as iOS. The
viewer returns early from `calcNearbyLights` and leaves a STALE
set behind; the shell clears instead, because turning lights
off must turn them off, not freeze them. Recorded in
`LightFade.swift`.

## Evidence checked

- **Lock:** Apple loop Session 348 started 22:30 CST with no
  completion line at cycle start — a 20-minute loop session in
  flight on the iOS tree. It does not touch mac-seed (separate
  repo/tree), and this cycle writes nothing to the Apple tree
  or the shared Apple STATE.md (the iOS subagent owns that
  edit). STATE.md NOT edited this cycle. Apple session 347 is
  COMPLETE (22:03 CST, U-74 survey).
- **Base surface re-pinned against design §6 line 469** (the
  fade model verbatim: `LIGHT_FADE_TIME = 0.2f`,
  `pipeline.cpp` blob `686638a0` `calcNearbyLights` `:5565` +
  `setupHWLights` fade `:5876-5892`, `pipeline.h` blob
  `c0513063` `Light` struct `:836-859`) and the iOS
  `LightFade.swift` + `docs/E3-PUNCTUAL-LIGHTS-IOS.md` fade
  section read in full. The local base-seed clone is STALE and
  was NOT used for pinning; base-seed untouched, no WORK-QUEUE
  claim. The base E-3 port has not landed (base ObjectDecoder
  records only 0x20 presence; base SimObject has no
  light/lightImage) — the registry is empty on the live grid.
- **Balance + pbxproj:** all 25 Swift files
  brace/paren/bracket-balanced by the proper mode-stack scanner
  (strings with `\(...)` interpolation + comments handled);
  pbxproj 69 ids defined, 0 dangling; all 25 Swift files on disk
  have Sources entries, none orphaned
  (`hidden_files/test-vectors/cycle12-macos-check.py`).
- **Test vectors F1–F9:** 35/35 pass by Python transliteration
  of the exact Swift fader logic
  (`hidden_files/test-vectors/cycle12-macos-fade-vectors.py`) —
  F1 fade-in (0.0833 / 0.9167 / 1.0), F2 fade-out (0.9995 /
  0.0828 / dropped frame 13), F3 reversal preserves 0.8333
  visibility, F4 non-deferred swap (~0.4 s, 7th visible frame
  14), F5 selected light never fades out, F6 intensity gate
  fades out like out-of-range, F7 localLightCount < 1 clears,
  F8 forget/reset, F9 faded intensity + spot flag. One vector
  bug found in-session: F2's frame loop counted one frame
  short (range(10) after frame 1 checks frame 11 as "frame
  12"); fixed to range(11), then 35/35. The resolver vectors
  V1–V15 are unchanged by this chunk (the fader reads the same
  distance rule) and were not re-run as regression — the fader
  vectors exercise the same rule through the fader's FIND phase
  on every frame.
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP 404
  = grid listening). No live leg — no live `ViewerSession` and
  no PARAMS_LIGHT traffic on the grid; the registry is empty
  until the base E-3 port feeds it. No live-socket MockGrid tests.
- **Disk:** 54 GB free at start and end (BELOW the 55 GB floor;
  source-only, no downloads).

## NOT verified (needs real Apple tooling)

No Xcode compile here — the framework module name, the
`ViewerSession` object-feed spelling, the CVDisplayLink
callback shape that will drive `updateFaded`, and the
`@MainActor`-vs-lock decision for the adapter/fader are
TODO(first-Xcode-build) pins in `LightFade.swift` /
`PunctualLightSessionAdapter.swift`. XCFramework not built; no
Simulator/device login run or live light observation. The
F32-vs-F64 fade arithmetic (Python vectors use F64, Swift uses
F32) agrees to ~1e-7 — recorded in the doc, not hidden.

## Honest gaps (recorded, not hidden)

- No Filament light entities, spot projection, or shadow maps
  (renderer remainder, later chunks). The renderer reads
  `nearbyFadedLights` from the adapter, not the raw resolver set.
- No live light leg — the base E-3 port (0x20/0x40 decode into
  `SimObject.light` / `lightImage`) is still the open base item;
  until it lands, `nearbyFadedLights` is [] on every grid.
- Multi-window multi-camera fade is a follow-up: the fader
  assumes one driving camera per frame (the active/focused world
  view), the same single-set shape as the adapter's raw
  `nearbyLights`.
- No avatar/attachment/HUD/complex-avatar exclusions from
  `calcNearbyLights` (no such data reaches the registry yet).
- First Xcode build (framework name + interop pins + XCFramework
  link), Simulator/device login + live E-3 leg, Filament world
  view replacing the connected view — all still pending.

## Gate note for the 20-min loop

Remote head is now `c2eb1656` (re-created commit; local HEAD
`a0ead9d` has the same tree) — next session must re-read remote
head before any push, per the push-race rule. U-62 is IN PROGRESS
in base (main session) — this loop stays read-only on base-seed.
