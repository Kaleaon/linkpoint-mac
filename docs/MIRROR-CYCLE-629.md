# Mirror cycle 629 (macOS)

Origin: iOS s1322 `a1a0b9748387b4215bf330e69357175bcbfc4678`
(parent `628ebab4`, 2 files): HttpResponseCap collector
finishes with the cap error before cancelling at all
three rejection sites; URLProtocol mock delivers headers
asynchronously; watchdog `task.response` poll documented
as a belt, not the sole guard (headers-only stall can
defer both callback and `task.response`).

macOS translation (never an iOS copy): this shell has no
cap collector, watchdog, or URLProtocol mock — core HTTP
is base-owned and shell reads use `macBoundedData`
(`bytes(for:)`, throws directly, no continuation race).
The one delegate collector owned here,
`MacDownloadDelegate` (self-update download), cancelled
before resuming with `sizeMismatch` on a written-bytes
cap breach; it now finishes before cancelling.
`MacHttpCapFinish629` pins the ordering, exactly-once
finish, task-response and async-mock rules, with test
vectors. pbxproj 420/421.

UNVERIFIED-ON-APPLE (no Xcode on this VM). Catch-up:
Xcode run; ~53 @Observable stores remain (batch 12 next).
