# Photo studio: poser + photo tools — macOS shell side (U-53, design §14)

Mirror cycle 53 — the U-53 shell-side piece in macOS parameters.
The core half landed in linkpoint-base Nov 30, 2026 (remote main
`64bf57bc`; suite 955→986, +31: 20 `PoserTest` + 6 `PhotoToolsTest`
+ 5 `PoserSessionTest`; live legs A+C green vs the local
OpenSim). This doc pins the macOS shell against remote base main
`f251ca87` (`src/commonMain/kotlin/app/linkpoint/core/scene/Poser.kt`,
29,130 bytes, blob `e5fb34e0`, and `PhotoTools.kt`, 7,599 bytes,
blob `e441724b` — both verified present via the GitHub API; the
local base-seed is READ-ONLY for this cycle and was not touched).

## 1. What U-53 is (design §14)

Firestorm's photo studio, re-implemented for the base in Kotlin:
pose the avatar bone-by-bone (incl. fingers), save poses; depth
of field, lens flare, vignette, motion blur, black & white, and
shadow distance decoupled from draw distance. The poser is a
shell-side bone manipulation over the AV-2 skeleton + U-30
rigging; the photo tools are Filament post-processing. It
extends U-13 (AnimationPlayer) and U-30 (rigging).

Firestorm is the reference (Apple loop session 293, full read of
`fsposeranimator.h` / `fsposingmotion.h` / `fsjointpose.h` /
`fsposestate.h` / `fspose.h/.cpp` @ `4c731f55`, 2,094 lines, refs
saved in the Apple goal's `hidden_files/refs/`): the poser poses
an avatar bone-by-bone on top of whatever animation is already
playing. The base has no additive-motion concept, so the poser
here is NOT a motion fed to the player — it is an override map
applied to the player's output, at the pose-map level
(`Poser.posedPose` over `AnimationPlayer.pose()`), so
rigged-attachment skinning follows a posed avatar with no
further plumbing and the U-31 bounds verbs read the posed map.

## 2. Decided pins (D-PS-1 … D-PS-10)

- **D-PS-1 (133 bones + 26 volumes, the core table verbatim):**
  the picker lists `AvatarSkeleton.BONE_TABLE` (133 bones, incl.
  all 30 finger bones) plus the 26 collision volumes — names,
  parents and groups only, copied verbatim into
  `Poser.swift`. Rest poses, aliases and pivots stay in the
  core; a second copy would drift. The vectors script checks
  this table name-for-name against the live core file.
- **D-PS-2 (delta model, Firestorm's):** a pose is a delta on
  top of the live joint — target rotation = delta * base,
  target position = delta + base, target scale = delta +
  baseScale. The delta is stored, never the absolute target,
  so a pose survives the underlying animation changing
  underneath it. The shell's rotation steppers describe the
  delta in the viewer's maya XYZ Euler order (`qz * qy * qx`
  in the standard product — `mayaQuatXyz`, SkinningBounds.kt:196;
  audit (90°, 90°, 0°) → (0.5, 0.5, -0.5, 0.5)).
- **D-PS-3 (interpolation is the core's):** posed joints
  approach their targets exponentially, τ = 0.25 s, snap when
  the residual is below 1e-6 (`Poser.INTERPOLATION_TIME` /
  `CLOSE_ENOUGH`, Poser.kt:575/578). The shell never
  interpolates — it hands the core a delta and the core's
  `posedPose` does the rest.
- **D-PS-4 (mirror reflects x and z):** `mirrorJointTo`
  reflects the source's target rotation (its x and z
  quaternion components negated, exactly
  `FSJointState::reflectRotation`) and stores on the target
  the delta that reproduces it against the target's base
  (Poser.kt:278-287). Clone copies the target rotation
  unchanged; swap exchanges two joints' target rotations.
  All three are core verbs; the shell passes two joint names.
- **D-PS-5 (undo is whole-map snapshots, bounded to 64;
  T-pose clears undo):** the core keeps whole-map snapshots,
  not Firestorm's per-joint deque — simpler, and the shell's
  undo button does not need per-joint granularity
  (`Poser.MAX_UNDO` = 64, Poser.kt:581). T-pose
  (`poserToRest`) poses every bone at its rest rotation,
  rotations only, collision volumes untouched, and clears the
  undo queue — a T-pose is a fresh start, not an edit.
- **D-PS-6 (pose save is the core's LLSD-XML string, stored
  verbatim):** `ViewerSession.savePose()` returns an LLSD-XML
  string in the `linkpoint-pose` v1 record form (format /
  version 1 / delta_save / joints / motion_states); the shell
  writes that string atomically to
  `~/Library/Application Support/Linkpoint/Poses/<account>/`
  and loads it back through `ViewerSession.loadPose(xml:)`.
  A record without a `version` loads as a legacy absolute
  pose (Firestorm's pre-format-4 rule); unknown joint names
  are skipped, not failed; a wrong format, unknown version or
  malformed entry fails the whole load and applies nothing.
  Joints with no override are absent from the record; the
  record holds only the user's novel work (a delta-save,
  always). There is NO Swift LLSD writer anywhere in the
  shell — the one-format-owner rule (the cycle-52 AO
  precedent).
- **D-PS-7 (nothing auto-applied on login):** unlike AO, no
  pose is applied when the account changes. A pose file is
  loaded only when the user asks for it in the pane, because
  applying a pose moves their avatar. The photo setup IS
  pushed on login (it changes no avatar).
- **D-PS-8 (scale is saved, not rendered):** a scale override
  is stored and saved (Firestorm saves it; dropping it would
  corrupt a round-trip), but it does not change the rendered
  pose — the core `JointPose` has no scale channel. The pane
  says so next to the scale steppers; it never hides it.
- **D-PS-9 (one format owner):** the core owns the pose
  record's serial form; the shell owns the file (name,
  account folder, atomic write). Presets are NOT files: they
  live in the core session store (`savePoserPreset` /
  `loadPoserPreset`) and die with the session.
- **D-PS-10 (photo settings: null = shell default):** every
  field of the core model is nullable; null means "not
  overridden — the shell leaves its own default alone", and
  the pane never invents a Filament default. Motion blur has
  NO Filament 1.81.0 built-in (survey F293.3) — the pane
  carries the setting so the shell can implement it with a
  custom post-process material, default off, and says the
  effect is not applied until that material lands. Shadow
  distance is decoupled from draw distance (survey F293.4):
  `shadowFar` plus the three cascade splits, independent of
  the camera far plane.

## 3. The core surface (all pins read at base `f251ca87`)

`scene/Poser.kt` (blob `e5fb34e0`):

- `Poser` — one live `PoserSession` per subject (`session` /
  `sessionOrNull` / `remove` / `clear` / `subjects`).
- `JointOverride` — rotation delta (default identity),
  position delta (null = no change), scale delta (null = no
  change), zero-base flag; `isIdentity`.
- `MotionState` — motion id, last-update time, capture order,
  in-layer order, joint numbers animated.
- `PoserSession` — the override map, the interpolation state
  (`current` + `lastTime`), the undo/redo stacks, the captured
  motion states; `pushUndo` / `undo` / `redo` / `clearUndo` /
  `clearAll`.
- `setJointRotation` / `setJointPosition` / `setJointScale`
  (false on an unknown joint name), `clearJoint`,
  `clearJoints`, `mirrorJointTo` (:278), `cloneJointTo`
  (:289), `swapJoints` (:299), `toRest` (:349),
  `posedPose` (:373), `captureMotionStates` (:438),
  `savePose` (:467), `loadPose` (:505).
- Constants: `INTERPOLATION_TIME` 0.25 (:575),
  `CLOSE_ENOUGH` 1e-6 (:578), `MAX_UNDO` 64 (:581),
  `POSE_FORMAT` "linkpoint-pose" (:584), `POSE_VERSION` 1
  (:587); `restRotation` (:590) / `restPosition` (:599) /
  `restScale` (:608).

`scene/PhotoTools.kt` (blob `e441724b`):

- `DepthOfFieldSettings` (:43) — enabled, focusDistance
  (>= 0), cocScale (>= 0), maxApertureDiameter (> 0),
  ringCount (> 0), maxCoc (>= 0).
- `LensFlareSettings` (:66) — enabled, starburst,
  ghostCount (>= 0), ghostSpacing (>= 0), haloThickness
  (>= 0), haloRadius (>= 0), haloThreshold (in [0, 1]),
  chromaticAberration (>= 0).
- `VignetteSettings` (:94) — enabled, midPoint (in [0, 1]),
  roundness (in [-1, 1]), feather (in [0, 1]), color (linear RGB).
- `BlackAndWhiteSettings` (:113) — enabled.
- `MotionBlurSettings` (:122) — enabled, strength (in [0, 1]).
- `ShadowDistanceSettings` (:138) — shadowFar (> 0),
  cascadeSplitPositions (exactly 3, ascending, in (0, 1)).
- `PhotoSettings` (:155) — one value per effect;
  `PhotoSettings.DEFAULT` (:165) is everything off / unset.

`ViewerSession.kt` (the session surface the adapter calls):

- `poser: Poser` (:442); `photoSettings: StateFlow<PhotoSettings>`
  (:445-446); `selfId: Uuid?` (:719) — the subject id every
  poser verb needs (the Kotlin default `subjectId = agentId`
  does NOT cross into Swift, so the adapter passes `selfId`
  explicitly and no-ops while it is nil).
- `posedPose(subjectId:now:)` (:2922) — the renderer seam;
  the adapter never calls it, the world view samples it when
  it lands. `startPosing` (:2928), `stopPosing` (:2933),
  `isPosing` (:2938), `setPoserJointRotation` (:2941),
  `setPoserJointPosition` (:2945), `setPoserJointScale`
  (:2949), `clearPoserJoint` (:2953), `clearPoserJoints`
  (:2957), `mirrorPoserJointTo` (:2960),
  `clonePoserJointTo` (:2964), `swapPoserJoints` (:2968),
  `undoPoserChange` (:2972), `redoPoserChange` (:2976),
  `poserToRest` (:2980), `capturePoseMotionStates` (:2984),
  `poseMotionStates` (:2988), `savePose` (:2996 — returns
  the LLSD-XML `String`), `loadPose` (:3006 — returns
  `Bool`), `startPoseAnimations` (:3018),
  `setLegacyPoseAnimation` (:3032),
  `legacyPoseAnimation()` (:3042), `savePoserPreset`
  (:3045), `loadPoserPreset` (:3051), `deletePoserPreset`
  (:3057), `poserPresets()` (:3060), `setPhotoSettings`
  (:3063), `updatePhotoSettings` (:3068).

Wire: NONE — the poser sends only ordinary AgentAnimation
START/STOP (the legacy pose animation path, plus a loaded
pose's captured motion states, both batched through the
session's own send).

## 4. macOS parameters

The poser + photo tools are two panes of the app's Settings
window (opened from the menu bar, ⌘,) — the sixteenth and
seventeenth panes, after Animation Override. Mouse + keyboard
first: Tab moves through the controls, the pickers take arrow
keys, Return commits a picked bone or pose, Escape closes the
Settings window. Undo is ⌘Z, redo is ⇧⌘Z, T-pose is a button
(no shortcut — ⌘T is taken by the window's tab bar). The bone
picker groups the 133 bones by the core's group field (Torso,
Spine, Arms, Legs, Hand, Limb, Face, Eyes, Ears, Nose, Mouth,
Lips, Groin, Tail, Wing, Extra) plus a Collision volumes
section; rotation / position / scale are precise numeric
steppers (0.5° / 0.01 m / 0.01 steps). No touch targets, no
safe areas, no sheets — a resizable desktop window pane, like
the rest of the app's settings. The iOS app has no menu bar
and no Settings window; its poser UI is a sheet instead, and
this pane does not copy it.

## 5. What the shell files hold

- `Linkpoint/Poser.swift` (new, pure Swift, no framework
  import) — `MacQuat` / `MacVec3` (the core's `Quat` / `Vec3`,
  transliterated, incl. the maya XYZ Euler order and the
  (90, 90, 0) audit vector), `MacJointOverride`, the bone
  table (`MacBone` / `MacCollisionVolume` / `MacSkeleton` —
  133 + 26, verbatim), and the per-account pose-file layout
  (`MacPoseFile` — sanitised account directory, sanitised
  file names, `.pose` extension, pose-name listing).
- `Linkpoint/PoserSessionAdapter.swift` (new, `import
  LinkpointBase`) — `MacPoserSessionAdapter`: `attach` /
  `detach` / `resetOnDisconnected` (the Area Search attach
  pattern), `setAccount` + `applyPhotoSettings` (the LOD push
  seam — guarded, so a no-change push is a no-op), the poser
  verbs, the photo-settings conversion (every field explicit
  — Kotlin defaults do not cross into Swift), and pose-file
  persistence (`savePoseFile` / `loadPoseFile` via the core's
  `savePose()` / `loadPose(xml:)` — no Swift LLSD writer).
  The FIRST XCODE BUILD banner pins every export spelling.
- `Linkpoint/PoserSettings.swift` (new) —
  `MacPoserSettings` (picked pose, picked bone, legacy pose
  id, per-account UserDefaults — the AO precedent) +
  `PoserSettingsStore` + `PoserSettingsView` — the minimal
  bone picker + steppers: posing toggle, joint picker,
  rotation / position / scale steppers, zero-base toggle,
  mirror / copy / swap, undo / redo / T-pose / clear-all,
  pose files, presets, legacy pose animation. Keyboard-first.
- `Linkpoint/PhotoToolsSettings.swift` (new) —
  `MacPhotoSettings` (flat mirror of `PhotoSettings`, with
  the core's range rules as `isValid`) +
  `MacPhotoSettingsStore` (per-account UserDefaults) +
  `PhotoToolsSettingsView` — DoF / lens flare / vignette /
  black & white / motion blur / shadow distance, each with an
  enable toggle and precise steppers; unset fields read
  "unset", never a zero.
- `LinkpointApp.swift` — app-level `poserStore` +
  `poserAdapter` + `photoStore`, the login onChange
  (`setAccount` + `applyPhotoSettings` — no pose
  auto-apply), and the POSER + PHOTO TOOLS tabs in the
  Settings window after Animation Override.
- `Linkpoint.xcodeproj/project.pbxproj` — the four new files
  (build-file ids `…97` / `…99` / `…9B` / `…9D`, file-ref ids
  `…98` / `…9A` / `…9C` / `…9E`).

## 6. What remains

- O-PS-1 (first Xcode build): module name, the twenty-two
  session verbs, the six photo data-class constructors,
  `Quat` / `Vec3` constructor labels, `Poser` companion
  constants, `Uuid.companion.fromString`, the `NSNumber?`
  bridging for nullable Kotlin primitives, the `Set<String>`
  / `List<MotionState>` bridging.
- O-PS-2 (live session attach): the session cycle calls
  `poserAdapter.attach(session:)` then `applyPhotoSettings`.
- O-PS-3 (no override read-out): the core exposes no
  per-joint override getter — the pane shows the delta it
  set. A core read-out (`poser.overrides` surfaced on the
  session) would let the pane show the live pose; until then
  the posed avatar is the truth.
- O-PS-4 (Filament application): the world view samples
  `posedPose` and applies `photoSettings` to its
  post-processing — DoF / flare / vignette / B&W / shadowFar
  on the Metal path, motion blur behind a custom
  post-process material (not yet written).
- O-PS-5 (3D gimbal editor / floater): the bone picker +
  steppers are the minimal UI; a manipulator in the world
  view is follow-up.
- O-PS-6 (BVH export): the core carries the `zeroBase` flag
  so the BVH zero-base intent round-trips; the exporter
  itself is a follow-up (survey O293.5).
- O-PS-7 (orbit camera): overlaps U-61/U-66, not this chunk
  (survey O293.3). The snapshot/readback seam for taking the
  photo itself is shell-side follow-up.
