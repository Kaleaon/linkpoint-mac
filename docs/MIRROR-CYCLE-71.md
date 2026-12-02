# Mirror cycle 71 — macOS leg (Phase 6 XR spike step 1, the XR seam)

## Target

Phase 6 XR spike step 1 — the XR seam (design §9 + U-33). The
design-first spec IS complete in NEW-VERSION-DESIGN.md §9 (session
274, Dec 2, 2026); the Android trunk seam code is still in
flight/uncommitted — this leg mirrors the DESIGN spec in macOS
parameters; cycle 72 re-verifies against the landed trunk.

## Result: LANDED + PUSHED

Remote head now 01c04741141e354d05aa2a7890797dd3fd127d3c (record; code commit 95a1c2e0ada43c119f746c327725a7be5dcfcf34; local 03d97df6d639dd03d9ae53796541dacd41b5bf9c, tree 3ee6bc5dd758f500e20d186ad512cf005a146b81).
Chain: code 95a1c2e0 → record 01c04741 → note-shas TBD (filled at push; each push: remote
head re-read fresh immediately before, remote tree verified ==
local parent tree, ref PATCHed, independent gh.py readback of head
+ parent + tree).

## What landed (5 files, +504/−0)

- `Linkpoint/MacXrCameraRig.swift` (new): per-eye view/projection
  math — head pose → eye/target/up triples, `fovToProjection`
  asymmetric frustum + symmetric 60° helper, flat-mode both-eyes
  = orbit camera. Pure Swift, no native code.- `Linkpoint/MacXrSessionController.swift` (new): the session state
  machine — IDLE → PROBING → READY → SESSION_RUNNING →
  SESSION_STOPPED → IDLE, NO_RUNTIME terminal from PROBING, ERROR
  from any state; illegal edges throw. Owns no native handle.
- `Linkpoint/MacXrRuntimeProbe.swift` (new): probe protocol +
  `Present` / `Absent(reason, xrResult)` / `LoaderMissing(reason)`
  + `NoRuntimeMacXrProbe` stub returning `Absent("No XR runtime
  found on this device", nil)` — the honest degrade.
- `Linkpoint.xcodeproj/project.pbxproj`: 3 build files + 3 file
  refs (`...DD`/`...DE`/`...DF` build, `...DD`/`...DE`/`...DF`
  refs; live max before the leg: build `...DB`, ref `...DC`).
- `docs/U33-XR-SEAM-MACOS.md` (new): parity spec.
- `docs/MIRROR-CYCLE-71.md` (new): this record.

Pure-Swift translation written from the design §9 semantics
directly (NOT a copy of the iOS leg's piece), in macOS parameters
(desktop orbit camera as the flat fallback eye; probe result
carries no UI — the "No XR runtime found" surface is a desktop
window, not a phone activity).

## Verification

Vectors `hidden_files/cycle71-macos-xr-seam-vectors.py` — plain
70/0/3; --landed 73/0/0 ALL PASS after the final push. R1
transliterates the spec vectors (identity pose, 90° yaw, IPD split,
flat mode, fovToProjection symmetric + asymmetric, state-machine
legal/illegal edges, probe Absent); R2 pins design §9 literals;
R3 balance scanner over all 133 Swift files + scanner self-tests;
R4 pbxproj referential validation (no duplicate ids); R5 OpenSim
HTTP 404. No Xcode compile — Apple proof pending.

## Traps honoured (not copied)

No native bridge/session/swapchain/device leg; flat projection
never re-derived; no runtime behaviour invented (no device here);
IPD split is fallback-only; no Cardboard/GVR anywhere. No macOS XR
runtime decided (probe is runtime-agnostic). Base untouched (no
base-side export needed; U-67 in flight there; base-seed flag
honoured); no WORK-QUEUE claim. Disk 47 GB at close (below the
55 GB floor; source-only, no downloads).

## Pending

Cycle-72 trunk re-verification (landed `core/.../xr/` vs this
leg); native bridge step 2 (device-gated; Metal graphics binding
question open); macOS XR runtime decision (Joe's call, if ever);
first Xcode build; live session attach; U-67 IN PROGRESS.
Apple STATE.md prepended with the cycle-71 entry; tracking entry
logged on goal_a00b6e7ea298; run note in ~/memory/2026-12-02.md.
