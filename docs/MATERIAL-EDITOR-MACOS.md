# Live material editor — macOS parity spec (mirror cycle 60)

Mirror target: **Phase 4 live material editor state model
(LLMaterialEditor live mode)** — the trunk's session-263/264
work, LANDED on Linkpoint-Android remote main `80e6d7ed`
(local `4fe3e38`, tree `fcead4e9`, parent `f2016b31`).
Capture note: the Android goal's
`hidden_files/material-editor-s263.md`. Read from the local
Android tree at `4fe3e38` (clean — `git log` confirms the
HEAD; the files below are read off disk at that commit).

## 1. The viewer shape (pinned official viewer cf58687)

Spec-capture session 263 (browser-task:210ee9da, 02:50–03:05
CST) corrected all three starting assumptions; this spec
carries the corrected shape:

1. The editor is the separate single-instance
   `live_material_editor` floater (`LLMaterialEditor`), NOT
   a Build-floater tab. LLFloaterTools has five tabs
   (General/Object/Features/Texture/Content);
   Material/Media are modes inside the Texture tab.
2. Live edits send on EVERY control commit
   (`applyToSelection` → `queueModify` → `flushUpdates`,
   llmaterialeditor.cpp:3354-3406/:3330/:3380). There is no
   Apply/OK in live mode.
3. The payload IS a full merged override doc per face
   (asJSON), dirty-flag merged — NOT the compact
   getOverrideLLSD encoding. The blank sentinel
   `BLANK_MATERIAL_ASSET_ID` is pinned; no-material/blank
   → defaults shown + controls disabled; writes fan out to
   every selected face. The Object tab is MultipleObjectUpdate
   UDP — a later chunk, NOT built here.

Further viewer rules carried in the model
(`MaterialEditor.kt` header + `llmaterialeditor.cpp`):
- The editor displays the face's MERGED render material
  (override ?: base asset,
  `LLTextureEntry::getGLTFRenderMaterial`).
- A face with a base material but no override IS editable;
  the first edit seeds a fresh default override.
- Transforms are never edited by the editor
  (`getGLTFMaterial` :3411 excludes them); they are carried
  through the merged document untouched.
- Transparency shares the BASE_COLOR dirty bit: it is
  baseColorFactor[3], not a separate field (the viewer has
  no D_TRANSPARENCY bit).
- The `mUnsavedChanges` gate: nothing sends until a field
  changed (`applyToSelection` returns without queueing).
- The `mOverrideInProgress` guard
  (llmaterialeditor.cpp:3354-3406): while a commit is in
  flight the editor drops selection updates, and a second
  commit is refused rather than interleaved.

## 2. Trunk surface (file:line pins, local `4fe3e38`)

| Trunk piece | File:line | What it is |
|---|---|---|
| `BLANK_MATERIAL_ASSET_ID` | `core/.../scene/MaterialEditor.kt:35` | `968cbad0-4dad-d64e-71b5-72bf13ad051a` (full UUID — read it whole, never truncated) |
| `MaterialFaceState` | `MaterialEditor.kt:38` | NO_MATERIAL / BLANK / BASE_ONLY / OVERRIDE |
| `EditorField` | `MaterialEditor.kt:48` | 11 D_* dirty bits (transparency shares BASE_COLOR) |
| `MaterialEdit` | `MaterialEditor.kt:55` | Sealed interface, one case per field |
| `MaterialEditorState` | `MaterialEditor.kt:102` | `editable` = BASE_ONLY \|\| OVERRIDE; `hasUnsavedChanges` = dirty non-empty; `transparency` from baseColor[3] |
| `alphaFromTransparency` / `transparencyFromAlpha` | `MaterialEditor.kt:129` / `:133` | alpha = 1 − transparency/100, clamped |
| `ResolvedPbr.toGltfMaterial` | `MaterialEditor.kt:137` | Resolved PBR → display document |
| `resolveEditorState` | `MaterialEditor.kt:153` | null/nil id → NO_MATERIAL; blank → BLANK; else merged, OVERRIDE iff override != null |
| `applyEdit` | `MaterialEditor.kt:177` | Non-editable is a no-op; clamps factors/alpha/transparency; null texture clears the slot; RGB edits keep alpha |
| `buildOverrideDocument` | `MaterialEditor.kt:235` | Nil unless editable + dirty; else the full merged display material |
| `commitFaceMaterialEdit` | `core/.../ViewerSession.kt:974` | Queue + flush immediately; `materialEditInFlight` guard (`ViewerSession.kt:209-214`); false while in flight, invalid, or flush fails |
| `GltfMaterial` / `MaterialOverride` / `ResolvedPbr` | `core/.../scene/GltfMaterial.kt:56` / `:237` / `:400` | Asset shape (sDefaults), override shape (nullable fields, presence-tracked), resolve (override → base → sDefault, factors clamped) |
| `TextureSlot` / `AlphaMode` / `TextureTransform` | `GltfMaterial.kt:38` / `:41` / `:44` | OPAQUE/BLEND/MASK; slots BASE_COLOR, NORMAL, METALLIC_ROUGHNESS, EMISSIVE (TextureInfo order); identity transform |
| `MaterialEditorTest` | `core/src/test/.../MaterialEditorTest.kt` | 18 tests, 18/18 green on the trunk |

## 3. Swift mapping (what landed this cycle)

| Trunk | Swift (`Linkpoint/MaterialEditor.swift`, unless noted) |
|---|---|
| `BLANK_MATERIAL_ASSET_ID` | `macBlankMaterialAssetId` — the full UUID, verbatim |
| nil-UUID check (`Llsd.NIL_UUID`) | `macNilMaterialAssetId` (`00000000-0000-0000-0000-000000000000`) |
| `GltfMaterial` | `MacGltfMaterial` (same sDefaults; `[Float]` in place of `FloatArray`; `transforms` keyed by slot, absent = identity) |
| `MaterialOverride` | `MacMaterialOverride` (nullable fields; `textures: [UUID?]` indexed by `MacTextureSlot` order) |
| `ResolvedPbr` / `resolve` | `MacResolvedPbr` / `macResolvePbr(base:override:)` |
| `TextureSlot` | `MacTextureSlot` (same order: baseColor, normal, metallicRoughness, emissive) |
| `AlphaMode` | `MacAlphaMode` — REUSED from `LitMaterial.swift`, not redeclared |
| `TextureTransform` | `MacUVTransform` — REUSED from `LitMaterial.swift` |
| `MaterialFaceState` | `MacMaterialFaceState` (noMaterial / blank / baseOnly / override) |
| `EditorField` | `MacEditorField` (11 cases, same order) |
| `MaterialEdit` | `MacMaterialEdit` (enum with associated values; `field` computed) |
| `MaterialEditorState` | `MacMaterialEditorState` (`editable`, `hasUnsavedChanges`, `transparency`) |
| `alphaFromTransparency` / `transparencyFromAlpha` | `macAlphaFromTransparency` / `macTransparencyFromAlpha` |
| `ResolvedPbr.toGltfMaterial` | `macResolvedPbrToGltfMaterial` |
| `resolveEditorState` | `macResolveEditorState(base:override:materialId:)` |
| `applyEdit` | `macApplyEdit` |
| `buildOverrideDocument` | `macBuildOverrideDocument` |
| `commitFaceMaterialEdit` + guard | `MacMaterialEditorSessionAdapter` (`MaterialEditorSessionAdapter.swift`): `commitFaceMaterialEdit(objectId:side:material:)`, `commitInFlight`, `selectionUpdateAllowed()`, `reset()` |
| Compose live-editor screen (trunk follow-up, not in s263/264) | `MaterialEditorView` + `MaterialEditorViewModel` (`MaterialEditorView.swift`) — see §4 |

Deliberate non-mirrors (documented, not drift):
- Swift `[Float]` instead of Kotlin `FloatArray` — same
  values, same order, value semantics either way.
- The trunk's `MaterialEdit.AlphaMode` fully-qualifies the
  nested-class collision; Swift has no such collision
  (`MacAlphaMode` is top-level).
- The trunk's model has no "mark clean" step after a commit;
  this mirror does not invent one. After a successful commit
  the dirty bits stay set until the session cycle re-resolves
  the face (on the server echo or a selection change); a
  further edit before that re-sends the full merged document,
  which is idempotent (see the view model).

## 4. macOS parameters (translation, never an iOS copy)

- **The floater is its own resizable macOS window**
  (`WindowGroup(id: "live-material-editor")`, Window menu,
  Ctrl+⌘+E; `LinkpointApp.swift`). Single-instance per the
  viewer — one editor window per app, not per world view.
- **Keyboard-first tab order** (the view order IS the tab
  order), **Return submits** a typed value (text fields and
  the numeric fields commit on Return), **Escape dismisses**
  (the Close button carries `.cancelAction`).
- **Multi-window + menu bar**: the window is a real desktop
  window; the menu bar stays live while it is open.
- **App Sandbox conventions**: nothing here touches the
  file system — the editor edits the live session only.
- **Per-session adapter**: one commit guard per session,
  shared by every material-editor window of that session
  (the same single-set shape as the amblit / glow / camera
  adapters). The adapter takes the live `MacViewerSession`
  as an init parameter, so it cannot be used before a
  session exists.
- **Selection updates are mouse-driven** on macOS; the
  drop-during-commit rule is the viewer's rule, not a touch
  rule.
- **No object-selection model exists yet**: the Face row
  takes objectId+side as typed input. Selection/picking is
  a separate prerequisite chunk — do NOT invent one here.
- **No Apply/OK**: live mode sends on every control commit
  (slider release, Return in a field, picker/toggle change).
- **Texture slots take a UUID** (typed or pasted; empty
  clears the slot; a non-UUID string is refused inline).
  The asset picker is a later chunk.

## 5. Vectors

`hidden_files/cycle60-macos-material-editor-vectors.py`
(Apple goal) — the 18 `MaterialEditorTest` cases
transliterated in Python against the Swift mirror, plus
the guard tests (second commit refused while one is in
flight; selection updates dropped during a commit;
`reset()` clears the flag), the trunk-surface pins, the
Swift source pins, the balance scan, the pbxproj
validation, and the OpenSim liveness probe. Run before the
push; counts in `docs/MIRROR-CYCLE-60.md`.

## 6. Base follow-ups (recorded, not faked)

1. **Base has NO material-editor half.** No
   `commitFaceMaterialEdit`, no `GltfMaterial` export in
   linkpoint-base remote `f251ca87` (verified by grep this
   cycle). The adapter therefore commits through
   `MacMaterialEditTransport`, whose base-backed
   implementation is the session cycle's work once base
   lands the verb. No base work in this cycle (no
   WORK-QUEUE claim; base-seed untouched — U-67 + U-52 AO
   overhaul in flight there; Session 2 flag blocks
   base-seed ops).
2. **Presence-aware serializer** (queued, trunk deviation):
   the trunk emits the full merged display document, so an
   edit freezes the displayed base values for untouched
   fields into the override; whether the viewer's asJSON
   omits non-overridden fields was NOT pinned by the
   spec-capture. Do not guess it here.

## 7. FIRST XCODE BUILD pins

- The `MacMaterialEditTransport` base-backed
  implementation: its call spelling
  (`commitFaceMaterialEdit(objectId:side:material:)` on
  the base `ViewerSession`, the `GltfMaterial` export
  spelling) is pinned against the generated
  `LinkpointBase-Swift.h` header when base follow-up 1
  lands — never guessed from the Android JNI spellings.
- `MacGltfMaterial` has no `toBase()` conversion yet for
  the same reason (see §6.1) — it is written when the
  export spelling is read, not before.
- The session cycle's attach point: the cycle attaches a
  `MacMaterialEditorSessionAdapter` (live session +
  transport) to `MaterialEditorViewModel` on connect, and
  calls `resolveFace(base:override:materialId:)` when face
  data arrives; `detach()` on logout.
- The `MaterialEditorView` `.cancelAction` Close button
  dismisses the WindowGroup window — confirm on device
  that Escape closes the floater window rather than
  cancelling a focused field (the field's own Return
  commit must win while a field is focused).
- `Slider(value:in:step:onEditingChanged:)` + the
  two-parameter `onChange(of:)` forms used here are the
  macOS 14 / Swift 5 shapes already in the tree — confirm
  no deprecation warning on the first build.

## 8. Honest limits

- No object-selection model / no build UI exists yet — the
  editor takes objectId+side as input; selection/picking is
  a separate prerequisite chunk (do NOT invent one).
- Live OpenSim proof unattempted (ModifyMaterialParams
  support unknown); server echo not consumed as
  confirmation.
- No live `ViewerSession` in the shell yet
  (`ViewerSession.connect` is the session cycle's work);
  until it lands, no commit reaches the grid and the
  editor is a shape + spec + verified model.
- No Xcode compile here — Apple proof pending.
- The Object tab (MultipleObjectUpdate UDP) is a later
  chunk — do NOT build it here.
