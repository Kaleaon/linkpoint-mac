# Mirror cycle 605 — macOS leg

Target: queued Apple PR #211, "Enable unified multiplatform
macOS Metal and visionOS RealityKit builds", merged
`d341522e` (head `3c089f14`), in Apple head `887d1fcf`
ancestry. Substantive, not already mirrored on macOS: cycle
604 took #208 (viewport consolidation) from the same range;
#211's macOS-enablement semantics were still open here.
Fallbacks #195/#187/#167 not needed.

Semantics (credited to #211): macOS 14+ mounts the live Metal
viewport host instead of black/fallback; accessibility
controls + movement pad compile off UIKit; copy buttons route
through a platform clipboard bridge; WebRTC/Filament
XCFrameworks carry macOS slices (`macos-x86_64_arm64` search
path, no iOS/xros paths); per-SDK macOS Info.plist with
`LSApplicationCategoryType`, `LSMinimumSystemVersion`,
`NSHighResolutionCapable`, no `LSRequiresIPhoneOS`; engine
publishes scene-prim updates; CI fails rather than skips when
the macOS slice/job is missing. Policy-file diffs in #211 are
swiftformat-only — no semantics, not mirrored.

## Landed (macOS parameters)

- `Linkpoint/Info.plist` — the three macOS metadata keys
  added to this repo's own plist (category
  social-networking, minimum version from
  `$(MACOSX_DEPLOYMENT_TARGET)` = 14.0 in pbxproj,
  high-resolution capable). Existing SLurl schemes, version
  keys, and microphone text untouched.
- `Linkpoint/MacMultiplatform605.swift` — pure contract:
  macosArm64/macosX64 slice selection (iOS/xros/tvOS/watchOS
  slices rejected), Info.plist required/forbidden key
  validation, viewport mount (live Metal always with HUD
  overlays + lifecycle hooks; fallback only hostless, always
  reasoned, never black), per-window multi-subscriber
  change-gated scene-prim feed, copy plan (empty never clears
  NSPasteboard), keyboard/mouse movement axes (WASD/arrows,
  opposing keys cancel), CI gate (skipped/missing-slice fail).
- `Linkpoint/MacMultiplatform605TestVectors.swift` — golden
  checks for all of the above.
- pbxproj registration (ids 376/377).

macOS parameters, distinct from iOS — translation, never a
copy: this repo stays the only macOS shell (mouse + keyboard,
multi-window resizable, menu bar, sandbox entitlements
unchanged); no unified-target, visionOS, RealityKit, or
ImmersiveSpace code enters it; movement is keys/mouse, not
touch geometry; copy is NSPasteboard; Filament on Metal over
base macosArm64/macosX64 frameworks.

## Defects not copied

- macOS built inside the iOS repo's unified target — repo
  rule violation if mirrored literally.
- Non-iOS `WorldViewportView` branch drops `hudOverlays` and
  all lifecycle hooks (backend-retry reset, AO/zen
  appear/disappear/change). Live mount here keeps both.
- `onScenePrimsUpdated` single optional closure: second
  subscriber clobbers the first; fires on unchanged prims.
  Multi-subscriber, token-unsubscribed, change-gated here.
- `NSPhotoLibraryAddUsageDescription` (iOS-only) in the macOS
  plist. Forbidden here; snapshots use the sandbox panel.
- Movement pad un-gated as touch geometry on desktop.
  Keyboard/mouse axes here.
- Staged visionOS base patch + `REQUIRE_ALL_SLICES` coupling
  macOS CI to xros slices. macOS gate here depends on the
  macOS job/slices only.

## Verification

UNVERIFIED-ON-APPLE: no Xcode on this VM. Swift balance via
fixed Apple `vectors.py` import (`swift_balance`), plist XML
parse, and a Python replica of the contract logic. Disk
45 GB, below the 55 GB floor — source-only, no downloads.
Shared Apple STATE.md not edited (iOS leg race); this doc is
the record.

## Gaps / catch-up

- G-605-mac-1: live wiring — mac host does not yet consult
  `resolveMount`, publish through `ScenePrimsFeed`, route copy
  buttons through `copyPlan`, or drive movement from
  `movementAxes`.
- G-605-mac-2: no CI workflow exists in this repo, so the
  macOS gate is contract-only until a macos job lands (needs
  LinkpointBase.xcframework present; Frameworks/ is README
  only today — a job added now would fail on the missing
  framework, so none was faked).
- G-605-mac-3: Xcode compile + vector run on
  macosArm64/macosX64.
