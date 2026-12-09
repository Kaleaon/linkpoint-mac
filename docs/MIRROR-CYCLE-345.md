# Mirror cycle 345 (macOS) — Account Hub (login-changes remainder)

Target: the login-changes remainder of Android `a60b1d1c`
("feat(viewer): add new UI layout packs and movement
preferences", v2.0.0.106, parent `cea65f1a`, tree
`ac97d8af`). The eighth bounded piece of the rest of
`a60b1d1c` (after theme data c337, movement prefs/joystick
c338, D261 AO c339, ChatLogStore c340, SavedAccountProfiles
c341, InventoryShoppingToolsUi c342, PresenceAndLogsUi c343,
QuickPrefsDrawer c344).

## Android source (verified this cycle, not trusted from the brief)

- Commit JSON fetched fresh via `gh.py` (STATUS 200,
  605,914 B, 46 files, `GH_LIMIT=1000000` — the 100k
  default truncates this commit's JSON).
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
  is NO login-screen behaviour remainder in this
  commit. Headers/containers/CRT are other
  pieces (excluded by the brief); the chip row is
  cycle 341.
- `ui/Root.kt`, blob
  `18fa1635f1171abffbc2b5e452f6180025ac969a`
  (110,022 B, 2,402 lines) — fetched fresh;
  `HeaderActionIcons` (:598) and the Account Hub
  (:640-906) are the remainder: the unified
  account menu that now owns the logout path
  (the standalone top-bar Log Out + My Profile
  buttons were REMOVED in this commit).
- `ViewerHost.kt` + `data/Prefs.kt` + core
  `ViewerSession.kt` patches (same commit JSON):
  every login-flow hunk belongs to an earlier
  cycle (341/338/340/339/343/342) or is CRT
  (excluded). No remainder.

## Files

- `Linkpoint/MacAccountHub.swift` (new): the hub
  popover view — resident header, presence
  quick-switch strip + Auto-Reply, Switch Alt
  Account row, separated Log Out footer.
- `Linkpoint/SessionView.swift`: standalone
  "Log Out" button replaced by the hub button
  (avatar + presence dot, session-gated); the
  Log Out cascade moves verbatim into
  `performLogOut()`, called only from the hub's
  footer.
- `Linkpoint.xcodeproj/project.pbxproj`: one new
  file (IDs `...15C`, next after the `...15B`
  max), all four places each.
- `docs/ACCOUNT-HUB-MACOS.md` (new): parity spec.
- `docs/MIRROR-CYCLE-345.md` (this file).

## Decisions (D-C345-*) — full text in ACCOUNT-HUB-MACOS.md

- D-C345-1 Mount: popover anchored to the
  account button in the scaffold's button row
  (a Menu cannot host the rich content);
  Escape dismisses; standalone Log Out gone.
- D-C345-2 Resident header: "grid · presence ·
  balance", trunk order; "L$ —" until first
  MoneyBalanceReply (cycle-77 rule).
- D-C345-3 Presence strip: chips per status via
  the cycle-343 adapter; Auto-Reply opens the
  Presence window; dots green/orange/red.
- D-C345-4 Switch Alt row: opens the
  alt-switcher window; supporting line verbatim
  from the trunk.
- D-C345-5 Log Out footer: separated, destructive,
  closes hub first, runs the unchanged cascade;
  keeps the default-action shortcut.
- D-C345-6 Honest omissions: My Profile row (no
  profile window on macOS yet); Teleport History
  section (no radar adapter in the scaffold, no
  teleport-execution verb for navigate targets);
  docked-root header mount (follow-up).
- D-C345-7 Accessibility identifiers mirror the
  trunk's testTags with the `mac_` prefix.

## Verification

- Android source re-verified via `gh.py` (STATUS
  200) — see above; all blobs by full 40-char sha.
- Independent Python re-implementation
  (`/tmp/c345-mac-accounthub-vectors.py`, from the
  Kotlin source) — **16/16 PASS**.
- Brace/paren/bracket balance 0/0/0 on both
  touched Swift files + the pbxproj (independent
  scanner, strings/comments stripped).
  `vectors.py` `swift_balance` was NOT run — it
  hung again on this run (30 s, no output, killed
  — same as cycle 343).
- pbxproj referential validation: new IDs
  `...15C` present in all four places (5
  occurrences — the build-file def line carries
  the id twice); buildfile defs 253→254, fileRef
  defs 255→256, Sources entries 250→251 (+1
  each); no buildfile references a missing
  fileRef; no group child references a missing
  def. The `...12E` collision untouched.
- Base-seed untouched (U-67 in flight). No
  WORK-QUEUE claim. No iOS code. Shared Apple
  STATE.md NOT edited (per brief).
- No Xcode compile — Apple proof pending. No
  Swift test file (no test target exists —
  established precedent). No live-socket tests.
  OpenSim not needed (no new grid call exists
  in this chunk — the hub reuses the existing
  login/logout/presence/alt-switcher paths).
- Disk 55 GB free at start and end — AT the
  floor; no downloads, source-only work.

## Pending / not claimed

- First Xcode build: `popover` presentation +
  `performLogOut()` call site in SessionView;
  the `MacAccountHubView` init arity; the
  earlier first-Xcode-build items carry over.
- My Profile row / Teleport History section /
  docked-root header mount (D-C345-6).
- The layout-pack headers/containers + CRT
  overlay from the same `a60b1d1c` LoginScreen
  diff remain other pieces' work.
- The pre-existing `...12E` pbxproj id collision
  — coordinator's call, not fixed here.
- The 9 untracked `docs/MIRROR-CYCLE-*.md` files
  in this tree (38/40/41/49/65/68/79/134/147)
  are pre-existing strays from earlier cycles —
  left untracked, not committed here.

## Commit

- Local leg commit: `d0a27b8b7fac2a4ba78e8da00b68e94245016c32`
  (tree `6730ae79e22ed19ab9a14aef897ff6e384d2d4d1`,
  parent `3170c5de8fd2abe23df316d87bccef78146f8550`).
- Remote leg commit: `a1bf9b649f83d87fb7ae44c59f53fbd104efa33a`
  (parent exactly `472a3f49a0ca0e2b532794f293f5d0373c1055e3`,
  tree exactly `6730ae79…` == local tree; read back via API:
  5 files, +642/−23). Remote main verified at
  `a1bf9b64…` after the ref update.
- Record commit: `a45260651b877bf7151f6069b219637564e649a7`
  (parent exactly `a1bf9b64…`, tree exactly
  `7fca4863…` == local tree; remote main verified at
  this sha by fresh readback after the ref update).
