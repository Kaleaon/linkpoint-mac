# Mirror cycle 632 — macOS leg

Target: no new landing since c631 (mac head abead3c4).
Fallback queued parity: @Observable batch 14 (~45
stores remained per c631 arithmetic).

Migrated end to end, in macOS parameters (app-level
@State owners shared across windows, GRAPHICS settings
pane, quick-prefs window, viewer-mode onboarding sheet,
client-AO pane, mouse + keyboard — translation, never
an iOS copy):

- `MacAdaptiveQualitySessionAdapter`
- `MacQuickPrefsSessionAdapter`
- `MacViewerModeSessionAdapter`
- `MacClientAoSessionAdapter`

Single-owner discipline (Appendix C.42): LinkpointApp
owns quick-prefs / viewer-mode / client-AO with
`@State`; the GRAPHICS pane owns adaptive-quality the
same way. Code search confirmed no other construction
site. Wrapper sites become plain properties
(quick-prefs window, viewer-mode pane, client-AO
pane); the session window is `@Bindable` for its
`$viewerModeAdapter.showOnboarding` binding.

Ignored-but-UI-read audit: `@ObservationIgnored` only
on the adaptive FPS source / controller / settings
store, quick-prefs defaults + session handle,
viewer-mode session handle, and client-AO seated
tracker / session handle / controller. Every formerly
`@Published` property stays tracked, plus
formerly-unpublished quick-prefs account and client-AO
lastLocomotion.

Defects fixed, not copied: equal-value assignments
invalidated readers on every feed/refresh/reset —
adaptive FPS samples, decision reasons and manual
re-picks, quick-prefs account/detach resets, status
lines and equal camera rigs (copy-compared),
viewer-mode readout re-reads, detach clears and
repeated no-session errors, client-AO
runtime/locomotion re-evaluates and sit/stand repeats.
All equality-suppressed.

Verification: swift_balance via vectors.py import on
every changed Swift file; python replica of the
policy arithmetic; wrapper grep clean for the four
stores. UNVERIFIED-ON-APPLE (no Xcode on this VM) —
GRAPHICS/quick-prefs/onboarding/client-AO window run
still owed.

Catch-up: G-632M-1 ~41 ObservableObject stores
remain (arithmetic from the c615 audit basis, not a
recount); G-632M-2 Xcode run.
