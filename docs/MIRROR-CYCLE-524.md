# Mirror cycle 524 (macOS) — TextureUploadBudget nanoClock

Android PR #359 stray slice (merge 0f22728e, head
ed503376, base fea8865c; inspected via PAT gh.py
GH_LIMIT=1000000, PR files + NativeBufferPool.kt at the
merge): TextureUploadBudget gained injectable
`nanoClock: () -> Long = System::nanoTime`, used as the
default nowNanos in beginFrame / canUpload / canPreload /
elapsedFrameNanos (+5/-4); SharedTextureCacheCoordinator
forwards its clockNs (+1); its test advances the fake
clock by DEFAULT_MAX_TIME_BUDGET_NS + 1, defers the
second texture, and asserts admission returns after the
next beginFrameBudget. Defaults 8 / 4 / 4 MiB / 4 ms,
clamps and first-upload anti-starvation unchanged.

Landed (cycle 526, with 522/523):
Linkpoint/MacTextureUploadBudget524.swift +
MacTextureUploadBudget524TestVectors.swift alongside
the 522/523 slices (re-verified intact cycle 526). Prior credit untouched:
MacNativeBufferPool (MacSharedRenderResourcePool),
MacPredictiveTexturePreloader, MacSharedTextureStreamer,
MacFilamentTextureUploads. No TextureUploadBudget
existed on macOS; this is the pure policy the Filament
Metal upload queue wires to (per-renderer/session-window
instance, DispatchTime monotonic default clock,
foreground drain before preload drain, menu bar
unclaimed, no entitlement change).

Defects recorded, not copied: (1) regressing clock /
stale nowNanos makes gate elapsed negative = within
budget forever — gates share the clamped elapsed.
(2) canPreload lacks anti-starvation, oversize preview
mip defers forever — first upload admitted via preload
too (maxPreload 0 still blocks). (3) byte sum can
overflow — headroom comparison + saturating record.

Verification: swift_balance via vectors.py import clean
([], 0) all six staged files (522 + 523 pairs
re-verified); python replica 16/16 PASS.
UNVERIFIED-ON-APPLE.

Landed cycle 526 via PAT Git Database API tree built on
remote bc981405 (tree a66925fb) — no synced checkout,
no git inside flagged scratch trees; pbxproj suffixes
02B2/02B3. Local mac-seed remains stale ce947fe (cycle-511
staged queue untouched); cycle-519 record-fill still
flag-held. UNVERIFIED-ON-APPLE.

Catch-up: wire budget into the Metal upload queue and
forward the coordinator clock (Android clockNs parity);
first Xcode run executes pinnedVectors522()/523()/524().

Remote: 6dd5c237 (tree cd9b9f9d), parent bc981405,
readback verified (landed cycle 526 with 522+523+524).
