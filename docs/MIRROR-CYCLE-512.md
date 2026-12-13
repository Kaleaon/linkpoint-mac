# Mirror cycle 512 (macOS) — background-notification consolidation

Target: Android PR #382, merge `fea8865c` (head
`45702e84`), "Consolidate background notifications into
BackgroundNotificationManager". Built atop mac main
`56dcfab8` (local `961601a`), independently of the
flag-held cycle-511 staged slice (`ce947fe` / tmp ref
`912f37a4`), which is untouched; pbxproj ids `29A/29B`
skip 511's `298/299` so the two slices compose.

## What #382 actually changed (verified from the diff)

- Group-chat observation tracks per-group
  `GroupChatEntry.id` with a first-emission baseline
  instead of list-size `seenCounts`, so a newly active
  group's first message and messages past the
  500-entry session cap still notify.
- Group notices are observed by the background manager
  (`observeGroupNotices`, id dedupe) on the `group_chat`
  channel; chat-log persistence stays always-on
  regardless of foreground / Do Not Disturb.
- Do-Not-Disturb guards added to chat, group-message,
  and group-notice delivery, matching world alerts.
- Four canonical channels (`private_im`, `group_chat`,
  `local_chat`, `world_alerts`); retired legacy ids
  (`localChat`, `groupChat`, `privateIM`) deleted at
  registration.
- Deep links: `showNotices` parsed from Bool or string
  extra; routing extracted to `applyNotificationDeepLink`
  (label fallbacks Resident/Group, missing target ->
  chat tab); Local Chat sets `chatTabTarget` to
  `(++chatNavSeq) to 0`.
- The same PR also carries an appearance-bake race fix
  (legacy-bake mutex, immediate-sync cancels debounced
  bake, wearables-request CAS) — core/session work, not
  part of this shell slice; queued for base/Android
  parity, not duplicated here.

## macOS translation

`MacBackgroundNotification512.swift` (pure policy,
Foundation only): channels become
UNUserNotification category identifiers, the Android
foreground gate becomes "a Linkpoint window is key"
(multi-window), deep links route to window/tab targets.
Group-chat id tracker, group-notice dedupe tracker,
DND/foreground/outgoing/preference gate, registration
plan, and deep-link router with 23 pinned vectors in
`MacBackgroundNotification512TestVectors.swift`.

Prior cycles credited: 426/434 notification centre and
group notices, 507 disconnect ordering. Live
UNUserNotificationCenter delegate wiring, Dock badge,
and window-raising on notification click are follow-ups,
not claimed.

## Android defects recorded, not copied

1. Empty group-chat emission clears last-ids and
   `retainAll` drops departed groups: a group that
   empties/reappears re-notifies its history. Tombstone
   last-ids survive here.
2. Empty notice emission clears seen ids and flips
   `firstEmission`, so pre-existing notices notify as
   new. Baseline is first non-empty emission here.
3. `RETIRED_LEGACY_CHANNEL_IDS` duplicates the existing
   `LEGACY_CHANNEL_IDS`; one list here, and a canonical
   id is never deleted even on overlap.
4. Seen-notice set unbounded on Android; FIFO-capped
   at 1000 here.

## Verification

UNVERIFIED-ON-APPLE (no Xcode on this VM):
`swift_balance` clean on both new files, Python replica
of the tracker/gate/router rules PASS, pbxproj ids
unique. Landed on linkpoint-mac main as `681ae68b`
(parent `56dcfab8`, tree `59618de0`, readback verified).
