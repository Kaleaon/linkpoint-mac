# Mirror cycle 630 — macOS leg

Target: queued @Observable parity, batch 12 (mac head
38192d66, no new landing to mirror; ~53 stores remained
per c628 arithmetic).

Migrated end to end, in macOS parameters (app-level
@State owners shared across windows, presence/chat-log
windows, script-dialog sheet, radar history menu +
Auto-Pilot banner, mouse + keyboard — translation,
never an iOS copy):

- `MacPresenceSessionAdapter`
- `MacScriptDialogAdapter`
- `MacRadarSessionAdapter`
- `MacChatLogSessionAdapter`

Single-owner discipline (Appendix C.42): LinkpointApp
owns presence/script-dialog/chat-log with `@State`;
MacRootDispatcher owns radar with `@State`. Code search
confirmed no other construction site for any of the
four. Wrapper sites become plain properties; the
chat-log window is `@Bindable` for its
`$adapter.selectedChannelKey` picker binding.

Ignored-but-UI-read audit: `@ObservationIgnored` only
on session handles, poll timers, script-dialog base
queue/first-seen stamps, chat-log account/store/
watermark/partner-name cache, and radar stop distances
(clamped internally, never view-read). Every formerly
`@Published` property stays tracked.

Defects fixed, not copied: equal-value assignments
invalidated readers on every poll/refresh — presence
attach/detach/status-line/lastError and equal settings
saves, script-dialog 1 s poll current/queuedCount plus
notification resolve/expire, radar history/autoPilot/
reset and accept/decline of an absent offer, chat-log
records/channels/status/lastError/chatLogsEnabled and
equal transcript reloads. All equality-suppressed
(tuple channel list compared element-wise).

Verification: swift_balance via vectors.py import on
every changed Swift file; python replica of the policy
arithmetic and equality-suppression rules; wrapper
grep clean for the four stores. UNVERIFIED-ON-APPLE
(no Xcode on this VM) — Settings/presence/chat-log
window run still owed.

Catch-up: G-630M-1 ~49 ObservableObject stores remain
(arithmetic from the c615 audit basis, not a recount);
G-630M-2 Xcode run.
