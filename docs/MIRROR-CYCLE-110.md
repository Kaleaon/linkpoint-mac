# Mirror cycle 110 — macOS — TPV 3-gap fix (ToS gate, disclosure, real build version)

Cycle 110, 2026-12-03 ~13:20 CST. Target: Android `41e8d244`
(parent `e32ae6d3`, commit `7b35d2b`) + follow-up `7d63ca88`
(full sha `7d63ca8866496bdad2d3310f23c0bf5748b45fd0`,
`Login.kt` only) — "fix(tpv): real build version at login,
in-app ToS acceptance, not-Linden-Lab disclosure". TPV
Directory application filed Dec 3, 2026, 12:09 CST as
secondlife/third-party-viewers#29. The fix is 7 files
+149/−11, read in full from the GitHub API by the macOS leg
itself — never briefed from a summary alone; refs in
`~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/c110-ref-android/`
(commit JSONs + all 7 changed files at `41e8d244`, plus
`Login.kt` at `7d63ca88` — all 8 blob SHAs recomputed and
matching the API-reported tree entries). The Android leg's
parity spec (`MIRROR-C110-ANDROID-SPEC.md` in the new-version
goal's `hidden_files/`) was read and its rules followed.
RESTRICTION (s287): PR #6's merge `9d206282` was NOT fetched,
checked out, read, or mirrored in any form. This cycle does
NOT touch base-seed (U-67 in flight there; Session 2 flag
stands) and makes NO WORK-QUEUE claim. It does NOT fold in
anything else from the Android tree — the TPV fix only.

## Lock

Shared Apple STATE.md last marker session 533 (gate
re-verification, verify-only, complete ~13:15 CST) — the lock
does not apply; this cycle proceeds and does NOT edit the
shared Apple STATE.md (the iOS leg owns it this cycle, per
precedent — avoids an append race). Remote mac head re-read
fresh at cycle start via the fixed-name `heads.py`:
`176e8040`, tree `2822468c` (the cycle-109 record).

## Sync (verified before writing anything)

Local mac-seed HEAD was `4c0d1c0` ("Mirror cycle 109: fill
record commit sha"), whose tree is `2822468c` — identical to
the remote head tree, verified by local `git rev-parse`
against the fresh API readback. Working tree was clean
except the known untracked `docs/MIRROR-CYCLE-*.md` files
(cycle 38/40/41/49/65/68/79 — pre-existing, untouched).
Disk 53 GB at start (below the 55 GB floor; source-only, no
downloads; already reported once — do not re-report).

## Stranded record (NOT touched this cycle)

The cycle-88 record commit `c40ef47` (parent `8927ad6`, tree
`142c8661`) is local only, preserved on branch
`stranded-c88-record`; its push was BLOCKED by a security
check (exact wording unrecovered), recovery conditional on
Joe's go-ahead (still pending). This cycle does NOT push
`c40ef47`, does NOT self-approve it, and does NOT re-report
it as a new blocker.

## What landed

Code commit `fe9e2b8cd2c5f743f48b753c9d7f5b4e272b858c`
(parent `176e8040a2620656d5e51b00eb4fd9c194bdc33c`, tree
`4bbf6b946d1d590a7e0ab6ba51a868c823de6efc`, 8 files +490/−6),
pushed via the PAT + Git Database API route
(`api_push_linkpoint_mac.py` + `patch_ref_linkpoint_mac.py`,
full 40-char SHAs); remote head re-read immediately before
the push (`176e8040`, unchanged since the cycle-109 close),
remote tree verified == local tree after, ref PATCH 200,
remote-head readback confirms `fe9e2b8c` with parent
`176e8040` and tree `4bbf6b94`. Full parity spec in
`docs/TPV-MACOS.md` (D110-1…D110-4, O110.1–O110.5).

1. **ToS acceptance gate, per grid (D110-2) — LANDED.**
   `MacTosAcceptanceStore` (`Linkpoint/MacTosAcceptance.swift`,
   pbxproj `...112`): one JSON file,
   `~/Library/Application Support/Linkpoint/TosAcceptance.json`,
   grid key → ISO-8601 acceptance timestamp; absence means
   "not accepted". Built-ins keyed by their key; custom grids
   get a distinct URL-derived key (`custom-<sanitized-login-url>`,
   the Android `customGridKey` rule translated). Blank key
   reads false, never writes; corrupt file reads as nothing
   accepted. The gate is INLINE in the login form
   (`LoginView.swift`): the grid's ToS link (Agni/Aditi →
   `https://lindenlab.com/legal/second-life-terms-and-conditions`,
   `LinkpointGrid.termsUrl`; other grids get the
   read-it-on-the-grid's-website notice) + a `MacCheckboxRow`
   ("I agree to the Terms of Service of the grid I'm logging
   into"), in Tab order after the password, before Log In.
   Deliberate choice against the brief's sheet-or-pane
   options: a sheet hides the precondition behind a click and
   a Settings pane is unreachable pre-login (see
   `MacTosAcceptance.swift` header). Blocking is twice: Log In
   disabled until accepted (`LoginViewModel.canLogIn` gains
   `&& tosAccepted`) AND the service refuses with
   `.termsRequired` before any RPC (`LinkpointBaseLoginService`
   guard). The checkbox state re-seeds on every grid change.
   Un-checking clears the acceptance and re-blocks (V7).
2. **Not-Linden-Lab disclosure (D110-3) — LANDED, verbatim.**
   "Linkpoint is an open-source third-party viewer. It is not
   made by, affiliated with, or endorsed by Linden Lab. Second
   Life is a trademark of Linden Lab." — on the login window
   below Log In and in the new Settings About pane (25th tab,
   after Updates: `MacAboutSettingsView.swift`, pbxproj
   `...113`), beside the version line and a per-grid ToS
   acceptance read-out. The README's shorter paraphrase was
   NOT substituted (F110-1: the macOS README still carries no
   disclosure line — a docs-pass follow-up).
3. **Real build version (D110-1) — SHELL HALF LANDED, WIRE
   BLOCKED ON BASE.** `MacLoginParameters.viewerVersion`
   reads the bundle marketing version (`CFBundleShortVersion-
   String`, fallback `"2.0.0"` = base `ViewerIdentity.VERSION`),
   exposed on the service contract and carried by the service
   — ready to wire into `LoginRequest` when base lands the
   field. The wire TODAY still carries the constant: base-seed
   `9ab9dd4` has no `viewerVersion` / `tosAccepted` /
   `criticalRead` on `LoginRequest` (`Login.kt:33-56`), no
   `termsUrl` on `Grid` (`Login.kt:11`), and `buildParams`
   (`Login.kt:201-217`) hardcodes `version`, `viewer_digest`,
   `agree_to_tos = true`, `read_critical = true`. This cycle
   does NOT claim the wire carries the real build (BF-110-1 /
   O110.1). No workaround in the shell.
4. **REASONS null-check audit (D110-4) — AUDITED, NOT PRESENT.**
   No equivalent lookup exists on macOS: `mapFailure` is a
   `switch` on `failure.code` with a `.unknown` default; no
   dictionary is consulted. Base-seed `describeFailure`
   (`Login.kt:224-235`) still has the old safe form. No fix
   owed; the trap is recorded in `docs/TPV-MACOS.md` so a
   future critical-branch port does not reintroduce it.
   Critical-message surfacing (grid text verbatim) was already
   present (`mapFailure` → `.criticalMessage(gridMessage)`).
   No `criticalMessageSeenGridKey` state was added — base
   hardcodes `read_critical` today, so it would be write-only;
   add it with the Android pattern when the base field lands.

## Verification

- Fixed vectors file `cycle74-macos-vectors.py` extended in
  place with Part AC (cycle 110) — no per-cycle vectors file
  created. Run standalone (the exact Part AC code, through a
  throwaway harness supplying the file's own shared helpers
  — the full file still cannot run end-to-end, F109-8):
  **AC checks passed, 0 failed** (Part AC adds checks: trunk
  pins incl. both commit JSONs + all 8 blob SHAs + the
  Android spec rules, the Python mirror of the ToS store
  contract (per-grid isolation, persistence, blank-key,
  corrupt-file, custom-key slug), the Swift pins (gate,
  disclosure verbatim, version accessor, service guard),
  the pbxproj 112/113 claim, balance, and the OpenSim leg).
  Note: Part AB's AB5c ("no id ...112 claimed yet") is stale
  by design now that this cycle claims ...112 — Part AC's
  AC5c supersedes it (no ...114 yet).
- Balance: the 7 touched Swift files are
  brace/paren/bracket-balanced by the strip-comments-and-
  strings scanner (AC4).
- pbxproj: both new files in all four spots (ids `...112`,
  `...113`); Sources count == Swift files on disk (178); ids
  unique.
- Local OpenSim probe: HTTP 404 = grid listening
  (http://127.0.0.1:9000/).
- No Xcode compile here — Apple proof pending (O85-1). No
  live login leg from this code (no live ViewerSession in the
  shell yet; the login CONTRACT was proved live in cycle 1 —
  not re-claimed; a real Agni/Aditi login is Joe-gated).
- Disk 53 GB at start and end (below the 55 GB floor;
  source-only, no downloads; already reported once — do
  not re-report).

## Push

- Code: remote `fe9e2b8cd2c5f743f48b753c9d7f5b4e272b858c`
  (parent `176e8040a2620656d5e51b00eb4fd9c194bdc33c`, tree
  `4bbf6b946d1d590a7e0ab6ba51a868c823de6efc` — verified by
  remote readback after the ref PATCH).
- Record: this commit (docs/MIRROR-CYCLE-110.md +
  docs/TPV-MACOS.md + README cycle-110 sentence) — sha filled
  below after its push.
- Record commit sha: a7cbb2cb398ad554470aa60bb9b091cc4a5b3ce3

## Still open

- O110.1 (base follow-up, BF-110-1): base lands
  `LoginRequest.viewerVersion` + `tosAccepted` +
  `criticalRead` + `Grid.termsUrl`; then the shell wires
  them (+ the `criticalMessageSeenGridKey` state) into
  `LoginRequest` in `LinkpointBaseLoginService.login` only.
  Until then the wire carries the constant version and the
  hardcoded flags — the shell halves are ready, the wire is
  not.
- O110.2 (first Xcode build): the new files compile, the
  About tab appears, the ToS checkbox blocks/enables Log In
  per grid, the disclosure renders on the login window.
- O110.3 (live session attach + real grid login, Joe-gated).
- O110.4 (README disclosure, F110-1): add the verbatim
  in-app string in the repo docs pass.
- O110.5 (ToS versioning, known gap): store the accepted ToS
  version/URL and re-prompt on change — follow-up; the
  timestamp is already stored.
- Cycle-88 record `c40ef47` still stranded locally (Joe's
  go-ahead pending). XR step-2 / `6fbb043` still unlanded
  (loop's). U-67 IN PROGRESS; U-68 claim once U-67 lands.
  F383.2 base half; first Xcode build, Simulator/device
  login, renderer remainder (Filament world view replacing
  ConnectedView); O-SD-1/O-SD-2; O-MS-1/O-MS-2; Vercel
  ingest function deploy (bug-reporting delivery).
