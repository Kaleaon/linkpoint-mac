# Mirror cycle 551 (macOS) — Android PR #545 sculpt seams + linear prim math

Target: newest substantive Android improvement in
ac946d02...c37beb70 (181 commits). #548 and #544 above
it are CI-only, so the B0 offline-planet fallback did
not preempt. PR #545 (head 5ff05d98, merge dbd057fc):
Sculpt.kt +107/-32, PrimVolume.kt +124/-42, tests
+354/-37.

Landed as a pure contract slice, macOS parameters
(mouse + keyboard inspector, multi-window shared
immutable plans, Filament/Metal mesh builder consumer;
never an iOS/Android shell copy):

- `Linkpoint/MacSculptPrimMath551.swift` — seam plan
  (wrapsX baseType != 3, wrapsY baseType == 2, closing
  seam column/row duplicated only when the map does not
  already duplicate it within 0.02), monotonic UVs over
  the expanded grid, coincident-only seam normal
  averaging, sphere pole-row averaging (spread < 0.02),
  mirror 0x80 / invert 0x40 with forward sampling and
  winding flip on mirror xor invert, centered shear
  `shear * (t - 0.5)`, linear scale
  `taperScale(1 - pathScale, t) * taperScale(taper, t)`
  (pathScale 1.5 shrinks the bottom to 0.5, 2.0
  collapses it, 0.5 halves the top).
- `Linkpoint/MacSculptPrimMath551TestVectors.swift` —
  goldens from Android's SculptTest/PrimVolumeTest
  (16x16 maps: open sphere 17x16, pre-duplicated
  16x16, plane 16x16, open torus 17x17, closed torus
  16x16; shear bounds -0.75...0.75).
- `Linkpoint.xcodeproj/project.pbxproj` — both files
  registered (A1B2C3D4...2E0/2E1).

Defects not copied: non-finite pathScale/taper/shear
and t outside 0...1 are rejected at the validated
shell boundary instead of propagating NaN/extrapolated
geometry. Kept for parity and recorded: absolute 0.02
seam epsilon in sculpt unit space, one non-coincident
row forcing whole-column duplication, collapsed-bottom
degenerate normals relying on the smooth-normal length
guard.

Verification: swift_balance ([], 0) on both Swift
files (vectors.py import), python replica of seam /
linear / shear / flag goldens PASS. No Xcode here —
UNVERIFIED-ON-APPLE.

Catch-up: G-551-mac-1 live wiring (Filament/Metal
mesh builder + inspector fields consuming the plan),
G-551-mac-2 Xcode/Appetize proof. Shared-core
candidate: seam plan + taper/shear math belong in
linkpoint-base commonMain eventually (not claimed
this cycle, U-67 in flight). c511 + c519 flagged
items untouched.

Landed: 5b6c5f03afa4bdc90433cd7e585515b61fc9e211 (parent f9a6364737f36272a708c220b5afc01b71142fde, tree 6e806ecd18570fb00da897b9a0d0ae646775f23d verified, compare ahead 1/behind 0, 4 files).
