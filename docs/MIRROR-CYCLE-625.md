# Mirror cycle 625 (macOS) — @Observable batch 8

Origin: Apple (iOS) 3d3e1211..87da9e78 is one commit,
s1316 "fix SessionModalCoordinator Appetize
expectations" (1 file +3/-4, no PR, test-only: loadState
.loading expectations + localized SLurl needle). Nothing
to mirror; queued mac parity advances instead.

Genuine macOS gap: ~69 ObservableObject stores remained
after c621 batch 7 (c622-c624 landed gateways and the
unpack/GridWeb contracts). This leg lands @Observable
batch 8 — four UI-read settings stores with all wrapper
sites in one commit:

- MacroSettingsStore
- CameraPresetStore
- MacGamepadMappingStore
- MacRenderSettingsStore

LinkpointApp owns gamepad/render with @State; panes,
rebind sheet, accessibility pane and session screen hold
plain properties. Macro/camera owners already held plain
properties. No $store bindings at any site, so no
@Bindable this batch. Neighbouring adapters/view models
stay @ObservedObject/@StateObject.

Defect fixed: `account` was not @Published in
camera/gamepad/render, yet the render pane reads
store.account for its header — an account switch alone
could leave a stale header. Account is tracked now;
setAccount(nil) clears to defaults. @ObservationIgnored
only on directory/file URLs (never view-read). update()
equality-suppresses (equal = already persisted or
fresh-load default, no early file, D-U67-6); render
saveCoreExceptionsText stays unguarded.

macOS parameters, not an iOS copy: app-level @State
owners shared across resizable windows, Settings-window
panes from the menu bar (Cmd-comma), mouse + keyboard,
per-account Application Support files. Sandbox/
entitlements unchanged.

Verification: swift_balance ([],0) on all touched/new
Swift via vectors.py import; asserted transforms;
Python replica of the policy/vector tables. No Xcode —
UNVERIFIED-ON-APPLE; Settings-pane / session-window run
owed. Remaining ~65 ObservableObject stores (G-621-1),
plus wiring the c624 unpack/GridWeb types. Disk 44 GB,
below the 55 GB floor — no downloads.
