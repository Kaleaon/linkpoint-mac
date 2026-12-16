# Mirror cycle 657 (macOS) — atomic session lifecycle latch

Android origin 138f00e1..b985a099: the tip is the
PR #1001 merge; its core commit eab39a70 makes
ViewerSession's job registries synchronized
(add/drain/replace under one lock, drain clears,
replace returns previous jobs to cancel), locks the
hover override, and starts circuit collectors
UNDISPATCHED. The mac shell owns no job list and no
hover override (base owns both), so the contract is
translated, not copied: the same race class in the
mac shell is MacViewerSession's lifecycle flags —
plain vars mutated by the base connect completion
from an unknown queue, with non-atomic isTornDown
guards in logout()/disconnect(). A window close
racing a menu logout could pass both guards, and a
failure could land after teardown cleared it.

- M657-1 claimConnect exactly once, never after
  teardown.
- M657-2 claimTeardown exactly once across
  logout + disconnect; winner alone cancels the
  scope; teardown clears the recorded failure.
- M657-3 recordFailure only for the claimed
  connect, before teardown, once; duplicates and
  post-teardown completions dropped unmutated.
- M657-4 No resurrection after teardown.

Consumer: MacViewerSession holds the latch under an
NSLock; connectStarted / connectFailure / isTornDown
keep their names and types as lock-guarded computed
properties, onConnectFailure is drained under the
lock on teardown and fired outside the lock exactly
once. Per-window parameters unchanged (each session
window owns its owner + scope; no app-wide state, no
iOS shell/settings). New:
MacSessionLifecycle657.swift + test vectors
(pbxproj 469/470). Modified: MacViewerSession.swift.

UNVERIFIED-ON-APPLE (no Xcode on this VM): balance +
replica proof only. Catch-up: Xcode run (window
close vs logout race, connect-failure banner once),
base ViewerSession init drift noted s1369
(MacViewerSession 7-param init vs base defaults —
Swift spellings for dispatcher/monitor/manager
unproven, needs generated header), G-646M-1 live
retryRecovery flush.
