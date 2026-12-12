# Mirror cycle 504 (macOS): mouselook pitch normalisation

Android PR #324 "Normalize camera pitch input and
MOUSELOOK transitions in CameraRig" (merge fad2e07f,
feature b81f166e parent 9173f6b6, in delta
8707335d..30a0456e; CameraRig.kt +62/-50 + 3 test
files), read exactly via PAT gh_compare/gh_file
(GH_LIMIT=1000000). Rest of delta (#384 voice, #375
shell registry, #362, #358) outside this chunk.

Semantics: pitch sign differs by family (orbit 0.32
and mouselook -0.32 both look down), so crossing the
MOUSELOOK boundary negates pitch — centralised in
the mode setter (leave: clamp(-pitch,-0.45,1.42);
enter: clamp(-pitch,-1.2,1.2); same-mode/family
untouched, zoom-out accumulator reset on change),
per-helper flips removed (no double-negation),
force-mouselook idempotent. orbit() positive
deltaPitch tilts up in every mode (adds in
mouselook, subtracts otherwise; clamps
[-1.42,1.42]/[-0.45,1.42]); drag unified to
-dy*0.004 (feel unchanged); captureCustomAngle
stores orbit-space pitch (negates in mouselook);
copyFrom/applyBookmark bypass the setter (raw
restore, no flip).

Landed: MacMouselookPitch504 policy + 40 pinned
vectors (pbxproj 284/285), and in-place fixes to
the credited prior translations — MacCameraRigState
(cycle 415: didSet conversion, signed orbit,
unified mouse drag, orbit-space capture,
cumulative 0.2 m zoom-out accumulator, restoreRaw)
and MacQuickCameraRig (cycle 344: toggle flips
instead of clamp-only). MacCameraBookmark494 codec
credited; applying a bookmark must use restoreRaw.

Defects recorded, not copied: Android's public
unclamped pitch propagates NaN (non-finite pitch/
delta) through coerceIn — here sanitised/no-op.
Boundary clamps are lossy (1.4 -> -1.2 -> 1.2;
0.9 -> -0.45): kept verbatim and pinned.

Catch-up: owed bfc2a50d..bca61a0a slice from 502
remains; #384/#375/#362/#358 and #377/#343 outside
this bounded chunk; live world-window mouse/menu
wiring + base camera seam (U-66/U-67).

Verification: swift_balance via vectors.py import;
python mirror PASS. UNVERIFIED-ON-APPLE.

Remote: 25e2903f00317969380e187793d48a13b998c343
(parent bc10d127 fresh-read, tree 6617d1f2 verified,
PATCH 200, readback 6 files).
