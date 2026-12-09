# Saved accounts on login — macOS parity spec (mirror cycle 341)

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
The in-world Alt Switcher list (`PresenceAndLogsUi.kt`
`SavedAccountRow` — switch + remove from the world
screen) is a SEPARATE surface and is NOT this cycle:
the login-screen half only. The movement enums in the
same Android file (`MovementControlStyle`,
`JoystickHorizontalMode`) were already mirrored in
cycle 338 and are NOT re-done here.

## Android source (verified this cycle, not trusted from the brief)

- `app/.../data/SavedAccountProfiles.kt`, blob
  `9863ad16512274e03961f18595b362a083b2f5ca`
  (95 lines, 3,381 B) — fetched fresh from the
  `a60b1d1c` tree (`ac97d8af361a77e8f8e3b222b1cf7d1e53a1d682`)
  via the GitHub API this cycle and read in full.
  `SavedAccountProfile` (gridKey / gridLabel /
  residentName / startLocation = "last" / lastLoginMs
  = 0), `normalizedIdentity()` (en_US-lowercase
  "gridKey|residentName"), `SavedAccountCodec`
  (esc: `\` → `\\`, `|` → `\p`, `\n` stripped;
  encode: one profile per line, fields in order;
  decode: blank/short lines skipped, fields
  trimmed, blank key/name dropped, dedupe
  first-wins by identity, sorted by lastLoginMs
  desc).
- `app/.../data/Prefs.kt` (31,367 B) — fetched
  fresh: `loadSavedAccounts` / `upsertSavedAccount`
  (dedupe by identity, sort desc, **cap 16**) /
  `removeSavedAccount` (lines 604–621).
- `app/.../ViewerHost.kt` (85,979 B) — fetched
  fresh: `savedAccounts` StateFlow (line 252),
  save on successful login gated on `remember &&
  name non-blank` with `lastLoginMs = now`
  (lines 657–665), `removeSavedAccount(profile,
  alsoClearPassword = true)` (lines 1737–1744),
  `switchToSavedAccount` (lines 1750–1781:
  logout if connected, wait ≤ 4 s for
  DISCONNECTED, set prefs, auto-login when a
  saved password exists AND grid ToS is accepted,
  else land on LoginScreen pre-filled).
- `app/.../ui/LoginScreen.kt`, blob
  `1c75ea8fae77a5dd0171a593657753d2eeff7c86`
  (1,219 lines, 56,521 B) — fetched fresh; the
  commit's +205 lines are mostly NavChrome layout-
  pack headers/containers (already mirrored in
  cycle 337) — the saved-accounts wiring is the
  "Saved Accounts" chip row: one chip per account
  ("residentName · gridLabel", SwitchAccount icon,
  active when grid + name match the form); tap
  fills gridKey (+ prefs), name, startLocation
  (SLurl-parsed into destination + input when
  `uri:`), `passwordEditedManually = false`;
  disabled while working.
- Base `Login.kt` `parseName` (local base-seed,
  read-only, U-67 in flight): split a typed name
  on the earliest of space / dot / underscore,
  last defaults to "Resident".

## What landed

- `Linkpoint/SavedAccountProfiles.swift` (new):
  `SavedAccountProfile` (wire record +
  `normalizedIdentity()` + `splitResidentName`
  + `init(macAccount:gridLabel:)` +
  `toSavedAccount()`), `SavedAccountCodec`
  (esc / unesc / encode / decode — transcribed
  verbatim; see D-C341-1/7).
- `Linkpoint/LoginViewModel.swift`: `SavedAccount`
  gains `lastLoginMs` (+ `normalizedIdentity()`);
  upsert/remove funnels go through identity +
  recency sort + cap 16; `saveCurrentAccount`
  stamps `lastLoginMs` on successful login;
  profile-only saves preserve the stamp;
  load/persist move to the codec store with a
  one-time legacy-JSON migration;
  `switchToSavedAccount(_:)` (logout-if-live +
  select + auto-login when hash + ToS).
- `Linkpoint/LoginView.swift`: sidebar rows show
  the last-login date; context menu gains
  "Switch to this account".
- `Linkpoint.xcodeproj/project.pbxproj`: one new
  file (IDs `...154`, next after the `...153`
  max): PBXBuildFile + PBXFileReference + group
  child + Sources phase entry.
- This spec (`docs/SAVED-ACCOUNTS-MACOS.md`) and
  the cycle record (`docs/MIRROR-CYCLE-341.md`).

## macOS decisions (D-C341-*)

- D-C341-1: the codec IS the macOS store format
  from this cycle: UserDefaults key
  `app.linkpoint.mac.savedAccountProfiles` holds
  the trunk's pipe-delimited wire string,
  byte-identical (a list copied from Android
  decodes as-is; a list written here decodes on
  Android). The legacy JSON key
  `app.linkpoint.mac.savedAccounts` is read once
  for migration and then kept as a backup —
  never deleted, never read again while the codec
  key exists. The codec key's mere presence makes
  it authoritative, even when it decodes to
  empty (the user removed every account), so a
  removal can never resurrect a deleted profile
  from the JSON backup. A corrupt JSON file loads
  empty and does NOT write a codec store, so a
  later fix can still retry the migration.
- D-C341-2: the wire carries no custom-grid login
  URL, so a custom-grid profile resolves on load
  by grid LABEL (= the custom grid's name; names
  are unique — `addCustomGrid` dedupes by name).
  An unresolvable grid fails open to Agni AT
  LOAD, never at selection. The load order in
  `init` changed for this: custom grids load
  before profiles.
- D-C341-3: identity is case-insensitive
  (`normalizedIdentity`, en_US lowercase) and
  carries the login URL on macOS — the trunk's
  two-field key would collide two custom grids
  (all share key "custom"). The upsert/remove
  funnels and the profile-only-save guards all
  match on it now, not on exact name + grid key.
- D-C341-4: `lastLoginMs` is stamped ONLY by a
  successful login (`saveCurrentAccount`, the
  trunk's `ViewerHost.kt:657-665` gate: remember
  + non-blank name). A profile-only save
  (`saveProfileFromForm`, `saveAccountProfileOnly`)
  preserves the existing stamp, or 0 when new.
  Selection never stamps. `sanitized()` carries
  the stamp through (it rebuilds the record —
  dropping it there would have zeroed every stamp
  on every load).
- D-C341-5: the cap is 16, applied in the upsert
  funnel only — decode never caps (the trunk's
  `Prefs` rule, not the codec's).
- D-C341-6: the macOS login screen keeps its
  sidebar (cycle 1 / 137) — the trunk's chip row
  is NOT copied as a second surface. The chip
  tap's fill is `selectSavedAccount` (grid + name
  + start, SLurl-parsed when `uri:`), unchanged.
  New: the row shows the last-login date, and
  the context menu gains "Switch to this
  account". Keyboard path for switching is the
  existing one: arrow-key to the row, Return in
  the form submits — the context-menu action is
  a pointer affordance, not the only path.
- D-C341-7: trim is `whitespacesAndNewlines` (a
  superset of Kotlin `trim()` on exotic unicode
  spaces; identical on ASCII). Line splitting
  uses `.newlines` so a `\r\n` wire never leaves
  a `\r` on the timestamp (Kotlin's
  `lineSequence` splits `\r\n` as one break).
- D-C341-8: `switchToSavedAccount` skips the
  trunk's 4 s DISCONNECTED wait: macOS
  `disconnect()` tears down local state
  synchronously (cycle 1), so there is nothing
  to wait for. The auto-login gates are the same
  two: a Keychain hash exists AND this grid's ToS
  is accepted (`selectSavedAccount` refreshes the
  per-grid acceptance before the check). MFA
  still challenges through the sheet — the trunk
  passes `mfaToken = ""` here too.
- D-C341-9: NO password is stored, verified
  against the trunk (not assumed): the profile
  file's header comment says passwords/MFA
  hashes are NEVER stored, and the code agrees —
  `Prefs.savePassword` / `saveMfaHash` go through
  Keystore-backed `SecretStore`, the upsert
  carries only metadata. macOS mirrors it: only
  the base's "$1$"+md5 hash lives in the Keychain
  (`MacKeychainStore`), never in a profile, never
  in the codec string.

## Not claimed

- The in-world Alt Switcher list
  (`PresenceAndLogsUi.kt` `SavedAccountRow`) —
  a separate world-screen surface; the login
  half only. `switchToSavedAccount` is the
  login-flow half (callable from the login
  sidebar); the world-screen caller is a later
  chunk.
- The NavChrome header/container branches in the
  same `LoginScreen.kt` diff — layout-pack
  chrome, mirrored in cycle 337.
- The `...12E` pbxproj id collision — untouched
  (coordinator's call).
- Xcode compile + on-device run — Apple proof
  pending (no Xcode on this VM).
