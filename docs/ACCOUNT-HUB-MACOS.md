# Account Hub (macOS) — parity spec

The macOS translation of the Android trunk's unified Account
Hub, from `a60b1d1c` ("feat(viewer): add new UI layout packs
and movement preferences", v2.0.0.106). Mirror cycle 345.

## Android source (verified this cycle)

- `ui/Root.kt`, blob
  `18fa1635f1171abffbc2b5e452f6180025ac969a`
  (110,022 B, 2,402 lines) — fetched fresh from the
  `a60b1d1c` tree (`ac97d8af`) via the GitHub API this
  cycle. `HeaderActionIcons` (:598): the hub button
  (:640-664), the sheet (:686-906) — Resident header,
  Presence strip + Auto-Reply, Teleport History,
  Switch Alt Account, separated Log Out footer.
- `ui/LoginScreen.kt`, blob
  `1c75ea8fae77a5dd0171a593657753d2eeff7c86`
  (56,521 B, 1,220 lines) — fetched fresh; the
  commit's +205/−0 breaks down exactly as:
  imports 3 + state 2 + layout-pack headers 87
  + saved-accounts chip row 50 + layout-pack form
  containers 60 + CRT overlay 3. State init
  (`passwordEditedManually` :109, `mfa` :135),
  MFA, checkboxes, login button, footer: ZERO
  changes — the diff is purely additive, so there
  is no login-screen behaviour remainder in this
  commit. Headers/containers/CRT are other pieces
  (excluded by the brief); the chip row is cycle
  341 (the sidebar + "Switch to this account"
  context menu + `switchToSavedAccount`).
- `ViewerHost.kt` + `data/Prefs.kt` patches (from
  the same commit JSON, fresh): every login-flow
  hunk belongs to an earlier cycle — saved accounts
  (341), movement/joystick (338), chat logs (340),
  AO (339), presence (343), unpacker (342), CRT
  (excluded). No remainder.
- `core/ViewerSession.kt` patch: no login-keyword
  hunks (presence/AO/chat-log arms only).

## What landed

- `Linkpoint/MacAccountHub.swift` (new):
  `MacAccountHubView` — the hub popover view.
- `Linkpoint/SessionView.swift`: the scaffold's
  standalone "Log Out" button is replaced by the
  hub button (avatar + presence dot, gated on a
  live session); the Log Out cascade moves
  verbatim into `performLogOut()` and is called
  only from the hub's footer.
- `Linkpoint.xcodeproj/project.pbxproj`: one new
  file (IDs `...15C`, next after the `...15B`
  max): PBXBuildFile + PBXFileReference + group
  child + Sources phase entry.

## Decisions (D-C345-*)

- D-C345-1 Mount: popover anchored to the account
  button in the scaffold's window-button row. A
  SwiftUI Menu cannot host the rich header +
  presence strip + separated footer; the popover
  is the desktop translation of the trunk's
  ModalBottomSheet. Escape dismisses natively.
  The standalone Log Out button is gone, as on
  Android — the footer owns Log Out now.
- D-C345-2 Resident header: name from the live
  session's full name; subline
  "grid · presence label · balance" in the
  trunk's exact order (Root.kt :745-747). Balance
  is "L$ —" until the first MoneyBalanceReply
  (cycle-77 rule, reused, not re-decided).
- D-C345-3 Presence strip: one chip per status
  (Online / Away / Busy, short labels), active =
  the adapter's live status; tap calls the
  cycle-343 adapter's `setPresenceStatus` (the
  same call the Presence window uses — safe
  unattached: the status changes locally and the
  animation syncs on attach). Auto-Reply opens
  the Presence window and closes the hub. Dot
  colours verbatim from
  `MacPresenceStatusChip.dotColor` (green /
  orange / red — the macOS translation of the
  trunk's primary / tertiary / error).
- D-C345-4 Switch Alt row: opens the
  alt-switcher window (id `alt-switcher`) and
  closes the hub; supporting line verbatim from
  Root.kt :845-851 — count > 1 gives
  "{n} saved accounts ready", otherwise
  "Manage saved accounts & instant switching".
  Count is `LoginViewModel.savedAccounts.count`.
- D-C345-5 Log Out footer: separated by a
  divider, destructive styling (the trunk's
  error-outline footer, translated to a bordered
  destructive button); closes the hub first,
  then runs the session's Log Out cascade
  unchanged. The cascade still tears down local
  state only (cycle-1 rule — no grid-side logout
  is claimed). The footer keeps the
  default-action shortcut the old standalone
  button owned.
- D-C345-6 Honest omissions (NOT silent drops):
  My Profile row — no profile window exists on
  macOS yet; Teleport History section — the
  history lives in `MacRadarSessionAdapter`,
  which is not instantiated at app level and is
  not a SessionView param, and
  `navigateBack`/`navigateForward` return a
  target entry with no teleport-execution verb
  behind it yet (the History menu ⌘[ / ⌘]
  stays the Back/Forward surface); docked-root
  header mount — follow-up, same as the
  cycle-343 docked-header chip note.
- D-C345-7 Accessibility identifiers mirror the
  trunk's testTags with the `mac_` prefix:
  `mac_account_hub_button`,
  `mac_account_hub_presence_online/away/busy`,
  `mac_account_hub_autoreply_button`,
  `mac_account_hub_alt_switcher_button`,
  `mac_account_hub_logout_button`.

## Verification

- Android source re-verified via `gh.py`
  (STATUS 200) — commit JSON (605,914 B, 46
  files) + both blobs fetched by full 40-char
  sha this cycle.
- Independent Python re-implementation
  (`/tmp/c345-mac-accounthub-vectors.py`, from
  the Kotlin source, not from the Swift) —
  **16/16 PASS**: dot mapping, subline format
  (full + no-balance), alt text (0 / 1 / 2 /
  16), presence testTags, TP-history visibility
  rule (shown only when canGoBack ||
  canGoForward — the section is omitted here
  per D-C345-6, the rule is recorded for the
  follow-up). One first-draft failure was the
  CHECK's own error (Python `.lower()` vs
  Kotlin `.lowercase()`) — fixed in the check,
  not the code. The Swift was traced against
  the vectors by hand (dot colours, label vs
  shortLabel in the subline, `> 1` alt rule,
  `rawValue.lowercased()` tags, `host != null`
  gate → session-gated button).
- Brace/paren/bracket balance 0/0/0 on both
  touched Swift files + the pbxproj
  (independent scanner, strings/comments
  stripped). `vectors.py` `swift_balance` was
  NOT run — it hung again on this run (30 s,
  no output, killed — same as cycle 343).
- pbxproj referential validation: new IDs
  `...15C` present in all four places (5
  occurrences — the build-file def line carries
  the id twice); buildfile defs 253→254,
  fileRef defs 255→256, Sources entries
  250→251 (+1 each — direct line counts; the
  earlier cycle's regex counts differ by the
  non-Swift entries whose comments don't match
  the `in Sources` pattern); no buildfile
  references a missing fileRef; no group child
  references a missing def. The `...12E`
  collision is untouched (0 lines in the diff).
- Base-seed untouched (U-67 in flight) — no
  WORK-QUEUE claim. No iOS code written or
  copied. Shared Apple STATE.md NOT edited
  (per brief). No Xcode on this VM — Apple
  proof pending. No live-socket tests; no
  OpenSim leg needed (no new grid call exists
  in this chunk — the hub reuses the existing
  login/logout/presence/alt-switcher paths).
  No downloads. Disk: 55 GB free at cycle
  start — AT the 55 GB floor.

## Pending / not claimed

- My Profile row (needs a profile window on
  macOS first).
- Teleport History section in the hub (needs
  the radar adapter threaded into the scaffold
  + a teleport-execution verb for the
  navigateBack/Forward target).
- Docked-root header mount of the hub button.
- First-Xcode-build items carry over (module
  name, ViewerSession constructor, StateFlow
  observation, Uuid description, enum
  spellings); this chunk adds: the `popover`
  presentation + `performLogOut()` call site in
  SessionView, and the `MacAccountHubView`
  init arity (residentName / gridLabel /
  balanceText / savedAccountCount /
  presenceAdapter / onClose / onLogOut).
- The layout-pack headers/containers + CRT
  overlay from the same `a60b1d1c` LoginScreen
  diff remain other pieces' work (explicitly
  excluded here).
