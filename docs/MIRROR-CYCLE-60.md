# Mirror cycle 60 — macOS Phase 4 live material editor state model (Dec 2, 2026)

Mirror target: **Phase 4 live material editor state model
(LLMaterialEditor live mode)** — the trunk's session-263/264
work, LANDED on Linkpoint-Android remote main `80e6d7ed`
(local `4fe3e38`, tree `fcead4e9`, parent `f2016b31`).
Capture note in the Android goal's
`hidden_files/material-editor-s263.md`. Read from the local
Android tree at `4fe3e38`.

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`9789d3b9fe34944877bc19746ff500c1a84d6505`**
  (local `e58e153d9b02c60e523be49c729873e5adc895d0`, tree
  `52a8abdb8466eea837c43f05072f9c14a97eb9f3` == remote,
  parent `8758e8e4cf57ffe2221c0e1cf2d983c6fe8168dc` re-read fresh
  immediately before pushing; remote tree verified ==
  local parent tree `e018969a8049ffca7147572437fcefde28bc604f`
  before pushing), message "Mirror cycle 60: Phase 4 live
  material editor state model (macOS shell)".
- This record (`docs/MIRROR-CYCLE-60.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45, 50,
  51, 52, 53, 54, 55, 56, 57, 58 and 59.
- Lock: shared Apple STATE.md session lock — per the brief,
  the shared Apple STATE.md is NOT edited (session 431 is
  COMPLETE ~04:00 CST; it does not touch mac-seed); this file
  is the record.
- The session-407 execution-risk flag is an iOS-tree matter —
  it does NOT block mac-seed landings; landed normally in the
  macOS repo. The iOS tree was not touched.
- Disk: 52 GB free at start, BELOW the 55 GB floor — no
  downloads, source-only (API + local reads).

## What landed (8 files)

- `Linkpoint/MaterialEditor.swift` (new) — the Swift mirror
  of the whole session-263/264 state model:
  `macBlankMaterialAssetId` (the full UUID
  `968cbad0-4dad-d64e-71b5-72bf13ad051a`, verbatim),
  `macNilMaterialAssetId`, `MacGltfMaterial` (sDefaults),
  `MacMaterialOverride` (nullable, presence-tracked),
  `MacResolvedPbr` + `macResolvePbr`,
  `MacTextureSlot` (TextureInfo order), `MacMaterialFaceState`,
  `MacEditorField` (11 D_* bits, transparency shares
  BASE_COLOR), `MacMaterialEdit` (associated values, `field`),
  `MacMaterialEditorState` (`editable`, `hasUnsavedChanges`,
  `transparency`), `macAlphaFromTransparency` /
  `macTransparencyFromAlpha`, `macResolveEditorState`,
  `macApplyEdit` (non-editable no-op, clamps, null texture
  clears, RGB keeps alpha), `macBuildOverrideDocument`
  (nil unless editable + dirty, else the full merged doc).
  Reuses `MacAlphaMode` + `MacUVTransform` from
  `LitMaterial.swift` — no redeclaration.
- `Linkpoint/MaterialEditorSessionAdapter.swift` (new) — the
  live commit verb + `mOverrideInProgress` guard:
  `MacMaterialEditTransport` (the transport seam — see
  below), `MacMaterialEditorSessionAdapter` taking the live
  `MacViewerSession` as an init parameter, `commitInFlight`,
  `selectionUpdateAllowed()` (selection updates dropped
  during a commit), `commitFaceMaterialEdit(objectId:side:
  material:)` (refuse while in flight, refuse torn-down,
  `defer` clears the guard), `reset()`.
- `Linkpoint/MaterialEditorView.swift` (new) — the floater:
  `MaterialEditorViewModel` (attach/detach, `resolveFace`
  with the drop rule, `apply` committing live on every
  control commit, no Apply/OK) + `MaterialEditorView` (face
  row with typed objectId+side, base-colour + transparency
  sliders, metallic/roughness, emissive + alpha mode/cutoff
  + double-sided, four texture UUID rows, status line,
  Close with `.cancelAction` = Escape dismisses; every
  control disabled while the face is not editable).
- `Linkpoint/LinkpointApp.swift` — the model at app level,
  `WindowGroup(id: "live-material-editor")` (default 560×760),
  Window menu "Live Material Editor" (Ctrl+⌘+E, disabled
  without a session).
- `Linkpoint.xcodeproj/project.pbxproj` — the three new
  files in Sources + group, next id pairs B5/B6, B7/B8,
  B9/BA (after B3/B4).
- `docs/MATERIAL-EDITOR-MACOS.md` (new) — the parity spec:
  the corrected viewer shape (separate floater, live send
  on every commit, full merged override doc), the trunk
  surface table with file:line pins, the Swift mapping
  table, macOS parameters, vectors, base follow-ups, FIRST
  XCODE BUILD pins, honest limits.
- `README.md` — the cycle-60 entry.
- `docs/MIRROR-CYCLE-60.md` — this cycle record (second
  commit).

## Verification

Vectors `hidden_files/cycle60-macos-material-editor-vectors.py`
(Apple goal) — **91 passed, 0 failed** (run before the push;
first run 90/91 — the one failure was a harness bug:
`git rev-parse HEAD` returns the full 40-char SHA, not the
abbreviated `4fe3e38`; fixed in the script, re-run ALL PASS).
T1 trunk-surface pins vs local Android `4fe3e38` via `git show`
(BLANK UUID, face state, 11 EditorField bits, resolve/apply/
build, the commit verb + guard, sDefaults, slot order, 18
@Test); T2 the 18 `MaterialEditorTest` cases transliterated
in Python against the Swift mirror semantics + 6 guard tests;
T3 Swift source pins (model + adapter + view + app wiring);
T4 scope (no iOS code, no base-seed writes, no `.mat` files,
spec pins); T5 Swift balance with the proper mode-stack
scanner over all Swift files; T6 pbxproj (ids resolve, disk
== project, the three new files in Sources + group, next id
pairs B5/B6, B7/B8, B9/BA); T7 spec + record + README, diff
is only this cycle's files (+ 4 pre-existing untracked
records); T8 OpenSim HTTP 404 = grid listening (no new grid
call in this chunk). No live leg — no live `ViewerSession`
in the shell yet; the commit reaches the grid only after
the session cycle lands. No Xcode compile here — Apple proof
pending.

## Traps held (from the brief + the capture note)

- **The BLANK UUID is read whole** —
  `968cbad0-4dad-d64e-71b5-72bf13ad051a` — never truncated
  in the model, the doc, or the vectors (the capture note's
  `968cbad0-…` ellipsis is NOT copied anywhere).
- **Transparency shares the BASE_COLOR dirty bit** — the
  viewer has no D_TRANSPARENCY bit; the Swift
  `MacMaterialEdit.transparency` case maps its `field` to
  `.baseColor`, exactly as the trunk does.
- **No "mark clean" step invented** — the trunk's model has
  none, so the mirror has none. After a successful commit
  the dirty bits stay set until the session cycle
  re-resolves the face; a further edit re-sends the full
  merged document, which is idempotent. Recorded in the
  view model and the spec (§3).
- **No base half faked** — base has no material-editor half
  (verified by grep: no `commitFaceMaterialEdit` in
  base-seed remote `f251ca87`). The adapter commits through
  `MacMaterialEditTransport`; the base-backed
  implementation is the session cycle's work once base lands
  the verb (base follow-up 1). No `toBase()` conversion is
  written before the export spelling is read.
- **No selection model invented** — the editor takes
  objectId+side as typed input; selection/picking is a
  separate prerequisite chunk.
- **Object tab NOT built** — MultipleObjectUpdate UDP is a
  later chunk; the floater is the material editor only.
- **No iOS code, iOS tree untouched** — the session-407 flag
  is an iOS-tree matter and does not block this landing.

## What remains

- Base follow-up 1: land `commitFaceMaterialEdit` + the
  `GltfMaterial` export in linkpoint-base, then the session
  cycle writes the base-backed `MacMaterialEditTransport`
  implementation and the attach point (see the spec §6–§7).
- Object selection / picking (prerequisite chunk): the
  floater's Face row stops being typed input once it lands.
- Texture asset picker (later chunk): the UUID rows take a
  typed/pasted UUID until then.
- Object tab (MultipleObjectUpdate UDP, later chunk).
- Presence-aware serializer (queued, trunk deviation): whether
  the viewer's asJSON omits non-overridden fields was NOT
  pinned by the spec-capture — do not guess it.
- First Xcode build (follow-up): the transport call spelling
  + `toBase()` conversion pinned against
  `LinkpointBase-Swift.h`, the session-cycle attach point,
  the `.cancelAction` Escape behaviour on device, plus the
  cycle-1/2 items.
- No live session yet: `ViewerSession.connect` is the
  session cycle's work; until it lands, no commit reaches
  the grid and the editor stays a shape + spec + verified
  model. Live OpenSim proof unattempted; server echo not
  consumed as confirmation.
