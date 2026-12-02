# Mirror cycle 53 — macOS U-53 Photo studio shell side (Dec 1, 2026)

Mirror target: **U-53 Photo studio — poser + photo tools (design
§14)** — core LANDED in linkpoint-base Nov 30 (remote main
`64bf57bc`; suite 955→986, +31: 20 `PoserTest` + 6 `PhotoToolsTest`
+ 5 `PoserSessionTest`; live legs A+C green vs local OpenSim).
Verified present on current remote base main `f251ca87`:
`src/commonMain/kotlin/app/linkpoint/core/scene/Poser.kt`
(29,130 bytes, blob `e5fb34e0` — fetched live via the GitHub API
this cycle) and `PhotoTools.kt` (7,599 bytes, blob `e441724b` —
fetched live via the GitHub API this cycle); the local base-seed
is READ-ONLY and was not touched, no WORK-QUEUE claim. Remote
heads at cycle start (verified fresh via the GitHub API):
base `f251ca87`, Android `8a01681ab`, pc `d2bd16a8`, Apple
`f795623c7`, mac `6b198cec`, linux `5439f28b` (re-read fresh
~23:52 CST by the Apple loop's session 417 gate re-verification,
unchanged since the cycle-52 close). U-67 NOT landed; it stays
in flight in base (Session 2 flag blocks base-seed ops).

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`f4b22b7ac970378d5738d8dd553c22269261fa77`** (local
  `3e71a97`, tree `7a671a3e3c0a567f0d06d772ef745c38d9cb6aee` ==
  remote, parent `6b198cec` re-read fresh immediately before
  pushing), message "Mirror cycle 53: U-53 Photo studio
  (macOS shell)".
- This record (`docs/MIRROR-CYCLE-53.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45, 50,
  51 and 52.
- Lock: shared Apple STATE.md session 417 carries a completion
  line (~23:55 CST) — no loop session in flight. Session 415
  complete ~23:14 CST. Shared STATE.md gets a small delimited
  macOS cycle-53 entry appended (this file is the record, per
  the brief).
- Remote head re-read fresh at cycle start: mac `6b198cec`
  (tree `dc00e9c3ebe08b38f027e88f1bd009aae4a89b93` == local HEAD
  tree — no sync commit needed; the chain starts on the current
  remote head). Local HEAD `ea4bddb` ("Mirror cycle 52: record")
  is the same tree under its local SHA — the API push recreates
  commits, so trees were compared, not SHAs.
- Disk: 52 GB free at start, BELOW the 55 GB floor — no
  downloads, source-only (API + local reads).

## What landed (10 files)

- `Linkpoint/Poser.swift` (new, pure Swift, no framework
  import) — `MacQuat` / `MacVec3` (the core's `Quat` / `Vec3`,
  transliterated, incl. the maya XYZ Euler order `qz * qy *
  qx` and the (90, 90, 0) → (0.5, 0.5, -0.5, 0.5) audit
  vector), `MacJointOverride`, the bone table (`MacBone` /
  `MacCollisionVolume` / `MacSkeleton` — 133 bones incl. all 30
  finger bones + 26 collision volumes, verbatim from the
  core's `AvatarSkeleton` table), and the per-account pose-file
  layout (`MacPoseFile` — sanitised account directory,
  sanitised file names, `.pose` extension, pose-name listing).
- `Linkpoint/PoserSessionAdapter.swift` (new, `import
  LinkpointBase`) — `MacPoserSessionAdapter`: `attach` /
  `detach` / `resetOnDisconnected` (the Area Search attach
  pattern), `setAccount` + `applyPhotoSettings` (the LOD push
  seam — guarded, so a no-change push is a no-op), the poser
  verbs (start/stop, per-joint rotation/position/scale,
  clear, mirror/clone/swap, undo/redo, T-pose, capture motion
  states, start pose animations, legacy pose animation,
  presets), the read-out (`isPosing`,
  `legacyPoseAnimationId`, `presetNames`, `motionStateCount`),
  and pose-file persistence (`savePoseFile` / `loadPoseFile`
  via the core's `savePose()` / `loadPose(xml:)` — no Swift
  LLSD writer, the one-format-owner rule). The FIRST XCODE
  BUILD banner pins every export spelling to confirm.
- `Linkpoint/PoserSettings.swift` (new) —
  `MacPoserSettings` (picked pose, picked bone, legacy pose
  id, per-account UserDefaults — the AO precedent) +
  `PoserSettingsStore` + `PoserSettingsView` — the minimal bone
  picker + steppers: posing toggle, joint picker (grouped),
  rotation / position / scale steppers, zero-base toggle,
  mirror / copy / swap, undo (⌘Z) / redo (⇧⌘Z) / T-pose /
  clear-all, pose files, presets, legacy pose animation.
  Keyboard-first; the toggle and picker persist without a
  session and apply on connect — except poses, which are never
  auto-applied on login (applying a pose moves the avatar).
- `Linkpoint/PhotoToolsSettings.swift` (new) —
  `MacPhotoSettings` (flat mirror of `PhotoSettings`, with the
  core's range rules as `isValid`) + `MacPhotoSettingsStore`
  (per-account UserDefaults) + `PhotoToolsSettingsView` — DoF /
  lens flare / vignette / black & white / motion blur /
  shadow distance, each with an enable toggle and precise
  steppers; unset fields read "unset", never a zero. Motion
  blur says "not applied yet" — Filament has no built-in.
- `LinkpointApp.swift` — app-level `poserStore` +
  `poserAdapter` + `photoStore`, the login onChange
  (`setAccount` + `applyPhotoSettings` — no pose auto-apply),
  and the POSER + PHOTO TOOLS tabs in the Settings window
  after Animation Override (the sixteenth and seventeenth
  panes).
- `Linkpoint.xcodeproj/project.pbxproj` — the four new files
  (build-file ids `…97` / `…99` / `…9B` / `…9D`, file-ref ids
  `…98` / `…9A` / `…9C` / `…9E`).
- `docs/PHOTO-STUDIO-MACOS.md` (new) — the spec: D-PS-1…
  D-PS-10 (133 + 26 verbatim; delta model; interpolation is
  the core's; mirror reflects x and z; whole-map undo bounded
  64 + T-pose clears; pose save is the core's string; nothing
  auto-applied; scale saved not rendered; one format owner;
  null = shell default), the core surface §3 (all pins read at
  base `f251ca87`), O-PS-1…O-PS-7.
- `README.md` — the cycle-53 entry.

## Verification

Vectors `hidden_files/cycle53-macos-poser-vectors.py` (Apple goal)
— **325 passed, 0 failed** (run before the push; first run
321/325 — four harness nits fixed in-session: the picker-groups
regex (names share lines), the degree-sign audit string, the `$0`
splits literal, and the BVH-follow-up file pin. Sources were right
in all four.)
T1 bone table vs the live core file (133 + 26, name/parent/group
in order; 30 finger bones; picker groups cover every core
group); T2 quaternion math (maya XYZ audit vector, Hamilton
product, conjugate/inverse, zero-guard) vs the live core
`Math.kt` / `SkinningBounds.kt`; T3 mirror/clone/swap +
interpolation + undo + T-pose rules vs the live core `Poser.kt`;
T4 pose record form (`linkpoint-pose` v1, delta-save,
legacy-absolute load) + the adapter's save/load seam; T5 photo
settings model field-for-field vs the live core `PhotoTools.kt`
incl. every range rule; T6 per-account isolation; T7 traps (no
Swift LLSD writer, no engine, no Filament, no BVH export, no
orbit camera, base-seed clean, mac-seed diff only this cycle's
files); T8 pbxproj (95 Swift files, ids resolve); T9 Swift
balance with the proper mode-stack scanner over all 95 Swift
files; T10 spec + README + record + app wiring; T11 OpenSim
HTTP 404 = grid listening. No live leg — no live
`ViewerSession` in the shell yet; the core's own LIVE-LEG-OK
covers the verbs. No Xcode compile here — Apple proof pending.

## What remains

- First Xcode build (O-PS-1): module name, the twenty-two
  session verbs, the six photo data-class constructors, `Quat` /
  `Vec3` constructor labels, `Poser` companion constants,
  `Uuid.companion.fromString`, the `NSNumber?` bridging for
  nullable Kotlin primitives, the `Set<String>` /
  `List<MotionState>` bridging.
- Live session attach (O-PS-2): the session cycle calls
  `poserAdapter.attach(session:)` then `applyPhotoSettings`.
- No override read-out (O-PS-3): the core exposes no per-joint
  override getter — the pane shows the delta it set.
- Filament application (O-PS-4): the world view samples
  `posedPose` and applies `photoSettings` to its
  post-processing; motion blur needs a custom post-process
  material first.
- 3D gimbal editor / floater (O-PS-5), BVH export (O-PS-6),
  orbit camera (O-PS-7) — all follow-up, all recorded in
  `docs/PHOTO-STUDIO-MACOS.md` §6.
