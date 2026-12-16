# Mirror cycle 672 (macOS)

Target: newest Android landing
`228613a3..b18f4cb5`, PR #1105
(`5172327e` "Arbitrate IK constraints by
per-joint priority and track ease weight",
verified via GitHub API compare + commit
patch). The rest of the range is R8/CI
removal, Experience permissions, COF
attachment reconciliation, and a Filament
Vulkan guard — no macOS shell surface in
this chunk; IK arbitration is the genuine
mirror target. macOS `AnimConstraints.swift`
(cycle 175) had no priority arbitration.

Landed: arbitration inside the existing
`MacAnimConstraints` solver +
`MacIkArbitration672TestVectors`
(pbxproj ID 499).

- `ConstraintApplication` gains `priority`,
  `sequenceId`, `trackWeight` (defaults
  0/0/1, so existing callers are unchanged).
- Effective weight = ease-window weight x
  clamped track weight (non-finite track
  weight is 0); at or below `1e-4` the
  constraint is skipped.
- Applications sort stably descending by
  `(priority, sequenceId)` before solving.
- `JointOwnership` + `recordOwnership`
  mirror the trunk `BlendedPose`
  jointPriorities/jointWeights recording:
  higher priority replaces, equal keeps the
  larger weight, negligible weight records
  nothing. The future macOS player fills
  this while blending; `apply` takes it as
  `jointOwnership` (default empty).
- `availableJointWeight` /
  `recordConstraintClaim` mirror the trunk
  helpers exactly, including the
  same-priority max-instead-of-sum rule.
- Chain constraints cap at the minimum
  leftover weight across every chain joint
  and record the claim on all of them;
  chainLength-0 positional constraints cap
  and record on the source joint. Fully
  suppressed constraints leave the pose
  untouched.

macOS parameters: arbitration state is
local to one solve, so each window's
avatar rig in a multi-window, resizable
desktop session arbitrates independently —
no cross-window claim leakage. Low Power
Mode deliberately does not alter
arbitration (correctness rule, not a
quality knob; frame-rate reduction stays
with the renderer/Metal frame loop).
Mouse, keyboard, and menu-bar surfaces are
not involved; nothing is copied from the
iOS shell.

Not claimed: a macOS animation player
filling ownership/track weights from live
animations (no local player yet — seam
only), the in-place workspace-buffer
overload Android also carries, renderer
frame-loop attach, Xcode compile.

Verification: Swift balance via vectors.py
import and a python replica of the
arbitration checks PASS. No Xcode on this
VM — UNVERIFIED-ON-APPLE.

Catch-up/next: player-side ownership
collection when the macOS player lands,
renderer frame-loop attach, per-voice
sound / PHASE attach, Xcode compile.
