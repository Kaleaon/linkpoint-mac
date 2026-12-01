# Director — keyframed machinima camera (U-66, design §14) — macOS

**Date:** 2026-12-01 (mirror cycle 33)
**Target:** U-66 Director, CORE LANDED in linkpoint-base remote main
`63b2ca34` (local base-seed `de2298c`, tree verified == remote;
landing record `docs/WORK-QUEUE.md:2416-2488`), TRANSLATED to macOS
parameters (never iOS code, never the Android form).
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha in
`docs/MIRROR-CYCLE-33.md`).

## §1 What U-66 is

Aurora 0.9.10's Director (PR #3815; survey Apple session 338 +
companion re-verification session 368, 59/59 vectors; WinUI shell
spec session 177), core side only. The core owns the track model,
the sampler, the pace model, the playback machine, the lock
resolver, the RLVa gate hook, the recorder seam (frame clock), and
the persistence format. The shell owns the timeline strip + window,
in-world path drawing, format bars, isolation application, the free
camera, undo/redo, and the encoder (ffmpeg user-supplied, never
shipped; Apple platform capture).

A Director track is a LOCAL camera tool: it never moves the avatar,
never sends the track/playback state to the grid, and never shows
another avatar's name for a lock target. Positions are GLOBAL
(D66.1) — region coordinates are never stored. U-72 (replay) is
separate — the playback clock is reusable by it, not re-implemented
here.

## §2 Surface table (core pins at base-seed `de2298c`)

All paths under
`src/commonMain/kotlin/app/linkpoint/core/`.

| Surface | Core pin | macOS mirror |
|---|---|---|
| `DirectorCurve` (CATMULL_ROM / STRAIGHT) | `scene/Director.kt:28` | `MacDirectorCurve` (`Director.swift`) |
| `DirectorFormat` (7 formats, aspect stored) | `Director.kt:36` | `MacDirectorFormat` (+ `label` / `aspect`) |
| `DirectorJoint` (6 joints, bone names) | `Director.kt:47` | `MacDirectorJoint` (+ `label` / `boneName`) |
| `DirectorFocusMode` | `Director.kt:57` | `MacDirectorFocusMode` |
| `DirectorLens` (aperture / focusMode / focusDistance; null = shell default) | `Director.kt:71` | `MacDirectorLens` |
| `DirectorIsolationMode` / `DirectorBackground` / `DirectorIsolation` (M3-gated, round-trip only) | `Director.kt:78,89` | `MacDirectorIsolationMode` / `MacDirectorBackground` / `MacDirectorIsolation` |
| `DirectorLockTarget` (kind / id / joint; `isWellFormed`) | `Director.kt:102` | `MacDirectorLockTarget` |
| `DirectorKeyframe` (time / position GLOBAL / rotation WITH roll / fov / duration / stop / lock; `forward`, `focusAt`, `toCameraSpec`, `fromCameraState`, `fromCameraSpec`) | `Director.kt:143,177` | `MacDirectorKeyframe` (+ `MacCameraSpec` parse/format, D66.16) |
| `DirectorTrack` (segmentCount / totalDuration / isStopSegment / meanSpeed / validate / withSegmentDuration / withTotalDuration / withEvenSpeed / withKeyframeTime / withKeyframe / addKeyframe / withoutKeyframe; FoV 30°–120°) | `Director.kt:212,240,277,312,330,349,380,401,415,426,441-442` | `MacDirectorTrack` |
| `DirectorSampler` (sampleAt / segmentLength / catmullRom / nlerp; focus default 10 m) | `scene/DirectorSampler.kt:36,38,81,110,121,173` | `MacDirectorSampler` (+ `MacDirectorFrame`) |
| `DirectorPlaybackState` (IDLE / DELAY / PLAYING / STOP_HOLD / END_HOLD) | `scene/DirectorPlayback.kt:8` | `MacDirectorPlaybackState` |
| `DirectorLockResolver` (resolveTarget / isDancing, default false) | `DirectorPlayback.kt:28` | `MacDirectorLockResolver` (+ `MacNullDirectorLockResolver`) |
| `DirectorPlaybackMachine` (play / stop / endForTeleport / scrubTo / resume / setLiveLock / tick / frameIndexAt / reset; delay 2000 ms, end hold 1000 ms, lock smoothing 0.15 s) | `DirectorPlayback.kt:56,107,129,141,154,167,184,283,354-358` | `MacDirectorPlaybackMachine` (+ `MacDirectorGateDecision`) |
| `DirectorClock` / `SystemDirectorClock` / `FakeDirectorClock` / `DirectorFrameClock` (frameIndexAt / presentationTimeMs) | `scene/DirectorClock.kt:10,32,34,40` | `MacDirectorClock` / `MacSystemDirectorClock` / `MacFakeDirectorClock` / `MacDirectorFrameClock` |
| `DirectorPersistence` (`linkpoint-director` v1; saveTrack / loadTrack, all-or-nothing) | `scene/DirectorPersistence.kt:34,38,87` | `MacDirectorPersistence` (record as JSON) + `MacDirectorStore` (per-account file) |
| `OrbitController` (orbit / dolly / pan / cameraState / fromCameraState; elevation ±89°, distance ≥ 0.1 m) | `scene/OrbitCamera.kt:28,33,42,53,61,79,81,84` | `MacOrbitController` (+ `MacOrbitState`) |
| Roll: `CameraState.lookAt(eye,target,roll)` / `withRoll` / `rollRadians` / `rollOf` | `scene/Camera.kt:147,160,167,178` | `MacCameraState.lookAt(eye:target:rollRadians:)` / `withRoll` / `rollRadians` + `macRollOf` (extensions in `Director.swift`; `CameraPresets.swift` untouched) |
| Session verbs: `directorTrack` / `directorState` flows; `setDirectorTrack` / `captureDirectorKeyframe` / `playDirectorTrack` / `stopDirectorPlayback` / `scrubDirectorTo` / `resumeDirectorPlayback` / `setDirectorLiveLock` / `directorFrameIndexAt` / `endDirectorPlayback` / `ensureDirectorTicker` (~33 ms) | `ViewerSession.kt:574,578,2526,2544,2559,2575,2585,2601,2614,2630,2633,2639` | `LinkpointBaseDirectorAdapter` (`DirectorSessionAdapter.swift`) |
| Camera spec `x,y,z\|x,y,z\|roll` (format drops trailing ".0") | `cmdline/CmdLine.kt:205-240` | `MacCameraSpec` + `macFormatFloat` |

## §3 Decisions

Core D66.1–D66.24 (landing record): positions GLOBAL; per-keyframe
lock targets; DoF track-level; lock steers rotation only;
persistence per `linkpoint-pose` precedent; recording shell-side; no
new event kind; RLVa gate; AgentUpdate camera centre follows the
playback camera during playback only; script-camera precedence;
uniform Catmull-Rom; pace; focus; lock smoothing; roll; capture
shares the CmdLine `pos|focus|roll` spec; orbit pure core math;
notices plain strings; C-ABI reservation proposed-only; time edit
moves only that keyframe; playback frames mode Flycam; publish stops
playback; duration/time invariant; addKeyframe places at the
keyframe's own time.

macOS decisions (this cycle):

- **D-MD-1 — the Director UI is its own WindowGroup, not a sheet.**
  macOS parameters: a resizable desktop window (`WindowGroup
  "director"`, Ctrl+⌘+D) + a Director menu with a one-line status,
  mirroring the camera window's shape. The iOS sheet is not copied.
- **D-MD-2 — the per-account file is one JSON file per track.**
  `~/Library/Application Support/Linkpoint/Director/<account>/`
  + `<sanitized track name>.director.json`, holding the v1 record
  verbatim (keys `format`, `version`, `name`, `curve`,
  `even_speed`, `smooth_start_end`, `picture_format`, `dof`,
  `isolation`, `keyframes`). The account sanitiser is the camera
  store's (`CameraPresetStore.sanitizedAccount`), so an account maps
  to the same directory name in all stores.
- **D-MD-3 — the window works offline, honestly.** Track editing +
  file persistence + the scrub preview (pure-Swift sampler) work
  with no session; capture, playback, and the live lock stay
  disabled until a session is attached. The window never pretends
  to play against a session that does not exist.
- **D-MD-4 — capture needs the live camera; offline adds use the
  preview camera.** The Capture button calls the session verb; the
  "Add preview keyframe" button captures Rear View at the origin
  and is labelled as a preview.
- **D-MD-5 — Escape cancels an edit first, else stops playback.**
  The keyframe editor's Esc cancels the draft; with no edit open,
  Esc stops playback (the machine returns to the pre-play view).
  Return applies a typed edit.
- **D-MD-6 — lock targets are UUID text until the in-world picker
  lands.** The editor takes kind / joint / UUID; a malformed UUID
  is refused, never invented. The session maps an attachment click
  to the wearer — the shell never looks a name up.
- **D-MD-7 — the joint rest offset is NOT mirrored.** Core
  `DirectorLockTarget.jointWorldOffset` needs the skeleton table;
  no skeleton table exists in this shell, and the session's lock
  resolver owns it.
- **D-MD-8 — no C-ABI surface.** D66.19's `lp_director_*`
  reservation is proposed-only; the adapter goes through the
  framework directly, like the camera adapter. The adapter's
  conversions fail closed (a lock / isolation id that does not
  parse fails the whole track, never invents a zero id).
- **D-MD-9 — the recorder arms the seam, nothing more.** fps
  (24/25/30/60) + armed state + the frame index from the core's
  frame clock. No frames are captured until the world view exists;
  the encoder is ffmpeg, user-supplied, never shipped; Apple
  platform capture (ReplayKit / ScreenCaptureKit) is unpinned
  until the world view exists.
- **D-MD-10 — undo is 100 whole-track snapshots.** Linear history:
  a new edit after an undo drops the redo stack.

## §4 Format bars + rule of thirds (shell geometry)

The core stores the aspect (D66.3's "bar geometry is the shell's").
`MacDirectorFormatBars.pictureRect(in:format:)` is the largest rect
of the format's aspect inside the viewport, centered;
`barRects(in:format:)` are the four letterbox/pillarbox bars around
it (zero-size where the picture touches the edge);
`thirdsLines(in:)` are the two vertical / two horizontal lines at
1/3 and 2/3 of the PICTURE (not the viewport — the bars are outside
the picture). The Director window's preview draws the same geometry
the world view will draw once it exists. Worked goldens (vectors
J1–J8): 16:9 in 640×360 fills it (bars zero); 9:16 gives a 202.5-wide
picture at x 218.75 (side bars 218.75); 2.39:1 gives height
640/2.39 ≈ 267.78 with top/bottom bars ≈ 46.11; thirds at 1/3, 2/3.

## §5 Recorder seam (D66.6)

The shell owns recording, the core owns the frame clock
(`MacDirectorFrameClock.frameIndexAt` / `presentationTimeMs`: the
film keeps real time — a late frame is repeated, never skipped).
`MacDirectorRecorderSeam` owns the fps, the armed state, and the
frame index the encoder stamps (`frameIndexAt(nowMs:)` — -1 when
nothing is playing). Recording is local capture only.

## §6 macOS parameters

- Window: own resizable `WindowGroup` (780×720 default), Director
  menu (Ctrl+⌘+D), status line in the menu (track name + playback
  state + connected or not).
- Input: mouse + keyboard first — Tab order, Return applies, Esc
  cancels/stops. No touch targets, no safe areas, no sheets for the
  main window.
- Files: per-account Application Support container (no new sandbox
  entitlement, no security-scoped bookmark); no secrets in the
  track files (camera paths only), nothing in the Keychain.
- FoV slider 30°–120° (the core's MIN/MAX_FOV_RADIANS), not the
  floater's 10°–120° range.

## §7 Test vectors

`hidden_files/test-vectors/cycle33-macos-director-vectors.py` —
**142/142 checks pass**: Part A sampler goldens (canonical
(5, 11.25, 0), straight (5, 10, 0), clamp, FoV lerp, focus default
10 m, lens 5 m, lock focus, lock-gone fallback); Part B pace
(total stretch 9→18, even speed, keyframe-time clamp + tail,
segment-duration tail, addKeyframe order + D66.24, delete-first
re-zero); Part C validation (every rule) + Swift source pins;
Part D persistence round-trip + corrupt fail-safe (wrong format /
version / malformed keyframe / unknown curve / invalid track /
malformed lock / unknown picture format; unknown keys ignored);
Part E frame clock (0/33→0, 34→1, 100→3, 1000→30, presentation
33); Part F playback machine (delay holds first view then plays,
stop-hold→resume→end-hold→idle, loop restarts with delay per loop,
escape returns pre-play view, teleport ends playback, scrub idle /
playing / clamp, play requires a valid track, gate denial at start
and per tick, live lock steers the idle camera, frame index -1
when idle, reset clears everything); Part G lock smoothing (0.1052
at 60 fps); Part H orbit (fromCameraState round-trip, dolly clamp,
elevation clamp); Part I roll (lookAt round-trip π/4, roll 0
reproduces plain lookAt, withRoll π/3, forward unchanged, CmdLine
spec share `1,2,3|4,5,6|0.25`); Part J format bars + thirds, undo
stack (100-step cap, redo, new-edit-drops-redo), camera-spec
format/parse.

Balance + pbxproj:
`hidden_files/test-vectors/cycle33-macos-check.py` — 57 Swift
files, 0 errors; 136/136 unique ids, 0 duplicated, 0 dangling, 0
unreferenced; 114 Sources entries == files on disk.

Local OpenSim answering (HTTP 404 = grid listening).

Two fixes during the run, both in the vectors script, not faked:
the loop vectors first used a 0 ms start delay while expecting the
2 s second-loop delay (the machine was right — the sequence was
wrong; aligned to the core test's no-stop track + default 2 s
delay), and the undo J12 check first asserted the redo stack was
empty after a redo had already emptied it (rewritten as
undo → push-new → redo empty).

## §8 Open items

- O-MD-1 — First Xcode build (framework module name + every
  `LinkpointBase.` export spelling in `DirectorSessionAdapter.swift`,
  incl. the nested `DirectorLockTargetKind` type name, the nullable-
  Float → NSNumber bridging, and the `DirectorTrack` / `DirectorKeyframe`
  constructor shapes). The adapter is written, not compiled.
- O-MD-2 — No live leg claimed (no live `ViewerSession` in the
  shell yet): playback, capture, scrub, live lock, and the recorder
  frame index are unproven against the local OpenSim.
- O-MD-3 — In-world path drawing + free-camera / photo-window
  integration wait on the world view (M3).
- O-MD-4 — Lock-target picking by UUID text until the in-world
  picker lands (the session maps attachment clicks to wearers).
- O-MD-5 — The joint rest offset is session-owned (D-MD-7); the
  shell cannot resolve a lock target offline.
- O-MD-6 — Recorder capture route (ReplayKit vs ScreenCaptureKit)
  unpinned until the world view exists; no encoder in this shell.
- O-MD-7 — Director notices not yet in the U-63 i18n table (core
  honest limit, carried over).
- O-MD-8 — Catmull-Rom tangent weighting by segment duration
  unverified (G-U66-5, core honest limit, carried over); the
  uniform form is the pinned default.
- O-MD-9 — Script-camera precedence is a core decision, not a
  viewer-pinned fact (core honest limit, carried over).
- O-MD-10 — No Settings pane for the Director yet (the window is
  the whole UI this cycle); the camera pane precedent is the shape
  when one is wanted.
- O-MD-11 — `macFormatFloat` vs Kotlin `Float.toString` can differ
  in scientific notation for extreme magnitudes; vectors use
  ordinary magnitudes only.

Apple-side status UNVERIFIED-ON-APPLE.
