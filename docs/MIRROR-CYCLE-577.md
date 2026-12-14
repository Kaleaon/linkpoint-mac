# Mirror cycle 577 (macOS)

Origin: Android PR #540, merge
`7cbeceea0e4ebfd2c8f5d232fd8514ae21da2d99` "shared state kit,
live SimStats telemetry, 22-screen canonical parity" (read via
PAT API, GH_LIMIT=1000000). Mac already had the state kit
(`MacStateKit565`, c565 de949bf4) and SimStats
(`MacSimTelemetry567`, c567 dc67662c) — not duplicated. Audit of
mac head `579584e5`: no `TransactionsLogic`,
`LocalGridAccountStore`, or `resolveSubViewKey` anywhere (code
search 0/0/0), no transaction/offline/route files; existing
cache/profile files (`MacCacheSettings`, `SavedAccountProfiles`)
are settings surfaces, not the canonical routes. So the genuine
remainder landed here as one contract slice.

Landed (Kaleaon/linkpoint-mac only):

- `MacTxOffline577.swift` — transactions (all/payments/receipts
  filter + search, session inflow/outflow skipping failed,
  itemized receipt text, LindeX buy URL), offline LocalGrid
  accounts (legacy/extended `residents.properties` line parse,
  name normalization, create/reset-password plans) and OAR
  (entry classification, prim field clamps, export entry plan,
  account/oar/assets/cache tabs), CACHE/NOTICES/PROFILE route
  resolution with sub-views (im/system, 2nd_life/picks) and
  notice-kind mapping, and the desktop presentation plan.
- `MacTxOffline577TestVectors.swift` — self-check vectors,
  including the origin parity-test fixture shape.
- `project.pbxproj` — build refs 318/319.

macOS parameters (translation, never an Android/iOS copy): one
resizable window per route with per-window state, menu-bar
commands with shortcuts (Cmd-Shift-T/K/N/P, Cmd-Shift-O offline
grid), Cmd-F search and Cmd-C copy-receipt in the transactions
window, arrow-key table selection, 28 pt pointer targets,
`.oar` import/export through NSOpenPanel/NSSavePanel under the
sandbox (user-selected files, security-scoped bookmarks),
`residents.properties` in Application Support, Buy L$ handed to
the default browser. Filament/Metal and base
macosArm64/macosX64 are untouched by this shell contract.

Defects not copied: `passwordHash` exposed to the UI (mac
summary carries only `hasCustomPassword`), malformed account
lines silently deleted on rewrite (mac quarantines with raw
text + reason), regex-only OAR extraction that is not round-trip
safe (mac structured fields, XMLParser + entity unescape at
wiring, same fields written back), NaN passing through clamps
(finite-or-default), oversized/traversal OAR entries silently
skipped (rejected with a kind), stale/any-region SimStats
(already handled c567, not reopened).

Verification: swift_balance `([], 0)` x2 via vectors.py import;
python replica of filter/totals/receipt/account/OAR/route logic
PASS. No Xcode: UNVERIFIED-ON-APPLE.

Catch-up: G-577-mac-1 live wiring (SwiftUI windows/tables/menus,
pasteboard, panels + bookmarks, XMLParser OAR codec over
gzip/tar, account store IO + Keychain, cache buckets, notices
mark-all-read, profile editor launch), G-577-mac-2
Xcode/Appetize verdict. With this, the #540 remainder is closed
on macOS at contract level (state kit c565 + SimStats c567 +
transactions/offline/routes c577).
