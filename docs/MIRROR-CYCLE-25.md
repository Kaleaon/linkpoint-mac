# Mirror cycle 25 — macOS (spot shadows, E-3 remainder)

2026-12-01, ~04:55–05:10 CST. Target: spot shadows (design §6, E-3
remainder), LANDED in Linkpoint-Android remote main `5c28af5b`
(local `22095e8`; sessions 241/242 COMPLETE ~04:10 CST Dec 1,
2026; capture note
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/spot-shadows-s241.md`).

## Lock

Apple session 365 START 04:50 CST, NO completion line — IN FLIGHT
at this cycle's start. Checked at start: session 365 is a U-49
SURVEY — it writes only its own
`hidden_files/test-vectors/session365-u49-survey.md` +
`session365-u49-vectors.py` (both appearing 04:55 CST); it touches
neither the mac-seed tree nor the iOS tree nor the shared STATE.md
beyond its own start marker (STATE.md mtime 04:52 CST = the marker
write). No mac-seed or linkpoint-apple file modified after 04:50
CST; both trees clean; mac-seed HEAD `fef819b`. Per the brief —
"if 365 is design-only and the tree is clear, land the piece" —
this cycle LANDED. Session 365's completion is awaited by the next
Apple session, not this cycle.

## Chunk done

**Spot shadows — macOS shell-side piece LANDED** — pushed to
Kaleaon/linkpoint-mac main at
`9de782b58715b8cd8aa1da01453b05244b37dd11` (local `b754bdf`, tree
`64a7e215`, parent remote head `7b3673e6` re-read into a variable
immediately before pushing, remote tree verified == local parent
tree `43a39ea3` before pushing; first push attempt 422'd on ref
creation as expected — the commit `9de782b5` was created with the
correct tree — then the existing `main` ref was PATCHed (PATCH
200); remote main re-verified after, head `9de782b5`, tree == local,
parent correct).

- `Linkpoint/SpotShadow.swift` (new) — `macMaxSpotShadows` 2,
  `macSpotShadowDetailMin` 2, `macShadowDetailDefault` 2,
  `macMinShadowDistance` 0.001, `macSpotShadowPriority` +
  `macSelectSpotShadowLights` with the doubly-offset eval point
  (`position + direction × radius − cameraAt × radius`,
  `llvovolume.cpp:3342–3350`); `MacShadowDetailSettings` +
  `MacShadowDetailSettingsStore` (UserDefaults
  `linkpoint.shadowDetail`, default 2, clamped 0...2) +
  `ShadowDetailSettingsView` (SHADOWS pane, radio rows, viewer
  labels None / Sun/Moon / Sun/Moon + Projectors, keyboard-first
  Tab order, level-1 no-op line).
- `Linkpoint/FilamentLights.swift` — `MacFilamentLightSpec`
  gains `radius` (+ `==`, + resolver fill, mirroring Android's
  "FilamentLightSpec gains radius"); `MacFilamentLightBackend.createLight`
  takes `castsShadow` (protocol doc updated — the old
  "castShadows(false) on EVERY entity" line is superseded);
  `MacFilamentLightSync` gains `appliedShadow` +
  `sync(specs:shadowWinners:backend:)` (a shadow-slot flip
  destroys + recreates, exactly like a point↔spot flip) +
  `castsShadow(for:)` inspection; the no-winners overload keeps
  the cycle-19 behaviour. `docs/FILAMENT-LIGHTS-MACOS.md` updated
  with the supersession note.
- `Linkpoint/PunctualLightSessionAdapter.swift` — `shadowDetail`
  (default 2) + `filamentLightSpecsAndShadowWinners(...)` (one
  `updateFaded` frame → resolve → select; the world view's
  once-per-frame call) + `spotShadowWinners(...)` (inspection /
  vectors entry — it runs a frame, so never call it alongside
  `filamentLightSpecs` in the same frame).
- `Linkpoint/LinkpointApp.swift` — `shadowDetailSettingsStore` at
  app level; SHADOWS tab (eighth pane). Its onChange is
  persist-only until the session cycle wires the adapter
  (the LOD draw-distance precedent).
- `Linkpoint.xcodeproj/project.pbxproj` — `SpotShadow.swift` in
  Sources, fresh ids `...36`/`...37` above the verified max
  (`...35`).
- `docs/SPOT-SHADOWS-MACOS.md` — parity spec (base/Android
  surface table, macOS parameters, vectors T1–T16, open items
  O-SS-1–O-SS-5).
- README status updated.

## Verification

- `cycle25-macos-spot-shadows-vectors.py` — T1–T16, 72/72 pass
  (first run 70/72 — one harness needle bug fixed in-session:
  T14f's phrase wraps across two doc-comment lines in the
  adapter; the Swift was right, the needle was wrong).
- `cycle25-macos-check.py` — Swift balance: 44 files scanned, 0
  errors; pbxproj: 110 definitions / 110 unique ids, 0
  duplicated, 0 dangling, 0 unreferenced, 88 Sources entries ==
  88 files on disk.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening); no live login leg — Joe-gated.
- NOT verified (needs real Apple tooling): no Xcode compile here
  — `LightManager.Builder.castShadows` spelling against the
  macosArm64/macosX64 framework headers, the `linkpoint_base`
  module name, and the `MacFilamentLightBackend` `Entity` spelling
  are TODO(first-Xcode-build) pins; no Simulator/device login run;
  no live shadow-map leg (no world view yet).

## Deliberately not built

- No projection texture / focus / ambiance (the projector pass is
  the next chunk — the texture id is carried in the spec for it).
- No sun shadows (4 splits, separate and later); the sun stays
  `castShadows(false)`.
- No `Drawn` / terrain / dome cast-receive flip (no world view
  yet — see `docs/SPOT-SHADOWS-MACOS.md`).
- No live session attach (no live `ViewerSession` exists in the
  shell — the adapter is constructed by the session cycle when
  one exists; until then the setting is STAGED and persists only).
- No iOS code. No base-seed (U-64 in flight there; Session 2
  flag), design, or Linkpoint-Apple writes. No WORK-QUEUE claim.
- No §12 open item decided. Shadow-detail scope (per-machine vs
  per-account) undecided (O-SS-1).

## Push

LANDED — pushed to Kaleaon/linkpoint-mac main at
`9de782b58715b8cd8aa1da01453b05244b37dd11` (local `b754bdf`, tree
`64a7e215`; parent remote head `7b3673e6` re-read into a variable
immediately before pushing AND remote tree verified == local
parent tree `43a39ea3` before pushing; first push attempt 422'd
on ref creation as expected — the commit was created with the
correct tree — then the existing `main` ref was PATCHed (PATCH
200); remote main re-verified after, head `9de782b5`, tree == local,
parent correct). This follow-up commit records the pushed shas
in the cycle note.

## Disk

54 GB free at start and end (BELOW the 55 GB floor; no downloads
by this cycle — source-only + API reads).
