# Mirror cycle 575 (macOS)

Origin: Linkpoint-Apple `8983e4a3ee346f159198043c96b92a53165a91b1`
(parent `1eaece17a0f908d160c6c0f10b1f3e5c22431b08`, ahead 1/0,
3 files +6/-3, read via PAT API compare): SwiftPM runtime-layer
fix — (1) `GyroRecenterChipView` raw `.font(.footnote)` ->
`.linkpointFont(.footnote)` (UI font scaling); (2) retired-skybox
test expectation (destroyed on `destroyRetired`/second update,
not immediately after first update); (3) Lighting & Shadows
header indent expectation in a test.

macOS disposition of (2)/(3): no behaviour to mirror.
`MacReflectionsManager` already carries the
retired-not-destroyed-until-consumers-switch contract, and mac
has no indent-pinned shared-controls test. Recorded, not faked.

Substantive gap behind (1): Android PR #487 handheld gyro look
(iOS mirror cycle 561) was still owed on macOS, and mac had no
gyro/motion-look policy at all.

Landed (Kaleaon/linkpoint-mac only):

- `MacGyroLook575.swift` — source-gated motion look. A Mac has
  no handheld device-motion sensor, no interface-orientation
  remap, no 44 pt touch chip, no scene lifecycle: tracking only
  when an external motion source actually reports samples, the
  View-menu recenter item stays visible but disabled with a
  named reason when unavailable (desktop menu convention), and
  mouse/trackpad orbit + keyboard remain the camera path — no
  fake sensor. Per-window state (baseline/smoothing/recenter
  never shared across windows), key-window + active-app gate,
  deadzone 0.0015 / smoothing 0.35 / settle 1e-4 / max step
  0.35 / zenith freeze / validated sensitivity [0.25, 2.0]
  pinned from #487, rig delta with mode-aware pitch limits and
  sit-camera clear, preference default off under mac-specific
  keys. Recenter chip is pointer-sized (28 pt) and its label
  goes through MacUiFontScale — the origin defect was a raw
  unscaled font. Cmd-Opt-G recenter; Escape never closes the
  window. No file IO, no entitlement/sandbox change.
- `MacGyroLook575TestVectors.swift` — self-check vectors.
- `project.pbxproj` — build refs 314/315.

Defects not copied: raw unscaled chip font, touch-sized target
on desktop, orientation remap with no desktop meaning, shared
cross-window baseline, non-finite sample poisoning the baseline,
assuming a built-in sensor.

Verification: swift_balance `([], 0)` x2 via vectors.py import;
python replica of the state machine PASS. No Xcode:
UNVERIFIED-ON-APPLE.

Catch-up: G-575-mac-1 live wiring (external-source detection,
View menu + chip, rig feed), G-575-mac-2 Xcode/Appetize verdict.
Still owed, not folded in: #540 remainder.
