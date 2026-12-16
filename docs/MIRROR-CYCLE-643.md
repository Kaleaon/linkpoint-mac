# Mirror cycle 643 (macOS leg)

@Observable batch 23: MacGroupSnoozeStore,
MacTornOffIMWindowManager, MacWorldMovementPadModel and
MacRenderStatsStore migrated end to end (plain view vars
in MacGroupChatView and the movement pad; the
Conversations menu and Groups window read the tracked
snoozes/detached maps directly, no bindings, no
environment sites). @ObservationIgnored only on what no
view reads: UserDefaults handles, the torn-off NSWindow
table, the pad's movement store + last-style mirror.

Latent defect fixed, not copied: the movement pad still
subscribed to `store.$movementControlStyle`, a Combine
publisher that stopped existing when
MacMovementControlStore migrated in batch 618 — that
line could not compile. It now mirrors the style via
withObservationTracking (re-registered after each
change, deferred read so the new value is seen), and
only a real style change resets the joystick to
NEUTRAL, preserving the cycle-347 stale-stick fix for
style changes from QuickPrefs/Settings. The now-unused
Combine import left MacWorldCockpit.swift.

Equal-value suppression: repeat setAccount (same
account no longer closes torn-off windows or reloads),
snooze/unsnooze/reload no-ops, detach of an already
detached partner (window still brought to front, no
re-persist), reattach of an unknown partner, joystick
note/reset/setStyle repeats, render-stats setters
(breadcrumb only on a real change).

5 ObservableObject stores remain (91/96): MacDirectorStore,
DirectorViewModel, LoginViewModel (dedicated form-binding
batch), MacAssetUploadViewModel, MacGridSearchTeleportHost464.
UNVERIFIED-ON-APPLE (no Xcode on this VM).

Catch-up: G-638M-1 live Friends wiring; batch 24
(5 stores); renderer begin/complete call sites;
first Xcode vectors run.
