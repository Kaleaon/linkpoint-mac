# Mirror cycle 631 — macOS leg

Target: Apple 63b47380 (s1325) is a test-only
HttpResponseCap stub fix (declared-length stubs now
finish loading so URLProtocol flushes; 1 file,
+19/-7) — nothing to mirror. Fallback queued parity:
@Observable batch 13 (mac head b72197e0; ~49 stores
remained per c630 arithmetic).

Migrated end to end, in macOS parameters (app-level
@State owners shared across windows, teleport
progress panel + menu-bar status, minimap window,
area-search and inventory windows with keyboard
search/sort, mouse + keyboard — translation, never
an iOS copy):

- `MacTeleportSessionAdapter`
- `MacMinimapSessionAdapter`
- `MacAreaSearchSessionAdapter`
- `MacInventorySessionAdapter`

Single-owner discipline (Appendix C.42): LinkpointApp
owns all four with `@State`. Code search confirmed no
other construction site. Wrapper sites become plain
properties (teleport progress panel, minimap views,
session window, root dispatcher); the area-search
and inventory windows are `@Bindable` for their
`$adapter.sort` / `$adapter.searchQuery` bindings.

Ignored-but-UI-read audit: `@ObservationIgnored` only
on the teleport store / auto-clear flag / re-issue
handler, the minimap waypoint store, and the
area-search / inventory session handles + inventory
poll timer. Every formerly `@Published` property
stays tracked, plus formerly-unpublished UI-read
values (teleport availability flags, minimap
account / cameraYawProvider / lastFeed — regionName,
regionHandle, radarSummary and nearbyAvatars derive
from it — and area-search account).

Defects fixed, not copied: equal-value assignments
invalidated readers on every poll/refresh — teleport
snapshot/lastFailure/pendingReissue clears, minimap
1 s feed (isConnected, self-position tuple, party
names, markers, waypoint bearing) and equal
zoom/rings sets, area-search sort re-pick, blacklist
refresh and detach/account clears, inventory 1 s
poll state/statusLine/lastError. All
equality-suppressed (tuple compared element-wise).

Verification: swift_balance via vectors.py import on
every changed Swift file; python replica of the
policy arithmetic; wrapper grep clean for the four
stores. UNVERIFIED-ON-APPLE (no Xcode on this VM) —
teleport/minimap/area-search/inventory window run
still owed.

Catch-up: G-631M-1 ~45 ObservableObject stores
remain (arithmetic from the c615 audit basis, not a
recount); G-631M-2 Xcode run.
