# Mirror cycle 437 (macOS) — SwapChain teardown / beginFrame gating

Target: Android PR81 merge `9737634631e44c7aa0b0292ea4123ee982c18e0c`
(parents ea44e024+f60f3415, 3 files +638/-179, read exactly via
PAT gh.py, STATUS 200). Disk 67 GB. Base untouched (U-67;
shell-only delta, zero core/base).

## Contract (PR81, exact bounded chunk)

- New `SwapChainLifecycleCoordinator`: probe
  `engine.flushAndWait(1_200_000_000 ns)` before destroy;
  window chain cleared immediately either way; stalled backend
  defers destruction FIFO to a 50 ms main-thread retry loop
  with a 2 ms probe; surfaceCreated retires headless + stale
  window chains and drains pending; 1x1 headless chain lazy,
  only with no window chain, retired with the 2 ms probe;
  `destroyAll()` cancels drains and destroys headless + window
  + pending synchronously.
- WorldRenderer: coordinator owns both chains; attach removes
  the previous surface's callback and checks surface validity;
  surfaceDestroyed no longer destroys directly nor eagerly
  creates headless; doFrame drains pending first, gates
  `update()` inside `renderer.beginFrame(sc, …)` (window and
  headless) with `endFrame()` in finally, and reports
  `vsyncController.recordFrameHealth(true)` on backpressure;
  destroy() removes the callback and `destroyAll()`s.
- 8 tests pin sync destroy, deferred destroy, rapid FIFO,
  duplicate-create retirement, headless rules, destroyAll,
  constants, and the WorldRenderer routing/gating shape.

## Landed (macOS translation)

The mac shell has no live Filament NSView/CAMetalLayer surface
yet (SessionView world pane is a placeholder), so this lands
the coordinator contract + app surface store, translated to
macOS parameters, never copied:

- `MacSwapChainLifecycle.swift`: generic
  `MacSwapChainLifecycleCoordinator` with the exact constants
  (1.2 s / 2 ms / 50 ms), FIFO deferred drain, headless rules,
  destroyAll, and `runWindowFrame`/`runHeadlessFrame`
  beginFrame gating (update only inside a successful begin,
  endFrame balanced via defer, backpressure callback).
  macOS-specific: window close/detach is the teardown event;
  minimize + occlusion PAUSE frames but KEEP the chain (the
  NSWindow/CAMetalLayer persists — deliberately unlike Android
  surface loss); live resize records drawable size only, never
  recreates. `MacSwapChainSurfaceStore` keys one coordinator
  per window (multi-window), retries drains on the main queue,
  and exposes the `MacSwapChainEngine` seam (nil until the
  Filament Metal view lands — honestly dormant).
- `MacSwapChainLifecycleTestVectors.swift`: pinnedVectors437 —
  9 checks mirroring the 8 Android tests plus
  occlusion/minimize/resize. No socket, no Filament.
- `LinkpointApp.swift`: @StateObject store; willTerminate
  destroyAll alongside the cycle-436 MCP teardown.
- pbxproj: both files registered (fresh IDs …16E/…16F).

## Verification

- swift_balance ([], 0) x3 via vectors.py import.
- Python mirror of the coordinator semantics passes the
  vector sequences (sync/deferred/FIFO/destroyAll).
- No Xcode — Apple proof pending, UNVERIFIED-ON-APPLE.

## Catch-up (base-candidate, U-67)

- Filament Metal NSView/CAMetalLayer surface wiring the engine
  seam (flushAndWait/destroySwapChain/create), NSWindow
  occlusion/miniaturize/close/resize notifications feeding the
  store, frame loop calling runWindowFrame with real
  beginFrame/endFrame + frame-health backpressure; Xcode
  compile + on-device run.

Landed: remote `1c16ee60e9c12e6e265b26f7a5e610a2742291aa`
(parent `36b4d648963641624b73d30d984a998e6129ad2a`, tree
`3120a2c73771d61652f168b7eb7742e4379128d9` == local tree),
verified by commit readback (5 files).
