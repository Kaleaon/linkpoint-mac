# Mirror cycle 339 — D261 client-side AO (macOS)

The D261 half of the rest of Android `a60b1d1c`
("feat(viewer): add new UI layout packs and movement
preferences", parent `cea65f1a`; remote Android main now
`d7557524`, a docs-only README commit for release
v2.0.0.106 "Linkpoint 2.0.4", LIVE). Cycle 337 mirrored
its theme data (remote mac `b6b3b394` record); cycle 338
mirrored its movement half (remote mac `29206c3c`);
this cycle takes the AO half only — the client-side
Animation Overrider as LANDED on Android, with its 11
spec deltas (s743 recheck §4). The rest of `a60b1d1c`
(ChatLogStore, SavedAccountProfiles list codec,
shopping tools, QuickPrefsDrawer, login changes,
WorldScreen rework, core ViewerSession changes) is NOT
mirrored here — queued follow-ups for cycles 340+.

## Android source (verified this cycle, not trusted from the brief)

- `core/tools/PresenceAndAo.kt`, blob
  `983ef37b…` (455 lines, 17,013 B) — re-read in full
  from `hidden_files/s743-blob-PresenceAndAo.kt`
  (SHA-verified vs the `d7557524` tree by session 743).
  `AoSlot` ×13, `AoAnimEntry`, `AoSet`, `AoProfile`,
  `AoLocomotionState`, `AoRuntimeState`,
  `ClientAoController.evaluate()`,
  `AoCodec` line records, `NotecardEncoder`.
- `ui/WorldAoDrawer.kt`, blob `23e1cdb2…` (507 lines,
  22,974 B) — re-read in full from
  `hidden_files/s743-blob-WorldAoDrawer.kt`. Drawer
  shape, toolbar chip, set picker, stand-cycle slider
  5–180, shuffle + override-sits, slot chips, "Playing
  now" rows, add-animation picker, inventory "Add to AO"
  dialog.
- `core/tools/PresenceAndAoTest.kt`, blob `314f0950…`
  (178 lines, 5 @Tests) — re-read in full; the
  controller / codec vectors in it are the cross-check
  inputs below.
- `data/Prefs.kt` AoCodec half (lines 593–600 of
  `hidden_files/s743-blob-Prefs.kt`):
  `loadAoProfile` / `saveAoProfile`, key
  `ao_profile_<sanitized-account>`, AoCodec encode /
  decode round-trip.
- `ViewerSession.kt` `sendAnimations` (lines 3611–3614
  of `hidden_files/s743-blob-ViewerSession.kt`):
  `if (updates.isEmpty() || _state != CONNECTED)
  return; circuit?.send(Messages.agentAnimations(...))`.
- `ViewerHost.kt` AO wiring (lines 258–260, 438–439,
  472–483, 1634–1654 of
  `hidden_files/s743-blob-ViewerHost.kt`): `aoProfile` /
  `aoRuntime` flows, load per account on login, save
  on every mutation, `evaluateAoNow()` → 
  `session.sendAnimations(updates)` when CONNECTED.
- Design spec `hidden_files/s509-d261-port-spec.md`
  reference only — the s743 recheck §4 documents the
  11 deltas between the spec and the LANDED surface,
  and this leg mirrors the LANDED surface.

## What landed

- `Linkpoint/MacClientAo.swift` (new): the 13-slot
  model (`MacClientAoSlot` with verbatim labels,
  `fromKey` case-insensitive), `MacClientAoAnimEntry`,
  `MacClientAoSet` (named multi-sets, default
  "Default AO", empty slots, dedup by asset id),
  `MacClientAoProfile` (enabled default OFF),
  `MacClientAoLocomotionState` + `detectSlot()`
  (precedence verbatim), `MacClientAoRuntimeState`,
  `MacClientAoController` (evaluate() returning
  minimal `(assetId, start)` diffs, stand-cycle
  5–600 s codec clamp, shuffle with no-immediate-
  repeat, the RUN→WALK / FLY_UP+FLY_DOWN→FLY-else-
  HOVER / HOVER→FLY / TURN→STAND fallback chain,
  smart-sit yield, clean stop), `MacClientAoCodec`
  (byte-compatible AoCodec line records).
- `Linkpoint/MacClientAoStore.swift` (new):
  `MacClientAoFile` (per-account file under
  `~/Library/Application Support/Linkpoint/ClientAo/<account>/ao_profile.txt`)
  + `MacClientAoStore` (ObservableObject: load on
  account change, save on every mutation, set
  create/delete/select, stand-cycle/shuffle/sits
  options, add/remove animation, reset).
- `Linkpoint/MacClientAoSessionAdapter.swift` (new):
  `MacClientAoSessionAdapter` (attach/detach,
  `evaluate(profile:locomotion:nowMs:forceNextStand:)`,
  `reevaluate(profile:)`, `cycleStandNow(profile:)`,
  live-apply via the proven
  `startAnimation`/`stopAnimation` pair — see
  D-D261-6).
- `Linkpoint/MacClientAoSettings.swift` (new):
  `MacClientAoSettingsView` — the Settings-window
  ANIMATION OVERRIDER pane (master toggle, live
  subtitle, set picker + create/delete, Next Stand +
  shuffle + 5–180 s stepper + override-sits, 13-slot
  picker with assigned rows + inline "Playing now",
  add-by-UUID, runtime read-out, reset).
- `Linkpoint/LinkpointApp.swift`: app-level
  `clientAoStore` + `clientAoAdapter`, login follow
  (`setAccount` on the login change), and the
  "Animation Overrider" Settings tab after "Movement".
- `Linkpoint.xcodeproj/project.pbxproj`: four new
  files (IDs `...14D` / `...14E` / `...14F` /
  `...150`, next after the `...14C` max): PBXBuildFile
  + PBXFileReference + group children + Sources phase.
- This record (`docs/MIRROR-CYCLE-339.md`).

## macOS decisions (D-D261-*)

- D-D261-1: the 13 trunk slots verbatim — FALL and
  TYPING deliberately ABSENT (the trunk never landed
  them, s743 §4.2). A profile file naming FALL /
  TYPING decodes with those lines skipped. This leg
  does NOT add them; that is a design-contract
  follow-up, not a mirror invention.
- D-D261-2: persistence is a per-account FILE, not
  UserDefaults: `~/Library/Application Support/
  Linkpoint/ClientAo/<sanitized-account>/
  ao_profile.txt`, whose bytes ARE the trunk's
  AoCodec line records (identical format to the
  `ao_profile_<sanitized-account>` SharedPreferences
  string). Format mapping pinned: `v=1`,
  `enabled=`, `active=`, `set|id|name|cycle|rand|
  sits`, `anim|setId|SLOT|itemId|assetId|name`;
  escaping verbatim (`\`→`\\`, `|`→`\p`,
  newline→`\n`, CR dropped); decode clamps the cycle
  5–600 s and defaults 30 s; malformed lines are
  skipped, never fatal. A profile file copied from
  Android decodes as-is. New set ids are lowercase
  UUIDs (the trunk's `UUID.randomUUID().toString()`
  shape); ids read from a file are kept verbatim.
  The account directory uses the SAME sanitiser as
  the other stores (`MacAoSetFile.sanitizedAccount`).
  Signed out the store holds the viewer defaults and
  writes nothing (the file-store precedent's rule).
- D-D261-3: the pane is a Settings-window tab
  ("Animation Overrider", after "Movement"): master
  toggle, live subtitle mirroring the trunk drawer's
  `liveSubtitle`, set picker + inline create/delete,
  Next Stand + shuffle + 5–180 s stepper +
  override-sits, 13-slot picker, assigned rows with
  inline "Playing now", add-by-asset-UUID (the
  TextMode pane's UUID-entry precedent — the
  inventory animation picker is follow-up, not
  faked), runtime read-out, reset. Keyboard-first:
  native controls with automatic Tab order; Return
  activates the focused control and Escape closes
  Settings by standard macOS behaviour — no custom
  key handling. Every row is at least 48 pt tall
  (spec S16 / trap T1). The trunk's drawer shape
  (420 dp max width, TopStart anchored,
  `ActiveWorldTool.AO`, toolbar chip "AO · <slot>")
  has no macOS equivalent and is not copied: no
  floatPanel / drag / minimise; the entry point is
  this Settings tab, not a toolbar chip. No menu-bar
  entry in this chunk (the brief's "and/or" — the
  Settings pane is the entry point; a Window-menu
  entry is follow-up).
- D-D261-4: enabled defaults OFF, matching the
  trunk (`AoProfile.enabled = false`), not the s509
  spec's on. A fresh account plays the Linden
  animations until the user opts in.
- D-D261-5: NO `ViewerNotice.Info` and no
  attachment / ZHAO HUD tint — both are NOT done on
  the trunk either (s743 §4.5 / §4.7: Models.kt
  byte-identical, HudRenderer.kt byte-identical).
  Play feedback is inline ("Playing now" in the row,
  live subtitle), same as the trunk. Nothing is
  invented here.
- D-D261-6: live-apply goes through the PROVEN
  per-animation pair, not a new send surface (see
  "Send-surface answer" below). The evaluate() diff
  is at most two toggles, applied as stop-then-start.
- D-D261-7: THIS IS NOT THE U-52 ANIMATION
  OVERRIDE. macOS already has a built-in multi-track
  AO (`AnimationOverride.swift`, the core's
  `AoEngine`, 26 Firestorm states, LLSD-XML sets
  under `AnimationOverride/<account>/`, Settings tab
  "Animation Override"). The D261 client-side AO is
  a SEPARATE overrider: 13 slots, named sets,
  AoCodec line records, folder `ClientAo/`, tab
  "Animation Overrider". Different folders, formats,
  type names (`MacClientAo*` vs `MacAo*`), send
  paths. They share nothing and must not be merged;
  a resident may run either. Both panes say so in
  their footers.

## Send-surface answer

The trunk's batched `ViewerSession.sendAnimations
(updates)` (Android `ViewerSession.kt:3612`) does NOT
exist in linkpoint-base — 0 hits in the remote base
`ViewerSession.kt` (blob
`1188ea69…`, 317,664 B, read at remote base main
`f251ca87`; the local base-seed copy differs from
remote for that file, so the remote blob is the
authority). What DOES exist, public and already
called by the macOS shell (`TextModeSessionAdapter`),
is the per-animation pair `startAnimation(animId:)` /
`stopAnimation(animId:)` (base `ViewerSession.kt:
2803` / `:2810`): one AgentAnimation toggle out
each, remembered in the core's `ownAnimations`, sent
through the core's own batched codec
(`sendOwnAnimations`, `:2256`, the Slipstream "one
message" rule applied per toggle). The adapter
applies the ≤2-toggle diff through those two proven
calls. Behaviour is the trunk's; the wire shape
differs only in that two AgentAnimation messages go
out instead of one batched message. BASE FOLLOW-UP
(specified, not faked): confirm the
`sendOwnAnimations(toggles: List<AoToggle>)` Swift
export shape (`AoToggle` construction from Swift) so
a future cycle can send the diff as ONE batched
AgentAnimation message, matching the trunk's
`sendAnimations` exactly. That is a base-side
confirmation, not shell code.

## Call point (specified, not faked)

No world view exists yet (D-JOY-6), so nothing calls
`evaluate` on a tick today. The caller is the world
view's locomotion tick (or the world input focus
controller's motion change): it builds a
`MacClientAoLocomotionState` from the held keys /
game-control axes and calls
`adapter.evaluate(profile:locomotion:nowMs:)`; the
adapter remembers the last locomotion so the pane's
Next Stand button and profile-change re-evaluation
have a snapshot. `attach` resets the controller so
the first post-login evaluate starts clean (a stale
"playing" asset must never suppress the first
start); `detach` resets it too and sends nothing —
the circuit is gone and the core clears its own
animations on disconnect. The session cycle attaches
the adapter when a live session exists, like the
U-52 adapter; no call site exists yet, and none is
claimed.

## Verification

- Android source re-read in full this cycle from
  the s743 SHA-verified blobs (PresenceAndAo.kt,
  WorldAoDrawer.kt, PresenceAndAoTest.kt, Prefs.kt
  AoCodec half, ViewerSession.kt sendAnimations,
  ViewerHost.kt AO wiring); the controller + codec
  transcription was checked line-for-line against
  `ClientAoController` / `AoCodec` / `detectSlot` /
  the fallback chain.
- `swift_balance` (fixed Apple `vectors.py`, cycle-73
  stack machine) BALANCED on all five touched Swift
  files (`MacClientAo.swift`,
  `MacClientAoStore.swift`,
  `MacClientAoSessionAdapter.swift`,
  `MacClientAoSettings.swift`,
  `LinkpointApp.swift`).
- Test vectors: an independent Python
  re-implementation of the KOTLIN controller + codec
  (`/tmp/c339-ao-vectors.py`, written from the
  Kotlin source, not from the Swift) run against the
  `PresenceAndAoTest.kt` vectors — ALL PASS:
  stand1→stand2 cycle at 10 s, same-stand silence,
  RUN→WALK fallback, smart-sit off/on, disable-stop,
  codec round-trip with escaped names
  ("Fancy | Stand \ 1", "Casual | Everyday"),
  FALL-line skip, empty-decode default, bad-UUID
  line skip, slot precedence (fly up/down/hover,
  jump, crouch, turns, ground sit, sit-beats-fly),
  FLY_UP→FLY / HOVER→FLY / TURN→STAND fallbacks,
  forceNextStand, shuffle no-immediate-repeat,
  empty-STAND stop. Two first-draft failures were
  the CHECK's own errors (a test set that HAD a
  HOVER entry, so no fallback applied) — fixed in
  the check, not the code; the controller was right
  both times (direct slot wins over fallback).
- pbxproj referential validation: parens/braces
  balanced; new IDs `...14D` / `...14E` / `...14F` /
  `...150` present in all four places (2x build-file,
  3x file-ref, matching the cycle-338 pattern);
  238 PBXBuildFile defs / 239 Sources phase entries
  with no missing fileRefs and no missing defs.
  NOTE — pre-existing defect found, NOT introduced
  here and NOT fixed in this cycle: PBXBuildFile /
  PBXFileReference id `...12E` is shared by TWO
  files (`AdaptiveQuality.swift` and
  `ChatModernisationSessionAdapter.swift`) in the
  remote head itself — one of them is effectively
  not in the build. Coordinator's call; out of this
  chunk's scope.
- Base read-only check: remote base main `f251ca87`
  (heads.py fresh read this cycle); `ViewerSession.kt`
  blob `1188ea69…` fetched and grepped:
  `sendAnimations` 0, `sendOwnAnimations` 14,
  `startAnimation` 2, `stopAnimation` 2,
  `stopAllAnimations` 1, `animationOverride` 23.
  Local base-seed is at `c7a163f` (its
  `ViewerSession.kt` blob `917b0e0f…` ≠ remote) —
  the remote blob is the authority for the
  send-surface answer. Base-seed untouched (U-67 in
  flight). No WORK-QUEUE claim.
- Lock: Apple session 897 started ~22:50 CST with NO
  completion line at cycle start — the shared Apple
  STATE.md was NOT edited by this leg (per
  convention) and the iOS checkout was not touched;
  all work is confined to mac-seed.
- No Xcode on this VM — Apple proof pending, as in
  prior cycles. No live-socket tests; no OpenSim leg
  needed (no session exists to drive). No downloads.
- Disk: 55 GB free at cycle start — AT the 55 GB
  floor. Source-only, nothing to clean from this
  leg's side; flag if it drops below 55 GiB.

## Pending / not claimed

- World-view hosting of the evaluate() call
  (D-JOY-6) — the world-view chunk's job, with the
  exact call point specified above.
- Inventory animation picker ("Add Animation" from
  the Animations folder + the inventory "Add to AO"
  dialog) — the pane adds by asset UUID today.
- Batched single-message send (`sendOwnAnimations`
  export-shape confirmation) — base follow-up above.
- FALL / TYPING slots, ZHAO defaults,
  ViewerNotice.Info notify, attachment link — all
  still open on the trunk too (s743 §4); none
  invented here.
- Menu-bar entry for the AO pane — follow-up.
- Xcode compile + on-device run — Apple proof
  pending (no Xcode on this VM).
- D243 NOT landed — untouched, as directed.
- The pre-existing `...12E` pbxproj id collision —
  coordinator's call, not fixed here.
- Base-seed untouched (U-67 in flight) — read-only
  verification of the send surface only.

## Landing

- Local commit: `d20f27afe41a253c9e97b5da93d306e11d44808a`
  (tree `e7aab56f79dbd88b910a51c6331d9b8596be30ab`)
- Remote commit: `1c5cac4bef1c8b8a9aa92541bd830787fda6cf42`
  (tree `e7aab56f79dbd88b910a51c6331d9b8596be30ab` ==
  local tree; parent exactly `29206c3c`; branch main
  now at `1c5cac4b` — verified by fresh readback).
- Remote head before push: `29206c3c` (tree
  `b5ac84ffdaabfd7b6b322e02949b03535086d3a7` == local
  parent tree — push gate satisfied, re-read fresh
  immediately before pushing).
