# Mirror cycle 542 — macOS leg (PR #374 simulator-controls connection-state gating)

Origin: Android PR #374 "Gate simulator controls on
connection state with safe UI action boundary"
(merge 44013776, head 9a249e64, base 8f6955cd,
9 files +980/-201), read exactly via PAT gh.py
(pulls/374, pulls/374/files) at Android head
aaf71c41. macOS remote before: 3a8319af (cycle-541
record-fill).

Android semantics: isConnected is exactly
CONNECTED; runConnectedSessionAction skips when not
connected, catches IllegalStateException from a
disconnect race, rethrows cancellation and other
failures, returns success so optimistic local state
applies only on dispatch. Balance pill opens cached
while reconnecting, refresh gated. Build Studio,
LSL editor and estate tools show a polite
reconnecting banner, disable every simulator-
mutating control (prerequisites AND in: permission
bits, PBR canCommit, canSave, buy-pass validation),
guard auto-fetches and re-run them on reconnect,
and keep local editing/inspection/dismissal
enabled. WorldScreen link dispatch guarded.

Credited, not duplicated: MacDisconnectOrdering507,
MacParcelAdminGate491, MacBuildStudioPickerPolicy475,
MacPaymentModel. Code search on mac main:
runConnectedSessionAction / SimulatorReconnecting
= 0 hits.

Landed: `MacSimulatorGate542` + pinned vectors
(pbxproj 2D0/2D1) + this doc, Kaleaon/linkpoint-mac
ONLY. macOS translation: one session-scoped gate
shared across windows (drafts/selections local,
never cleared by reconnect), menu-bar items
present-but-disabled with status reason, shortcuts
through the same boundary, banner in the key
window only with tooltip reason elsewhere, one
VoiceOver announcement per disconnect episode,
local LSL draft save-to-disk ungated while
Save & Compile gates, Escape always cancels.

Origin defects not copied: banner says
"Reconnecting" for every non-connected state
(here state-specific text); status reporting opt-in
and mostly silent (here every gated dispatch
reports); auto-refresh refires per flap with no
dedupe (here once per surface per connection
epoch, claimed session-wide); LSL running state
stale after reconnect (here open editor re-queries
once on the new epoch); source-string regression
tests (here behavioural vectors).

Verification: swift_balance ([],0) x2 via
vectors.py import, python replica PASS.
UNVERIFIED-ON-APPLE (no Xcode here).
Catch-up: G-542-1 live SwiftUI/menu wiring of the
gate into Build/LSL/Estate/Balance windows;
G-542-2 Xcode/Appetize verdict. Policy only.

Landed remote: 67b9b8d588175baa705bca715c05acfb4cecd7bd (tree 123a2d7d03c6e4a381aab3236a500d6be09a5743).
