# Mirror cycle 626 (macOS)

Origin: Apple `a3f3a2ff..5afa436e` = 1 commit,
`5afa436e777e21e2a74fd3a9386b850f806eac71`
"test(ios): pin SessionModal my-profile loadState to
unavailable when disconnected" — test-only
(SessionModalCoordinatorTests +2/-2, `.loading` ->
`.unavailable("Not connected to Second Life.")`).
Nothing to mirror; mac social/profile load states
landed cycle 613. No PR, unshipped (test expectation).

Fallback queued parity: @Observable batch 9.

Migrated end to end (store + every wrapper site,
code-search audited):

- `MacCmdLineStore` (CmdLine.swift)
- `MacViewerModeStore` (ViewerMode.swift)
- `LocalRegionStore` (LocalRegion.swift)
- `MacOmnifilterStore` (Omnifilter.swift)

LinkpointApp: `@StateObject` -> `@State` x4. Panes /
editor / onboarding / session screen: plain properties,
except `LocalRegionSettingsView` `@Bindable` (binds
`$store.enabled` / `$store.shareable`). Neighbouring
adapters and `OmnifilterEditorModel` stay
`@ObservedObject`.

Audit: `@ObservationIgnored` only on
directory/settingsURL/stateURL/fileURL/defaults.
Account tracked in cmdline/viewer-mode/omnifilter;
viewer-mode account was unpublished yet pane-read
(stale header on account switch).

Defect fixed: CmdLine/Omnifilter `setAccount` never
assigned the new directory/file URL (lets), so
`save()`/`loadFileText()` kept hitting the init
account's file. Both repoint now, like ViewerMode.

Equality suppression in `update()` x3 (Equatable);
Omnifilter equal update still saves while `loadError`
is set; viewer-mode `saveCoreText` unguarded.
LocalRegion didSet write-through unchanged.

+ `MacObservable626` policy / test vectors, pbxproj
414/415. ~61 stores remain (arithmetic from c615
audit ~96, 35 migrated).

UNVERIFIED-ON-APPLE (no Xcode here). Base untouched.
