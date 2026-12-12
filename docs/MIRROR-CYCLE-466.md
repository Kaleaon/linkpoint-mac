# Mirror cycle 466 (macOS) — PR #120 pre-compiled Filament materials + CI freshness

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE. Builds on remote 99aa73c9 (465 record).

## Target

Android PR #120 feature 38016ee55af625088090c4998b7330415557b971
"build: pre-compile all Filament materials and verify
freshness in CI" (60 files +350/-1281, merge 000442d8,
read exactly via PAT; HEAD form 22052949 credited, never
the stale branch): canonical `.mat` sources consolidated
in `materials/` (+ `materials/include/atmosphere.glsl`),
12 duplicate asset `.mat` copies removed, 20 mobile
GLES+Vulkan `.filamat` pre-compiled with Filament 1.81.0
matc (`--platform=mobile --api=opengl --api=vulkan
--optimize-size`), `preferSourceOverAsset` removed from
Materials.kt (8 materials now load the pre-compiled asset
directly; 13 precompiled-only + 7 load-or-compile fallback
at HEAD), `tools/compile_materials.sh` gains `//!include`
expansion + matc version check (material version 81 =
middle component of the pinned 1.81.0), ci/publish
freshness gates (SHA-256-verified filament-v1.81.0-linux.tgz
`ce4ee046…`, cache key `filament-matc-linux-1.81.0-ce4ee046`,
recompile then `git diff --exit-code` + porcelain check),
10 material tests repointed at canonical sources.
Cycle-369 depth-culling/sky-clipping params and cycle-438
weather_precip credited, not redone.

## macOS translation

Android's mobile GLES/Vulkan `.filamat` binaries must
never ship on macOS. The Mac compiles its own Metal
variants from the same canonical `.mat` sources:
`--platform=desktop --api=metal --optimize-size`, same
matc 81. Verified in-sandbox this cycle: all 20 canonical
HEAD sources (fetched via PAT, sky/clouds/water with
atmosphere.glsl include-expanded) compile to desktop/
Metal bundles with the local Filament 1.81.0 matc; sky
recompile byte-identical (deterministic). Bundle sizes
pinned in the contract (sky 46973, water 64597,
prim_lit 137968, prim_lit_mask 146463, …). One compiled
set shared by all resizable multi-window surfaces; no
`.mat` source in the Mac bundle, no source preference.

- `MacMaterialPrecompile.swift` (new): toolchain pins
  (1.81.0 / matc 81 / linux tgz SHA-256 / CI cache key),
  the 20 canonical materials with load mode, includes and
  measured Metal bundle sizes, mac matc argument vector,
  ship gate (desktop/Metal only — mobile GLES/Vulkan
  rejected), expected-matc-version derivation,
  `//!include` expansion mirroring compile_materials.sh,
  load decision (asset first; runtime-compile fallback
  only for the 7 load-or-compile materials; missing
  precompiled-only asset is a failure), and the freshness
  gate verdict (toolchain failure / no sources / missing
  include / missing bundle / extra bundle / stale bundle
  / fresh, toolchain checked first as in the script).
- `MacMaterialPrecompileTestVectors.swift` (new):
  pinnedVectors466(), 32 checks.
- pbxproj IDs …218/…219 (fresh beyond …217; duplicate-
  definition audit clean, 661 definitions, no dups).

## Gaps

- G-466-1: compiled Metal `.filamat` bundles are not yet
  committed into linkpoint-mac or wired into a bundle
  resource + CI freshness job — the contract, measured
  sizes and gate semantics land first; committing binaries
  needs the canonical-source sync route (sources live in
  Linkpoint-Android `materials/`) so the gate can recompile
  from the same inputs instead of drifting copies.
- G-466-2: no Filament-Metal runtime load path on macOS
  yet; load decisions are policy-pinned only.
- G-466-3: first Xcode run must execute pinnedVectors466();
  Apple proof pending.

Verification: swift_balance ([],0) x2 via fixed vectors.py
import form; python mirror of include-expansion PASS;
matc 81 desktop/Metal compile of all 20 canonical sources
PASS in scratch (determinism spot-checked); vectors pinned
not executed, no Xcode. Disk 66 GB.

Remote: aeb8033427700122fde4c762f848a0935a7305cb, tree
77568a9f7eea9324b9506bcbe45c4e5991470c41 (verified equal
local/remote, parent 99aa73c9, 4 files).
