# Mirror cycle 82 — macOS — PR #5 (group chat, notices, offers)

Cycle 82, 2026-12-02 ~19:13–19:45 CST. Target: Android PR #5
("feat: group chat sessions, group notices, and interactive
pending offer cards"), merged on Linkpoint-Android main as
`0637ec86` (parents `1440e2c4` + `92215f6c`, merged
2026-12-02T20:37:27Z = 14:37:27 CST; 13 files, +2467/−108).
CORRECTION carried from the brief: cycles 77–81 wrongly recorded
PR #5 as "still unmerged" — the GitHub API says merged: True,
merge_commit_sha `0637ec86`, and it is an ancestor of main (PR #7's
branch head `e7139666` has parent `0637ec86`). It had NEVER been
mirrored to any shell before this cycle.

## Lock

Apple loop session 481 carries a completion line (~19:20 CST) —
the lock did not apply. Session 481 was verify-only (no repo tree
written, no push). The mac tree (`~/workspace/linkpoint-repos-work/mac-seed`)
was free to write. The shared Apple STATE.md was NOT edited this
cycle (the iOS leg owns the STATE.md entry).

## Remote head

Re-read fresh at cycle start via the GitHub API
(`/repos/Kaleaon/linkpoint-mac/branches/main`): `a99596a3`,
tree `125615ae` — matches the local HEAD `021dd2e` (tree
`125615ae`). No sync commit needed. Re-read again fresh before
pushing (see below).

## What landed

PR #5's core half lives in the ANDROID TRUNK core, not in
linkpoint-base commonMain. NO base work this cycle (U-67 in flight
there; Windows-loop Session 2 flag blocks base-seed ops). The
macOS piece wires against the base surface that already exists
(base `ViewerSession.groups` / `chat` / `offers` / `groupStore`,
verbs `openGroupChat` / `sendGroupChat` / `leaveGroupChat` /
`acceptGroupChatInvite` / `dismissGroupChatInvite` /
`requestGroupNotices` / `requestGroupNotice` / `sendGroupNotice` /
`setGroupAcceptNotices` / `acceptOffer` / `declineOffer` /
`respondToGroupNoticeAttachment` — all verified in base-seed,
read-only; base tree clean after the run, vectors J7f).

Files (7 new/modified + pbxproj, all in Kaleaon/linkpoint-mac only):

- `Linkpoint/MacGroupChat.swift` (new) — pure models + pure
  logic: caps 16 / 100 / 500 / 25, `MacImDialog`, verbatim
  asset-type labels, `MacGroupChatEntry` / `MacGroupChatSession` /
  `MacGroupNotice` (+ summary) / `MacPendingOffer` (+ kind) /
  `MacGroupChatInvite`, merge/dedup/eviction functions, event
  heuristic + `.ics` builder (SLT = America/Los_Angeles).
- `Linkpoint/MacGroupChatSessionAdapter.swift` (new) —
  `ObservableObject`, 1 s poll, `attach` / `detach` /
  `resetOnDisconnected`, selection + per-group drafts, all chat /
  notice / invite / offer verbs. FIRST XCODE BUILD banner lists
  every export spelling to confirm.
- `Linkpoint/MacGroupChatView.swift` (new) — `MacGroupChatView`
  (`NavigationSplitView` source list + transcript + composer),
  `MacGroupNoticeCardView` (attachment Save/Decline + `.ics`
  export via `NSSavePanel`), `MacPendingOfferCardView`
  (Accept/Decline; LoadUrl opens the link), `MacComposeNoticeView`.
- `Linkpoint/LinkpointApp.swift` — `groupChatAdapter`
  `@StateObject`, `WindowGroup(id: "groups")` (900×640), Window
  menu `Groups` entry (Ctrl+Cmd+G).
- `Linkpoint/SessionView.swift` — `groupChatAdapter` parameter,
  `Groups` button, Log Out reset.
- `Linkpoint/ViewerMode.swift` — `MacViewerModeWindowEntry.groups`
  case (hides in Simplified mode like Chat History).
- `Linkpoint.xcodeproj/project.pbxproj` — the three new files,
  ids `…F4`/`…F5`/`…F6`; live max now F6, next claim from F7.
- `docs/GROUP-CHAT-NOTICES-OFFERS-MACOS.md` (new) — the parity
  spec: base surface table, trunk-vs-base divergences, macOS
  translation table, base follow-ups F82-B1–F82-B4, open items
  O-82-1–O-82-6.
- `docs/MIRROR-CYCLE-82.md` (this file).

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part J (cycle 82) — no per-cycle vectors file
  created. Run: `python3 cycle74-macos-vectors.py` → **12820
  passed, 0 failed** (baseline: cycle-81 run 12742/0; Part J
  adds 78 PR #5 checks; I9i re-pinned F3 → F6).
- Balance: the 3 new + 3 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-strings
  scanner (J8a–c).
- pbxproj referentially validated: F4/F5/F6 in all four spots
  each, ids unique, Sources count == Swift files on disk (155).
- Android symbols read with file:line pins from the
  merge-commit files (durable copy in
  `hidden_files/c82-ref-android/`; all seven files fetched at
  ref `0637ec86` via the contents API and base64-decoded;
  blob SHAs on decode: Models.kt `44cf0010ab8b`,
  ViewerSession.kt `237236f0aa04`, Messages.kt `dd6520ccaef8`,
  ChatScreen.kt `b7d8c4a8ac3b`, InfoScreens.kt `c09b30d55b35`,
  GroupAndOffersTest.kt `da8ee16d795c`).
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O-82-1). No live
  group-chat leg from this code (needs a live session + a group
  — Joe-gated, O-82-4).
- Disk 53 GB at start and end (below the 55 GB floor; source-only,
  no downloads; already reported once — do not re-report).

## Push

- Code commit: local SHA TBD, remote SHA TBD (see below).
- Record commit (this file): local SHA TBD, remote SHA TBD.
- Parent re-read fresh before pushing; ref PATCHed for the
  existing branch; head + tree re-verified after.

## Base follow-ups recorded (not landed)

F82-B1 (base `GroupNotice` has no attachment state — adapter
tracks accept/decline shell-locally this session), F82-B2 (trunk
core types have no base equivalent — `GroupChatEntry`,
trunk-shaped `GroupNotice`, `InventoryOffer`/`GroupInvitation`
names), F82-B3 (base keeps no 16/100/500 caps), F82-B4 (base has
no notice `.ics` export). Full text in
`docs/GROUP-CHAT-NOTICES-OFFERS-MACOS.md`.

## Divergences found (recorded, not papered over)

- D82-1: leave is dialog 18 under two names (trunk
  `SESSION_LEAVE`, base `SESSION_DROP`) — same wire byte.
- D82-2: base `sendGroupChat` requires an open session; trunk
  starts lazily — the adapter selects (which opens) first.
- D82-3: base `GroupInvite.fee` is the same L$ fee the trunk
  decodes — the banner's upfront fee line matches.
- D82-4: trunk offline-invitation cap path exists in base;
  the adapter does not special-case it.

## Open items

- O-82-1 first Xcode build pins (adapter banner).
- O-82-2 notice attachment picker (compose posts text only).
- O-82-3 group profile / charter / members / roles (later cycle).
- O-82-4 no live group-chat leg (Joe-gated).
- O-82-5 `AreaSearchSessionAdapter`'s `Uuid.fromString` with
  `if let` looks wrong (throwing, not failable) — flagged for
  the first Xcode build; this cycle uses failable `parse`.
- O-82-6 session-cycle attach: nothing in the tree calls
  `groupChatAdapter.attach(session:)` yet (same as
  `dialogAdapter` / `chatHistoryAdapter` today) — the session
  cycle is the caller.

## Run line

Vectors: `python3 cycle74-macos-vectors.py` →
**12820 passed, 0 failed** (baseline cycle 81: 12742/0; Part J
added 78 PR #5 checks; I9i re-pinned F3 → F6).
