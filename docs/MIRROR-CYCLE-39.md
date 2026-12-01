# Mirror cycle 39 — macOS: E-7 sun shadows

**Date:** 2026-12-01 ~16:07–16:35 CST
**Target:** E-7 sun shadows (design §6), LANDED in Linkpoint-Android
remote main `633acd27` (sessions 251/252/253, COMPLETE ~15:30 CST;
capture note
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/sun-shadows-s251.md`).
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — remote main `8e985783` (code `41cb5f4f`,
docs `fc072b31`, record `8e985783`; this fill-in commit
records the record sha). See §V39.5 for the chain
verification.
**Files:** `Linkpoint/SunShadow.swift` (new),
`Linkpoint/PunctualLightSessionAdapter.swift` (sun-shadow sync
state + `sunShadowSync` + `resetSunShadow`; `shadowDetail` doc),
`Linkpoint/SpotShadow.swift` (level-1 no-op claims corrected),
`Linkpoint/LinkpointApp.swift` (Shadows-pane comment),
`Linkpoint.xcodeproj/project.pbxproj` (SunShadow.swift, ids
`...7D`/`...7E`), `docs/E7-SUN-SHADOWS-MACOS.md` (new parity
spec), `README.md` (status), this record.
**Verification:** `cycle39-macos-e7-vectors.py` — 143/143 pass
(see §V39.4). No Xcode compile — Apple proof pending. No live
sun-shadow leg — Joe-gated.

## Lock

Shared Apple STATE.md at leg start: Session 396 START 16:02 CST
has no completion line (session 395, 15:10 CST, also open) — a
loop session may be IN FLIGHT. Per the cycle-38 macOS leg's
established analysis (recorded in `docs/MIRROR-CYCLE-38.md`):
Apple-loop sessions work the iOS tree
(`~/workspace/linkpoint-apple`) and, at most, harness files in
the goal's `hidden_files/` — they are NOT macOS-tree writers.
This leg's writes are entirely in mac-seed (new files + the
four edits above), so there is no collision, and the leg
LANDS the code. Shared Apple STATE.md NOT edited (the iOS leg
owns it; avoids an append race); this note is the macOS cycle
record. Disk 52 GB free (BELOW the 55 GB floor; API reads +
local source-only work, no downloads). Base-seed NOT touched
(U-67 in flight). iOS repo NOT touched; no iOS code copied
(macOS parameters throughout — see §V39.2).

## V39.1 — remote head + trees (re-read fresh via the GitHub API)

- Remote head at leg start (fresh `gh_head.py` read):
  `6a85af67c01f09295c8b684826961f49bd72a912`, tree
  `3ccbecab8bbd552df469f0ca1691199f8975646c` — unchanged since
  the cycle-38 close, as briefed.
- Local HEAD `0f21c26` ("Mirror cycle 37: fill in record-commit
  sha"), tree `3ccbecab` — identical to the remote head tree.
  Working tree CLEAN except the untracked local-only
  `docs/MIRROR-CYCLE-38.md` (the cycle-38 verification leg's
  record file, intentionally uncommitted — it stays local-only
  and is NOT part of this push).
- Remote head re-read fresh immediately before the push
  (see §V39.5) — TBD.

## V39.2 — what landed (translation, never an iOS copy)

- **SunShadow.swift (new, ~470 lines, Foundation + simd
  only):** `macResolveSunShadowSplits` (viewer formula
  `pipeline.cpp:10102–10134` verbatim, camera planes as
  near/far inputs), `macBlurHappySize`, `macSunShadowsEnabled`
  (detail ≥ 1), `macSunSplitCount` (cap rule, record only),
  `macResolveSunShadowOptions` (square map = max dimension),
  `macSunSplitApplyEpsilon` 0.02 hysteresis,
  `MacSunShadowSync` (pure decision + `record(_:)` +
  `reset()`), `MacSunShadowViewerDefaults` (all pinned
  settings incl. bias/offset/error record-only; NO
  `RenderShadowMapSize` / `RenderShadowDarkness`),
  `macSunShadowCastReceive` audit lookup. The two 1.81 traps
  are in the header + the doc: setters take instances not
  entities (`getInstance` + 0-guard), and
  `cascadeSplitPositions` is a setter, not a field.
- **Session adapter wiring:** `PunctualLightSessionAdapter`
  owns `sunShadow` state (one per session, shared by every
  world-view window) + `sunShadowSync(...)` (environment
  cadence ~1/s, like the trunk) + `resetSunShadow()`
  (region change / logout, alongside `resetLightFades()`).
  The sync is pure — the caller applies through the backend
  and records only after a successful apply. Deliberate
  difference from the trunk: the trunk mutates applied state
  inside `syncSunShadows`; the macOS sync returns the
  decision and the caller records it.
- **Settings surfacing:** the Shadows pane already surfaces
  `RenderShadowDetail` 0/1/2; this cycle corrects what level
  1 says — it is no longer a no-op (`isNoOpLevel` →
  `isSunOnlyLevel`; the pane now reads "Sun/Moon enables the
  sun shadow maps only … nothing casts a shadow on screen
  until the world view lands"). The `LinkpointApp` onChange
  seam stays persist-only until a session exists (the LOD
  draw-distance precedent); the session cycle pushes the
  value into the adapter's `shadowDetail` when a session
  exists.
- **Stale-claim sweep:** every "level 1 is a no-op" / "the sun
  stays `castShadows(false)`" claim in `SpotShadow.swift`,
  `PunctualLightSessionAdapter.swift`, and the README is
  corrected to the E-7-landed reading. The README's
  spot-shadows paragraph now points at the E-7 paragraph
  below it.
- **macOS parameters throughout:** per-session (not
  per-window) sync state; camera basis / viewport / camera
  far taken as parameters, never guessed; CVDisplayLink (not
  CADisplayLink) named as the future frame callback; menu-bar
  Settings window (⌘,) pane, keyboard-first; UserDefaults
  per-machine persistence (O-LOD-UI-4 undecided, not decided
  here); `SIMD3<Float>` types. No iOS file was read as a
  source for this leg — the reference is the Android trunk +
  the design doc only.

## V39.3 — findings

- **F39.1 — The trunk's E-7 landing is the reference and it
  holds.** The split formula, map size, gate, cap rule, and
  the 1.81 in-place apply all transliterate cleanly; the
  hand-computed vectors (§9 of the spec) reproduce in Python
  to the trunk's own tolerances (1e-3 planes, 1e-6 exact
  fractions).
- **F39.2 — No wire numbers, and none copied.** E-7 has no
  wire numbers. The standing F393.1 warning is carried in
  the spec (D-E7-14) and the Swift files without repeating
  the wrong numbers anywhere in this leg's files; the
  vectors script asserts no standalone wire-number tokens
  of that class in the new/edited Swift files + the spec.
- **F39.3 — Bias deliberately not ported** (D-E7-12): the
  viewer bias/offset values are in the viewer's shadow-map
  units and do not map onto Filament's world-unit
  `constantBias` / unitless `normalBias`; the shell starts
  on the Filament defaults and tunes on-device. Not a gap
  to fix by guessing — recorded.
- **F39.4 — OpenSim leg re-verified** — service active, grid
  answering HTTP 404 (see §V39.4; first curl 000 was a
  transient, F39.8).
- **F39.5 — Lock did not block the landing** (see Lock
  above): the open session 395/396 markers are iOS-tree
  sessions; no mac-seed writer was in flight.
- **F39.6 — Four harness bugs found and fixed in-session;
  the sources were right in all four.** (a) The audit-tuple
  reader took regex groups 1/2 instead of 2/3 (group 1 is the
  case list); (b) the P-audit case check required a lone
  `case .x:` label, but the switch groups cases (`.prim,
  .terrain:`); (c) the wire-number check false-alarmed on the
  pre-existing `WorldRenderer.kt` line-range citation
  `:431-453` in `SpotShadow.swift:11` — line-range citations
  are source pins, not wire numbers, and are now stripped
  before the search; (d) the pbxproj checks inherited three
  cycle-14 assumptions that are wrong for this project: the
  definition regex matched reference positions too, the
  `= {isa =` same-line requirement missed every multi-line
  definition (groups, phases, targets, project, build
  configs) and the comment-less root PBXGroup, and the
  `in Sources` text matches twice per file (build-file
  definition + phase list) — there is ONE target and ONE
  Sources phase, not two. The scanner also gained raw-string
  (`#""#`) handling: the cycle-14 scanner false-alarmed on
  `Diagnostics.swift:188` (the redactor regexes), because a
  bare `"` inside a raw string does not terminate it.
- **F39.7 — Swift file count reconciled: 74, not 68.** The
  cycle-30 P25 "68" pin is cycle-36-era and was never
  refreshed after cycle 37: 68 + 5 cycle-37 files
  (ScriptDialog, ScriptDialogSessionAdapter, ScriptDialogView,
  WaterGlint, WaterUnderwater) + 1 this cycle (SunShadow) =
  74. The vectors script pins 74 with that reconciliation.
- **F39.8 — OpenSim first curl returned 000 (transient).**
  The grid was listening on 9000 the whole time (ss +
  dotnet process alive); the immediate retry answered HTTP
  404 in 0.06 s, and the vectors script's own V14 check
  passed. Recorded as a transient, not a grid outage.

## V39.4 — verification

`hidden_files/test-vectors/cycle39-macos-e7-vectors.py` —
**143/143 pass** (final run, exit 0; first full run 125/141 —
the 16 failures were the four harness bugs in F39.6, sources
right in all of them; the second run 141/143 was the two
pbxproj-harness bugs, also F39.6).
Covers: V-E7-1…V-E7-11 numeric vectors (Python
transliteration, trunk tolerances), V-E7-12 Swift balance
(mode-stack scanner over all 74 Swift files, raw strings
handled) + pbxproj referential validation (definitions
unique, no dangling, the one Sources phase of 74 == files on
disk, SunShadow.swift in the phase + its build-file
definition),
V-E7-13 no-wire-numbers, V-E7-14 OpenSim HTTP 404, source
pins (constants, formula text, traps, adapter wiring,
level-1 correction), file inventory. No Xcode compile —
Apple proof pending. No live-socket tests. No suite run
(U-67 in flight).

## V39.5 — push chain (PAT + Git Database API only)

- Remote head re-read fresh immediately before pushing: still
  `6a85af67c01f09295c8b684826961f49bd72a912` — no push race.
- Code commit `41cb5f4f97dfc7aee6690416b15cb38c05805ae9`
  (parent `6a85af67…`, tree `976a2a11` == local `0904417`
  tree, 5 files, 5 blobs, 0 deletions). Ref PATCHed; head
  re-read after = `41cb5f4f…`.
- Docs commit `fc072b31487e3f585e63e7f40da1953d08ed4acb`
  (parent `41cb5f4f…`, tree `6d2c41dd` == local `7af582d`
  tree, 2 files, 2 blobs). Remote head re-read fresh before
  pushing = `41cb5f4f…` (unchanged). Ref PATCHed; head
  re-read after = `fc072b31…`.
- Record commit `8e985783d8e5c3a740a71002a22c91ad566069f6`
  (parent `fc072b31…`, tree `07c2cbeb` == local `f792aca`
  tree, 1 file, 1 blob). Remote head re-read fresh before
  pushing = `fc072b31…` (unchanged). Ref PATCHed; head
  re-read after = `8e985783…`.
- Fill-in commit TBD (this commit: records the record sha
  above in the Result line; parent `8e985783…`).
- Each push: ref PATCHed for the existing branch, head
  re-read after. Push order: code → docs → record, early in
  the cycle (not in the tail). The record's own sha is filled
  in by the follow-up commit below (the cycle-37 pattern).

## Still open (macOS, E-7)

- First Xcode build (O-E7-1): `setShadowOptions` /
  `setShadowCaster` spellings against the macosArm64/macosX64
  framework headers; module name; framework link.
- Renderer remainder (G-E7-1): the Filament Metal shadow-map
  application (§6 of the spec) — specified, not faked.
- Live leg (O-E7-2, Joe-gated): on-screen sun shadows against
  the local OpenSim, then the live grid; bias tuning
  on-device (G-E7-2).
- No visible-point-cloud fit (G-E7-3); no per-split
  ortho/perspective fit, 5-tap PCF, or blur passes (G-E7-4);
  `RenderShadowSplits` cap not surfaced in the UI (G-E7-5).
- Per-machine vs per-account scope of the shadow detail
  (O-E7-3 / O-LOD-UI-4) — undecided.
- Pre-existing open items carried over (unchanged by this
  leg): first Xcode build + Simulator/device login (whole
  shell), renderer remainder (Filament world view replacing
  ConnectedView); U-67 IN PROGRESS in base (base-seed
  untouched); U-68 claim once U-67 lands; F383.2 stale-KDoc
  fix (owner-blocked); F391.3/F391.4 doc-only drifts
  (HUD-MACOS.md); Vercel ingest function deploy (bug-reporting
  delivery); cycle-38 macOS record file stays local-only
  (uncommitted by design).
