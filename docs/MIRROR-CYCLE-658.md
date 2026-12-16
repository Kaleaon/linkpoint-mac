# Mirror cycle 658 (macOS): ViewerSession init at current base surface

Origin: newest Apple landing `45d149ac` (iOS cycle 657) fixed the
iphoneos build against base pin `4fa5741c`, where `ViewerSession`
gained `complexityDebounceMs` / `complexityMaxWaitMs` /
`complexityDispatcher` / `networkMonitor` / `errorRecoveryManager`.
That landing explicitly left "the macOS shell's own stale
7-parameter `ViewerSession` init" as mac-leg work; the macOS
cycle-657 record carried it as the base-init-drift catch-up. No
iOS shell code was copied — the values and helper spellings are
the base contract, re-expressed in macOS parameters.

## Landed

- `MacViewerSession` (the only `ViewerSession` construction site)
  now passes all twelve parameters explicitly — Kotlin defaults
  do not cross into Swift. Numeric values are the base defaults
  (handshake 30 s, silence 60 s, watchdog 5 s, complexity
  debounce 250 ms, max wait 1 s), held as named constants in
  `MacSessionInit658` with ordering invariants
  (debounce < maxWait, watchdog < silence, handshake < silence)
  and golden vectors.
- Per-window, never shared: each login window's owner constructs
  its own network monitor and error recovery manager on its own
  scope, matching the existing one-scope-per-window rule
  (File > New Window never couples two sessions).
- `Dispatchers` / `BasicNetworkMonitor` are not re-exported
  through the generated header (the same reason
  `linkpointMainScope()` exists), so the core hands them over via
  `ShellScopeKt.linkpointDefaultDispatcher()` /
  `linkpointBasicNetworkMonitor()` /
  `linkpointErrorRecoveryManager(networkMonitor:scope:)`.
  `docs/linkpoint-base-shellscope-session-params.patch` adds
  those helpers to base `ShellScope.kt`; apply it to the base
  checkout before building `Frameworks/LinkpointBase.xcframework`
  (Frameworks/README.md updated) until the helpers land upstream.
  The macOS repo has no XCFramework build script or base pin —
  the framework is built by hand — so the patch + README step is
  the macOS form of the iOS script's marker-guarded apply.
- `session.connect(result:)` completion closure parameter is now
  explicitly typed `(error: Error?)`, the same closure-inference
  fix the iOS landing needed at its connect site.

## Not fixed here

- G-646M-1 live recovery flush and the renderer begin/complete
  sites remain queued; neither is touched by an init-surface fix.
- UNVERIFIED-ON-APPLE: no Xcode on this VM. First Xcode build
  against a framework built from current base (patch applied)
  is the proof: init + connect closure past the header, helper
  spellings confirmed in `LinkpointBase-Swift.h`.
