# Mirror cycle 494 (macOS): PR #264 camera-bookmark codec

Android PR #264 (merge 8fe5468b, "fix(ci): restore broken
build, re-enforce guardrails, and enable Merge Queue", 223
files) split independently: overwhelmingly restore/tooling
— Lovense/Phototools restoration (already mirrored),
ShellChromeState alignment (MacShellChromePolicy exists),
localization/Spotless/lint, CI guardrails, merge_group
triggers, ruleset docs. No fall-through to PR #159 needed:
one substantive slice was not yet on macOS.

## Slice landed

Unified camera-bookmark persistence: Prefs reads
`camera_bookmarks_v1` first, falls back to legacy
`phototools_camera_bookmarks_json`; codec caps 50, names
trimmed to 64, blank names dropped, yaw wrapped (-pi, pi],
pitch [-1.42, 1.42], distance [1.2, 64], fovDegrees
[10, 150] (legacy `fov` key, default 60), rollDegrees
[-180, 180], mode by name (unknown -> ORBIT),
focusTarget/freeOffset clamped +/-4096/axis, malformed or
non-finite payloads decode empty/skipped, `{"items":[...]}`
wrapper accepted.

- `MacCameraBookmark494` + vectors (pbxproj 266/267):
  model, mode enum with Android wire names, sanitize /
  encode / decode, UserDefaults store (sandbox), docked
  Photo Tools panel section (list, mouse selection,
  context-menu + Delete-key removal, count vs cap).
  Save-current disabled honestly — live rig capture/apply
  waits on base camera seam U-66; stored bookmarks load
  for real.
- macOS credit, not duplicated: MacVec3, MacCameraMode /
  MacCameraSnapAngle, PhotoToolsSettings, snapshot
  preview (492). No CameraBookmark existed on macOS.

## Defects not copied

1. Android encode takes first 50 before dropping blank
   names (wastes slots) — filter first, then cap.
2. Encode writes non-finite floats verbatim — sanitized
   to clamped defaults on encode too.
3. Save never clears the legacy key (stale resurrection
   if v1 blanked) — save removes legacy after writing v1.
4. Missing id falls back to non-unique name — kept for
   wire compat, duplicates de-duplicated with suffix.
PR body claims DEFAULT_FOV_DEGREES/clampRollDegrees
restored; at 8fe5468b neither symbol exists
(clampFovDegrees + inline roll clamps do) — mirrored as
actually present.

Catch-up: live rig capture/apply + bookmark apply wiring
(U-66), Xcode build proof, base U-67.

UNVERIFIED-ON-APPLE (no Xcode); swift_balance clean on
all 3 changed Swift files (vectors.py import), python
mirror 9/9 vector groups. Base untouched (U-67), iOS repo
untouched, shared Apple STATE.md untouched (iOS leg owns
it this cycle). Disk 65 GB free.

Remote: 8f7e00af, tree 4b767788 verified equal to local aec88d2 tree, PATCH main 200, parent 6f57ffdd.
