# Asset upload — macOS parity spec

Mirror cycle 120/121. Target: the ASSET UPLOAD WORKFLOW
half of Android trunk
`6bb511b51f42fd10102e328293bf009ccfee7010` — "feat: add
asset upload workflow and render settings" (parent
`d7fb4747`, tree `c10fd43f`, committed 2026-12-03
22:08:01Z = 16:08:01 CST Dec 3; 52 files, +11292/−1058).
Upload half ONLY — render-settings / chat / haptics /
misc hunks from `6bb511b5` are NOT this cycle. Trunk refs
in `~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c116-macos/`
(`commit-6bb511b5.json`, the `commit-6bb511b5-body.json`
twin) and
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/c120-macos/`
(`trunk-new/` / `trunk-after/` / `trunk-extra/` +
manifests, every entry `match: true`).

The cycle-120 macOS leg wrote the 9 Swift files + the
`MacDiskCache` edit and verified them, but was stopped
by the cron timeout before commit/push. The cycle-121
re-push leg reviewed the diff, re-ran verification,
added the missing pbxproj entries, and pushed the code
(`7710da31`, local `2edda3c`, tree `26ca3e4c`, parent
remote head `1540f8eb`). The coordinator's correction
then found the job bigger than a re-push — LinkpointApp
wiring, docs, and vectors were still owed — so this
cycle's follow-up commit lands those on top of
`7710da31`: the app wiring (below), this parity doc,
and vectors Part AK in `cycle74-macos-vectors.py`.

## What the trunk added (upload half)

- `AssetUploadLogic.kt` +526 (`64f20aad`) — kind
  detection, Collada→glTF prepare, image / sound /
  animation / material / text inspection, readiness,
  byte/duration formatting.
- `AssetUploadPreviewCards.kt` +715 (`5d782edc`) —
  preview cards (mirrored into `MacAssetUploadView`).
- `MeshUploadDialog.kt` +692/−176 (`d7c9ee73`) — the
  upload dialog composable (mirrored as
  `MacAssetUploadView`, a desktop window — D121-1).
- `ColladaToGltfConverter.kt` +771 (`d5fdd211`).
- `BackgroundAssetCache.kt` +460 (`a1b5692b`).
- `PredictiveTexturePreloader.kt` +568 (`a75463f1`).
- `MeshUploadEncoder.kt` +36/−5 (`47b84c03`).
- `ViewerSession.kt` +151/−10 (`7c1d7396`) — the
  upload hunks only (`hasUploadCapability` :3458,
  `uploadNewFileAgentInventory` :3465, the seven
  per-kind verbs :3515–:3675).
- `DiskByteCache.kt` +298/−33 (`73cd99ff`).
- `TextureData.kt` +237/−35 (`d0a83fcd`) — the
  predictive-preloader support (`isPreviewMip`,
  `requestMip` / `peekMip`) — D121-10.
- Tests: `AssetUploadLogicTest` +155, `ColladaToGltf-
  ConverterTest` +213, `PredictiveTexturePreloaderTest`
  +360, `AvatarSystemTest` +207, `CacheAndCredentialsTest`
  +244 (pinned as source text / mirrored in vectors AK2,
  not run — no JVM here).

## Decisions

- D121-1 Entry point: the studio is its own resizable
  desktop window (`WindowGroup(id: "asset-upload")`,
  1000×680), NOT a sheet. The trunk hosts
  `MeshUploadDialog` as a dialog composable; on macOS
  a phone dialog becomes a desktop window, the
  Inventory precedent (PR #15, cycle 83). Two-pane
  above 820 pt, single column below (the trunk's
  responsive split, unchanged).
- D121-2 Window-menu entry "Upload Asset" after
  Inventory, ⌃⌘U, gated by the new
  `MacViewerModeWindowEntry.assetUpload` case (hidden
  in Simplified — uploading is a Build-family tool,
  the Live Material Editor rule). NOT disabled
  without a session (the Message Rules precedent):
  the studio's offline half works with no session,
  and the window says so in its no-session state.
- D121-3 Session-screen button in `SessionView` after
  Inventory (same `openWindow` + `statusLine` help
  pattern) and `assetUploadAdapter.
  resetOnDisconnected()` in Log Out (the inventory
  adapter's reset pattern).
- D121-4 Adapter at app level as `@StateObject` (the
  inventory/group-chat pattern). `statusLine` +
  `resetOnDisconnected()` were added to
  `MacAssetUploadSessionAdapter` in the follow-up —
  the cycle-120 file had neither, so the session
  screen had no one-line status and Log Out had
  nothing to reset.
- D121-5 Background engine: constructed in `init()`
  from the same `MacAssetCacheManager` and started
  once per launch from the main window's `.task`
  (`start()` is idempotent — a re-run of the task on
  a login/session view swap is a no-op). It attaches
  the write-behind hooks to every managed disk cache
  and runs the writer + periodic auto-purge monitor.
- D121-6 The view model is constructed per window
  with `gltfCache: cacheManager.gltfAssets` — the
  converted `.glb` cache under
  `gltf_conv_<content-hash>` (trunk `contentHashKey`,
  unchanged).
- D121-7 `tick()` returns `[]` when disabled, exactly
  as the trunk (`return emptyList()`) — never ported
  as always-on (cycle-116 Android-leg finding).
- D121-8 LLSD encode-only: `MacLlsdBinary` mirrors
  `encode` only. The mesh-upload pipeline needs the
  binary writer (the LLMesh payload is a
  zlib-deflated binary-LLSD map); the parse half is
  NOT mirrored — the shell never parses binary LLSD
  yet, and the upload response is LLSD XML.
- D121-9 Diagnostics half-only: `analyzeFace` +
  `analyzeAsset` only. The scene scanner
  (`scanSceneAndLoadedAssets`) and the markdown
  report builder need a live `SceneStore` /
  `MeshFetcher` / `SculptFetcher` the shell lacks yet
  (O-UPL-3).
- D121-10 TextureData: NO separate port. The trunk's
  `TextureData` upload hunks are the preloader's
  data-side contract (`isPreviewMip`, `requestMip` /
  `peekMip`); on macOS the preloader carries its own
  two-tier progressive store in-file
  (`MacPredictiveTexturePreloader.swift:1041`) and
  takes `requestMip` as a closure, so no
  `MacTextureData` file is needed.
- D121-11 AvatarAppearance / AvatarRig / SceneStore
  carry ZERO upload hunks (scope correction, parent's
  cycle-120 close, corroborated by the cycle-121
  Android leg and re-verified here by diffing
  `trunk-before/` vs `trunk-after/`): their diffs are
  §13 ride-alongs (baked-texture merge, fitted-mesh
  collision volumes, texture-entry merge), not upload
  work. Not ported.
- D121-12 This doc is the upload parity doc.
  `docs/ASSET-STREAMING-MACOS.md` is the cycle-28
  U-69 asset-streaming doc, NOT a cycle-120 upload
  doc — it was not included in the upload commit and
  is not refreshed here. The upload surface is
  documented here instead (closes O-UPL-4 as
  superseded).
- D121-13 pbxproj ids `...11B`–`...123` (BuildFile +
  FileReference + group children + Sources phase
  each), placed as one block after
  `AssetStreamingSessionAdapter.swift` in the group.
  Process note: the first edit minted 25-char ids
  (`...00000111B` — one zero too many); the
  re-validation grep found zero lines with the
  intended ids, which exposed the extra digit; all 9
  corrected to 24-char form and re-validated exactly
  before commit.

## Findings

- F121-1 Bucket weights rebalanced by the trunk
  commit (sounds 0.10→0.08, streaming 0.25→0.20,
  textures 0.35→0.30, downloads 0.10→0.07) plus the
  `GLTF_ASSETS` bucket (0.15, purge priority 5) —
  mirrored in `MacDiskCache` (D120.1/D120.2 in that
  file's header).
- F121-2 `DiskByteCache.put` takes an explicit
  `timestampMs`; the macOS `put` keeps its
  two-argument call sites and adds the timestamp as
  a defaulted parameter — same bytes, same names.
- F121-3 The trunk's `nextOwnerPermissionsMask`
  forces TRANSFER when neither copy nor transfer is
  set (fallback keeps TRANSFER, drops MODIFY/COPY) —
  mirrored verbatim (PERM_MOVE 0x80000, MODIFY
  0x4000, COPY 0x8000, TRANSFER 0x2000, all
  unchanged).
- F121-4 The Collada gate: a pending or in-progress
  conversion MUST block grid upload; only
  `GLTF_READY` with non-nil `.glb` + non-empty
  LLMesh unlocks it (trunk
  `AssetUploadLogicTest.colladaUploadIsGatedUntil-
  GltfConversionCompletes`, mirrored in vectors AK2).
- F121-5 The WAV/BVH inspection goldens (1 s mono
  44100 Hz 16-bit PCM → channels 1, rate 44100,
  bits 16, duration 1.0 s; BVH 2 joints, 60 frames)
  are mirrored in vectors AK2.
- F121-6 The adapter's line pins are against the
  LOCAL base-seed read (HEAD `9ab9dd4`) and trunk
  `6bb511b5` — re-pin against the generated
  framework header on the first Xcode build
  (module name, the seven `suspend fun` verbs'
  Swift spellings, `Llsd.toXml` shape).
- F121-7 No live upload exists yet anywhere: the
  adapter's verbs return `.unavailable("base upload
  verb owed")` until base lands the surface, and no
  live `ViewerSession` exists in the shell yet — the
  session cycle that calls `attach(session:)` does
  not exist yet for ANY adapter (O-UPL-6).
- F121-8 The cycle-120 leg's files arrived unstaged
  (untracked `??` + unstaged `M`), not staged as
  briefed; the re-push leg staged exactly the 11
  files (9 new Swift + `MacDiskCache.swift` +
  pbxproj).

## Base follow-ups (carried from the adapter header)

- F120-B1 Base `commonMain` has NO upload surface at
  all (zero `uploadNewFileAgentInventory` /
  `uploadTexture` / `NewFileAgentInventory` hits in
  base-seed `core/src/main/kotlin/` at local `9ab9dd4`,
  remote `f251ca87`). Every upload verb returns
  `.unavailable("base upload verb owed")` until base
  lands `uploadNewFileAgentInventory` + the seven
  per-kind verbs. The in-shell conversion + preview
  is pure Swift and works offline; only the grid
  send waits on base.
- F120-B2 The trunk's two-step upload posts LLSD XML
  (`Llsd.toXml`) to the capability URL; the
  request builder (`uploadRequestXml`) produces the
  same 9-field document. Confirm its shape against
  `Llsd.toXml` on the first Xcode build.

## Open items

- O-UPL-1 Base upload verb owed (F120-B1) — the
  adapter is a contract + bridge until the base half
  lands. No live upload exists yet.
- O-UPL-2 `MacLlsdBinary` parse half unmirrored by
  design — mirror it when the shell first parses
  binary LLSD.
- O-UPL-3 Diagnostics scene scanner +
  `formatMarkdownReport` unmirrored — needs a live
  `SceneStore` / `MeshFetcher` / `SculptFetcher`.
- O-UPL-4 SUPERSEDED by this doc (D121-12) —
  `ASSET-STREAMING-MACOS.md` stays the cycle-28
  U-69 doc; the upload surface lives here.
- O-UPL-5 First Xcode build, Simulator/device login,
  renderer remainder — Apple proof pending for this
  leg like every macOS leg. Re-pin the adapter's
  framework spellings on that build (F121-6).
- O-UPL-6 Session-cycle attach seam: no caller of
  any adapter's `attach(session:)` exists in the
  shell yet — the upload adapter waits on the
  session cycle like every other adapter.
