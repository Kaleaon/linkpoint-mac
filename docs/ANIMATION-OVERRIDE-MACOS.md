# Built-in multi-track Animation Override — macOS shell side (U-52, design §14)

Mirror cycle 52 — the U-52 shell-side piece in macOS parameters.
The core half landed in linkpoint-base Nov 30, 2026 (remote main
`33a45459`; suite 905→955, +50: 44 `AnimationOverrideTest` + 6
`AnimationOverrideSessionTest`; live legs A+C green vs the local
OpenSim). This doc pins the macOS shell against remote base main
`f251ca87` (`src/commonMain/kotlin/app/linkpoint/core/scene/AnimationOverride.kt`,
66,013 bytes, blob `d2fe9000` — verified present via the GitHub API;
the local base-seed is READ-ONLY for this cycle and was not touched).

## 1. What U-52 is (design §14)

Firestorm's animation override, re-implemented for the base in
Kotlin: an AO set maps each of the 26 avatar animation states
(plus the Always pseudo-state) to the animations that replace the
built-in one, with per-state step cycling and named parallel
tracks. The engine watches the avatar's signaled animation list
(the sim's `AvatarAnimation`) and, for the self avatar, starts
the mapped replacements and stops the system animations they
replace, mirroring Firestorm's `AOEngine::override()`
(fs-aoengine.cpp @ 4c731f55). The base has no per-motion hook:
`ViewerSession` feeds `AnimationPlayer.setAnimations` wholesale
per `AvatarAnimation` signal, so the engine diffs the previous
signaled list against the new one, emits the batched
`AgentAnimation` toggles for the change, and the session feeds
the engine's effective playlist to the player.

## 2. Decided pins (D-AO-1 … D-AO-10)

- **D-AO-1 (26 states, NOT 27):** `Standing` = 0 …
  `AlwaysPlay` = 25 (`AOSTATES_MAX` = 26); the Always state's
  remap id is null and it is never picked up by motion mapping.
  The survey's F292.4/F292.5 wording was corrected against
  aoengine.cpp before the core landed (see §7).
- **D-AO-2 (Always is one step at a time):** `startAlwaysAnimations`
  starts ONE step's animations — the current step — plus each
  track's current animation; the step CYCLES via `cycleAlwaysStep`
  on its timer. Always is a cycling single step plus parallel
  tracks, exactly like a posture state for steps.
- **D-AO-3 (built-in stopped ONLY on enable):** Firestorm does
  NOT send STOP for the overridden built-in in the normal
  `override()` start path. The built-in is stopped (a) on
  enable — `sendAnimationRequest(mLastOverriddenMotion, STOP)`
  (`enable()`:796), the one place the overridden built-in itself
  is stopped; (b) the VARIANTS on enable, because the viewer
  itself started them locally while the AO was off. The cleanup
  loop stops leftover REPLACEMENT animations in other states,
  not built-ins.
- **D-AO-4 (cycle off-by-one, Firestorm-faithful):**
  `getAnimationsForState` / `getAnimationForTrack` increment
  BEFORE returning when cycle is on, so a cycling track's first
  play is index 1, not 0 (`mCurrentAnimation` starts 0); with
  cycle off the first animation always plays.
- **D-AO-5 (random uniform with repeats):** random is a uniform
  pick, repeats allowed. Slipstream deliberately avoids
  repeats; this engine does not.
- **D-AO-6 (TYPE is an overlay):** TYPE never stops the posture
  state's tracks and never becomes the set motion; on a TYPE
  stop the front animation is returned and the previous state's
  timer is reset. TYPE is never recorded as last motion.
- **D-AO-7 (transients pass through):** `SIT_GROUND`,
  `SIT_GROUND_CONSTRAINED`, `PRE_JUMP`, `STANDUP`, `LAND`,
  `MEDIUM_LAND` start their replacements AND the built-in
  starts locally too; on stop the replacements stop and the
  built-in passes through. They are excluded from the cleanup
  list. The ground-sit built-in is never stopped (removing it
  stands the avatar up); `ANIM_AGENT_WALK` is never stopped.
- **D-AO-8 (sit cover-up + smart-sit):** SIT start sends
  `START(SIT_GENERIC)` as cycle-point cover-up plus the
  smart-sit one-shot timer (0.1 s × 10 ticks, ~1 s, calling
  `checkSitCancel`); SIT stop stops `SIT_GENERIC`. The sit
  override is skipped when the set has sit-override off, and
  ground-sit on a prim is skipped.
- **D-AO-9 (one format owner):** the LLSD-XML serial form is the
  core's (`AoSet.toLlsdXml()` / `AoSet.fromLlsdXml()`). The shell
  writes NO Swift LLSD serializer (the D-U65-M1 rule in
  Omnifilter.swift) — the adapter persists by calling the core
  through the framework, and the per-account file holds the
  core's own bytes.
- **D-AO-10 (shell owns the file, core owns the model):** shells
  own the per-account file; the core holds the model + its
  serial form. Same settlement as U-51's blacklist. The macOS
  file is one LLSD-XML file per set under
  `~/Library/Application Support/Linkpoint/AnimationOverride/<account>/`
  (the Macro/TextMode/Camera precedent).

## 3. Core surface wired against (read-only; base-seed untouched)

`AnimationOverride.kt` @ base `f251ca87` (verified via the
GitHub API this cycle — the file, its 66,013 bytes, and its blob
`d2fe9000`):

- `BuiltInAnimations` — the UUID table, verified value-for-value
  against the official viewer's llanimationstates.cpp @ cf586871
  (37 UUIDs + `STAND_VARIANTS` / `WALK_VARIANTS` / `RUN_VARIANTS`
  / `SIT_VARIANTS` / `AGENT_STAND_ANIMS` / `AGENT_WALK_ANIMS` /
  `TRANSIENT` / lazy `CLEANUP_STATES`).
- `AoState` — the 26 states in Firestorm enum order, with
  `remapId`, `displayName`, `alternates`; `byRemapId` (first in
  enum order wins; `SIT_GROUND` normalised to
  `SIT_GROUND_CONSTRAINED`; zero never maps) and `byName`
  (case-insensitive over display name + alternates).
- `AoAnimation` / `AoStep` / `AoTrack` / `AoStateConfig` /
  `AoSet` — the model. `AoSet.toLlsdXml()` /
  `AoSet.fromLlsdXml(xml:)` is the serial form (LLSD-XML v1:
  `version`, `name`, `inventory_id`, `sit_override`, `smart`,
  `mouselook_stand_disable`, `states` keyed by display name).
- `AoInventoryLayout` — the folder-name encodings: set
  `<name>[:SO][:SM][:DM]` (`:**` for the default set); state
  `<name>[:CT<time>][:CY][:RN]`; track `<name>:TR[:CT<time>]
  [:CY][:RN]`; group step `<name>:OR<sortOrder>`. Reading sets
  in place from inventory is follow-up, not this chunk.
- `AoEngine` — `enable()` / `disable()` / `selectSet(set)` /
  `updateAoState(state, config)` / `onSignaled(signaled)` /
  `effectivePlaylist(signaled)` / `cycle(mode)` / `tick(now)` /
  `checkSitCancel()` / `reassertAlways(signaledIds,
  onlyIfMissing)` / `stateForMotion(motion)`; `enabled`,
  `enabledStands`, `inMouselook`, `underWater`,
  `foreignAnimations`, `sittingOnPrim`, `currentSet`,
  `lastMotion`, `lastOverriddenMotion`, `currentState`,
  `signaledIds`, `playing`.
- `ViewerSession` surface (`ViewerSession.kt` @ `f251ca87`):
  `animationOverride: AoEngine` (:430), `aoCurrentState()`
  (:2198), `aoPlaying()` (:2201),
  `setAnimationOverrideEnabled(enabled:)` (:2210),
  `selectAoSet(set:)` (:2215), `updateAoState(state, config:)`
  (:2221), `cycleAoStateNext()` (:2226),
  `cycleAoStatePrevious()` (:2231),
  `reassertAlwaysAnimations()` (:2236), `sendOwnAnimations`
  (one batched AgentAnimation, :2239), `applyOwnAnimations`
  (:2872 — the self-avatar intercept: foreign/on-prim inputs,
  `onSignaled`, then `effectivePlaylist` into the player),
  `animationOverrideTickLoop` (:2906 — 100 ms cadence).

## 4. What this cycle landed (macOS shell)

- `Linkpoint/AnimationOverride.swift` (new, pure Swift, no
  framework import — compiles without it): the 26-state table
  (`MacAoState`, enum order + remap ids + display names +
  alternates + `byRemapId` / `byName`), the 37-UUID built-in
  table (`MacBuiltInAnimations` + variant lists + `TRANSIENT`),
  the `CLEANUP_STATES` set (20 states, a plain static — the
  core's eager-init trap cannot occur here, see the file
  header), the set model (`MacAoAnimation` / `MacAoStep` /
  `MacAoTrack` / `MacAoStateConfig` / `MacAoSet` — pure data,
  runtime cursors live in the core engine), the
  folder-name encodings (`MacAoInventoryLayout` + two-decimal
  `:CT` formatting), the pure cycle-index rules
  (`macAoCycleStepIndex` — the D-AO-4 off-by-one + D-AO-5
  uniform random; `macAoManualNextIndex` /
  `macAoManualPreviousIndex` — manual cycling works with cycle
  off), and the per-account file layout (`MacAoSetFile` —
  directory, sanitised file name, set-name listing, account
  sanitiser shared with the TextMode/Macro stores).
- `Linkpoint/AnimationOverrideSessionAdapter.swift` (new,
  `import LinkpointBase`): `MacAnimationOverrideSessionAdapter`
  — `attach(session:)` / `detach()` / `resetOnDisconnected()`
  (the Area Search attach pattern), `setAccount(_:)` +
  `applySettings(_:)` (the LOD push seam — guarded, so repeated
  calls with the same selection are no-ops; the core's
  `selectSet` stops everything and restarts, so it must never
  run when nothing changed), the verbs (`setEnabled`,
  `selectSet(named:)`, `updateState`, `cycleNext`,
  `cyclePrevious`, `reassertAlways`), the read-out
  (`currentState`, `playing`, `isConnected`, `lastError`),
  and persistence (`loadSet` / `saveSet` via the core's
  `AoSet.fromLlsdXml` / `toLlsdXml` — D-AO-9, no Swift LLSD
  writer). The FIRST XCODE BUILD banner pins every export
  spelling to confirm (module name, the eight session verbs,
  the five data-class constructors, `AoState` case spellings,
  the `AoSet` companion, `Uuid.companion.fromString`, the
  `Map`/`Set` bridging).
- `Linkpoint/AnimationOverrideSettings.swift` (new):
  `MacAnimationOverrideSettings` (enabled + selected set
  name, per-account UserDefaults — the Animesh precedent: two
  plain values with no core file format of their own) +
  `AnimationOverrideSettingsStore` (`init` / `setAccount` /
  `update` / `resetToViewerDefaults`, the TextMode store
  shape) + `AnimationOverrideSettingsView` — the minimal set
  picker in the Settings window: enable toggle, set picker,
  Previous/Next stand buttons, current-state + playing
  read-out. Keyboard-first (Tab order, picker arrow keys,
  Return commits, Escape closes — standard macOS); the toggle
  and picker persist without a session and apply on connect
  (the LOD precedent); the Cycle buttons are live verbs and
  stay disabled until a session exists.
- `LinkpointApp.swift`: app-level `aoStore` + `aoAdapter`
  (the glow-store precedent), the login onChange calls
  `aoStore.setAccount` / `aoAdapter.setAccount` /
  `aoAdapter.applySettings(aoStore.settings)` (same closure —
  the core never serves the old account's set to the new
  login), and the ANIMATION OVERRIDE tab in the Settings
  window after the Glow tab (the fifteenth pane).
- `Linkpoint.xcodeproj/project.pbxproj`: the three new files
  (build-file ids `…91` / `…93` / `…95`, file-ref ids `…92` /
  `…94` / `…96` — the shared counter after LitMaterial's
  `…8F` / `…90`).
- This doc + `docs/MIRROR-CYCLE-52.md` + the README cycle-52 entry.

## 5. macOS parameters honoured (translation, not a copy of iOS)

- Mouse + keyboard input (Tab order, picker arrow keys,
  Return/Escape — no touch targets, no safe areas, no sheets).
- Multi-window resizable desktop UI: the picker is a pane of
  the menu-bar Settings window (⌘,), not a sheet or a
  Preferences screen — iOS has no menu bar and no Settings
  window, so there is no iOS pane to copy from.
- Per-account files under the app's Application Support
  container (the Macro/TextMode/Camera precedent — created by
  the app itself, no new sandbox entitlement, no
  security-scoped bookmark).
- The adapter's `applySettings` guard exists because the
  macOS pane can re-push a selection on every login change
  and every onAppear — the core's `selectSet` restarts
  everything, so a no-change push must be a no-op.

## 6. Verification

Vectors `hidden_files/cycle52-macos-ao-vectors.py` in the
Apple goal — 10 groups (T1–T10), all run against the
mac-seed tree only (no base-seed writes, no Android/iOS
reads): the 26-state table (enum order, remap ids, display
names, alternates, `byRemapId` first-wins + SIT_GROUND
normalisation + zero-never-maps, `byName` case-insensitive);
the 37-UUID table (value-for-value against the core file
fetched from remote base main `f251ca87`); the Always
one-step rule; the cycle off-by-one (first play is step 1);
uniform random with repeats; enable-only built-in stop
(the word `STOP` appears in the adapter only in the
enable-path comment — no Swift-side stop emission);
serial-form round-trip (the core's LLSD-XML writer
transliterated in Python: version/name/flags/states keys,
`<boolean>1/0</boolean>`, `<real>`, `<uuid>`, map/array
shapes, unknown-key tolerance, missing-key defaults);
folder-name encodings (`:SO`/`:SM`/`:DM`, `:CT` two-decimal,
`:TR`, `:OR`); per-account isolation (sanitised account
directory, disjoint set lists); the pbxproj referential
validation (ids resolve, disk == project, 91 Swift files);
Swift balance with the proper mode-stack scanner over every
Swift file; the spec doc + README + cycle record; the OpenSim
liveness probe (HTTP 404 = grid listening). No live leg — no
live `ViewerSession` in the shell yet; the core's own
LIVE-LEG-OK covers the verbs. No Xcode compile here — Apple
proof pending.

## 7. Survey corrections carried (not re-litigated)

Apple session 292 / Firestorm aoengine.cpp @ 4c731f55: 26
states, NOT 27; Always steps cycle ONE step at a time via
`cycleAlwaysStep` (NOT all together); the built-in is stopped
ONLY on enable (never on the normal override start path);
cycle off-by-one reproduced (first play is step 1); random
uniform with repeats (Slipstream no-repeat NOT copied); hook
at motion start/stop for the SELF avatar only. Finding:
`CLEANUP_STATES` was built eagerly and read nulls from the
circular `AoState`↔`BuiltInAnimations` init — fixed lazy in
the core (pinned by the echo-interleaved state-change test);
the Swift mirror is a plain static, so the trap cannot occur
here. Honest limits (the core's own): the scripted session
test proves wire + engine state, not the player's
loaded-playing set; sim `AvatarAnimation` echo unproven live
in this sandbox; AO richness proof is Joe on a real grid + a
second viewer.

## 8. Open items (O-AO-1 …)

- **O-AO-1 (first Xcode build):** confirm the module name
  (`LinkpointBase` vs `linkpoint_base`), the eight session
  verbs, the five data-class constructors, `AoState` case
  spellings, the `AoSet` companion shape, `Uuid.companion.fromString`,
  and the `Map`/`Set` bridging (the adapter banner lists them
  all in one place).
- **O-AO-2 (live session attach):** the session cycle must call
  `aoAdapter.attach(session:)` then
  `aoAdapter.applySettings(aoStore.settings)` when a
  `ViewerSession` exists; until then the pane persists only.
- **O-AO-3 (editor / floater):** the full set editor + floater
  (state rows, step/track editing, set picker with create /
  clone / delete) — this pane is the minimal picker only.
- **O-AO-4 (ZHAO-II notecard import):** no notecard reader in
  the base; the import is a shell-side follow-up.
- **O-AO-5 (Firestorm sets in place):** reading sets from the
  `#Firestorm` → `#AO` inventory layout needs inventory
  traversal + link resolution; the constants are pinned
  (`MacAoInventoryLayout`), the reader is follow-up.
- **O-AO-6 (underwater transitions):** the core has no
  below-water signal yet (`mTransitionId`); swim states are
  reachable only when `AoEngine.underWater` is set by a caller
  that can compute it (region water height vs agent position).
- **O-AO-7 (sex-based remap):** the core performs NO sex-based
  remap and never starts the stand/walk/run/sit variants
  locally (U-13 plays the signaled list verbatim); the variant
  UUID lists are exposed as data for a remapping shell.
