# Mirror cycle 459 (macOS) — centralize 3D math (Android PR #116)

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE. Builds on remote 582101fb (458 record).

## Target

Android PR #116 feature
4ea36fc33a9aefff9769a6c751c0cd491179becc "Centralize 3D math
helpers in core/scene/Math.kt" (22 files, +423/-382): Math.kt
gains Vec3.normalized(eps=1e-12, fallback=+Z),
Quat.normalized(eps=1e-6, fallback=IDENTITY), smoothstep
(equal-edge guard), composeTrsMatrix x3 (scalar / Vec3+Quat+
diag scale / uniform scale, column-major T*R*S),
normalizeVec3Array (in-place, fallback), computeSmoothNormals
(area-weighted, OOB indices skipped, fallbackNormals
normalized with eps floor); 20 call-site files deduped onto
them; MathTest added (6 tests). Read exactly via PAT gh.py
(GH_LIMIT=1000000, STATUS 200).

## macOS translation

Pure value math for resizable session windows / Filament-Metal
surfaces; no touch/safe-area/lifecycle parameters. Types nested
under `MacMath` — mac-seed already has multiple top-level
MacVec3 definitions, so a new top-level Vec3/Quat would
collide; existing call-site types are untouched.

- `Linkpoint/MacMath.swift` (new): MacMath.Vec3/Quat with the
  exact eps/fallback defaults, smoothstep, composeTrsMatrix
  (scalar + Vec3/Quat diag into inout [Float]; uniform
  allocating), normalizeVec3Array inout, computeSmoothNormals
  with fallbackNormals semantics.
- Dedupe wiring where semantics match exactly:
  AuroraAtmosphere.smoothstep delegates to MacMath.smoothstep;
  MacMeshUploadEncoder.normalizeVec3Array delegates with its
  +Y degenerate fallback preserved. Director's Double
  smoothstep(u) is a different (single-arg) helper — left.
- `Linkpoint/MacMathTestVectors.swift` (new):
  pinnedVectors459(), 26 checks transcribing MathTest
  case-for-case. Kotlin assertSame on the out-array has no
  Swift value-type analogue; inout contents checked instead.
- pbxproj IDs …208/…209 (verified free, no duplicate def IDs
  among 641).

## Gaps

- G-459-1: remaining mac duplicates (per-file MacVec3
  normalized variants with differing fallbacks, MacRenderBackend
  nested Vec3/Quat, computeNormals copies) not yet migrated —
  each needs its fallback audited before delegating.
- G-459-2: first Xcode run must execute pinnedVectors459();
  Apple proof pending.

Verification: swift_balance ([],0) x4 (both new files + both
edited files); python numeric mirror of smoothstep/TRS PASS;
vectors pinned not executed. Disk 68 GB.

Remote: 17abacac03102fb7ef438ee60c97064672e9b677, tree feb5fa7cac949384b503344c5f6b5b9977d53d85 (verified equal local/remote, parent 582101fb, 6 files).
