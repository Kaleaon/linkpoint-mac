# CI #65 mirror — Gestures wiring, procedural pose factoring, file-token collapse, diagnostics headings (macOS)

- **Cycle:** 151 (coordinator run, Dec 4, 2026 ~22:53 CST)
- **Target:** Android remote main `b5d51ec95146a749bc021709e31a1bc83cb2188a`
  (tree `28677c2c`, parent `0f7a0472`),
  "fix(ci): restore CI #65 — Gestures chip wiring, modifier-first
  lint, procedural pose factoring" (7 files, +120/−31).
- **Result:** PARTIAL — 1 of 4 sub-items landed in code this cycle
  (`sanitizeFileToken` collapse); Gestures wiring, procedural-pose
  factoring, and the diagnostics headings are spec + test vectors
  here, with their landing surfaces named. Nothing is faked: the
  macOS shell has no Gestures sheet, no live avatar rig, and no
  scene-inventory markdown surface yet, so there is nothing to
  wire those three into — this spec is the wiring plan for when
  those surfaces land.
- **Scope guard:** ONLY the CI #65 substance. E-1, the Shout fix,
  and everything else are NOT folded in.

## What Android b5d51ec9 actually changed

1. **Gestures chip wiring** — `WorldScreen.kt` +24/−1 (`GESTURES`
   added to `ActiveWorldTool`, themed Gestures HUD chip with
   `WavingHand` icon, `GESTURES → WorldGesturesSheet` branch; the
   sheet + its test existed but had NO UI entry point) +
   `WorldGesturesSheet.kt` +1/−1 (modifier-first lint: `modifier`
   before `onClose` in the parameter list).
2. **Procedural pose factoring** — `AvatarRig.kt` +53/−23
   (`proceduralLocalRotations` + `proceduralPelvisOffsetZ` factored
   out of `computePose`) + `AvatarRenderer.kt` +19/−4 (two
   `baseRotations` feed sites + `stepAnimations` parameter).
3. **`BugReportModels.kt` +1** — `sanitizeFileToken` collapses runs
   of `_` to one (`.replace(Regex("_+"), "_")`).
4. **`SceneDiagnostics.kt` +1/−1** — `toFullSceneMarkdown`
   full-scene heading `"All Objects: 200"`;
   `SceneDiagnosticsTest.kt` +1/−1 — face probe aligned to
   `"Face 19:"`.

## (a) Gestures tool wiring — SPEC (catch-up, no code this cycle)

### State of the macOS shell (verified this cycle)

- There is NO Gestures sheet, NO Gestures panel, NO world-tool
  enum in the macOS shell. Grep over `Linkpoint/` + `docs/` finds
  only: `LinkpointApp.swift` / `SessionView.swift` help text
  naming gestures inside the U-60 text-mode window description;
  `TextModeSettings.swift` (gesture assets are gated by text
  mode, never fetched when on); `TextModeSessionAdapter.swift`
  (`session.playGesture(itemId:)` / `playGestureAsset(assetId:)`).
- Gesture PLAYBACK exists, via inventory:
  `MacInventorySessionAdapter.playGesture(item:)` (:403–407) →
  base `ViewerSession.playGesture(itemId:)` (:2840) →
  `playGestureAsset(assetId)` (:2859); the Inventory view calls
  it at `MacInventoryView.swift:390`. What is missing is the
  DISCOVERY surface: a list of the avatar's gestures + active
  gestures, and a tool/panel entry point for it — exactly the
  gap Android b5d51ec9 closed on its side (sheet existed, chip
  did not).
- Base seams (read-only reference, base-seed
  `ViewerSession.kt`): `gestureFetcher` (:391–392, `GestureFetcher`
  over the ViewerAsset cap), `gesturePlayer` (:2679,
  `GesturePlayer`), `playGesture(itemId:)` (:2840),
  `playGestureAsset(assetId:)` (:2859).
- Base gap (B-GEST-1, base follow-up, NO claim made here —
  base-seed is read-only this cycle, U-67 in flight): base
  `ViewerSession` exposes NO `activeGestures` observable. Android's
  sheet reads `host.session.activeGestures`; until base (or the
  Android core module) publishes that flow, the macOS panel lists
  gestures from inventory (gesture items, via the existing
  inventory adapter) and tracks plays locally. The panel must
  never present a locally-tracked play as a grid-confirmed active
  gesture.

### Wiring spec (macOS parameters — TRANSLATION, never an iOS copy)

- **GEST-1 — Panel, not a sheet.** Gestures is a panel in the
  PANELS launcher (`docs/O4-PANELS-LAUNCHER-MACOS.md`): panel id
  `gestures`, a floating window by default (desktop multi-window
  UI), dockable like the other migrated panels. Android's HUD chip
  + sheet is a phone pattern; macOS does not get a chip.
- **GEST-2 — Menu-bar entry.** A `View → Gestures` menu item
  (same menu bar that carries the other panel toggles), with the
  panel's toggle semantics ("Close Gestures" when open). No new
  global keyboard shortcut is minted in this spec: the menu audit
  has not cleared a free combination, and inventing one risks a
  collision — the shortcut is an open point at landing time.
- **GEST-3 — Keyboard-first order.** The panel's gesture list is
  a keyboard-navigable SwiftUI `List`: arrow keys move focus,
  **Return** plays the focused gesture, **Escape** closes the
  panel. No pointer-only affordance: every row action has its
  keyboard equivalent, per the macOS accessibility rules.
- **GEST-4 — Content.** Two sections: the avatar's gestures
  (inventory gesture items; each row shows name + play state)
  and active gestures (base `activeGestures` when B-GEST-1
  lands; until then the section is absent, never a locally
  faked list). Playing a gesture while text mode is on reports
  that it cannot fetch it, exactly as `TextModeSettings.swift`
  already specifies — the panel never bypasses the text-mode
  gate.
- **GEST-5 — No iOS code.** The iOS leg's Gestures wiring (its
  own repo, its own leg) is not copied: iOS gets a sheet in its
  own parameters; macOS gets the panel above.

### Test vectors (V-GEST-1..6, to run at landing)

- V-GEST-1: the `gestures` panel id is registered in the PANELS
  launcher and raises from there; it is absent from the legacy
  strip.
- V-GEST-2: `View → Gestures` toggles the panel; the menu item
  reads "Close Gestures" while it is open.
- V-GEST-3: arrow keys move list focus; Return plays the focused
  gesture (adapter `playGesture` called once with that item's id);
  Escape closes the panel.
- V-GEST-4: with text mode on, playing a gesture reports the
  cannot-fetch message; no fetch is attempted.
- V-GEST-5: before B-GEST-1 lands, the panel shows no active-
  gestures section at all (absence, not a faked empty list).
- V-GEST-6: no file in the macOS tree is copied from the iOS
  Gestures implementation (no iOS sheet code, no iOS settings).

## (b) Procedural-pose factoring rule — SPEC (catch-up, no code this cycle)

### State (verified this cycle)

- The macOS shell has NO live avatar rig and NO renderer yet
  (`Diagnostics.swift`: "the world view is not built yet, so no
  frame is drawn"). `Poser.swift` is a pose-delta editing pane
  over base `scene/Poser.kt` (`Poser` / `PoserSession` /
  `JointOverride`, `POSE_FORMAT` "linkpoint-pose") — it edits
  deltas, it never computes a live pose.
- Base has NO `AvatarRig`: base-seed holds `AvatarSkeleton.kt`,
  `AvatarAppearanceStore.kt`, `AvatarComplexity.kt` — no
  `computePose`, no `proceduralLocalRotations`. Android's
  `AvatarRig.kt` lives in the Android repo's own core module
  (`core/src/main/kotlin/app/linkpoint/core/scene/`), NOT in
  linkpoint-base. So the factoring rule has two landings ahead
  of it: (B-POSE-1) a rig in base, (M-POSE-1) the macOS shell
  side when the renderer lands. Neither is claimed here.

### The rule (from Android b5d51ec9, translated to Swift naming)

- **POSE-1 — Two pure functions, factored OUT of the pose
  computation.** `proceduralLocalRotations(motion:phaseSeconds:)
  -> [String: MacQuat]` — the locomotion pose the `.anim` blend
  starts from: idle breathing, walk/run swing, sit, fly,
  hover/fall/jump, crouch. Joints not listed keep bind pose.
  Pure: the same inputs give the same map. And
  `proceduralPelvisOffsetZ(motion:phaseSeconds:hScale:) -> Float`
  — the only procedural term that depends on the height scale,
  so it lives apart from the rotations.
- **POSE-2 — The two halves stay in sync.** Both are the same
  motion spec, split by what they depend on. A motion added to
  one must be added to the other in the same change.
- **POSE-3 — The motion table (exact constants from b5d51ec9).**
  STAND: breath `sin(phaseSeconds * 1.4)`; WALK/RUN: freq 6.2 /
  9.5, stride 0.38 / 0.62, armSwing 0.30 / 0.55, pelvis bob
  `|cos(phaseSeconds * freq)| * (0.025 / 0.05) * hScale`;
  SIT: pelvis `-0.30 * hScale`; SIT_GROUND: `-0.58 * hScale`;
  FLY: `0.05 * sin(phaseSeconds * 2.1) * hScale`; HOVER/FALL/
  JUMP: `0.04 * sin(phaseSeconds * 2.2) * hScale`; CROUCH:
  `-0.32 * hScale`. Joint names are the `m`-prefixed skeleton
  names (`mPelvis`, `mChest`, `mHead`, `mHipLeft/Right`,
  `mKneeLeft/Right`, `mElbowLeft/Right`, `mTorso`).
- **POSE-4 — The renderer feeds the procedural pose to the
  animation player BEFORE the blended pose is applied**
  (Android's `stepAnimations(..., baseRotations:)` parameter):
  the player's `evaluate` takes `baseRotations` and starts the
  `.anim` blend from them. The macOS renderer, when it lands,
  does the same — it never folds the procedural pose back into
  `computePose` and never lets a caller reach inside the pose
  computation for the locomotion terms.
- **POSE-5 — Tests reference the factored functions directly.**
  The factoring exists so tests can pin the procedural pose
  without running a full pose computation; the vectors at
  landing time assert goldens on `proceduralLocalRotations`
  and `proceduralPelvisOffsetZ` per motion (STAND breath sign,
  WALK/RUN bob magnitude, SIT/SIT_GROUND/CROUCH offsets).

## (c) sanitizeFileToken "_" collapse — LANDED this cycle

- Android b5d51ec9 (`BugReportModels.kt`): `sanitizeFileToken`
  gains `.replace(Regex("_+"), "_")` — the only line changed
  in that file.
- macOS adoption: `MacBugReportStore.sanitizeFileToken(_:)`
  (`Linkpoint/Diagnostics.swift`, mirror cycle 151) mirrors the
  trunk chain verbatim — backslash and `/` to `_`, `..` to `_`,
  anything outside `[A-Za-z0-9._-]` to `_`, runs of `_` collapsed
  to one (the b5d51ec9 line), leading/trailing `.`/`_` trimmed,
  capped at 120, nil when blank — and `fileURL(forId:)` now
  routes through it (blank falls back to `report`, so a file
  URL is never a bare `.json`). Real report ids
  (`<epochMs>-macos-<counter>-<hex>`) contain no `_`, `/`,
  `.`, or `..`, so no stored filename changes; `reconcile()`
  (id derived from filename) is unaffected.
- Goldens (V-TOKEN-1..8, pinned in vectors.py R56):
  `a__b` → `a_b`; `a///b` → `a_b`; `a..b` → `a_b`;
  `a...b` → `a_.b` (non-overlapping `..` replacement, same as
  Kotlin); `  spaced  ` → `spaced`; `a/b\c` → `a_b_c`;
  `..` → nil; `` → nil; 200 `x` → 120 `x`.

## (d) Diagnostics full-scene heading — SPEC (catch-up, no code this cycle)

### State (verified this cycle)

- The macOS shell has NO scene-inventory markdown surface:
  `Diagnostics.swift` holds summary lines + bug reports only,
  and `MacMeshAssetDiagnostics.swift` is per-asset
  (`analyzeFace` / `analyzeAsset`) — no `toFullSceneMarkdown`,
  no object list, no `"All Objects"` anywhere in the tree.

### The adoption spec (exact strings from Android b5d51ec9)

- **DIAG-1 — Full-scene heading.** When the macOS
  scene-diagnostics markdown surface lands, its full-scene
  heading is exactly
  `## Full 3D Scene Inventory (All Objects: N)` where N is the
  total object count — never the truncated form
  `## Full 3D Scene Inventory (M of N)`. The non-full (in-sight)
  heading stays `## Detailed In-Sight Scene Inventory (Top M of N)`.
- **DIAG-2 — Face lines.** Face lines in the full-scene output
  are `Face N:` with 1-based numbering (`Face 19:` is the 20th
  face) — never the `f19:` form.
- **DIAG-3 — No truncation in full-scene output.** The
  full-scene output includes every object (the 200th object
  past the 150-object default cap is present) and carries no
  "additional object(s) omitted" note.

### Test vectors (V-DIAG-1..4, to run at landing)

- V-DIAG-1: full-scene markdown contains
  `## Full 3D Scene Inventory (All Objects: 200)` for a
  200-object snapshot.
- V-DIAG-2: the 200th object (`ScenePrim #200`) is present.
- V-DIAG-3: `Face 19:` is present; `f19:` is absent.
- V-DIAG-4: "additional object(s) omitted" is absent from the
  full-scene output.

## Base follow-ups (recorded, not claimed)

- **B-GEST-1** — base `ViewerSession` needs an `activeGestures`
  observable before the macOS Gestures panel can show active
  gestures (Android reads `host.session.activeGestures`).
- **B-POSE-1** — a rig (`AvatarRig` / `computePose`) in base,
  with the POSE-1 factoring rule applied there first; the
  Android `AvatarRig` is in the Android repo's core module,
  not in base.
- **B-DIAG-1** — a scene-diagnostics markdown surface in base
  (`SceneDiagnostics` / `toFullSceneMarkdown`) before the macOS
  shell has anything to adopt DIAG-1..3 into.

## Proof status

- No Xcode compile — Apple proof pending (no Xcode on this VM).
  Swift balance checked with the vectors.py scanner
  (`swift_balance`); `sanitizeFileToken` goldens pinned in
  Python (R56) against the exact Kotlin chain.
- No live-socket tests; no OpenSim contact needed for this
  cycle (pure-function change + specs).
