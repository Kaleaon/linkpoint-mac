# Mirror cycle 503 (macOS): login/seed response caps

Android ce10de8b "fix(login): raise login/seed response
caps so large accounts can connect" (parent bca61a0a, in
delta bca61a0a..8707335d; 3 files +150/-3), read exactly
via PAT gh.py/gh_compare (GH_LIMIT=1000000).

Semantics: XML-RPC login cap 1 MiB -> 16 MiB
(= Http.DEFAULT_MAX_RESPONSE_BYTES; account-scaled
inventory skeleton/buddy list/gestures — Erin 2.0.247
blocked outright at 1 MiB); new seed cap 8 MiB
(capability map + inline SimulatorFeatures) and
EventQueueGet cap 8 MiB (batch scales with queued
activity); /get_grid_info and small fixed-shape
capability replies (SetDisplayName, SimulatorFeatures,
GetDisplayNames, legacy material) stay 1 MiB. Inclusive
byte bounds; >=400 error bodies still shrink to 64 KiB.

Landed: MacLoginSeedCaps503 per-surface policy
(cap/classify/allows/declaredAllows/effectiveCap,
delegating to MacHttpByteCaps as the single pinned
source) + 29 pinned vectors, pbxproj 282/283, and the
cycle-455 MacHttpByteCaps pins raised in place
(loginXmlRpcBytes 16 MiB, new seedBytes 8 MiB,
eventQueueBytes 8 MiB; its vectors updated). Credited:
MacHttpByteCaps bounded-read decisions, MacViewerSession
seed/EventQueue supervision. Base Http seam untouched
(U-67) — the base actual must pass these caps; that
wiring is the standing catch-up, not duplicated here.

Defects recorded, not copied: Android's regression test
never drives an EventQueue poll at/over its cap (only
asserts the constant >1 MiB) — vectors here pin the
EventQueue boundary; its seed fixture pads with a
synthetic "Padding" entry (fixture shortcut).

Catch-up: owed bfc2a50d..bca61a0a slice from cycle 502
remains; other bca61a0a..8707335d commits (PRs
#319/#343/#377) are outside this bounded chunk.

Verification: swift_balance ([],0) x4 via vectors.py
import; python mirror PASS. UNVERIFIED-ON-APPLE.

Remote: ca5e86fb0be7b1374d6656d792b76b28e5e3c747
(parent c5eaeabf fresh-read, tree 93206f8e verified,
PATCH 200, readback 6 files).
