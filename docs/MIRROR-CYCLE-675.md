# Mirror cycle 675 — macOS leg

Origin: Android burst remainder, PR #1047 Places unified
travel (3fa6e129; contract extracted cycle 674 in
mirror-c674-android.md), extending the cycle-673 Places
window (PR #1093). Find Original (PR #1086) not taken this
cycle — queued, not faked.

Landed on Kaleaon/linkpoint-mac only:

- `MacPlacesTravel675.swift` — pure unified-travel policy:
  quick-teleport parsing (SLURL spellings, hop, web-map,
  `uri:` start, bare `Region/x/y/z`) with Android's
  128/128/25 per-axis defaults for missing/unparsable
  coordinates (z=25 deliberately, not the SLURL parser's
  30), empty-region and foreign-scheme rejection, submit
  gate taxonomy (unparseable / notConnected /
  rlvaRestricted / ready), back/forward eligibility over
  `MacTeleportHistoryState` gated by the RLVA-aware
  `canExecuteLocationTeleport` with non-mutating peeks,
  history rows newest-first capped at 32, persisted-tab
  encode/decode with the cycle-673 Destinations fallback,
  and the Destinations full-width/slim-top-bar layout
  policy honouring Reduce Motion.
- macOS parameters, not a drawer copy: the policy targets
  the Places auxiliary window — toolbar quick-teleport
  field (Cmd-L, Return submits), toolbar chevrons +
  Cmd-[ / Cmd-] for history, @AppStorage tab restore,
  window-content expansion. No touch chrome, no bottom bar.
- `MacPlacesTravel675TestVectors.swift`, pbxproj ids
  504/505.

Gaps (catch-up): G-675-mac-1 the Places window adapter
still exposes no location-teleport verb or teleport-history
feed, so the policy is not yet wired to live controls (no
dead UI shipped); Find Original (#1086) and the rest of the
burst remainder stay queued; Xcode run owed.
UNVERIFIED-ON-APPLE. Disk 44 GB, below the 55 GB floor —
no downloads taken.
