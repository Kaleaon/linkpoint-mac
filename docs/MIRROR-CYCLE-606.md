# Mirror cycle 606 — macOS leg

Target: newest Apple landing `887d1fcf..5ffabfca` in
Kaleaon/Linkpoint-Apple — one commit, `5ffabfca`
"Fix bare @testable import Linkpoint in 3 policy tests
(dual-import header)". No PR number: a direct landing
(the s1292 dual-import pusher), not a Stitch merge.
Fallbacks #195/#187/#167 not needed; the range is
substantive and unmirrored here.

Semantics (credited to 5ffabfca):
`EffectsBudgetPolicyTests` (c598),
`CanonicalCatalogOrderPolicyTests` (c599) and
`SourceScrapingRatchetPolicyTests` (c603) carried a
bare `@testable import Linkpoint`, which fails the
SwiftPM `LinkpointCore` test step with "no such module
Linkpoint" (same class as s1273). Each file (+5/-1)
now carries the established header verbatim:

```swift
#if canImport(LinkpointCore)
    @testable import LinkpointCore
#else
    @testable import Linkpoint
#endif
```

## Landed (macOS parameters)

This repo has no `LinkpointTests/` target and no
`Package.swift` (verified on remote tree `0c062204`):
golden checks are in-app `Linkpoint/*TestVectors.swift`
compiled into the app module. There is no bare-import
file to patch, and inventing a test target to patch
would fake the milestone. What mirrors is the contract:

- `Linkpoint/MacDualImport606.swift` — canonical header
  constant (verbatim), path→context classification
  (in-app vectors / Xcode test host / SwiftPM core
  tests / app source), per-context verdicts (bare app
  import breaks core, bare core import breaks app,
  compiles-here bare forms still not portable,
  reformatted dual header = drift, missing import,
  self-import), an audit ratchet over a file list, and
  the macOS test-host plan.
- `Linkpoint/MacDualImport606TestVectors.swift` —
  golden checks incl. the three pre-fix Apple files
  flagging and the post-fix forms passing.
- pbxproj registration (ids 378/379), additions only.

macOS parameters, distinct from iOS — translation,
never a copy: mouse + keyboard UI tests are the only
class needing a key window and the menu bar; policy
tests are windowless and multi-window state is never a
precondition; the test runner inherits the app sandbox
and the header grants/needs no entitlement; in-app
vectors must carry no `@testable` import at all (they
are already inside module Linkpoint) — the inverse of
the iOS test-target rule, and the form the defect
would take here.

## Defects not copied

- Bare import that happens to compile in one host:
  rejected in both, matching the Apple uniformity fix
  rather than only fixing the failing host.
- Reformatted/partial dual header: flagged as drift,
  not accepted as equivalent — verbatim or violation.
- A test file with no module import: flagged missing,
  not silently passed by the ratchet.

## Verification

UNVERIFIED-ON-APPLE: no Xcode on this VM. Swift balance
via fixed Apple `vectors.py` import (`swift_balance`),
Python replica of the verdict/audit/host-plan logic,
pbxproj diff vs remote head additions-only. Disk 44 GB,
below the 55 GB floor — source-only, no downloads.
Shared Apple STATE.md not edited (iOS leg race); this
doc is the record.

## Gaps / catch-up

- G-606-mac-1: when a macOS test target / SwiftPM core
  package lands, its files must pass `audit` and the
  ratchet should run in CI; today there is no CI
  workflow in this repo (see G-605-mac-2).
- G-606-mac-2: Xcode compile + vector run on
  macosArm64/macosX64.
