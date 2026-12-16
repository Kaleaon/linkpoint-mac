# Mirror cycle 641 (macOS leg)

Target: newest Android landing 448af79a..15918e72.
Genuine delta: one commit, `fix(renderer): suppress
ApplySharedPref lint on crash-marker commit (#856)`,
Prefs.kt +2 — an Android lint annotation with no macOS
counterpart. Nothing to mirror; the c640 renderer
recovery it annotates is already landed on mac
(f48fc988). This leg advances queued mac parity instead:
@Observable batch 21. Renderer begin/complete call sites
remain pinned (no engine creation site in this shell —
not faked); live Friends wiring (G-638M-1) remains the
larger gap with no live FriendsScreen yet.

## @Observable batch 21

Migrated end to end (LinkpointApp `@State` owners x4,
SessionView plain, `@Bindable` in the macro/material
windows that bind text fields, plain in camera/text-mode
windows, no environment sites):

- `CameraViewModel`
- `MacroConsoleViewModel`
- `MaterialEditorViewModel`
- `TextModeViewModel`

`@ObservationIgnored` only on the macro settings store.
Session adapters stay tracked: `isConnected`/`canRun`
derive from adapter presence, so ignoring an adapter
would stale those gates on attach/detach. The camera
preset store was already `@Observable`; nested settings
reads track through the let.

Defects fixed, not copied: repeat-call equal assignments
(camera refresh, macro callback refresh, material face
resolve, text-mode refresh) equality-suppressed.
Isolation kept even (@MainActor camera/macro only).

~13 ObservableObject stores remain (c615 audit basis
~96, 83 migrated; LoginViewModel form bindings are the
dedicated-batch candidate). UNVERIFIED-ON-APPLE
(no Xcode on this VM).

Catch-up: G-638M-1 live Friends wiring; batch 22
(~13 stores); renderer begin/complete call sites when
an engine creation site lands; first Xcode vectors run.
