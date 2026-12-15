# Mirror cycle 602 (macOS)

## Android primary source

Range `bb0fb41b..361d97d5` (17 commits, ahead 17 / behind 0) is
PR #683 "Raise minSdk to 29 and remove pre-Android 10
compatibility shims" (primary commit `bfda618e`, merge
`e05eae6a`) plus `361d97d5`, a spotless trailing-blank-line fix
in `SocialTest.kt`. The substantive change is an Android
deployment floor: `minSdk` 29, legacy shims deleted, no user
behaviour change on supported devices. Translating it by
raising this repo's `MACOSX_DEPLOYMENT_TARGET` (14.0) would
invent a product decision about dropping macOS versions, so
there is no behaviour to mirror. (`bb0fb41b` itself was already
mirrored in cycle 601, mac `0f3acf86`; no duplicate.)

## Mirrored instead: Android PR #776 ratchet

Per the cycle brief, this leg lands the owed #776
source-scraping ratchet (merge `e8f0f2a6`) in macOS parameters:

- `tools/ci/check_source_scraping_tests.py` — scans **every**
  `.swift` file in the repo. This repo has no separate test
  target (TestVectors live in the app target under
  `Linkpoint/`), so Android's `app/src/test`-only scope would
  be a hole here. A scraper is a file that both reads from disk
  (`String`/`Data`/`NSString` `contentsOf`, `FileHandle`,
  `FileManager.contents(atPath:)`) and references `.swift`
  source. In-memory seam policies receiving source strings as
  parameters are not scrapers.
- `tools/ci/source_scraping_test_allowlist.txt` — baseline is
  zero scrapers, zero entries (verified against the remote
  head at landing; see below).
- `Linkpoint/MacSourceScrapingRatchet602.swift` + TestVectors —
  the ceiling contract as a pure policy.

## Defects in the Android original, not copied

1. **Regenerate-to-green**: Android's `--write-allowlist`
   rewrites the allowlist from the current tree, so any new
   scraper becomes green by construction. The mac checker has
   no regenerate mode; the flag is rejected as unknown.
2. **Upward re-baseline**: with `--previous-allowlist <path>`
   (merge-base copy), a new entry or a raised ceiling fails
   even when the actual count matches the raised ceiling.
3. **App-test / readText-only holes**: repo-wide `.swift`
   scope and all Foundation read APIs, not one test directory
   and two Kotlin calls.
4. **Ceilings never auto-lower**: actual below ceiling is an
   error demanding the ceiling drop to actual in the same
   change; actual zero / file gone is a stale entry that must
   be removed. Ceilings carry no slack.

## Verification

Python replica of the checker contract (synthetic fixtures:
clean, unlisted, exact, over, slack, stale, new-entry,
raised-ceiling, lowered-exact, `--write-allowlist` rejected)
plus `swift_balance` on both new Swift files, and a scan of
the remote head's Swift files confirming the zero baseline.
UNVERIFIED-ON-APPLE: no Xcode on this VM; wiring the checker
into CI / an Xcode scheme pre-action is a follow-up
(G-602-mac-1), as is the Xcode build itself (G-602-mac-2).
