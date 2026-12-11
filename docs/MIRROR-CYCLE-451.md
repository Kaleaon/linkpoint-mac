# Mirror cycle 451 (macOS) — canonical MCP audit password redaction

## Realignment follow-up (supersedes the *** alignment below)

Android landed `ffc5db73` harmonizing MCP audit redaction to
`password=[REDACTED]` — the house form already used by the
macOS auto-bug-reporter / diagnostics redactors
(`key=[REDACTED]`, `Bearer [REDACTED]`). That supersedes this
cycle's just-landed `***` alignment (macOS `441f514a` + record
`01d9fcf8`, the prior mac head). macOS now emits exactly
`[REDACTED]` for password/token keys in
`MacMcpPolicy445.summarizeArguments`, with exact-form vectors:
`password=[REDACTED], action=login`,
`bearerToken=[REDACTED]`, and (449 vectors)
`action=login_credentials, password=[REDACTED]`; the secret
and the old `<redacted>` / `***` markers never appear.

Root cause of the original mismatch confusion: a display
artifact — tool-output redaction rewrites the literal
`password=***` as `password=<redacted>` in displayed text,
while the file bytes are `***` (byte-verified this cycle:
line 199 of MacMcpCorePolicyTestVectors.swift held
`password=` + 0x2A 0x2A 0x2A). Readings taken from displayed
output therefore appeared to show an `<redacted>` assertion
matching no shipped code. The `[REDACTED]` house form is
immune to that artifact and matches Android ffc5db73.

The section below is the original cycle-451 record, retained
for provenance; its `***`-canonical conclusion and G-451-1
are superseded by the realignment above.

---

Target: resolve the cycle-449 G-449-3 mismatch. Cycle 449
followed the Android sub-chunk E test assertion; this cycle
aligns macOS to the form consistent with shipped audit logs.

## Canonical evidence (PAT route, extracted this cycle)

- Android shipped code, at both the E commit
  `5959400e1f409846bf418f3b11eb1c38b9743f84` and current
  main `c5f6d57bc7794e069a1eb58ea63ac13fbbfa57db` (same blob
  `4c437488af89e98a69d81c10f4e476225fdd103e`):
  `core/src/main/kotlin/app/linkpoint/core/mcp/McpPolicyController.kt`
  `summarizeArguments`, line 334 comment "Redact password
  fields from audit logs", line 336 emits exactly `***`
  for keys containing `password` or `token`.
- Android E test, same blob at both refs
  (`40270fa8893b8b24df3ba5143d2122e85b515f5e`):
  `core/src/test/kotlin/app/linkpoint/core/McpServerAndPolicyTest.kt`
  line 436 asserts the summary contains
  `password=<redacted>` — which the shipped code never
  emits, so that assertion would fail as written. It is
  unchanged at current Android main; fixing it is the
  Android loop's call, not a macOS mirror change.
- Canonical form is therefore `***`: it is what shipped
  audit logs contain, and log consumers / grep patterns
  must match it. (`<redacted>` elsewhere, e.g. diagnostics
  URL-parameter redaction and the macOS MCP security
  banner copy, is a different surface and is untouched.)

## Landed (macOS only, Kaleaon/linkpoint-mac)

- `MacMcpCorePolicy.swift` (`MacMcpPolicy445.summarizeArguments`):
  redaction marker reverted from `<redacted>` (cycle 449)
  to `***`, comment now records the canonical evidence.
- `MacMcpCorePolicyTestVectors.swift`: explicit exact-form
  vectors — summary equals `password=***, action=login`,
  does not contain `<redacted>`, and
  `bearerToken=***` exact equality.
- `MacMirrorTestPolicy449TestVectors.swift`: explicit
  exact-form vector — summary equals
  `action=login_credentials, password=***`, does not
  contain `<redacted>`, secret never present.
- No new Swift file, so no pbxproj change; IDs stay
  unique and the next fresh suffix remains ...195
  (per cycle 450). No iOS shell code copied; this is a
  pure policy decision expressed in the macOS shell
  (menu/window MCP surface unchanged).

## Verification

- swift_balance via the Apple goal's fixed vectors.py
  (import form) on the three touched Swift files.
- Python mirror of summarizeArguments: exact strings
  above, secret absent, `<redacted>` absent.
- Apple proof pending — no Xcode compile on this VM;
  vectors pinned, not executed. UNVERIFIED-ON-APPLE.

## Catch-up

- G-451-1: CLOSED by Android `ffc5db73` — shipped code +
  test harmonized to the `[REDACTED]` house form; macOS
  realigned in the follow-up above.
- G-451-2: Xcode/device proof, XCTest target for vectors
  (carried from G-449-2 / G-450-1).

Remote: 441f514af6c6912b3f208568688dbdc92397cfa3, tree
094a88b23b8e4831879181c1f5871b69ab9515fc (verified equal
local/remote, parent 18e1310639c5d6c69fd8707316c913735217dd1a).

Realignment remote: ee629c714bbdfee80088a0a350b299fa302ee049,
tree 5b22843986dcf97a1b02a719738f54d6bc55baf5 (verified equal
local/remote, parent 01d9fcf88875fbb33dca23cb3e895c2ed125667e;
Android source ffc5db73fb9de2f0436be61c6483b0cb0ddedc07).
swift_balance ([],0) x3 via vectors.py import form; Python
mirror PASS. Apple proof pending — UNVERIFIED-ON-APPLE.
