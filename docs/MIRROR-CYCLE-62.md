# Mirror cycle 62 — macOS U-57 Render-others-as / avatar-complexity management (Dec 2, 2026)

Mirror target: **U-57 Render-others-as / avatar-complexity
management (design §14)** — CORE LANDED 2026-11-30 in
linkpoint-base remote main `484ee96d` (claim `4e4d1e9d`),
verified by the coordinator as an ancestor of remote base main
`f251ca87` (compare ahead 54, behind 0). Never mirrored before
— this is the first U-57 mirror. The core side is pinned against
base remote main `f251ca87` per file, not assumed: the blob SHAs
in `docs/U57-MACOS.md` are the remote files' at that ref,
fetched live via the GitHub API, and the vectors re-fetch them
every run.

## Result: LANDED — macOS shell side on Kaleaon/linkpoint-mac main

- Code: remote **`12d60fb4099c3d8a7226ba8c7e91031c6bc7ca36`**
  (local `f562b282ec7b5aa7734eb53ba80ac40bbc8b28bd`, tree
  `5c1c85b3b39da54c849e8035941ad26182057b4e` == remote,
  parent `4a8f9d6baf6a7fdf00b08e162db3b007719c86f7` re-read fresh
  immediately before pushing; remote tree verified ==
  local parent tree `215cf52ecc322b0ae9a56d00c2b5677c4ff1cd91`
  before pushing), message "Mirror cycle 62: U-57 Render-others-as (macOS shell)".
- This record (`docs/MIRROR-CYCLE-62.md`) is committed
  separately below, after the code push, with the landed shas
  filled in — the same two-commit pattern as cycles 44–45, 50,
  51, 52, 53, 54, 55, 56, 57, 58, 59, 60 and 61.
- Lock: Apple session 435 START 2026-12-02 04:50 CST is a gate
  re-verification of the cycle-61 close — verify-only, no repo
  tree writes; it does not touch mac-seed. Per the brief, the
  shared Apple STATE.md is NOT edited (the iOS leg owns the
  append this cycle — avoids the append race); this file is the
  record.
- The session-407 execution-risk flag is an iOS-tree matter —
  it does NOT block mac-seed landings; landed normally in the
  macOS repo. The iOS tree was not touched. Base-seed was not
  touched.
- Disk: 52 GB free at start, BELOW the 55 GB floor — no
  downloads, source-only (API + local reads).

## What landed (10 files)

- `Linkpoint/RenderMode.swift` (new) — the Swift mirror of the
  whole core U-57 decision surface: `MacRenderComplexityMode`
  (0/1/2), `MacVisualMuteSetting` (0/1/2), `MacRenderOthersMode`
  (all five — EVERYONE / IMPOSTERS / SILHOUETTES /
  SELF_AND_EXCEPTIONS / ONLY_SELF, pinned from the file),
  `MacJellyReason`, `MacRenderSettings` (all 19 fields, official
  defaults), `MacRenderDecisionInputs`, the pure functions
  (`macIsTooComplex`, `macIsTooSlow`, `macIsVisuallyMuted`,
  `macComputeTooSlow`, `macShouldImpostor`,
  `macUpdateImpostorRendering`, `macDecideRender`,
  `macJellyColor`, `macComputeUpdatePeriod`,
  `macShouldNotifyRegion`), `MacRenderExceptions` (parse /
  serialize in the core's exact `linkpoint-render-exceptions
  v1` format), the per-account `MacRenderSettingsStore`
  (`render-settings.json` + `render-exceptions.txt` under
  `~/Library/Application Support/Linkpoint/RenderMode/<account>/`),
  `MacRenderWarningBar` (the regular-avatar over-limit line, the
  "Not Everyone Is Rendered Fully" header, the region-notice
  line, the visibility-rank rule), and `MacRenderDrawAction`
  (the draw mapping, with `drawnByRendererYet` honest about
  what can draw). The shared `MacRenderDecision` type lives in
  `AnimeshSessionAdapter.swift` (cycle 2) and is reused, not
  redefined; the animesh warning line lives in
  `AnimeshSettings.swift` (`AnimeshWarningLine`) and is not
  duplicated here.
- `Linkpoint/RenderModeSessionAdapter.swift` (new) — attach /
  detach, `applySettings` (all 19 fields passed explicitly),
  `loadStoredExceptions`, `setAvatarSetting` /
  `clearAvatarSetting`, `renderExceptionsText`,
  `setAvatarRenderTime` (the ART-feed seam),
  `recomputeComplexity`, `renderDecisionFor`,
  `complexityFor`, `reportedComplexityFor`,
  `regionNoticeIfDue(now:)` + `acknowledgeRegionNotice(now:)`
  (the 300 s delay + change rule, shell-side), and the
  published read-outs (`currentSettings`, `regionReport`,
  `overLimitCount`). The FIRST XCODE BUILD banner pins every
  export spelling it touches.
- `Linkpoint/RenderModeView.swift` (new) — the RENDER MODE
  Settings pane (seventeenth): complexity mode picker, max
  complexity stepper (0 = disabled), non-impostors stepper
  (66 = unlimited), max render-time stepper, friends toggles,
  nearby exceptions + range, the five-mode Render-Others-As
  radio group, imposter / jelly toggles, the region report
  read-out + acknowledge button, reset to viewer defaults.
  Keyboard-first: Tab order, arrow-key steppers, Return commits
  a typed number, Escape closes the Settings window.
- `Linkpoint/LinkpointApp.swift` — the store + adapter at app
  level, the account following the login, the RENDER MODE pane.
- `Linkpoint/SessionView.swift` — the adapter + store passed in,
  the render-mode status line, and the adapter reset on Log Out.
- `Linkpoint.xcodeproj/project.pbxproj` — the three new files in
  Sources + group, next id pairs C1/C2, C3/C4, C5/C6 (after
  BB/BC, BD/BE, BF/C0).
- `docs/U57-MACOS.md` (new) — the parity spec: the core surface
  table with file:line pins + blob SHAs, the ARC formula
  constants, the decisions carried (D57.1–D57.10), the gaps
  carried (F57.1–F57.10), macOS parameters, FIRST XCODE BUILD
  pins, honest limits.
- `README.md` — the cycle-62 entry.
- `docs/MIRROR-CYCLE-62.md` — this cycle record (second commit).

## Verification

Vectors `hidden_files/cycle62-macos-u57-vectors.py`
(Apple goal) — **110 passed, 0 failed** (run before the push;
first run 109/1 — the one failure was a missing
`renderModeStore.setAccount(newValue)` in the login-follow
block, a real wiring gap: the pane's onAppear set the account
but the login-change path did not; fixed in LinkpointApp.swift,
re-run ALL PASS).
T0 core files live from remote base main `f251ca87` (blob SHAs
re-computed from the decoded bytes and compared with the
contents API); T1 the core-surface pins (enums, the 19
defaults, the decision priority, the jelly goldens, the v1
exceptions format, the 10% region rule, the ARC constants, the
cap loop, the session verbs, the 0x20 light param, the
TextureEntry flags); T2 the base U-57 test vectors
transliterated in Python against the Swift mirror semantics
(all 24 RenderModeTest tests + the Swift literal pins); T3
Swift source pins (model + adapter + view + app wiring +
session view); T4 scope (no iOS code, no base-seed writes, no
duplicated animesh line, diff is only this cycle's files (+ 4
pre-existing untracked records)); T5 Swift balance with the
proper mode-stack scanner over all Swift files; T6 pbxproj
(ids resolve, disk == project, the three new files in Sources +
group, next id pairs C1/C2, C3/C4, C5/C6); T7 spec + record +
README, diff is only this cycle's files; T8 OpenSim HTTP 404 =
grid listening (no new grid call in this chunk). No live leg —
no live `ViewerSession` in the shell yet; the mode reaches the
grid only after the session cycle lands. No Xcode compile here
— Apple proof pending.

## Traps held (from the brief + the landing record)

- **Five modes, pinned from the file.** The Catznip switch has
  exactly five modes (EVERYONE / IMPOSTERS / SILHOUETTES /
  SELF_AND_EXCEPTIONS / ONLY_SELF) — the fifth is not guessed;
  the vectors pin all five against the core enum.
- **Parse ≠ default, and settings ≠ exceptions.** The
  exceptions file is the core's format (round-trips through
  core parse/serialize); the settings file is shell-owned JSON
  (the core has no settings serialize format, D57.9). The two
  are never collapsed into one file or one format.
- **A per-avatar setting beats the mode switch (D57.1).** The
  mute list beats everything — a blocked avatar is never
  resurrected as an imposter. Pinned in `macDecideRender`, in
  the Python transliteration, and in the pane's help text.
- **ONLY_SELF exempts animeshes (D57.2).** The only-myself
  filter must exempt control avatars, per the U-58 interaction
  (`RenderAvatarFriendsOnly` does not affect in-world control
  avatars, nor self). Pinned in the decision, the transliteration,
  and the pane footnotes.
- **The ARC totals are the core's.** The shell never recomputes
  ARC — the gatherer owns the formula (body parts 200,
  particle `partMaxAge`, weighted-mesh ×1.2, +1000 surcharge).
  A shell-side ARC would drift the moment either changed.
- **No imposter or jelly drawn yet.** `drawnByRendererYet` is
  false for those two actions, and the world view must fall back
  to drawing the avatar normally — never to hiding it — while a
  decision it cannot draw yet is in force. The pane says so in
  its footer; the spec says so in its honest limits.
- **No ART feed yet.** `setAvatarRenderTime` is exposed, unwired;
  until the renderer feeds it, no avatar is ever slow. Not
  faked with a timer or a placeholder value.
- **No live AvatarRenderInfo leg.** The local OpenSim does not
  offer the cap, so the loop never starts there and the region
  report stays nil; live proof needs a real SL region.
- **The animesh adapter's stale pins are not this chunk's.**
  Its banner still cites ViewerSession.kt:4450-4453 for
  `renderDecisionFor`; the surface moved to :5293-5294 at
  `f251ca87`. Recorded in the spec, left for that adapter's next
  touch.
- **Caps.WANTED count moved.** `AvatarRenderInfo` was 27th at
  landing; U-63's `UpdateAgentLanguage` makes it 28th of 29 now.
  The spec and the vectors pin the current position, not the
  brief's stale number.
