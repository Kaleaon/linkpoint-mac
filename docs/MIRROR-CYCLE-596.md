# Mirror cycle 596 (macOS): per-grid WebView storage isolation

Target: Android PR #848 (merge ~812c75c9, Android head e8f0f2a6) —
`GridWebViewStorageManager`: AndroidX WebKit multi-profile
`grid_<GridCacheKey>` profiles isolating cookies, DOM storage and
HTTP cache per grid, bound before load, live views tracked per
profile, deletion deferred to last dispose, clear/delete/clear-all
per grid, and a purge-the-default-store fallback when multi-profile
is unsupported.

Audit at mac main 41f91d14: code search `WKWebsiteDataStore` = 0
hits — no per-grid web storage contract existed. This leg lands the
policy only; no live WKWebView consumes it yet.

## macOS translation (own parameters, not an Android/iOS copy)

- `WKWebsiteDataStore(forIdentifier:)` (macOS 14+) is the identified
  persistent store. The identifier is a deterministic name-based UUID
  (SHA-256 over a namespaced sanitized grid key, version/variant bits
  set), so all windows on one grid share a store while windows on
  different grids are isolated simultaneously — multi-window desktop
  semantics, not one active grid.
- A WKWebView's data store is fixed by its `WKWebViewConfiguration`
  at creation and cannot be rebound. A window switching grids needs
  a new WKWebView built with that grid's store before first load;
  rebind attempts are typed rejections (`rejectedRebind`).
- Pre-macOS-14 fallback: non-persistent store per view plus purging
  the legacy default store only on actual grid change.
- Stores live in the app sandbox container under WebKit's ownership;
  no entitlement added, no user file access. Existing
  `network.client` sandbox entitlement is unchanged.
- Mouse/keyboard surface is the menu bar: Privacy > Clear Web Data
  for <grid>…, confirmation sheet on the key window, no destructive
  keyboard shortcut.
- Sanitizing mirrors base `GridCacheKey.sanitize` (empty → default,
  mock → local, presets/safe segments pass, unsafe → slug-hash16).

## Defects in the origin deliberately not copied

- Android `clearGridStorage` also deleted the profile when idle,
  conflating clear with delete. Here clear only removes data
  (all 9 WKWebsiteDataType buckets); delete is explicit.
- Android detach guessed the fallback bucket when the profile bucket
  was absent. Here each binding records its exact grid key.
- Android attach silently cancelled a pending deletion after the
  data was already purged. Here `dataAlreadyPurged` is reported.
- `isGridProfileName` accepted any `grid_` prefix. Here the
  remainder must be a safe sanitized segment.

## Files

- `Linkpoint/MacGridWebDataStore596.swift` — policy/state machine.
- `Linkpoint/MacGridWebDataStore596TestVectors.swift` — pinned vectors.
- `Linkpoint.xcodeproj/project.pbxproj` — target membership.

## Verification

swift_balance ([], 0) on both Swift files via vectors.py import;
python replica of the pinned vectors PASS (recorded in the cycle
report). No Xcode on this VM — UNVERIFIED-ON-APPLE.

## Catch-ups

- G-596-mac-1 live wiring: WKWebView creation with per-grid
  configuration store (shared-media/splash surfaces), grid-switch
  view recreation, Privacy menu + confirmation sheet, removeData /
  remove(forIdentifier:) calls, fallback availability check.
- G-596-mac-2 Xcode build + macOS run verdict.
