# Mirror cycle 627 (macOS)

Origin: Apple `bb359eb4..49b22629` = 1 commit,
`49b22629` "fix(ios): optional-call syntax for forwarded
URLSession delegate methods in boundedData collector"
(HttpResponseCapPolicy.swift +13/-13, Appetize compile
fix). Verified from primary source: macOS has no such
collector — `MacHttpByteCaps.macBoundedData` streams via
`URLSession.bytes(for:)` and no mac file forwards optional
delegate methods (code search `Delegate.urlSession` = 0).
Nothing to mirror; no iOS copy made.

Fallback queued parity: @Observable batch 10.

Migrated end to end (store + every wrapper site,
code-search audited):

- `MacSlurlDeepLinkHandler` (MacSlurlDeepLink.swift)
- `MacUpdateController` (MacUpdateController.swift)
- `MacAdaptiveOptimizationSessionAdapter`
  (MacAdaptiveOptimizationSettings.swift)
- `MacAgentPositionChannel465` (MacAgentPosition.swift)

LinkpointApp: `@StateObject` -> `@State` x2 (SLurl sheet
binding `$slurlDeepLink.pendingTeleportPrompt` kept).
Update gate modifier + Settings pane: plain properties.
Inventory/minimap/adaptive-pane sites were already plain.

Audit: `@ObservationIgnored` only on
checker/defaults/prefs/didRunAutoCheck and
governor/sharedPool/prepWorker/predictivePreloader/
lastPredictiveScheduleNs/store — never view-read.
Emission counters tracked with position/metadata.

Defect fixed: adaptive adapter assigned `lastSnapshot`
and `lastReason` every frame note even when unchanged,
invalidating status readers at frame rate. Both are now
equality-suppressed (BudgetSnapshot Equatable), as is
`onDisabled`. `lastFrameDurationNanos` still per-frame.

+ `MacObservable627` policy / test vectors, pbxproj
416/417. ~57 stores remain (arithmetic from c615 audit
~96, 39 migrated).

UNVERIFIED-ON-APPLE (no Xcode here). Base untouched.
