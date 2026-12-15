# Mirror cycle 628 (macOS)

No new landing to mirror (mac head `172be3e9` unchanged).
Fallback queued parity: @Observable batch 11.

Migrated end to end (store + every wrapper site,
code-search audited):

- `MacMcpBridgeLifecycleController`
  (MacMcpBridgeLifecycle.swift)
- `MacSwapChainSurfaceStore` (MacSwapChainLifecycle.swift)
- `MacRenderBackendStore` (MacRenderBackend.swift)
- `MacDockedSessionStore` (DockedSessionWindow.swift)

LinkpointApp: `@StateObject` -> `@State` x4. Plain
properties: render-backend settings sections + fallback
banner, docked floating/root/chat/placeholder views,
SessionView (docked + render backend), MacRootDispatcher
(docked). No `$` binding sites for these four.

Audit: `@ObservationIgnored` only on MCP
sessionConnected/hooks/transport/watchdog/closures,
swap-chain engine/coordinators/drainWork, render-backend
defaults, docked knownFloatingIds/storeDismissedIds/
placeholderIds (mutated in `panelView` during body) and
panelContent (didSet cache-clear, never @Published).
Docked account/defaultPackKey/panelIds stay tracked —
legacy strip / launcher read panelIds through computed
paths.

Defects fixed: swap-chain `refreshCounts` assigned both
counts on every attach/detach/drain retry even when
unchanged; MCP shutdown/relay-feed/scope/URL applies,
docked chatMode/strip-selection/floatingIds, and
render-backend setBackend/refreshProbe/updateStatus
assigned equal values unconditionally; staged-materials
struct mutated in place notified on no-op attach/reset/
destroy. All now equality-suppressed / copy-compared
(all value types Equatable).

+ `MacObservable628` policy / test vectors, pbxproj
418/419. ~53 stores remain (arithmetic from c615 audit
~96, 43 migrated).

UNVERIFIED-ON-APPLE (no Xcode here). Base untouched.
