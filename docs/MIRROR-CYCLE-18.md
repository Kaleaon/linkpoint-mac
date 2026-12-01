# Mirror cycle 18 — macOS: U-62 voice moderation + voice processing

**Date:** 2026-12-01 ~01:27–02:00 CST
**Target:** U-62 parcel/group voice moderation + AI noise
suppression, CORE LANDED in linkpoint-base remote main `17c9be78`
(tree `2df47a4c`; record commit `a2ebd045`).
**Repo:** Kaleaon/linkpoint-mac, local
`~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main `8d669c84` (code).

## Pins (remote-verified, not local-tree)

Every U-62 pin was cross-checked against remote main `17c9be78`
via the GitHub raw API (HTTP 200 on all five files) — the local
base-seed tree is dirty with U-63 i18n WIP and its
`ViewerSession.kt` line numbers have already drifted, so the
remote figures are the cited ones:

- `VoiceModeration.kt:42-53` constants (PF_ALLOW_VOICE_CHAT
  1<<29, PF_USE_ESTATE_VOICE_CHAN 1<<30, GP_SESSION_MODERATOR
  1<<37); `:55-59` operands; `:95-120` Context; `:132-143`
  `isNearbyChatModerator` verbatim from
  `llnearbyvoicemoderation.cpp:197-224` @ cf586871;
  `:146-163` `canManageEstate` / `isParcelOwnedByAgent`.
- `VoiceSession.kt:316-325` the four moderate verbs;
  `:327-334` fail-closed `moderate()`; `:477-488`
  `applyModeratorMute`.
- `VoiceTypes.kt:118-127` `VoiceParticipant`;
  `:146` `VoiceEvent.SelfModeratorMuted`.
- `ViewerSession.kt:2157` `voiceProcessingSettingsText()`;
  `:2167-2184` `moderationContext()`; `:2193-2202`
  `trustRankFor()`.
- `VoiceProcessingSettings.kt` (echo/AGC/NS 0..4, defaults
  1/1/4, `# linkpoint-voice-processing-settings v1`,
  tolerant parse + clamp); `TrustRank.kt:66-95`
  (`forAvatar` / `suggestLocalMute`, thresholds 7/30/180/365,
  CROWD_THRESHOLD 10).
- Control map: the Windows session-172 moderation-menu spec
  (read-only) — D-VMM-1–D-VMM-8 translated into macOS
  parameters (resizable multi-window list, menu-bar Moderation
  menu, right-click / Ctrl-click / per-row Moderation button,
  keyboard-first).

## What landed

- `Linkpoint/VoiceModeration.swift` (new) — constants, parcel
  view, context, the predicate verbatim, trust ranks
  (display-only badge), the participant model (muted tag
  unattributed, K3), the four actions + status lines, the menu
  model (hidden-not-disabled, all four items, no toggle), and
  `MacVoiceModerationAdapter` (participants, context, trust
  inputs, personal mutes, self-mute state, PTT state, status
  line; seams: `moderateHandler`, `peerMuteHandler`,
  `voiceProcessingHandler`, `updateParticipants`,
  `updateContext`, `updateTrustInputs`, `applyModeratorMute`,
  `noteSelfModeratorMuted`, pending-at-join,
  `stageVoiceProcessingSettings`, `resetOnDisconnected`).
- `Linkpoint/VoiceProcessingSettings.swift` (new) — the
  settings model (exact v1 format, tolerant parse, NS clamp),
  the per-account store
  (`~/Library/Application Support/Linkpoint/Voice/<account>/
  voice-processing-settings.txt`), and the Settings pane
  (two toggles + None/Low/Moderate/High/Very High picker +
  reset). No DSP: the settings are knobs, not the effect.
- `Linkpoint/VoiceModerationView.swift` (new) — the
  participant list, the "Moderation options" context menu
  (fresh at every open) + the per-row Moderation Menu button
  (keyboard path), the trust-rank header, the self-mute banner,
  the microphone state line, and the status line.
- `Linkpoint/LinkpointApp.swift` — adapter + store at app
  level, the `voice-moderation` WindowGroup (560×480), the
  Voice Processing Settings tab (fourth pane), the Moderation
  CommandMenu (Ctrl+⌘+M), the Window-menu entry, the store's
  account follows the login.
- `Linkpoint/SessionView.swift` — the moderation section, the
  Moderation button, `resetOnDisconnected()` in Log Out.
- `Linkpoint.xcodeproj/project.pbxproj` — 3 new sources
  (build files `...00000024`/`...00000025`/`...00000026`,
  file refs `...00000025`/`...00000026`/`...00000027`, above
  the verified section maxima 0x23 / 0x24).
- `docs/VOICE-MODERATION-MACOS.md` — parity spec (surface
  table with remote file:line pins, vectors V1–V10, macOS
  parameters, deviations, honest gaps). README status updated.

## Evidence checked

- **Lock:** Apple loop session 353 COMPLETE 00:22 CST and
  mirror cycle 17 COMPLETE ~01:20 CST — clear; no loop session
  in flight in the mac tree. Shared Apple STATE.md NOT edited
  (iOS subagent owns it this cycle). MIRROR-STATE.md NOT edited
  (parent owns it).
- **Balance + pbxproj:** all 36 Swift files brace/paren/
  bracket-balanced by the proper mode-stack scanner (strings
  with `\(...)` interpolation + comments handled); pbxproj 92
  definitions / 92 unique ids, 0 duplicated, 0 dangling, all
  36 Swift files on disk have Sources entries, none orphaned
  (`hidden_files/test-vectors/cycle18-macos-check.py`).
- **Test vectors:** voice-moderation vectors 82/82 by Python
  transliteration of the exact Swift logic
  (`hidden_files/test-vectors/cycle18-macos-voice-moderation-vectors.py`)
  — V1 ten T1 enablement contexts + 5 extra branches, V2 flag
  derivation, V3 wire operands + `_all` omits `agent_id`, V4
  trust-rank fixtures + boundaries, V5 `suggestLocalMute`, V6
  menu model, V7 status lines, V8 self-mute state machine, V9
  settings parse/serialize/clamp, V10 adapter gating. One
  fixture bug caught and fixed before running (V1a/V1b used a
  restricted parcel, which routes to the parcel-owner branch —
  the estate cases need an unrestricted parcel).
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP
  404 = grid listening). No live leg — no live `ViewerSession`,
  no moderation POST; the adapter + panel are vector-verified
  only. No live-socket MockGrid tests.
- **Disk:** 54 GB free at start and end (BELOW the 55 GB
  floor; source-only, no downloads).
- **Base-seed untouched** (U-63 in flight there, flag-blocked);
  no WORK-QUEUE claim; no iOS code written, linkpoint-apple
  untouched.

## Push

- Local commit `cde4a8b` ("Mirror cycle 18: U-62 voice
  moderation + voice processing (macOS)"), parent local
  `ee4aaa7`.
- Remote head re-read into a variable immediately before
  pushing: `cbd81bbebd7011cd7d3bab38fd71c72b09f24b87` (the
  cycle-17 record commit; remote tree `95b4fcd0...` == local
  parent tree — no clobber). The brief's stated head `cbd81bbe`
  was correct.
- Pushed via PAT + Git Database API (`api_push_generic.py`):
  8 blobs, remote tree `9182ff27` == local tree, ref PATCHed
  (no 422).
- Remote main re-verified after: head `8d669c84`, tree
  `9182ff27` == local, parent `cbd81bbe` correct.
- Docs push: this record (`docs/MIRROR-CYCLE-18.md`) is
  committed and pushed separately: local `29be33c`, remote
  `f30e4211` (tree `751f2c09` == local, parent `8d669c84`,
  ref PATCHed, no 422; remote head re-verified after, tree ==
  local, parent correct — the first read after the PATCH
  still showed the old head, a GitHub replication lag of
  ~15 s, confirmed on re-read).

## Not verified (needs real Apple tooling)

- No Xcode compile here — the `List` / `contextMenu` / `Menu`
  shapes, the per-row Menu button focus order, the Settings
  pane layout, and the WindowGroup wiring are
  TODO(first-Xcode-build) pins. XCFramework not built; no
  Simulator/device login run or live moderation observation.
  Apple-side status UNVERIFIED-ON-APPLE.

## Honest gaps (recorded, not hidden)

- No live moderation leg (see above); the moderation cap grant
  itself is unproven on any grid (OpenSim has no moderation
  cap — the honest limit; Agni leg is Joe-gated).
- No engine APM (Apple VoiceProcessingIO is U-32's half).
- No mute-all readback (O-B8.12-3); no moderator identity in
  the self-mute notification (O-B8.12-7); viewer submenu exact
  labels unpinned (G1); viewer notification exact string
  unpinned (G2 — Linkpoint's own wording used, labelled so).
- No parcel-properties request on region entry (O-VMM-4, base
  follow-up): parcel owners may see the menu late, or never on
  grids that do not volunteer parcel events.
- Group powers may populate after login (O-B8.12-9): mitigated
  by fresh evaluation per menu open, not solved.
- Nameplate trust-rank badge is a separate follow-up (O-VMM-6);
  this chunk covers the menu header only.

## Gate note for the 20-min loop

Remote head is now `8d669c84` (re-created commit; local HEAD
`cde4a8b` has the same tree) — next session must re-read remote
head before any push, per the push-race rule. U-63 is IN
PROGRESS in base (main session) — this loop stays read-only on
base-seed.
