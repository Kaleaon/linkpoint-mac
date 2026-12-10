# Mirror cycle 418 (macOS) — MFA hardening

Target: Android PR64 `e46dd861` MFA hardening, as briefed by
the mirror coordinator. Remote macOS head at cycle start:
`7a1967fc71776dbc1f90a33da5c250acb1e8e284`, tree
`8eafd34e0667e1e4b363905232b76ae2e837e721`; local mac-seed
HEAD tree identical — sync gate passed before editing.
Disk 68 GB free, above the 55 GB floor; source-only, no
downloads.

## Android contract (as briefed)

1. `sanitizeMfaToken` strips whitespace + U+00A0/U+2007/
   U+202F and '-' + U+2010..U+2015/U+2212; cap 32.
2. Failure reason -> `error_code` fallback; `mfa_hash`
   trimmed empty -> null.
3. `rejectedCode` = code `mfa_failed` OR reason
   `mfa_failure` OR submitted token non-empty.
4. remember = false clears the stored MFA hash.
5. Show the MFA field if NeedsMfa OR grid agni/aditi OR
   input non-empty; filter input to alphanumeric/space/dash,
   cap 32; submit gates Working / blank name / empty
   password / no ToS / custom-start-no-destination /
   NeedsMfa-with-empty-sanitized-code.
6. Account change clears MFA + prompt; field error =
   `rejectedCode` && sanitized input empty; submit label
   "Verify & Log in" while NeedsMfa.

## What landed (macOS, this cycle)

- `Linkpoint/LoginViewModel.swift` (existing file, no new
  Swift file, no pbxproj change): appended pure
  `MacMfaHardening` policy implementing all six points,
  `LoginError.mfaFailureCode`, and
  `MacMfaHardeningTestVectors.checkAll()` pinning every
  point (unicode strip sets, cap 32 both paths, fallback,
  hash null, each `rejectedCode` arm, remember clearing,
  field visibility, input filter, each submit gate, field
  error, label). The view model is wired to it:
  `mfaChallengePending` / `mfaCodeRejected` latched in
  `loginFailed`, `canLogIn` is `canSubmit`, `logIn` submits
  the sanitized token (a code typed up front on agni/aditi
  rides the first attempt) and clears the stored hash when
  remember is off, `selectSavedAccount` / `logOut` clear
  MFA + prompt.
- `Linkpoint/LoginView.swift`: the B.3 MFA sheet is retired
  for an inline field in the login window's form (Tab order
  after the password, Return submits — macOS mouse/keyboard
  parameters, not an iOS copy), shown per point 5, input
  filtered per point 5, field error per point 6, submit
  button titled per point 6. The cycle-90 polite-status
  prompt copy carries over to the inline field.
- `Linkpoint/LinkpointBaseLoginService.swift`:
  `mapFailure` resolves reason -> `error_code` fallback
  (point 2a; `mfa_failure` maps to `.mfaFailed`), and the
  request's `mfaHash` is normalized (point 2b; nil crosses
  as "" while the base field is a non-optional String).
- `Linkpoint/CoreLoginService.swift`,
  `Linkpoint/LinkpointApp.swift`: NeedsMfa / overlay-open
  comments and the crash-popup overlay check updated from
  the retired sheet to the pending challenge.

## Verification

- Swift balance via fixed `vectors.py` `swift_balance`,
  imported and called directly on all five edited files:
  `([], 0)` each — 0 errors.
- No Swift/Xcode toolchain on this VM — Apple proof
  pending, UNVERIFIED-ON-APPLE until an Xcode/Appetize
  run; test vectors are pinned, not executed here.

## Remains (catch-up, not this chunk)

- Adopting a fresh `mfa_hash` from a successful login:
  `SessionInfo` carries no hash today, so the stored-hash
  half is clear/keep only (point 4) until base surfaces
  the result's hash to the shell.
- First-Xcode-build pins already recorded in
  `LinkpointBaseLoginService` (LoginFailure crossing the
  suspend boundary) now also cover `failure.reason`.

Landed on remote mac main as
`449d9dc162ba167064a747abb8d8117f81ad40f9` (parent
`7a1967fc`, tree `4bbe5ea11aa7ac3a909baeadea9f33ef81e64dc4`
= local tree; head re-read fresh after PATCH). This
record-fill commit follows it.
