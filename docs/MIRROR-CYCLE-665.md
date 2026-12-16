# Mirror cycle 665 (macOS)

Origin: Android b985a099..e3f0b8d6 (25 commits). Genuine shell-facing
contract: PR #1057 flexi-prim cull/throttle/pool
(`SharedFlexiblePrimPolicy.kt` blob 4741b505 at e3f0b8d6). Rest of
the range is test-race/lint/CI fixes — no shell contract.

Landed: `MacFlexiblePrimPolicy665` + test vectors, wired into
project.pbxproj. 48 m distance cap, 8 m near-camera frustum guard
(distSq 64), 0.5 m min radius, divisors 1/2/3/4 (macOS: Low Power
Mode flag instead of battery-saver, caller-supplied thermal
throttling), bend-radius padding with softness clamp 0...3 and
tension floor 0.25, floor-mod slot staggering, grow-only per-window
scratch buffers (multi-window: one per viewer window render
instance, never shared). Frustum intersection injected; deform and
culler remain base/renderer seams. No protocol behaviour invented.

Verification: python replica of radius/stagger checks PASS, Swift
brace/paren/bracket balance PASS. No Xcode on this VM —
UNVERIFIED-ON-APPLE.

Catch-up/next: per-voice sound / PHASE attach (after c664
MacSoundOutput664), wiring this policy into the mac renderer frame
loop, Xcode compile.
