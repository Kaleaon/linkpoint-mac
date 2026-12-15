# Mirror cycle 620 (macOS) — D693 Appendix C.42 state ownership

Target: design D693 Appendix C.42 state-ownership contract
(single-owner state, equal values don't rebuild,
ignored-but-UI-read named stale, lifecycle-gated collection,
busy/error observed and reset on success/logout, no stale
login snapshot past logout, presentation observed).

Genuine macOS gap: ~77 ObservableObject stores remained after
c619 batch 5. This leg lands @Observable batch 6 — four
Settings-window stores with all wrapper sites in one commit:

- MacAccessibilitySettingsStore
- MacClientAoStore
- MacGraphicsQualitySettingsStore
- MacLanguagePreferenceStore

LinkpointApp owns them with @State; panes/quick-prefs hold
plain properties. Adapters/neighbouring stores stay
@ObservedObject/@StateObject (separate owners).

Defects fixed: `account` was not @Published in any of the
four, yet accessibility/language panes read it and the
language pane keys `.onChange(of: store.account)` draft
reset on it — an account switch alone could leave stale UI.
Account is tracked now; setAccount(nil) clears to defaults.
@ObservationIgnored only on defaults/directory/file URLs
(never view-read). update() equality-suppresses (equal =
already persisted or fresh-load default, no early file,
D-U67-6); client-AO equal updates still retry while
lastError is set so success clears the error, and
setAccount clears it. Graphics deleteSavedPreset no-ops on
an absent name.

Verification: swift_balance ([],0) on all touched/new Swift
via vectors.py import; asserted transforms; replica checks.
No Xcode — UNVERIFIED-ON-APPLE; Settings-pane run owed.
Remaining ~73 ObservableObject stores (G-620-1).
