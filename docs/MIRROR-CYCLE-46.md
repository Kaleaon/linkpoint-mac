# Mirror cycle 46 — macOS leg: E-5 glow/bloom landing verification + correction

## What this cycle did

Read-only verification of the cycle-45 macOS E-5 landing, plus ONE
correction commit — a real defect was found in the landed piece.

## Verification of the cycle-45 landing (remote 67c42a239)

- Remote head re-read fresh via `gh_head.py`: still
  `67c42a23969e8e7116514c5eb6353761ed4f45c8` ("Mirror cycle 45:
  record (macOS E-5 glow/bloom)"). Local HEAD `dd6902a`, tree
  `0938ef83` == remote tree `0938ef83` (independent `gh_commit.py`
  readback: parent `74b674de`, tree `0938ef83`, one file
  `docs/MIRROR-CYCLE-45.md` +129). Parent chain intact, nothing
  reverted.
- The 8 files: 7 in code commit `dee6e8e` (`Glow.swift`,
  `GlowSessionAdapter.swift`, `GlowSettings.swift`,
  `LinkpointApp.swift`, pbxproj, README, `docs/GLOW-BLOOM-MACOS.md`)
  + the record `docs/MIRROR-CYCLE-45.md` in `dd6902a`. All present
  on the remote at the verified tree.
- Diff review vs design §6 + trunk `Glow.kt` (read-only — the
  Android tree is the loop's, untouched): all twelve
  `RenderGlow*` defaults match field-for-field; every resolver
  matches the trunk (`macGlowBufferResolution` 512-clamp,
  `macGlowBlurPassCount` iterations×2, `macGlowBlurDelta` 1024-clamp
  halved when pow<9, extract luminance/warmth/alpha, `resolveGlowBloom`
  → 0.325/512/4/threshold/ADD); traps avoided (no custom chain,
  minLuminance inert at 9999, TE glow not a PBR emissive term, no
  width knob, no noise path); the honest mismatch (Filament blooms
  any pixel over 1.0 vs the viewer glow-alpha-only) recorded in the
  code, the pane footer, and the spec. NO divergence found.
- pbxproj: ids …86/87/88 present in all four sections
  (PBXBuildFile, PBXFileReference, group children, Sources phase).
- `LinkpointApp.swift`: app-level glow store + fourteenth Settings
  tab; the `onChange` body is intentionally empty until the session
  cycle wires the adapter — honestly documented, the LOD precedent.
- Vectors re-run: `cycle45-macos-glow-vectors.py` **109/109** before
  the fix, **112/112** after (T12 added — see below).
- OpenSim: HTTP 404 on http://127.0.0.1:9000/ (grid listening).

## REAL DEFECT FOUND — and fixed (F46.1)

`Glow.swift` could not compile. It calls `.clamped(to:)` at five
sites — Float: `settings.strength.clamped(to: 0...1)` and the
smoothstep `t.clamped(to: 0...1)`; Int:
`resolutionPow.clamped(to: 0...30)` (twice) and the levels
`.clamped(to: 3...12)` — but NO visible definition exists: the
tree's only `clamped(to:)` helpers are `private extension`s (Float
in `PunctualLight.swift`, Double in `WaterGlint.swift`), both
file-scoped and invisible to `Glow.swift`, and there is NO Int
version anywhere in the repo (verified by a whole-tree grep).
Swift's stdlib has no `clamped(to:)`. The first Xcode build would
have failed on `Glow.swift`. Why it slipped through: the vectors
transliterate the formulas in Python and the balance scanner only
counts delimiters — neither can catch a missing Swift symbol.

**Fix (commit `0423e42` local → remote `ed5cd153122b12ed87f0bca03154db82f15884a2`):** file-local `private extension
Float` + `private extension Int` `clamped(to:)` appended to
`Glow.swift` (24 lines), following the tree's own per-file
private-extension pattern. No other file touched, no behaviour
change — the resolvers' formulas are unchanged, only now
compilable. Vectors re-run after the fix: **112/112**, including
new T12 (three checks guarding the fix: both extensions present,
all five call sites covered).

## Found, OUT OF SCOPE — not fixed here (F46.2)

`SunShadow.swift:289` has the SAME latent defect: it calls
`.clamped(to: 0...1)` on a Double with no `clamped(to:)`
definition in that file (whole-tree audit: Glow 5 calls now
covered, PunctualLight 6 covered, WaterGlint 7 covered,
SunShadow 1 UNCOVERED). That file is the E-7 piece (cycle 40),
not the E-5 landing — this cycle does not fold in another chunk.
Flagged for the E-7 / first-Xcode-build follow-up: the same
file-local private-extension fix applies there.

## Lock / push notes

- Shared Apple STATE.md: session 407 COMPLETE ~20:41 CST — no
  Apple loop session in flight at start; lock clear. The shared
  STATE.md was NOT edited by this leg (per the brief — avoids an
  append race with the iOS leg); this record is the cycle's macOS
  account.
- Base-seed untouched (U-67 in flight; flag-blocked — no
  WORK-QUEUE claim made).
- Disk 52 GB at start and end (BELOW the 55 GB floor; source-only,
  no downloads). Apple-side UNVERIFIED-ON-APPLE (no Xcode here —
  O-GLOW-1/2/3 are first-Xcode-build pins).
- The three pre-existing untracked docs (`MIRROR-CYCLE-38.md`,
  `MIRROR-CYCLE-40.md`, `MIRROR-CYCLE-41.md`) left alone.
- Push: PAT + Git Database API route (`push_chain_generic.py`,
  bare repo name `linkpoint-mac`); remote head re-read fresh
  immediately before pushing (still `67c42a239`, parent tree
  `0938ef83` == remote head tree — no push race); fix commit
  recreated as remote `ed5cd153`, parent `67c42a23`, tree
  `224d8e12` == local tree, exactly one file (`Glow.swift` +24),
  verified by independent `gh_commit.py` readback. The record
  commit (this file) is pushed the same way, chained on
  `ed5cd153`.

## Next macOS chunk

The session cycle's feed wiring (`glowOn` from the live
`ViewerSession`'s settings + the store push into the adapter's
`settings` once a session exists), then the world view's Filament
Metal bloom application (O-GLOW-2/3) when the world view lands.
F46.2 (SunShadow clamped) rides with the first-Xcode-build work.
