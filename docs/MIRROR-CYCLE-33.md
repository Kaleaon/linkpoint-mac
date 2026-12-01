# Mirror cycle 33 — macOS: U-66 Director

**Date:** 2026-12-01 ~10:37–11:13 CST
**Target:** U-66 Director — keyframed machinima camera (design §14),
CORE LANDED in linkpoint-base remote main `63b2ca34` (record
`7336281c`; local base-seed HEAD `de2298c`, tree verified == remote;
landing record `docs/WORK-QUEUE.md:2416-2488`, read read-only),
TRANSLATED to macOS parameters (never iOS code, never the Android
form).
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha below).

## Shared-core result

NO base work — the Director core landed before this cycle
(`63b2ca34`); no base-side export needed. base-seed NOT touched
(Windows-loop Session 2 flag blocks base-seed ops; read-only
reference). NO WORK-QUEUE claim.

## Lock

Apple session 380 COMPLETE 10:20 CST was the latest at cycle start
— read-only survey work, no tree writes; mirror cycle 32 macOS
LANDED (remote `23d86be8`, tree `146610ad` == local HEAD `ea8a8d6`
tree, parent `273e7bdc`) — clear, no newer Apple session marker at
cycle start. Shared Apple STATE.md NOT edited (the iOS subagent
owns it this cycle); this note + `docs/DIRECTOR-MACOS.md` are the
macOS cycle record. mac-seed tree was clean at start (HEAD
`ea8a8d6`, tree `146610ad`). Disk 54 GB free at start (BELOW the
55 GB floor; source-only work, no downloads — 53 GB at push time,
the 1 GB drop is other agents' work, not this cycle's ~130 KB).

## What landed

- `Linkpoint/Director.swift` (new, framework-free) — the pure-Swift
  mirror of the core Director surface: `MacDirectorCurve` /
  `MacDirectorFormat` (7 formats, aspect stored) / `MacDirectorJoint`
  (6 joints, bone names) / `MacDirectorFocusMode` / `MacDirectorLens`
  / `MacDirectorIsolationMode` / `MacDirectorBackground` /
  `MacDirectorIsolation` / `MacDirectorLockTarget` (`isWellFormed`);
  `MacCameraSpec` (`pos|focus|roll` parse/format, D66.16) +
  `macFormatFloat`; `MacDirectorKeyframe` (GLOBAL position, rotation
  WITH roll, `forward` / `focusAt` / `toCameraSpec` /
  `fromCameraState` / `fromCameraSpec`); `MacDirectorTrack`
  (validation with the core's exact messages, totalDuration,
  withSegmentDuration / withTotalDuration / withEvenSpeed /
  withKeyframeTime / withKeyframe / addKeyframe (D66.24) /
  withoutKeyframe, FoV 30°–120°); `MacDirectorSampler` (Catmull-Rom
  on segment-local u + straight lines, nlerp, segmentLength, focus
  default 10 m) + `MacDirectorFrame`; `MacDirectorClock` /
  `MacSystemDirectorClock` / `MacFakeDirectorClock` /
  `MacDirectorFrameClock`; `MacDirectorPlaybackState` +
  `MacDirectorGateDecision` + `MacDirectorLockResolver` (+ null
  resolver) + `MacDirectorPlaybackMachine` (idle → 2 s delay →
  playing → last view held 1 s → idle, stop-hold, loop restarts
  with delay, Escape/stop ends, teleport ends, RLVa gate at start
  AND per scrub/lock AND per tick, lock smoothing 0.15 s);
  `MacOrbitController` (+ `MacOrbitState`, elevation ±89°, distance
  ≥ 0.1 m); `MacDirectorPersistence` (`linkpoint-director` v1
  record as JSON, all-or-nothing load) + `MacDirectorStore`
  (per-account files under `~/Library/Application Support/
  Linkpoint/Director/<account>/`, one `<track>.director.json` per
  track); `MacDirectorUndoStack` (100 steps, linear history);
  `MacDirectorFormatBars` (picture rect + four bars + rule-of-thirds
  lines); `MacDirectorRecorderSeam` (fps, armed, frame index —
  Apple platform capture note, NO encoder); roll extensions on
  `MacCameraState` / `MacQuat` (`lookAt` with roll, `withRoll`,
  `rollRadians`, `macRollOf`, `aroundAxis`, quat `*`) —
  `CameraPresets.swift` untouched.
- `Linkpoint/DirectorSessionAdapter.swift` (new, the ONLY file
  touching the framework for the Director) —
  `LinkpointBaseDirectorAdapter` over the pinned session verbs
  (`setDirectorTrack` / `captureDirectorKeyframe` /
  `playDirectorTrack` / `stopDirectorPlayback` / `scrubDirectorTo` /
  `resumeDirectorPlayback` / `setDirectorLiveLock` /
  `directorFrameIndexAt`, `ViewerSession.kt:2526-2645`) with
  toBase/fromBase conversions that fail closed (a lock / isolation
  id that does not parse fails the whole track — never a zero id).
  FIRST XCODE BUILD banner names every spelling to confirm,
  including the nested `DirectorLockTargetKind` type-name guess and
  the nullable-Float → NSNumber bridging. No C-ABI surface (D66.19
  proposed-only).
- `Linkpoint/DirectorView.swift` (new) — `DirectorViewModel`
  (app-level: store + adapter once attached; track manager; undoable
  edits validated + published + saved; capture; playback; scrub;
  live lock by UUID; recorder seam) + `DirectorView` (track section,
  keyframe list + scrub strip with offline sampled view, playback
  controls, keyframe editor with Return apply / Esc cancel, format
  & lens, isolation, recorder, format-bars + thirds preview).
  Offline the window edits + persists + previews; capture, playback,
  and the live lock stay disabled until a session is attached.
- `Linkpoint/LinkpointApp.swift` — `directorModel` at app level,
  account following, `WindowGroup(id: "director")` (780×720),
  `CommandMenu("Director")` (status line + window button,
  Ctrl+⌘+D).
- `Linkpoint.xcodeproj/project.pbxproj` — the three files added
  (build files `A1B2C3D40001000100000052/54/56`, file refs
  `A1B2C3D40003000300000053/55/57`; fresh ids, verified unused
  before minting).
- `docs/DIRECTOR-MACOS.md` (new parity spec: §1 what U-66 is, §2
  surface table with core file:line pins at `de2298c`, §3 decisions
  D66.1–D66.24 + macOS D-MD-1–10, §4 format-bars geometry, §5
  recorder seam, §6 macOS parameters, §7 test vectors, §8 open
  items O-MD-1–11) + this note (`docs/MIRROR-CYCLE-33.md`).
- README status paragraph (cycle-33 Director).

## Deliberately NOT done

- No in-world path drawing and no free-camera / photo-window
  integration — they wait on the world view (M3).
- No lock-target picking by UUID text beyond the editor (the
  in-world picker is the follow-up); no joint rest offset mirror
  (D-MD-7: the skeleton table lives in the session's resolver).
- No recorder capture and no encoder — the seam arms only (D-MD-9);
  ReplayKit vs ScreenCaptureKit unpinned until the world view.
- No Settings pane for the Director (the window is the whole UI
  this cycle).
- No live leg claimed (no live `ViewerSession` in the shell yet).

## Verification

- Test vectors:
  `hidden_files/test-vectors/cycle33-macos-director-vectors.py`
  — **142/142 checks pass**: Part A sampler goldens (canonical
  (5, 11.25, 0), straight (5, 10, 0), clamp, FoV lerp, focus
  default 10 m, lens 5 m, lock focus, lock-gone fallback); Part B
  pace (total stretch 9→18, even speed, keyframe-time clamp + tail,
  segment-duration tail, addKeyframe order + D66.24, delete-first
  re-zero); Part C validation (every rule) + Swift source pins;
  Part D persistence round-trip + corrupt fail-safe; Part E frame
  clock; Part F playback machine (delay / stop-hold / loop /
  escape / teleport / scrub / gate / live lock / frame index /
  reset); Part G lock smoothing (0.1052 at 60 fps); Part H orbit;
  Part I roll + CmdLine spec share; Part J format bars + thirds,
  undo (100-step cap), camera-spec format/parse. Two fixes during
  the run, both in the vectors script, not faked: the loop vectors
  first used a 0 ms start delay while expecting the 2 s second-loop
  delay (aligned to the core test's no-stop track + default 2 s
  delay), and the undo J12 check first asserted an already-empty
  redo stack (rewritten as undo → push-new → redo empty).
- Balance + pbxproj:
  `hidden_files/test-vectors/cycle33-macos-check.py` —
  57 Swift files, 0 errors; 136/136 unique ids, 0 duplicated, 0
  dangling, 0 unreferenced; 114 Sources entries == files on disk.
- Local OpenSim answering (HTTP 404 = grid listening). Disk 53 GB
  free at push time (BELOW the 55 GB floor; no downloads by this
  cycle — source-only, ~130 KB).

## Push

- Code commit: local `1b6f040`, tree `782ce4cb`, remote
  `455c8158a5510ccfe7aa0300be14b04203fdc1ed` (tree `782ce4cb`
  == local tree, parent `23d86be8` — remote head re-read into a
  variable immediately before pushing, remote tree verified
  == local parent tree `146610ad` before pushing; ref updated,
  head + tree + parent re-verified after).
- Record commit (this note + spec + README): local `02d0cc6`,
  tree `1178134c`, remote
  `5cb94f440c9c1ddef69c03370ce24a4e38a4e3a6`.
- Fill-in commit (record-commit shas): local (sha below),
  remote (sha below).

## PENDING (honest, not faked)

First Xcode build (framework module name + every
`LinkpointBase.` export spelling in the adapter, incl. the nested
`DirectorLockTargetKind` type name, nullable-Float → NSNumber
bridging, and the track/keyframe constructor shapes); the live leg
vs local OpenSim (Joe-gated — playback, capture, scrub, live lock,
recorder frame index against a real session); the in-world path
drawing + free-camera / photo-window integration with the world
view (M3); lock-target picking in-world; the recorder capture
route (ReplayKit vs ScreenCaptureKit); Director notices in the
U-63 i18n table; the Settings pane (if wanted). Apple-side status
UNVERIFIED-ON-APPLE.
