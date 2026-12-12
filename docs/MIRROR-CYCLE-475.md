# Mirror cycle 475 (macOS) — Build Studio picker / batch PBR

Target: Android PR #306 merge `4fba852f` "Add Build Studio
inventory asset picker and transactional batch PBR commits",
read via PAT gh.py GH_LIMIT=1000000, STATUS 200, 8 files
+1501/-175. Large, so ONE bounded sub-chunk: the pure
contract/policy logic. Base untouched (U-67 in flight).
Disk 65 GB free. UNVERIFIED-ON-APPLE (no Xcode on this VM).

## Contract (PR #306, exact)

- `SimObject.resolvedFaceCount`: positive decoded mesh
  count wins; sculpt = 1; mesh infers max(materialIds,
  highest explicit texture face + 1) else DEFAULT_MAX_FACES
  8; parametric prims from PrimVolume face count, >= 1.
- Face targeting bounded by resolved count: negative = all
  faces; explicit clamped; inspection face = first
  non-nil material id within count else 0; labels
  "All Faces (N face/faces)" / "Face F<i>".
- Picker: asset type 0 (Textures) / 57 (Materials); default
  folder = typeDefault match else root; AT_LINK unwrapped,
  unresolved/nil asset rejected; blank query browses direct
  children, non-blank searches all loaded items by
  name/description; name-sorted; display name by asset id
  with IMG_BLANK = "Blank Texture"; cycle-safe breadcrumbs.
- Batch commit: distinct non-negative sides queued into
  MaterialWriter, ONE ModifyMaterialParams flush POST;
  false while in flight, on no valid sides, or when nothing
  queued; optimistic editor state rolled back on failure.
- Typed status (message + isError); strict required-UUID
  parsing extended to the Legacy texture field.

## Landed (macOS translation)

- `MacBuildStudioPickerPolicy475.swift`: face-count /
  target / inspection / label policy; picker default-folder,
  asset resolution, entry filtering, display name,
  breadcrumbs over credited MacInventoryState (cycle 420
  resolveItem/effectiveAssetType/navigationPathTo, cycle 473
  tabs kept separate); batch plan + single-flush gate +
  generic rollback; typed status; strict UUID parse.
  Desktop parameters: resizable sheet/auxiliary window,
  sidebar tree, breadcrumb path control, Cmd-F search,
  Cmd-Up/Cmd-R, keyboard selection — no bottom sheet, no
  48dp touch targets. Wire send (ModifyMaterialParams POST)
  and picker/Build Studio UI wiring are session/host-owed.
- `MacBuildStudioPickerPolicy475TestVectors.swift`: pinned
  vectors for every rule above.
- pbxproj IDs ...234/...235 (next sequential, checked free).

## Defects / divergences (not copied blindly)

- Android batch is only partly transactional: sides that
  queue successfully flush even if others fail to queue;
  rollback restores UI editor state only. Mirrored as-is
  (plan + queued gate) and flagged, not "fixed" silently.
- Out-of-range explicit face clamps to the last face
  instead of rejecting — kept for parity, flagged.
- Android picker search can repeat an item listed under
  two folders (flatten, no dedupe); mac dedupes by item id.

## Catch-up owed

- Build Studio inspector UI + picker sheet/window wiring,
  auto-open/auto-fetch of unloaded folders, session
  ModifyMaterialParams batch send, prim-volume face-count
  host input, strings/localization. Xcode compile verdict.

Remote: main 33a2c737, tree fdbe958e (read back).
