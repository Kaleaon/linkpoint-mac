# Mirror cycle 341 — SavedAccountProfiles (macOS)

The SavedAccountProfiles half of Android `a60b1d1c`
("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106 "Linkpoint 2.0.4"). Cycle 337
mirrored its theme data, cycle 338 its movement half,
cycle 339 its D261 AO half, cycle 340 its ChatLogStore
half; this cycle takes the SavedAccountProfiles half
only — the saved-accounts-on-login model + wiring.
The rest of `a60b1d1c` (shopping tools,
QuickPrefsDrawer, login changes beyond saved accounts,
WorldScreen rework, core ViewerSession changes) is NOT
mirrored here — queued follow-ups for later cycles.
The movement enums in the same Android file were
already mirrored in cycle 338 and are NOT re-done.
The in-world Alt Switcher list is a separate surface
and is NOT this cycle (see docs/SAVED-ACCOUNTS-MACOS.md).

## Android source (verified this cycle, not trusted from the brief)

- `app/.../data/SavedAccountProfiles.kt`, blob
  `9863ad16512274e03961f18595b362a083b2f5ca`
  (95 lines, 3,381 B) — fetched fresh from the
  `a60b1d1c` tree (`ac97d8af`) via the GitHub API
  this cycle and read in full: `SavedAccountProfile`,
  `normalizedIdentity()`, `SavedAccountCodec`.
- `app/.../data/Prefs.kt` (31,367 B) — fetched
  fresh: `loadSavedAccounts` / `upsertSavedAccount`
  (dedupe, sort desc, cap 16) / `removeSavedAccount`
  (lines 604–621).
- `app/.../ViewerHost.kt` (85,979 B) — fetched
  fresh: `savedAccounts` flow (line 252), save on
  successful login (lines 657–665),
  `removeSavedAccount` (lines 1737–1744),
  `switchToSavedAccount` (lines 1750–1781).
- `app/.../ui/LoginScreen.kt`, blob
  `1c75ea8fae77a5dd0171a593657753d2eeff7c86`
  (1,219 lines, 56,521 B) — fetched fresh; the
  commit's +205 lines are mostly NavChrome
  layout-pack chrome (cycle 337) — the
  saved-accounts wiring is the "Saved Accounts"
  chip row (one-tap select fills grid + name +
  start, SLurl-parsed when `uri:`).
- Base `Login.kt` `parseName` (local base-seed,
  read-only, U-67 in flight): earliest of space /
  dot / underscore, last defaults to "Resident".
- The Android leg's parity spec
  (`mirror-savedaccounts-parity-spec.md`) did NOT
  exist when this leg started — worked from the
  Android blobs directly, per the brief.

## What landed

- `Linkpoint/SavedAccountProfiles.swift` (new):
  `SavedAccountProfile` (wire record +
  `normalizedIdentity()` + `splitResidentName`
  + `init(macAccount:gridLabel:)` +
  `toSavedAccount()`), `SavedAccountCodec`
  (esc / unesc / encode / decode, transcribed
  verbatim from the trunk).
- `Linkpoint/LoginViewModel.swift`: `SavedAccount`
  gains `lastLoginMs` (+ `normalizedIdentity()`);
  upsert/remove funnels go through identity +
  recency sort + cap 16; `saveCurrentAccount`
  stamps `lastLoginMs` on successful login;
  profile-only saves preserve the stamp;
  load/persist move to the codec store with a
  one-time legacy-JSON migration (JSON kept as
  backup, never deleted); `switchToSavedAccount(_:)`
  (logout-if-live + select + auto-login when
  Keychain hash + per-grid ToS).
- `Linkpoint/LoginView.swift`: sidebar rows show
  the last-login date; context menu gains
  "Switch to this account".
- `Linkpoint.xcodeproj/project.pbxproj`: one new
  file (IDs `...154`, next after the `...153`
  max): PBXBuildFile + PBXFileReference + group
  child + Sources phase entry.
- This record (`docs/MIRROR-CYCLE-341.md`) and
  the parity spec (`docs/SAVED-ACCOUNTS-MACOS.md`).

## Verification

- Android source re-read in full this cycle from
  fresh `a60b1d1c`-tree blobs (`SavedAccountProfiles.kt`,
  `Prefs.kt`, `ViewerHost.kt`, `LoginScreen.kt`
  diff); the codec + upsert + login-save +
  switch were transcribed line-for-line against
  `SavedAccountProfiles.kt` / `Prefs.kt:604-621` /
  `ViewerHost.kt:252,657-665,1737-1781` /
  `LoginScreen.kt` chip row / base `parseName`.
- `swift_balance` (fixed Apple `vectors.py`,
  cycle-73 stack machine) BALANCED on all three
  touched Swift files (`SavedAccountProfiles.swift`,
  `LoginViewModel.swift`, `LoginView.swift`).
- Test vectors: an independent Python
  re-implementation of the KOTLIN codec + upsert +
  parseName (`/tmp/c341-savedaccounts-vectors.py`,
  written from the Kotlin source, not from the
  Swift) — ALL 34 PASS: encode shape, escape
  round-trip (pipe / backslash / newline),
  blank decode, malformed lines (short / bad
  timestamp / extra fields / blank start),
  dedupe first-wins case-insensitive, stable
  sort, upsert cap 16 + oldest-dropped +
  replace-and-resort, label fallback, unknown
  escape + trailing backslash, blank key/name
  dropped, field trim, parseName splits
  (space / dot / underscore / single /
  multiword-last / earliest-wins), full
  round-trip incl. `uri:` start. Two first-draft
  failures were the CHECK's own errors (Python
  `int()` strips whitespace where Kotlin
  `toLongOrNull` does not — V12/V12b) — fixed in
  the check, not the code. No first-draft failure
  was in the Swift.
- The Swift was traced against the vector battery
  by hand (no Swift compiler on this VM): `esc`
  replacement order (backslash first), `unesc`
  scan (unknown escape keeps the char, trailing
  backslash kept), decode (blank check, ≥5
  fields, `parts[4]` untrimmed for the timestamp,
  extras ignored), `sorted` stability, cap via
  `prefix(16)`, `splitResidentName` earliest
  separator. One real defect was caught by the
  trace (not the vectors): `SavedAccount.sanitized()`
  rebuilt the record without `lastLoginMs`,
  which would have zeroed every stamp on every
  load — fixed in the code before committing.
- pbxproj referential validation: parens/braces/
  brackets balanced (0/0/0); new IDs `...154`
  present in all four places (build-file def +
  file-ref def + group child + Sources phase
  entry, 5 occurrences — the def line carries
  the id twice); 243 PBXBuildFile defs / 243
  Sources phase entries with no missing fileRefs
  and no missing defs; 244 referenced fileRefs,
  247 defs, no missing defs, 3 unreferenced defs
  (unchanged from cycle 340). The `...12E`
  lines were NOT touched (0 lines in the diff) —
  the pre-existing id collision stands exactly
  as before; coordinator's call, out of this
  chunk's scope.
- No-password verification (not assumed): the
  trunk stores no password/MFA hash in profiles
  (file header + `SecretStore` code paths in
  `Prefs.kt:138-171`); macOS stores only the
  "$1$"+md5 hash in the Keychain, never in a
  profile or the codec string. No new secret
  surface was added.
- Base-seed untouched (U-67 in flight) — read-only
  verification of `parseName` only. No WORK-QUEUE
  claim. No iOS code written or copied. Lock:
  Apple session 897 COMPLETE ~23:05 CST — the
  shared Apple STATE.md was NOT edited by this
  leg (per convention) and the iOS checkout was
  not touched; all work is confined to mac-seed.
- No Xcode on this VM — Apple proof pending, as in
  prior cycles. No live-socket tests; no OpenSim
  leg needed (no new grid call exists in this
  chunk — the switch path reuses the existing
  login). No downloads. Disk: 55 GB free at cycle
  start — AT the 55 GB floor. Source-only, nothing
  to clean from this leg's side.
- Disk at close: 55 GB free — AT the 55 GB floor, unchanged from cycle start. Source-only, nothing to clean from this leg's side.

## Pending / not claimed

- The in-world Alt Switcher list
  (`PresenceAndLogsUi.kt`) — the world-screen
  caller of `switchToSavedAccount` is a later
  chunk.
- Xcode compile + on-device run — Apple proof
  pending (no Xcode on this VM). First-Xcode-build
  items carry over (module name, ViewerSession
  constructor, StateFlow observation, Uuid
  description, enum spellings); this chunk adds
  one: the synthesized Codable default for
  `SavedAccount.lastLoginMs` (legacy JSON without
  the key must decode to 0 — standard Swift
  synthesis behaviour, to be confirmed by the
  first compile).
- The legacy JSON backup key
  (`app.linkpoint.mac.savedAccounts`) is kept on
  disk indefinitely — a future cycle may remove
  it once the codec store has shipped a release
  or two.
- D243 NOT landed — untouched, as directed.
- The pre-existing `...12E` pbxproj id collision
  — coordinator's call, not fixed here.
- Base-seed untouched (U-67 in flight).

## Landing

- Local commit: `1d98c68f31ea67e3e209b0d901726fe471afdb83`
  (tree `c9d6fa878ce3d121d94536db3913a7d0e8f97f1a`)
- Remote commit: `c17397e7d7226714cee6f73512d1bf1272422252`
  (tree `c9d6fa878ce3d121d94536db3913a7d0e8f97f1a` ==
  local tree; parent exactly `ae3db393677bd281197e6e86093188657f90fb7c`; branch main
  now at `c17397e7` — verified by fresh readback).
- Remote head before push: `ae3db393677bd281197e6e86093188657f90fb7c` (tree
  `73820e9f5bb4a8eb501684d4f53d37f5f57f3b81` ==
  local parent tree — push gate satisfied, re-read
  fresh immediately before pushing).
