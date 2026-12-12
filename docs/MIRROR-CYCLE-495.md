# Mirror cycle 495 (macOS): PR #159 AIS->UDP inventory fallback

Android PR #159 slice (specified cycle 494): AIS inventory
fetch failure falls back to UDP FetchInventoryDescendents,
guarded by a circuit breaker. Landed here as one bounded
pure-value policy; live AIS cap call + UDP send remain
session-layer wiring (base U-67 verbs pending).

## Slice landed

- `MacInventoryFetchFallback495` + vectors (pbxproj 268/269):
  transport-neutral request (owner, folders, wire sortOrder,
  fetchFolders/fetchItems), AIS outcome classification,
  decision (`tryAis` / `fallbackUdp(batches)` /
  `joinInFlight` / `suppressReplay` / `noFetch`), breaker
  (3 consecutive failures open, 60 s cooldown, single
  half-open probe, probe success closes / failure re-opens),
  in-flight dedupe (30 s TTL), completed-request replay
  guard (120 s TTL, armed by AIS success and UDP finish),
  UDP batches of at most 255 folders.
- macOS translation: one policy value owned by the session
  actor, shared by all resizable session windows and
  menu-bar/context-menu inventory actions; injected monotonic
  time. No iOS/Android shell code copied.

## Defects not copied (recorded cycle 494)

1. No TTL — in-flight, replay, and breaker entries all expire.
2. Non-idempotent replay — completed key suppresses re-send
   inside its TTL.
3. No dedupe — identical concurrent requests (folder order
   aside) join one in-flight entry.
4. Owner/sort hardcoded — ownerId and sortOrder pass through
   verbatim into every batch; different sort = different key.
5. take(255) truncation — folders past 255 form further
   batches (600 folders -> 255/255/90), none dropped;
   duplicate folder ids fetched once.

Cancelled fetches never fall back and never trip the
breaker; cap-unavailable/malformed/timeout/transport/HTTP
errors do fall back.

Catch-up: live AIS/UDP session wiring (U-67), Xcode build
proof, base consolidation candidate (fallback policy is
shared-core shaped; no claim this cycle).

UNVERIFIED-ON-APPLE (no Xcode); swift_balance clean on both
Swift files (vectors.py import form). Disk 65 GB free.

Remote: 4099cc2c, tree b253fcb9 verified equal to local 10616d8 tree, PATCH main 200, parent eba53c6a.
