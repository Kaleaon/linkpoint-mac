# Voice moderation + voice processing — macOS (mirror cycle 18, Dec 1, 2026)

Mirror target: **U-62 parcel/group voice moderation + AI noise
suppression, shell side** (base remote main `17c9be78`, record
`a2ebd045`; landing record base-seed
`docs/WORK-QUEUE.md:2191-2246`). The core half LANDED; this chunk
is the macOS shell UI on top of it: the moderation menu, the
voice-processing settings, the trust-rank badge, and the self-mute
surfacing. No engine APM is built here (Apple VoiceProcessingIO
is U-32's half). No live session exists in the shell yet, so no
live moderation leg is claimed.

## Base surface (read from remote main 17c9be78 — NOT from the local base-seed tree, which is dirty with U-63 i18n WIP)

Every pin below was cross-checked against remote main `17c9be78`
via the GitHub raw API (all three voice files HTTP 200, exact
constants and line numbers). The local base-seed tree agrees on
the voice files but its `ViewerSession.kt` line numbers have
drifted under the U-63 WIP — the remote figures are cited here.

| Base symbol | Location (remote 17c9be78) | What the macOS shell mirrors |
|---|---|---|
| `PARCEL_FLAG_ALLOW_VOICE_CHAT` 1<<29, `PARCEL_FLAG_USE_ESTATE_VOICE_CHAN` 1<<30, `GP_SESSION_MODERATOR` 1<<37 | `VoiceModeration.kt:44-53` | `macParcelFlagAllowVoiceChat`, `macParcelFlagUseEstateVoiceChan`, `macGroupPowerSessionModerator` (VoiceModeration.swift:68-78) |
| `Operand` wire strings mute/unmute/mute_all/unmute_all | `VoiceModeration.kt:55-59` | `MacModerationOperand` (VoiceModeration.swift:84-90) |
| `ParcelView` + `from` (voiceRestricted = estate-chan flag clear, allowsVoice = allow flag set) | `VoiceModeration.kt:74-93` | `MacModerationParcelView.fromFlags` (VoiceModeration.swift:98-132) |
| `Context` (everything the predicate reads) | `VoiceModeration.kt:95-120` | `MacModerationContext` (VoiceModeration.swift:137-170) |
| `isNearbyChatModerator` verbatim from `llnearbyvoicemoderation.cpp:197-224` @ cf586871 | `VoiceModeration.kt:132-143` | `macIsNearbyChatModerator` (VoiceModeration.swift:173-184) |
| `canManageEstate` (`llviewerregion.cpp:942-947`), `isParcelOwnedByAgent` (`llviewerparcelmgr.cpp:2638-2669`) | `VoiceModeration.kt:146-163` | `macCanManageEstate`, `macIsParcelOwnedByAgent` (VoiceModeration.swift:186-210) |
| `VoiceParticipant` (level 0–1, speaking, muted) | `VoiceTypes.kt:118-127` | `MacVoiceParticipant` (VoiceModeration.swift:319-335) |
| `VoiceEvent.SelfModeratorMuted(muted)` | `VoiceTypes.kt:146` | `MacVoiceModerationAdapter.noteSelfModeratorMuted` (VoiceModeration.swift:562-581) |
| `moderateMute` / `moderateUnmute` / `moderateMuteAll` / `moderateUnmuteAll` | `VoiceSession.kt:316-325` | `MacVoiceModerationAdapter.moderateHandler` seam (VoiceModeration.swift:520-527) — the bridge wraps the `suspend fun`s |
| `moderate()` fails closed without the cap (false, no POST, no throw) | `VoiceSession.kt:327-334` | `MacModerateResult.capNotGranted` / `.requestFailed` (VoiceModeration.swift:385-428) |
| `applyModeratorMute` (fold + mic cut + event, on change only) | `VoiceSession.kt:477-488` | `applyModeratorMute`, `noteSelfModeratorMuted` (VoiceModeration.swift:545-581) |
| `moderationContext()` | `ViewerSession.kt:2167-2184` | `MacVoiceModerationAdapter.updateContext` (VoiceModeration.swift:531-537) |
| `trustRankFor(agentId, ageDays, avatarGroupIds)` | `ViewerSession.kt:2193-2202` | `MacVoiceModerationAdapter.trustRank(for:)` (VoiceModeration.swift:487-495) |
| `voiceProcessingSettingsText()` | `ViewerSession.kt:2157` | `MacVoiceProcessingSettings.serialize` (VoiceProcessingSettings.swift:91-99) |
| `VoiceProcessingSettings` (echo/AGC bools, NS 0..4, defaults 1/1/4, `# linkpoint-voice-processing-settings v1`, tolerant parse + clamp) | `VoiceProcessingSettings.kt` | `MacVoiceProcessingSettings` (VoiceProcessingSettings.swift:63-166) |
| `TrustRank.forAvatar` / `suggestLocalMute` (thresholds 7/30/180/365, CROWD_THRESHOLD 10) | `TrustRank.kt:66-95` | `MacTrustRank.forAvatar` / `suggestLocalMute` (VoiceModeration.swift:215-314) |

## Control map

The Windows session-172 moderation-menu spec
(`voice-moderation-menu-spec.md`, read-only) is the control map,
translated into macOS parameters. Its decisions stand unchanged:

- **D-VMM-1 — Single host.** The menu hangs off a Nearby-voice
  participant list (the Conversations-floater shape, CHAT · 2010
  LOCAL mode). On macOS that is the moderation window + a
  session-window section — a resizable desktop List, not a
  WinUI ListView and not a phone sheet. The Voice tab's rows
  stay a read-only display; RADAR carries no menu.
- **D-VMM-2 — Voice-milestone scope, NOT M2.** The list and the
  menu arrive with the voice milestone; CHAT · 2010 itself ships
  in M2 without them.
- **D-VMM-3 — Hidden when not a moderator, never disabled.**
  `macModerationMenuItems` returns nil when the local user is
  not a moderator right now; the submenu is then absent from
  the context menu entirely (and the per-row Moderation button
  is absent too) — not greyed out.
- **D-VMM-4 — No toggle: all four items always offered.** The
  `muted` flag conflates moderator mute with the personal-mute
  echo (K3), and sticky mute-all has no readback — so no
  Mute/Unmute toggle and no checkmark anywhere.
- **D-VMM-5 — Moderator actions ONLY in the submenu.** Personal
  mute ("Mute for me only") is a separate row toggle wired to
  `setPeerMuted` (SLData `"m"` frame, local only) — never inside
  "Moderation options".
- **D-VMM-6 — Enablement fresh at every menu open.** The menu
  is built from the last fed context at open time; the adapter
  never caches a "not a moderator" verdict across opens.
- **D-VMM-7 — Every action reports, never silently.** Each verb
  posts a status line (success or the failure reason).
- **D-VMM-8 — Same-region only.** Rows exist only for
  current-region participants; no menu item can address an
  avatar in another region, by construction.

## What landed

- `Linkpoint/VoiceModeration.swift` (new) — constants, parcel
  view, context, the predicate verbatim, trust ranks, the
  participant model, the four actions + status lines, the menu
  model, and `MacVoiceModerationAdapter`: the per-session
  adapter (participants, context, trust inputs, personal mutes,
  self-mute state, PTT state, status line) with the session
  cycle's seams (`moderateHandler`, `peerMuteHandler`,
  `voiceProcessingHandler`, `updateParticipants`,
  `updateContext`, `updateTrustInputs`, `applyModeratorMute`,
  `noteSelfModeratorMuted`, `notePendingSelfMute` /
  `applyPendingSelfMuteOnJoin`, `stageVoiceProcessingSettings`,
  `resetOnDisconnected`). Framework-free.
- `Linkpoint/VoiceProcessingSettings.swift` (new) — the
  settings model (echo/AGC/NS 0..4, defaults 1/1/4, exact v1
  format, tolerant parse with clamping), the per-account store
  (`~/Library/Application Support/Linkpoint/Voice/<account>/
  voice-processing-settings.txt`, D56.5 pattern, same account
  sanitiser as the macro/text-mode stores), and the Settings
  pane (`VoiceProcessingSettingsView`: two toggles + a
  None/Low/Moderate/High/Very High picker + reset).
- `Linkpoint/VoiceModerationView.swift` (new) — the participant
  list with the "Moderation options" context menu (right-click /
  Ctrl-click, built fresh per open) + the per-row Moderation
  Menu button (the keyboard path: Tab, Space, arrows), the
  trust-rank header (`<name> — <rank>`, display-only), the
  self-mute banner, the microphone state line, and the status
  line. The "muted" tag is shown WITHOUT attribution.
- `Linkpoint/LinkpointApp.swift` — the adapter + store at app
  level; the `voice-moderation` WindowGroup (560×480); the
  Voice Processing Settings tab (fourth pane); the Moderation
  CommandMenu (status + "Moderation Window", Ctrl+⌘+M); the
  Window-menu "Voice Moderation" entry; the store's account
  follows the login.
- `Linkpoint/SessionView.swift` — the moderation section, the
  Moderation button (Ctrl+⌘+M), and `resetOnDisconnected()` in
  Log Out.
- `Linkpoint.xcodeproj/project.pbxproj` — 3 new sources
  (build files `...00000024`/`...00000025`/`...00000026`,
  file refs `...00000025`/`...00000026`/`...00000027`, above
  the verified section maxima 0x23 / 0x24).

## Evidence checked

- **Lock:** Apple loop session 353 COMPLETE 00:22 CST and
  mirror cycle 17 COMPLETE ~01:20 CST — clear; no loop session
  in flight in the mac tree. Shared Apple STATE.md NOT edited
  (the iOS subagent owns that edit this cycle). MIRROR-STATE.md
  NOT edited (parent owns it).
- **Balance + pbxproj:** all 36 Swift files brace/paren/
  bracket-balanced by the proper mode-stack scanner (strings
  with `\(...)` interpolation + comments handled); pbxproj 92
  definitions / 92 unique ids, 0 duplicated, 0 dangling, all
  36 Swift files on disk have Sources entries, none orphaned
  (`hidden_files/test-vectors/cycle18-macos-check.py`).
- **Test vectors:** voice-moderation vectors 82/82 by Python
  transliteration of the exact Swift logic
  (`hidden_files/test-vectors/cycle18-macos-voice-moderation-vectors.py`)
  — V1 the ten T1 enablement contexts (+ 5 extra branches:
  wrong-group power, non-WebRTC, godlike shape, unrestricted
  parcel-owner-only, public land), V2 flag derivation, V3 wire
  operands + `_all` omits `agent_id`, V4 trust-rank fixtures
  + boundaries, V5 `suggestLocalMute`, V6 menu model (hidden
  vs shown, header, four items, no personal-mute item, no
  toggle), V7 status lines, V8 self-mute state machine (cut,
  change-only, unmute never re-enables, multiagent ignored,
  pending-at-join), V9 settings parse/serialize/clamp, V10
  adapter gating. One fixture bug caught and fixed before
  running (V1a/V1b used a restricted parcel, which routes to
  the parcel-owner branch — the estate cases need an
  unrestricted parcel).
- **Local OpenSim** answering on http://127.0.0.1:9000/ (HTTP
  404 = grid listening). No live leg — no live `ViewerSession`,
  no moderation POST; the adapter + panel are vector-verified
  only. No live-socket MockGrid tests.
- **Disk:** 54 GB free at start and end (BELOW the 55 GB
  floor; source-only, no downloads).
- **Base-seed untouched** (U-63 in flight there, flag-blocked);
  no WORK-QUEUE claim; no iOS code written, linkpoint-apple
  untouched.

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
  cap — the honest limit, Windows spec G8, Joe-gated for Agni).
- No engine APM: the settings are knobs, not the effect
  (Apple VoiceProcessingIO is U-32's half).
- No mute-all readback (O-B8.12-3): both all-items are always
  offered, with no state.
- No moderator identity in the self-mute notification
  (O-B8.12-7): the banner never names a moderator; the exact
  viewer `NearbyVoiceMutedByModerator` string is unpinned (G2)
  and Linkpoint's own wording is used instead, labelled as such.
- No parcel-properties request on region entry (O-VMM-4, base
  follow-up): parcel owners may see the menu late, or never on
  grids that do not volunteer parcel events (§4.1 of the
  Windows spec).
- Group powers may populate after login (O-B8.12-9): mitigated
  by fresh evaluation per menu open, not solved.
- The nameplate trust-rank badge is a separate follow-up
  (O-VMM-6); this chunk covers the menu header only.
  **Cycle 58 (Dec 2, 2026) closes the conversation-list half:**
  the participant row now shows the same display-only rank
  label beside the level (`VoiceModerationView.swift`, row
  HStack, `Text(rank.label)` — same `MacTrustRank.label`
  source as the menu header, shown whether or not the local
  user is a moderator, gating nothing). The in-world 3D
  nameplate half stays open — no nameplate view exists in
  the macOS tree to attach it to.
- Viewer submenu exact labels unpinned (G1): the four item
  labels are Linkpoint's, in the viewer's words where pinned.
