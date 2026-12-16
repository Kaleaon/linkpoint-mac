# Mirror cycle 648 — macOS leg

Target: G-647M-1 base friends feed attach into the c647
Friends window.

Base surface read at 4fa5741c: `ViewerSession.friends:
StateFlow<List<Friend>>` (ViewerSession.kt:134-135),
`Friend(id, name: String?, online: Boolean?,
rightsGiven, rightsHas)` (model/Models.kt:41). Login
seeds name/online null; names and OnlineStatus fill in
after, so nulls are transient and never rendered as
fact.

macOS: `MacFriends648SessionAdapter` (attach/detach/
resetOnDisconnected, 1s poll, synchronous `.value`
snapshot — group-chat adapter precedent) + pure
`MacFriends648Mapper` (nil/blank names withheld and
counted pending, duplicates last-wins, online nil ->
presence Unknown) + vectors, pbxproj 451/452.
`MacFriends647Row` gained `isOnlineKnown` (default
true): unknown sorts after known-offline, dot/label/
accessibility read Unknown, online count/tab count
known-online only. `LinkpointApp` holds the feeder;
account switch detaches it (stops polling, clears the
window) alongside the c647 reset.

No live ViewerSession exists in the shell yet, so
nothing attaches until the session cycle — until then
the Friends window keeps its honest no-session state;
no friend, presence, or Conference/Profile action is
faked. swift_balance + python replica PASS.
UNVERIFIED-ON-APPLE (no Xcode; first-build header
checklist in the adapter file).

Catch-up: session-cycle attach call site (with every
other adapter), G-646M-1 recoveryState link, renderer
begin/complete call sites, first Xcode vectors run.
Disk 51 GB, below floor — source-only, no downloads.
