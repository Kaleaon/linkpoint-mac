# Mirror cycle 501 (macOS): PR #292 avatar version tokens

Newest Android delta 9173f6b6..bfc2a50d was CI/tooling
only (PRs #311/#312/#313, no viewer semantics), so the
501 leg fell through to burst PR #292 "Cache avatar BoM,
ARC, and VisualParams with monotonic version tokens"
(merge e8b0e834, core 8a922cda). Files were staged by
the 501 leg but not landed; landed by cycle 502 leg
2026-12-12 after re-verification.

Landed: MacAvatarVersionToken501 (completion counter,
base-colour resolution, hidden-slot PBR scan gating,
complexity-settings counter, per-avatar BoM/ARC dirty
verdicts with UNVERSIONED -1 / NO_READY_FILTER -2 /
NO_PBR -3 sentinels) + 47 pinned vectors, pbxproj
280/281. Credited: MacSceneIndex structuralVersion,
MacBackgroundAssetCache/MacSceneDirtyScans. Defects not
copied: none identified; UNVERSIONED recomputes every
frame by design (recorded, kept).

Verification: swift_balance ([],0) x2 via vectors.py
import; python mirror PASS. UNVERIFIED-ON-APPLE.

Remote: 66cfa48cb1f0c628ab984fe80734d1a6e9a2cd8e (parent d53e0adb fresh-read, tree 09936944 verified, PATCH 200, readback).
