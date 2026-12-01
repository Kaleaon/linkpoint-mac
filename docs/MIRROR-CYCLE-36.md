# Mirror cycle 36 — macOS: Filament 1.81 upgrade

**Date:** 2026-12-01 ~14:00–14:25 CST
**Target:** Filament 1.81 upgrade, LANDED in
Kaleaon/Linkpoint-Android remote main (`2199047a1` pin +
`3a8a7df74` Scene.remove + `75933f79c` cubemap adaptation,
11:50–11:54 CST; toolchain follow-ons through `ae773152`,
13:44 CST).
**Core:** none — Android-trunk-only upgrade; linkpoint-base has
NO Filament pin anywhere (Dec 1 all-versions sweep). base-seed
NOT touched (U-67 in flight; Session 2 flag blocks base-seed
ops). NO WORK-QUEUE claim.
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — spec + verification record pushed to
remote main `5042722e` (code local `e273045`, tree `6c76b3d3`
== local; parent remote head `0db1284b` re-read immediately
before pushing; ref PATCHed; head + tree re-verified after).
No code pin exists in mac-seed to bump, so the piece is the
pin doc + audit, not a version bump.

## Lock

No macOS loop session in flight at cycle start (memory log:
last Apple session 389 was iOS, complete 13:38 CST; cycle-35
close ~13:55 CST). The macOS loop HAD landed after the
parent's start check: remote head moved `4f9e6195` → `0db1284b`
(HUD expansion, contract, 13:56 CST) while the local clone sat
at `f8d8ae1`. Local tree was CLEAN. The leg synced the 5 HUD
files locally first (blob-sha-verified against remote tree
`7af6fc83`, all 5 MATCH) as scaffold commit `775bdbd`, whose
tree == remote tree `7af6fc83` — then built the Filament
commit on top of it. The HUD content belongs to the loop
session; this leg only carried it so the push could chain on
the current head. Shared Apple STATE.md NOT edited (the iOS
subagent owns it); this note + `docs/FILAMENT-1-81-MACOS.md`
are the macOS cycle record. Disk 53 GB free at start and end
(BELOW the 55 GB floor; source-only work, no downloads).

## What landed

- `docs/FILAMENT-1-81-MACOS.md` (new) — the pin: Filament
  **1.81.0** as the macOS renderer target version; the
  material-version rule (all `.mat` sources recompiled with
  matc 1.81.0 → material Version 81, zero source changes;
  v81 blobs rejected by a 1.53.4 runtime; no mixed-version
  sets); the CORRECTED API-break list in native C++ reading
  (`Scene.removeEntity` → `Scene.remove` is binding-level —
  the C++ spelling is pinned at first build, O-FIL81-1;
  FaceOffsets overload does NOT exist in 1.81 — per-face
  uploads from day one, D-FIL81-3; PixelBufferDescriptor
  3-arg deprecation is Java-only, N/A); the 3
  verify-at-compile items as they apply to macOS
  (`Engine.create` → expected
  `Engine::create(Backend::METAL)`, O-FIL81-2;
  `destroySwapChain` → per-window teardown ordering,
  O-FIL81-3; `setImage` overloads → pin from 1.81 headers,
  O-FIL81-4); the JNI double-shift non-applicability proof
  (zero JNI / `setImage` / `removeEntity` calls in Swift; no
  engine, no Metal view); macOS parameters (multi-window,
  mouse + keyboard, menu bar, sandbox settings O-FIL81-6);
  the eight "1.53.4" provenance references, deliberately left
  (D-FIL81-5); decisions D-FIL81-1–5; open items O-FIL81-1–8.
- `docs/MIRROR-CYCLE-36.md` (new) — this note.
- `README.md` — Filament 1.81 paragraph in the Status section.
- No Swift file added or changed: no Filament pin exists in
  mac-seed to bump, and no pin location was invented
  (D-FIL81-4). The eight "1.53.4" strings were NOT edited.

## Verification

Vectors `cycle36-macos-filament-vectors.py` (in the Apple
goal's `hidden_files/`) — **PASS** (counts in the script
output): the 1.81.0 pin + Version 81 rule in the spec doc;
the eight pre-existing "1.53.4" references are exactly the
known descriptive set (further mentions are in this cycle's own
spec doc / cycle note / README paragraph, all upgrade-record
context; no pin-pattern match anywhere); zero
JNI / `nSetImage` / `setImage` / `removeEntity` /
`Texture.Builder` calls in the 68 Swift files; no
`Engine.create` / `MTKView` / `CAMetalLayer` in the shell;
pbxproj Sources == Swift files on disk (68 == 68, ids
unique, no dangling); the HUD sync files present with the
remote blob shas; local OpenSim answering on
`http://127.0.0.1:9000/` (HTTP 404 = grid listening). Push:
remote head re-read into a variable immediately before
pushing, remote tree verified == local parent tree, ref
PATCHed, head + tree re-verified after: remote commit
`5042722e` (tree `6c76b3d3` == local `e273045` tree), parent
`0db1284b`, 3 files. Record commit (this note's sha fill-in)
follows as a second push.

## Pending

- First Xcode build (O-FIL81-1/2/4/8 pins: C++ scene-remove
  spelling, `Engine::create` spelling, `setImage` overloads,
  `LightManager.setCastShadows` existence). Apple-side status
  UNVERIFIED-ON-APPLE.
- macOS matc invocation for the Metal backend (O-FIL81-5);
  move the pin into the backend's dependency declaration when
  it lands (O-FIL81-7).
- Script dialogs (`da6e1b062`) + E-4 remainder (`95f6a0fc`)
  still queued (cycle-37 candidates); U-67 still in flight in
  base.
