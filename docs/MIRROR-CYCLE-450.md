# Mirror cycle 450 (macOS, ORIGIN leg) — pbxproj duplicate-ID fix + manifest audit

Target: fix the mac pbxproj duplicate-ID defect first
noted cycle 339 (re-scoped s1052/s1053) and audit the
whole project manifest. Base untouched (U-67 in flight);
no Swift source changed, no iOS shell code/settings
copied — macOS parameters only.

## Defect (verified against the remote blob)

At remote head 3af99df5 the pbxproj blob is byte-identical
to the local mac-seed copy, and buildFile/fileRef ID
suffix ...12E was shared by two files:

- `A1B2C3D4000100010000012E` / `A1B2C3D4000300030000012E`
  defined twice each — once for AdaptiveQuality.swift,
  once for ChatModernisationSessionAdapter.swift — with
  both files also listing the same IDs in the group
  children and the Sources build phase (8 lines total).
  Xcode resolves a duplicated object ID to one object,
  so one of the two files was effectively not in the
  build.

## Fix

ChatModernisationSessionAdapter.swift takes the fresh
pair ...194 (suffixes previously ran through ...193;
...194 was unused):

- buildFile `A1B2C3D40001000100000194`,
  fileRef `A1B2C3D40003000300000194`
- all four of its lines updated consistently
  (PBXBuildFile, PBXFileReference, group child,
  Sources phase entry).
- AdaptiveQuality.swift keeps ...12E unchanged.

## Full manifest audit (pre- and post-fix)

- 613 object definitions, 612 unique post-fix; the only
  remaining repeated ID is the native-target ID
  `A1B2C3D40006000600000001`, which legitimately appears
  again as the TargetAttributes key in PBXProject —
  standard pbxproj structure, not a duplicate object.
- Zero dangling references: every 24-hex ID referenced
  anywhere in the file is defined.
- 294 Swift sources on disk, 294 PBXBuildFile entries in
  Sources, 294 Sources-phase entries (293 unique IDs
  pre-fix, 294 post-fix); no Swift file on disk missing
  from the project, none in the project missing on disk.
- 299 file references: the 294 Swift files plus
  Localizable.xcstrings, Linkpoint.entitlements,
  Info.plist, LinkpointBase.xcframework, Linkpoint.app.
- No other duplicate IDs anywhere in the manifest.

## Verification

- Remote blob fetched via PAT route at head 3af99df5 and
  diffed against local: identical apart from transport
  framing; defect present remotely, not a local artifact.
- Post-fix audit re-run: duplicate definitions gone
  (target/TargetAttributes aside), Sources entries
  294/294 unique, dangling refs still zero.
- Apple proof pending — no Xcode on this VM, so the
  project has not been opened/built by Xcode here;
  UNVERIFIED-ON-APPLE. The fix is a pure ID rename in
  the manifest; both Swift files were already on disk
  and unchanged.

## Catch-up

- G-450-1: Xcode open/build proof that both
  AdaptiveQuality.swift and
  ChatModernisationSessionAdapter.swift now compile
  into the target (needs a Mac/Xcode run).
- Next fresh pbxproj suffix is ...195.

Remote: 0f6d75db8dc0c1ad3d2e332219dfeaebc833494e, tree ae92c67a9f6444d3eb60f9a76f483e4f48b42171 (verified equal local/remote, parent 3af99df5).
