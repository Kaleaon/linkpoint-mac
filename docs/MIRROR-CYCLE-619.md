# Mirror cycle 619 (macOS) — login draft + language a11y

Target: Android PR #619 "Preserve login draft state
across recreation and add language button
accessibility", head `d1953d9d`, merge `377ad177`,
13 files +249/-24 (read in full via gh.py). In-memory
`LoginFormDraft` in ViewerHost beside loginUi —
plaintext never enters savedInstanceState/Prefs —
cleared after `session.connect`, on account change and
on clearing saved passwords; LoginScreen restores
password/visibility/edited/unlocked when accountKey
matches `"$gridKey|$name"`; `selectedDest` restored via
`resolveRestoredDestination(customStartMode,
customStartInput, start)`; localized
`shell_login_language_cd` ("Language: %1$s", 11
locales) on `login_language_button`; system-default
labels react to `LocalConfiguration.current` in
LoginScreen and LanguagePickerSheet. Owed since cycle
582; mirrored to Kaleaon/linkpoint-mac only — iOS is a
separate leg, nothing here is marked mirrored on an
iOS check.

## Audit

At mac main `d84544a3` (1001 paths), credited and not
duplicated: `LoginViewModel`/`LoginView` own the form
(password, showPassword, customStartMode/Input,
selectedDestination); saved accounts persist
name+grid+start only in UserDefaults; the secret is
the base `"$1$"`+md5 hash in the Keychain
(`MacKeychainStore`) — `selectSavedAccount` fills the
field with that hash and `switchToSavedAccount`
auto-logs-in when hash + per-grid ToS are present
(macOS auto-login-from-Keychain-hash). `MacSlurlParser`
already parses `Region/x/y/z` and `uri:Region&x&y&z`;
`MacLanguagePill568` already resolves the active
language and builds "Language: <native>". Genuine
gaps: no draft survives login-window/scene recreation
(locale change, window close/reopen),
selectedDestination is not re-derived on recreation,
and system-default label reactivity to a system locale
change is not contracted.

## Landed

`MacLoginDraft619` + test vectors (pbxproj ids
348/349), contract-level:

- In-memory-only draft store (never UserDefaults,
  Keychain-as-plaintext, @SceneStorage/@AppStorage or
  state restoration; dies with the process), structured
  account key (grid key + login host + normalized name,
  length-prefixed encoding), sync/restore rules,
  clear on login success, account change, clearing
  saved passwords, saved-account removal and logout.
- Destination restoration resolution over
  `MacSlurlParser`: custom input wins, `uri:` start
  (case-insensitive) next, `last` is none; empty custom
  input is a quiet outcome, invalid custom input is
  distinguished.
- Language-button accessibility label from the
  localized `shell_login_language_cd` template filled
  with the active native name (568 resolution), plus
  the system-default recompute contract: labels
  recompute on system locale change only while the
  selection follows the system; a locale change never
  clears the draft.
- Keychain-hash interaction: a draft records typed vs
  keychainHash source (`"$1$"`+32hex detected); a hash
  draft is never marked manually edited, never
  restored visible, never re-stored to the Keychain
  (no hash-of-hash), and restoring a draft never
  triggers auto-login — only explicit
  `switchToSavedAccount` does, under its existing
  hash + ToS gates.

## Defects not copied

- Android plaintext lifetime is unbounded (until
  success/account-change/clear-saved; survives failed
  logins and disconnect), and `passwordVisible=true`
  plus `unlockedAccountKey` restore as-is — a recreated
  screen can show the password in clear and skip the
  biometric gate. Here: 300 s TTL, terminal failure
  clears (MFA challenge keeps a 60 s grace), visibility
  never restored shown, unlock restored only alongside
  the password it unlocked, inside the TTL.
- `"$gridKey|$name"` collides (`a|b`+`c` vs `a`+`b|c`),
  is case/whitespace sensitive, and conflates custom
  grids sharing a key. Here the key is structured and
  normalized, host included.
- Android's sync effect runs after the account-change
  clear, re-attributing a manually edited password to
  the new account. Here sync carries a generation
  token; account change bumps it and stale syncs are
  rejected.
- Visibility alone counted as restorable state, and
  empty custom-start input parsed to nil, surfacing
  the custom-start error on recreation. Here neither.
- Draft not cleared on logout/disconnect or
  saved-account removal. Here both clear it.

## macOS parameters

Resizable multi-window, menu bar, keyboard-first:
the draft is app-global process state (one login
identity), every login window restores the same draft
for the same account; recreation means window/scene
close-reopen and system locale change, not Activity
recreation; the language button keeps identifier
`login_language_button`, is keyboard-focusable, and
its VoiceOver label is the localized template above.
Sandbox/entitlements unchanged — no new entitlement.

## Verification / catch-up

swift_balance ([], 0) on both new files via the fixed
vectors.py import; python replica of the policy logic
PASS. No Xcode here — **UNVERIFIED-ON-APPLE**.

- G-619-mac-1: live wiring — LoginViewModel owns a
  `MacLoginDraftStore619`, syncs on form change,
  restores on window/scene creation, clears on the
  contracted events; LoginView applies
  `resolveRestoredDestination` and the language-button
  label; locale-change notification drives the
  system-default recompute.
- G-619-mac-2: localized `shell_login_language_cd`
  strings for the macOS catalog (Android shipped 11
  locales; mac catalog follows MacLocaleCatalog586).
- G-619-mac-3: Xcode build + macOS run (window
  recreation, locale change, VoiceOver label).

---

# Mirror cycle 619 (macOS, Dec 15) — @Observable batch 5

Origin: Linkpoint-Apple `6b82ead2..4c632414` is one commit,
`4c632414` "Session 1307 (iOS): fix SwiftPM test-compile
layer (WorldTools unpack)" — test-only (closure arity +
`.done` destructure aligned to canonical signatures). No
app behaviour for other shells to mirror; the contract
primary source is the iOS store/wiring tests, already
canonical on iOS.

Fallback chunk (per brief): migrate the next bounded batch
of remaining `ObservableObject` stores (~81 at c618) to
`@Observable`, UI-read first. This batch:
`MacAdaptiveOptimizationSettingsStore`,
`MacWorldInputSettingsStore`, `MacPhotoSettingsStore`,
`MacRecordingConsentStore` — Settings-window pane stores
(menu bar, Cmd-comma; mouse + keyboard, resizable
multi-window parameters, not iOS touch/safe-area), no
`objectWillChange`, no Combine publishers. Code search
confirms each store's only wrapper sites are its own file
+ `LinkpointApp` (docs aside); panes now hold the store as
a plain property, `LinkpointApp` owns all four with
`@State` instead of `@StateObject`. Session adapters in
the same files stay `@ObservedObject` (separate stores).
Deployment target macOS 14, so `@Observable` is available.
Sandbox/entitlements unchanged.

Defect fixed in passing (c616/c618 class): `account` was
not `@Published` in world-input/photo/recording, so an
account switch alone never invalidated a pane reading it.
It is now tracked; non-UI
`defaults`/`directory`/`settingsURL`/`consentURL` are
`@ObservationIgnored`. `update(_:)` now
equality-suppresses (all value types `Equatable`; adaptive
compares after `normalized()`): an unchanged value no
longer persists or invalidates, and an equal recording-
consent update no longer creates the consent file early
(absence already means the default, D-U67-6).

Catch-up: G-619-1 remaining ~77 `ObservableObject` stores
(adapters with `objectWillChange`/Combine/per-tick state
need individual audits; MacroSettingsStore has extra
wrapper sites in MacroConsoleView/Omnifilter/
MacroSessionAdapter/CmdLine); G-619-2 Xcode build +
Settings-pane run on a Mac (UNVERIFIED-ON-APPLE, no Xcode
here).
