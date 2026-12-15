# Mirror cycle 633 — macOS leg

Target: queued parity, no new origin landing (mac head
dcf875bf). Fallback @Observable batch 15 (~41 stores
remained per c632 arithmetic).

Migrated end to end, in macOS parameters (app-level
@State owners shared across windows, Settings
animation-override pane, session-window streaming
diagnostics card, upload studio window, chat-history
window, mouse + keyboard — translation, never an iOS
copy):

- `MacAnimationOverrideSessionAdapter`
- `MacAssetStreamingAdapter`
- `MacAssetUploadSessionAdapter`
- `MacChatHistorySessionAdapter`

Single-owner discipline (Appendix C.42): LinkpointApp
owns all four with `@State`; code search confirmed no
other construction site. Wrapper sites become plain
properties; no `$` binding to any of the four exists.

Ignored-but-UI-read audit: `@ObservationIgnored` only
on session handles, the upload capability map +
inventory snapshot (read only through the tracked
capability-state/status-line refresh), and chat-history
account / archive / poll timer / list-refreshed flag.
Every formerly `@Published` property stays tracked,
plus formerly-unpublished animation-override account
(the pane's set list derives from it — an account
change with an already-equal selection previously
invalidated nothing, a stale pane) and streaming
feedAttached.

Defects fixed, not copied: equal-value assignments
invalidated readers on every poll/refresh/reset —
chat-history 1 s poll lines/sync/status, conversation
rebuilds and selection fix-ups, AO readout re-reads,
detach/setAccount clears and repeated errors,
streaming snapshot/diagnostics re-notes and resets,
upload capability refreshes and detach clears. All
equality-suppressed.

Verification: swift_balance via vectors.py import on
every changed Swift file; python replica of the
policy arithmetic; wrapper grep clean for the four
stores. UNVERIFIED-ON-APPLE (no Xcode on this VM) —
Settings/session/upload/history window run still owed.

Catch-up: G-633M-1 ~37 ObservableObject stores remain
(arithmetic from the c615 audit basis, not a recount);
G-633M-2 Xcode run.
