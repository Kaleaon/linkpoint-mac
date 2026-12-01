# Mirror cycle 21 — macOS: E-3 fade hysteresis (verify-only, no drift)

**Date:** 2026-12-01 ~02:54–03:05 CST
**Target:** E-3 fade hysteresis (`LIGHT_FADE_TIME = 0.2 s`),
mirroring Android's `LightFade.kt` (remote main `49e97948`,
session 240, ~02:50 CST) — a verbatim port of iOS
`NearbyLightFader`.
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** VERIFIED — NO DRIFT. Nothing landed; the macOS
fade piece from mirror cycle 12 stands unchanged.

## Why verify-only

macOS already has its fade from mirror cycle 12
(`Linkpoint/LightFade.swift` — `macLightFadeTime` 0.2,
`MacFadedNearbyLight`, `MacNearbyLightFader.update` — + the
`PunctualLightSessionAdapter` fader, remote `f6f79235`),
and the cycle-19 renderer remainder
(`FilamentLights.swift` + `MacFilamentLightSync`, remote
`fce89e9`). This cycle's job was to confirm that piece
stands with no regression since cycle 12. It does.

## Evidence checked

- **Remote head re-read fresh:** `fe39e1f3470c688843cf5e848392dc3e1f26d2ee`
  (main), tree `b25ef4d0e0ff0f064b939ff866e3ce637d208a98` ==
  local parent tree — local HEAD `6ad4b08` is exactly remote
  main. (The `master` branch ref redirects; `main` is the
  live branch.)
- **git log on the fade files since cycle 12:** no
  regression — last touches are cycle 19 (`fce89e9`,
  Filament lights) and cycle 12 (`a0ead9d` fade,
  `d0ea127` docs). `LightFade.swift`,
  `PunctualLightSessionAdapter.swift`,
  `FilamentLights.swift`, `docs/PUNCTUAL-LIGHTS-E3-MACOS.md`,
  `docs/FILAMENT-LIGHTS-MACOS.md` all untouched since
  cycle 19's verification.
- **Test vectors F1–F9 re-run:** 35/35 PASS by Python
  transliteration of the exact Swift logic
  (`hidden_files/test-vectors/cycle21-macos-fade-vectors.py`
  in the Apple goal — a copy of the cycle-12 script, the
  cycle-12 record untouched). F1 fade-in, F2 fade-out,
  F3 reversal preserves visibility, F4 non-deferred
  replacement (~0.4 s swap), F5 selected light stays,
  F6 intensity gate, F7 `localLightCount < 1` clears,
  F8 forget/reset, F9 faded colour/intensity + spot flag.
- **Cycle-19 piece stands:** `MacFilamentLightSync`
  (`FilamentLights.swift:313`) present; forward scales
  colour, deferred gates membership (fade note).
- **MeshLod floor-form fix (cycle 15) stands:**
  `MeshLod.swift:107` uses `.rounded()` (half AWAY from
  zero, `.toNearestOrAwayFromZero`); the comment explicitly
  forbids `.toNearestOrEven`. T11 re-pinned: `lodNames`
  is the canonical
  `["lowest_lod", "low_lod", "medium_lod", "high_lod"]`
  (`MeshLod.swift:68`).
- **Balance + pbxproj:** all 39 Swift files balanced by
  the proper mode-stack scanner (strings with `\ (...)`
  interpolation + comments handled); pbxproj 98
  definitions / 98 unique ids, 0 duplicated, 0 dangling,
  0 unreferenced, all 39 Swift files on disk have Sources
  entries, none orphaned
  (`hidden_files/test-vectors/cycle21-macos-check.py` in
  the Apple goal). The cycle-16 duplicate-id class
  (`...00000009` pair) has NOT recurred on macOS.
- **Local OpenSim** answering on http://127.0.0.1:9000/
  (HTTP 404 = grid listening). No live leg — base E-3 port
  still missing, registry empty on the live grid; verified
  against scripted vectors only, never faked live. No
  live-socket MockGrid tests.
- **Disk:** 54 GB free (BELOW the 55 GB floor; source-only,
  no downloads).
- **Base-seed untouched** (U-63 in flight there; Session 2
  flag blocks base-seed ops); no WORK-QUEUE claim; no iOS
  code written, linkpoint-apple untouched. Shared Apple
  STATE.md NOT edited (iOS owns it this cycle).
  MIRROR-STATE.md NOT edited (parent owns it).

## Push

- This record (`docs/MIRROR-CYCLE-21.md`) only: local
  commit `2323d0b` ("Mirror cycle 21: E-3 fade hysteresis
  verified, no drift (macOS)"), parent local `6ad4b08`.
  1 file, +103.
- Remote head re-read into a variable immediately before
  pushing: `fe39e1f3470c688843cf5e848392dc3e1f26d2ee`
  (remote tree `b25ef4d0...` == local parent tree — no
  clobber).
- Pushed via PAT + Git Database API
  (`api_push_generic.py`): 1 blob, remote tree `06151354`
  == local tree, ref updated directly (no 422).
- Remote main re-verified after: head
  `e51d2dc73c257178b81e02f1d122e25e300f477d`, tree == local,
  parent correct.
- Shas recorded in this note: local `TBD` (follow-up
  commit), remote `TBD`.

## Not verified (needs real Apple tooling)

- No Xcode compile here — the `CVDisplayLink` frame
  callback, the `@MainActor` decision, and the Filament
  light upload are TODO(first-Xcode-build) pins. No
  Simulator/device run, no live light leg. Apple-side
  status UNVERIFIED-ON-APPLE.

## Honest gaps (recorded, not hidden)

- **No live light leg** — base E-3 port still missing;
  JOE-GATED, never attempted by an agent.
- **Multi-window multi-camera fade** is a follow-up, not
  silently modelled (one driving camera per frame
  assumed, recorded in `LightFade.swift`).
