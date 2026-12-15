# Mirror cycle 621 (macOS) — @Observable batch 7

Origin: Apple (iOS) c60fabbf..24b48f11 is one test-only
commit (WorldToolsAndMuteListTests SocialChatStore
bindSession agentId UUID -> uuidString) — trivial, nothing
to mirror. Queued mac parity advances instead.

Genuine macOS gap: ~73 ObservableObject stores remained
after c620 batch 6. This leg lands @Observable batch 7 —
four UI-read settings stores with all wrapper sites in
one commit:

- MacMotionInterpolationSettingsStore
- MacShadowDetailSettingsStore
- MacControllerMappingsStore
- MacAppearanceStore

LinkpointApp owns shadow/appearance/remap with @State;
panes/editor hold plain properties. Appearance moves
from @EnvironmentObject to the @Observable environment
(.environment at app level, @Environment(MacAppearanceStore.self)
in LoginView/SessionView). Motion-interpolation is not
instantiated yet (M3 shape); it migrates now so its first
owner never wires the old wrapper. No $store bindings at
any site, so no @Bindable this batch. Neighbouring
adapters/stores stay @ObservedObject/@StateObject.

Defect fixed: `account` was not @Published in
motion/appearance/remap, so an account switch alone could
leave a stale pane. Account is tracked now;
setAccount(nil) clears to defaults. @ObservationIgnored
only on defaults/directory/file URLs (never view-read).
Appearance resolved/palette/layout stay computed from
tracked settings. update() equality-suppresses (equal =
already persisted or fresh-load default, no early file,
D-U67-6).

Verification: swift_balance ([],0) on all touched/new
Swift via vectors.py import; asserted transforms; replica
checks. No Xcode — UNVERIFIED-ON-APPLE; Settings-pane /
login-window run owed. Remaining ~69 ObservableObject
stores (G-621-1).
