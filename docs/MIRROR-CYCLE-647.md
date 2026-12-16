# Mirror cycle 647 — macOS leg

Target: reconcile incomplete c646. G-645M-1 session-recovery
live wiring VERIFIED-ALREADY landed c646 at b249907d
(c3ceeae5..b249907d, ahead 1: MacSessionRecovery646Live +
vectors, LinkpointApp banner/menu wiring, pbxproj 447/448).
No duplicate landed. Next queued chunk: G-638M-1 Friends
live wiring.

macOS: `MacFriends647Live` (pure core + @Observable adapter
+ window view) + test vectors, pbxproj 449/450;
`LinkpointApp` wiring — app-level adapter, resizable Friends
window (own-name header stacked full panel width, Conference
/ My Profile underneath, segmented All/Online bar scrolling
by panel width per MacFriendsHeaderPolicy638, native List
with arrow-key selection), Conversations menu Friends
Cmd-Shift-F, account-switch reset. Core: exactly-once
ingest, online-first sort, blank-row drop, tab filtering.
swift_balance ([],0) x3, python replica PASS.
UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: G-647M-1 base friends feed attach (until then
no-session state, Conference/Profile disabled — nothing
faked); G-646M-1 recoveryState link; renderer begin/complete
call sites; first Xcode vectors run.
Disk 51 GB, below floor — source-only, no downloads.
