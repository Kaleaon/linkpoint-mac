# Mirror cycle 58 — macOS U-62 remainder: conversation-list trust-rank badge (Dec 2, 2026)

Mirror target: **U-62 parcel/group voice moderation + AI noise
suppression, macOS shell side** — CORE LANDED in linkpoint-base
remote main `17c9be78` (Dec 1, 2026; present on current remote
main `f251ca87`).

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`3fe52b03be14c9b8a538383e2536014aa37e07e6`**
  (local `c499cb67fea4832401ab786fccd4f6aa1b739591`, tree
  `8d3aad149ae7cba7cf9613b8bb1806ed48636d01` == remote, parent
  `890aa065` re-read fresh immediately before pushing),
  message "Mirror cycle 58: U-62 conversation-list trust-rank badge (macOS)".
- This record (`docs/MIRROR-CYCLE-58.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45, 50,
  51, 52, 53, 54, 55, 56 and 57.
- Lock: shared Apple STATE.md session lock — session 427
  COMPLETE ~02:45 CST, clear; per the brief, the shared Apple
  STATE.md is NOT edited (the iOS leg owns it this cycle); this
  file is the record.
- The session-407 execution-risk flag is an iOS-tree matter —
  it does NOT block mac-seed landings; landed normally in the
  macOS repo (cycles 50–57 precedent). The iOS tree was not
  touched.
- Disk: 52 GB free at start, BELOW the 55 GB floor — no
  downloads, source-only (API + local reads).

## What this cycle found

The U-62 macOS shell piece already LANDED in mirror cycle 18
(Dec 1, 2026, commit `cde4a8b`, 8 files, +1650/−6): moderation
menu (menu-bar CommandMenu + context menu + per-row keyboard
Menu button), self-mute banner + PTT-cut surfacing, the
voice-processing Settings pane + per-account file under
`~/Library/Application Support/Linkpoint/Voice/<account>/`,
and the trust-rank badge in the menu header. The core voice
files are byte-identical at remote base main `f251ca87`
(sha256-verified this cycle via `gh_file.py`: VoiceModeration.kt
`4a2ad548…`, VoiceProcessingSettings.kt `fe53982a…`, TrustRank.kt
`c9be5fd9…` — equal to the local base-seed copies), and the
core commit `606dee9` (07:02 UTC Dec 1) predates the cycle-18
landing, so nothing in the core moved under the shell. The
cycle-18 vectors still pass **82/0** unmodified.

The one honest gap cycle 18 recorded was O-VMM-6, the
trust-rank badge beyond the menu header. This cycle lands its
conversation-list half — the only half with a surface to attach
to (no nameplate view exists in the macOS tree; the in-world 3D
nameplate badge stays open, honestly).

## What landed (2 files)

- `Linkpoint/VoiceModerationView.swift` (+16) — the
  participant row now shows the trust-rank badge beside the
  level: `Text(rank.label)` (caption, secondary) with a
  display-only help tooltip, rendered from the same
  `MacTrustRank.label` source as the menu header so row and
  menu agree. It sits in the row's always-rendered HStack,
  OUTSIDE the `if let items = menuItems` moderator gate
  (D-VMM-3): the badge shows whether or not the local user is
  a moderator, and it gates nothing — no menu item is labelled
  by it. File header comment updated to record the
  conversation-list half landed and the in-world nameplate half
  still open.
- `docs/VOICE-MODERATION-MACOS.md` (+8) — O-VMM-6 updated:
  conversation-list half closed in cycle 58, in-world
  nameplate half still open.

No new files, so no pbxproj change. No iOS code, no base-seed
touch, no WORK-QUEUE claim.

## Verification

- **Cycle-58 vectors** (`hidden_files/test-vectors/cycle58-macos-u62-vectors.py`):
  **24 passed / 0 failed**, exit 0 — V58-1 row badge label ==
  menu header label for all six ranks; V58-2 badge outside the
  moderator gate, every row built with a rank; V58-3 badge never
  gates anything (help text, count pins); V58-4 row and header
  share the rank value; V58-5 core files byte-identical
  (sha256); V58-6 the rest of the cycle-18 surface intact
  (menu model, self-mute + PTT-cut, unmute-never-reenables,
  settings pane + per-account file).
- **Cycle-18 vectors re-run** (`cycle18-macos-voice-moderation-vectors.py`):
  **82 passed / 0 failed** — the landed U-62 shell logic is
  unchanged and still verifies against the current core.
- **Balance + pbxproj** (`cycle58-macos-check.py`, exit 0):
  105 Swift files scanned, 0 errors; pbxproj 232 definitions /
  232 unique ids, 0 duplicated, 0 dangling, 210 Sources entries,
  no file without a Sources entry, none orphaned. The check
  script is the cycle-18 scanner plus `#"` raw-string handling:
  the cycle-18 scanner flagged `Diagnostics.swift:188`
  (unmatched `]`) — a scanner artifact, not a real imbalance:
  the `]` sits inside a `#"..."#` regex literal
  (`[^\\s\"'&,\\]]+`), which the old scanner did not skip.
  No file changed to fix it; the scanner learned raw strings.
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP
  404 = grid listening). No live leg — no live `ViewerSession`,
  no moderation POST; the badge is vector-verified only. No
  live-socket MockGrid tests.
- **Remote heads re-read fresh this cycle** (gh_head.py):
  base `f251ca87`, Android `f2016b31` (amblit wiring landed
  after the cycle-57 close — coordinator's note), pc `36a7ac92`,
  Apple `f795623c7`, mac `890aa065`, linux `7e0c514b`.

## Not verified (needs real Apple tooling)

- No Xcode compile here — the row badge layout and the Menu
  button focus order are TODO(first-Xcode-build) pins. Apple-side
  status UNVERIFIED-ON-APPLE.

## Honest gaps (recorded, not hidden)

- In-world 3D nameplate trust-rank badge still open (O-VMM-6
  remainder): no nameplate view exists in the macOS tree yet.
- No live moderation leg; the moderation cap grant itself is
  unproven on any grid (OpenSim has no moderation cap — the
  honest limit, Windows spec G8, Joe-gated for Agni).
- No engine APM: the settings are knobs, not the effect
  (Apple VoiceProcessingIO is U-32's half).
- No mute-all readback (O-B8.12-3); no moderator identity in
  the self-mute notification (O-B8.12-7); no parcel-properties
  request on region entry (O-VMM-4, base follow-up); group
  powers may populate after login (O-B8.12-9, mitigated by
  fresh evaluation per menu open).
