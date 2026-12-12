# Mirror cycle 482 (macOS): voice-call persistence + incoming calls

Android PR #199 (`ci: centralize Filament matc setup and align
CI, publish, and hook gates`, merge
`42733e40ce77c8e8287b1cd02b85dd3b50ef9d50`, 8 files: composite
action, workflows, hooks, compile_materials, wrapper checksum)
is tooling-only — no viewer semantics. This leg fell through to
PR #217 (`feat(voice): add microphone FGS persistence and
incoming call notifications`, merge
`7cb87b7900366cfc500d4460e15c60d07f83038a`), read exactly via
PAT `gh.py`/`gh_fetch.py` (14 files).

## Landed

- `Linkpoint/MacVoiceCallNotificationPolicy.swift` — pure
  Foundation policy:
  - `MacIncomingVoiceCall` with both Android label precedences
    pinned (`label` session-first, `displayTitle`
    caller-first; group session wins both; "—" placeholder
    rejected); inline channel only as uri+credentials pair.
  - Ring gate: voice-flagged derivation (voice_channel_info /
    voice_credentials / voice_info / voice_enabled /
    voice_call / bare channel_uri), not-self, VOICE_CHAT mute
    for sender (Linden-exempt) and group.
  - `MacIncomingCallLifecycle`: invite replaces, 45 s ring
    timeout (<=0 disables), id-matched reject ->
    IncomingCallRejected + ChatSessionRequest
    "decline invitation", silent clear on logout. Accept
    emits exactly one "accept invitation" POST (inline) or
    retains the call through credential resolution; failed
    resolve restores ringing before the deadline instead of
    Android's clear-before-resolve silent loss, and the
    duplicate accept POST (uri non-blank + credentials blank)
    is not copied.
  - Active-call surface: label resolution ("Spatial Voice" /
    "Voice Call"), Connecting…/Connected + Listen-only/Muted
    body, Mute/Unmute label, capture-start fallback to
    listen-only.
  - macOS parameters (translation, not iOS/Android copy): no
    foreground service; persistence = audio-input entitlement
    + NSMicrophoneUsageDescription + TCC authorization
    (denied/restricted/missing prerequisite = listen-only,
    notDetermined = prompt at capture, never at ring),
    ProcessInfo activity assertion while connecting/connected,
    UNUserNotificationCenter category/action identifiers for
    Accept/Reject and Mute/Hang Up, Dock badge + menu-bar
    status always, banner only when not active-with-visible-
    window (in-app card then), notification denial never
    hides a ringing call.
- `Linkpoint/Linkpoint.entitlements`:
  `com.apple.security.device.audio-input` added (was absent —
  sandboxed capture was impossible; MacWebRtcVoiceEngine
  TODO-A2).
- `Linkpoint/Info.plist`: `NSMicrophoneUsageDescription`
  added (was absent).
- `Linkpoint/MacVoiceCallNotificationPolicyTestVectors.swift`
  — 30 pinned vectors (`pinnedVectors482()`).
- `project.pbxproj` IDs 244/245.

Credited already present: MacVoiceController microphoneMuted /
PTT / moderator mute, MacVoiceTypes session states, cycle-426
background-session notification policy. No incoming-call
lifecycle, notification categories, or mic entitlement existed.

Remote: linkpoint-mac main `548cb41429b90c9f40c11e501ee3f2287081fc9f` (parent `e9a3c94d`, tree `b43d716f` == local, PATCH 200, head readback, tmp branch deleted 404).

## Verification

- `swift_balance` via import form from the Apple goal's
  `hidden_files/vectors.py`: `([], 0)` for both new Swift
  files (vectors.py never run whole).
- Python mirror of label/deadline arithmetic PASS; both
  plists parse via `plistlib` (audio-input true, usage
  string present).
- No Xcode on this VM: **UNVERIFIED-ON-APPLE**. No socket
  tests run.

## Gaps / catch-up

- Base/host wiring: ChatterBoxInvitation parse feeding the
  ring gate, ChatSessionRequest accept/decline POSTs,
  WebRTC join on `.join`, UNUserNotificationCenter category
  registration + delegate actions, TCC prompt, ProcessInfo
  assertion hold/release, Dock badge/menu-bar/in-app card.
- Xcode run of `pinnedVectors482()`; TCC prompt + sandboxed
  capture proof on a real Mac.
