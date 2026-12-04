# Mirror cycle 121 — macOS — Asset upload workflow (re-push of cycle 120)

Cycle 121, 2026-12-03 ~22:45 CST. Target: the ASSET
UPLOAD WORKFLOW half of Android trunk
`6bb511b51f42fd10102e328293bf009ccfee7010` — "feat: add
asset upload workflow and render settings" (committed
16:08 CST Dec 3). This is the RE-PUSH of the cycle-120
macOS leg: that leg wrote the complete macOS piece and
verified it, but was stopped by the cron timeout BEFORE
commit/push, leaving the files uncommitted in
`~/workspace/linkpoint-repos-work/mac-seed`. The
cycle-121 leg reviewed the diff, re-ran verification,
added the missing pbxproj entries (the cycle-120 leg
had not registered the 9 new files in the Xcode
project), then committed + pushed. Upload half ONLY —
render-settings / chat / haptics / misc hunks from
`6bb511b5` are NOT this cycle.

Trunk refs (coordinator's fetch, in
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/c120-macos/`):
`trunk-new/` (new files), `trunk-after/` (modified
files), `trunk-extra/` (supporting files) + the
manifests, every entry `match: true` against the API.
Blob SHAs recomputed from the fetched files by this
leg and matching the manifest / the headers' pins:
`AssetUploadLogic.kt` `64f20aad`, `BackgroundAssetCache.kt`
`a1b5692b`, `PredictiveTexturePreloader.kt` `a75463f1`,
`DiskByteCache.kt` `73cd99ff`, `MeshUploadEncoder.kt`
`47b84c03`, `ViewerSession.kt` `7c1d7396`,
`LlsdBinary.kt` `cb5b8960` (exactly the sha cited in
`MacLlsdBinary.swift`'s header), `MeshAssetDiagnostics.kt`
`ad77e931`.
RESTRICTION (s287): PR #6's merge `9d206282` was NOT
fetched, checked out, read, or mirrored in any form.
This cycle does NOT touch base-seed (U-67 in flight
there; Session 2 flag stands) and makes NO WORK-QUEUE
claim. It does NOT touch the stranded cycle-88 record
commit `c40ef47` and does NOT attempt its recovery.
The shared Apple STATE.md was NOT edited by this leg
(the iOS leg owns the STATE.md append this cycle —
avoids an append race); this doc is the macOS record.

Starting head: local mac-seed HEAD `eadad32` (tree
`e731efd0` == remote head `1540f8eb`'s tree — the
local chain recreates the remote chain's content;
remote head re-read fresh immediately before the
push, still `1540f8eb`). Brief corrections found on
arrival: the files were NOT staged (untracked `??` +
unstaged `M`, not staged as briefed) — this leg
staged exactly the 11 files below; and
`docs/ASSET-STREAMING-MACOS.md` is already tracked
since cycle 28 and UNMODIFIED, so there was nothing
to commit for it (it is not a new file).

## What landed

- `Linkpoint/MacAssetUpload.swift` (new, 764 lines) —
  `MacAssetUploadLogic` mirror (kind detection,
  Collada→glTF prepare, image / sound / animation /
  material / text inspection, readiness,
  byte/duration formatting) + `MacUploadedAssetReceipt`.
- `Linkpoint/MacAssetUploadSessionAdapter.swift` (new,
  419 lines) — the `ViewerSession` upload surface
  bridge (`uploadTexture` / `uploadMeshModel` /
  `uploadSoundAsset` / `uploadAnimationAsset` /
  `uploadMaterialAsset` / `uploadNotecardAsset` /
  `uploadScriptAsset`, capability + inventory notes);
  base upload verb owed — `ViewerSession.
  uploadNewFileAgentInventory` (trunk
  `ViewerSession.kt:3465`) has no base counterpart at
  `f251ca87`, so no live upload is claimed.
- `Linkpoint/MacAssetUploadView.swift` (new, 721 lines) —
  `MeshUploadDialog` + preview cards in macOS
  parameters (NSImage, UTType file picker,
  multi-window sheet).
- `Linkpoint/MacBackgroundAssetCache.swift` (new, 522
  lines) — `MacBackgroundAssetCacheEngine` (avatar
  prefetcher, glTF asset cache, background
  writer/reader hooks into `MacDiskCache`).
- `Linkpoint/MacColladaToGltf.swift` (new, 901 lines) —
  `MacColladaToGltfConverter.convert` (DAE → glTF/GLB).
- `Linkpoint/MacLlsdBinary.swift` (new, 123 lines) —
  `MacLlsdBinary.encode` ONLY — the mesh-upload
  pipeline needs the binary writer; the parse half is
  NOT mirrored (the upload response is LLSD XML,
  parsed by the adapter's own reader).
- `Linkpoint/MacMeshAssetDiagnostics.swift` (new, 472
  lines) — `analyzeFace` + `analyzeAsset` only; the
  scene scanner (`scanSceneAndLoadedAssets`) and the
  markdown report builder are NOT mirrored: they need
  a live `SceneStore` / `MeshFetcher` /
  `SculptFetcher`, which the macOS shell does not have
  yet (O-UPL-3).
- `Linkpoint/MacMeshUploadEncoder.swift` (new, 544
  lines) — `MacMeshUploadEncoder` (`parseModel` /
  `parseGlb` / `parseGltfJson` / `encodeToLlMesh` — the
  LLMesh payload is a zlib-deflated binary-LLSD map).
- `Linkpoint/MacPredictiveTexturePreloader.swift` (new,
  1211 lines) — `MacPredictiveTexturePreloader`;
  `tick()` returns `[]` when disabled, exactly as the
  trunk (never ported as always-on).
- `Linkpoint/MacDiskCache.swift` (+409/−47) — the
  glTF bucket (weight 0.15, purge priority 5),
  rebalanced weights (sounds 0.08, streaming 0.20,
  textures 0.30, downloads 0.07), `MacDiskSpacePolicy`
  + `autoPurgeIfNeeded`, `put` timestampMs,
  background writer/reader hooks, purge/evict APIs.
- `Linkpoint.xcodeproj/project.pbxproj` (+36) — the 9
  new files registered, ids `...11B`–`...123`
  (BuildFile + FileReference + group children +
  Sources phase each), placed as one block after
  `AssetStreamingSessionAdapter.swift` in the group.

## Verification

- Balance: all 10 touched Swift files are
  brace/paren/bracket-balanced by the cycle-73 stack
  machine (strings / interpolation / comments / raw
  strings handled), re-run from the fixed
  `vectors.py` scanner after the pbxproj edit —
  **10/10 clean**.
- pbxproj referentially validated after the edit:
  396 single-line definitions, no duplicates; 194
  BuildFiles, 199 FileReferences, no dangling
  fileRef, no Swift file missing on disk; each new
  id appears exactly 5 times (BuildFile def + its
  fileRef + FileReference def + group child + Sources
  entry). **Process catch (mine, fixed before
  commit):** the first pbxproj edit minted 25-char
  ids (`...00000111B` — one zero too many); the
  re-validation regexes initially matched shifted
  24-char windows and reported OK, but the direct
  grep found zero lines with the intended ids, which
  exposed the extra digit; all 9 ids corrected to
  24-char form and re-validated exactly.
- Trunk pins: bucket weights 0.08/0.20/0.30/0.20/
  0.15/0.07 match `DiskByteCache.kt`; `put` /
  `putImmediate` timestampMs match; `tick()`
  disabled → `[]` matches the trunk's `return
  emptyList()`; converter / encoder / LLSD /
  diagnostics / background-cache / upload-logic
  surfaces match the trunk files listed above.
- Cross-references: every `Mac*` type the new files
  use is defined in the mac tree (`MacCameraPose` /
  `MacGltfMaterialLite` / `MacPredictiveScene` in the
  preloader itself, `MacInventoryState` in
  `MacInventory.swift`, `LinkpointBase.ViewerSession`
  is the established adapter pattern); the
  background engine wires the `MacDiskCache`
  `pendingReader` / `backgroundWriter` hooks added
  in the same commit; the upload logic wires
  Collada converter → `parseGlb` → `encodeToLlMesh`
  → `analyzeAsset`.
- Scope: the `MacDiskCache.swift` diff (+409/−47)
  is upload-only (buckets, policy, purge, hooks) —
  no render-settings hunks.
- No Xcode compile — Apple proof pending.
- OpenSim probe: grid answering HTTP 404 on
  127.0.0.1:9000.
- Disk: 53 GB free — BELOW the 55 GB floor
  (source-only, no downloads; already reported once
  — do not re-report).

## Follow-up (cycle 121 correction)

The coordinator's correction to the re-push brief
arrived after the code + record + fill commits were
already on remote main: the job was bigger than a
re-push — LinkpointApp wiring, docs, and vectors
were still owed (the cycle-120 leg had written the
9 Swift files + the `MacDiskCache` edit but no
wiring, no parity doc, and no vectors). This follow-up
commit lands those on top of `7710da31`:

- LinkpointApp wiring: `assetUploadAdapter` as
  `@StateObject` at app level; `backgroundAssetCache-
  Engine` constructed in `init()` from the same
  `MacAssetCacheManager` and started once per launch
  from the main window's `.task`; `WindowGroup(id:
  "asset-upload")` with the studio view (view model
  built per window with `gltfCache:
  cacheManager.gltfAssets`); Window-menu "Upload
  Asset" entry (⌃⌘U, new `MacViewerModeWindowEntry.
  assetUpload` case, NOT disabled without a session —
  the offline half works); `SessionView` button +
  Log Out reset.
- `MacAssetUploadSessionAdapter`: `statusLine` +
  `resetOnDisconnected()` added (the cycle-120 file
  had neither).
- `docs/ASSET-UPLOAD-MACOS.md` (new parity doc —
  decisions D121-1–D121-13, findings F121-1–F121-8,
  base follow-ups F120-B1/B2, open items O-UPL-*).
- Vectors Part AK in `cycle74-macos-vectors.py`
  (trunk pins, Python mirrors of the trunk test
  contracts, Swift surface pins, balance + pbxproj
  pins, wiring pins, docs pins, OpenSim leg).
- Scope re-verified: AvatarAppearance / AvatarRig /
  SceneStore carry zero upload hunks (diffed
  `trunk-before/` vs `trunk-after/` — §13
  ride-alongs only); TextureData hunks are covered
  by the preloader's in-file two-tier store, so no
  `MacTextureData` port.

## Push

- Code commit sha: 7710da31468e123b3dc82ba4a80e7225a1efe275 (local 2edda3c)
- Record commit sha: ae75316143ff948edfe4ee2a513e35c7969990bc (local c98c610)

## Open items

- O-UPL-1: base upload verb owed —
  `ViewerSession.uploadNewFileAgentInventory` has no
  base counterpart at `f251ca87`; the adapter is a
  contract + bridge until the base half lands (U-68
  / F383.2 family). No live upload exists yet.
- O-UPL-2: `MacLlsdBinary` parse half unmirrored by
  design (upload response is LLSD XML) — mirror it
  when the shell first parses binary LLSD.
- O-UPL-3: diagnostics scene scanner +
  `formatMarkdownReport` unmirrored — needs a live
  `SceneStore` / `MeshFetcher` / `SculptFetcher`.
- O-UPL-4: SUPERSEDED by the follow-up —
  `docs/ASSET-UPLOAD-MACOS.md` is the upload parity
  doc; `ASSET-STREAMING-MACOS.md` stays the cycle-28
  U-69 doc and is not refreshed.
- O-UPL-5: first Xcode build, Simulator/device login,
  renderer remainder (Filament world view replacing
  ConnectedView) — Apple proof pending for this leg
  like every macOS leg.
- O-UPL-6: session-cycle attach seam — no caller of
  any adapter's `attach(session:)` exists in the
  shell yet; the upload adapter waits on the session
  cycle like every other adapter.
- macOS cycle-88 record `c40ef47` still stranded
  locally, recovery conditional on Joe's go-ahead.
