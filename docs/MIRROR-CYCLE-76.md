# Mirror cycle 76 — macOS leg: self-update (GitHub-release update popup)

## Target

Linkpoint-Android remote main `93fcd098`
(full `93fcd09888888f606d29c0dcd32197221a9848db`,
2026-12-02T20:42:45Z = 14:42:45 CST; parent `ccfab4bf`,
tree `c6e3c276cbbeee8713cc7a530b5d7647315e6adf` —
"feat: self-update — GitHub-release update popup with
download + installer hand-off"). All fifteen focal blob
SHAs re-fetched from the committed remote and
SHA-verified by recomputation (see R2).

Remote heads at leg start (~15:05 CST Dec 2, 2026):
base `f251ca87` (U-67 still in flight, NOT landed),
Android `93fcd098` (the target; live head has since
moved to `9bceeccf` — see F76.1), pc `656e1f23`,
Apple `0e5a297a`, mac `b43f0b9a` (cycle-75 record —
LANDED, local HEAD `0b70327`, tree
`c6a50c440c8d48ab8bc6dd7b286007daa1e3ac5c` == remote
tree), linux `c752cd97`.

Lock: shared Apple STATE.md session 459 carries a
completion line (~11:40 CST) — the lock did not apply.
The mac-seed tree holds no in-flight leg work (only
the six pre-existing untracked cycle docs). Per the
brief, this leg does NOT edit the shared Apple STATE.md
(append race with the parallel iOS leg) — this file is
the cycle record. Disk: 54 GB free at leg start (BELOW
the 55 GB floor; source-only, no downloads; already
reported once — do not re-report).

## Scope guard (enforced)

`93fcd098`'s diff is a pure new feature (15 files, all
additions — no modifications to existing logic). Mirrored
ONLY the self-update surface: release-JSON parsing +
run comparison + asset pick + availability, the
checker (fetch + verified download), the controller
state machine, the installer hand-off, the gate popup +
Settings row, and the App wiring. NOT mirrored: PR #5
(group chat, `0637ec86`), PR #7 (map/radar/logo a11y,
`ccfab4bf`), stream reliability (`4917ec97`), PR #1
(`5d46e3ea`), PR #2 (`da320b7f`) — later cycles'
targets, per the brief. The Android-only hunks
(`REQUEST_INSTALL_PACKAGES`, `file_paths.xml`, OkHttp /
org.json, the README / AUTO-PUBLISH paragraph) have no
macOS form — inventoried in `docs/UPDATE-MACOS.md`.
Base `core/update` package: none exists, and U-67 is
still in flight — base-seed is read-only this cycle; a
shared release-JSON parser in `commonMain` is a base
follow-up, not this leg.

## What landed

### 1. Release model — `Linkpoint/MacUpdateInfo.swift` (new)

Trunk `UpdateInfo.kt` (blob
`4f64b67974dea89a70aae5532615978130de8b33`):

- `MacReleaseAsset` / `MacReleaseInfo` — the subset of
  a GitHub release the updater needs (tag, name, run,
  installable asset; size -1 when absent; digest
  `sha256:<hex>` lowercased).
- `macRunFromVersion` — the trunk's `runFromVersion`,
  unchanged (`v1.0.15` -> 15; nil on malformed).
- `macInstalledRun` — the macOS version rule (D76.3):
  last dotted component when the version name carries
  a run (`1.0.<run>`, >= 2 dots), else build − 1000
  when the build is >= 1000, else 0. Installed `1.0` /
  build `1` is run 0, so every published macOS release
  counts as newer.
- `macSelectInstallableAsset` — first `.dmg`
  (case-insensitive), else first `.pkg`, else nil
  (D76.1 — the trunk's `selectApkAsset` shape with the
  macOS asset types).
- `macIsUpdateAvailable` — verbatim: run strictly
  newer AND installable asset AND tag != skipped tag.
- `macParseReleaseJson` — JSONSerialization in place
  of org.json; nil on any malformed input, never a crash.

### 2. Network — `Linkpoint/MacUpdateChecker.swift` (new)

Trunk `UpdateChecker.kt` (blob
`902a4171345dad223226ffa7d073eb78fa3a86cc`):

- `fetchLatest()` — URLSession GET on the
  per-platform latest URL (`Kaleaon/linkpoint-mac`,
  D76.2); nil on non-2xx / bad body / any throw.
- `download(asset:to:onProgress:)` — delegate-based
  `URLSessionDownloadTask` (progress via
  `didWriteData`); verifies size + SHA-256 over the
  temp file in 64 KiB chunks, then moves the verified
  file into place; any mismatch deletes temp +
  partial (D76.10). A streaming `URLSession.bytes`
  loop was NOT used (one byte per async hop — the
  wrong cost for a ~50 MB disk image).

### 3. Controller — `Linkpoint/MacUpdateController.swift` (new)

Trunk `UpdateController.kt` (blob
`08085c57e3a2549ff1f97fa07224e7436961bf57`):

- `@MainActor ObservableObject` with `@Published
  state` (StateFlow -> @Published). States: Idle /
  Checking / UpToDate / Available / Downloading /
  DownloadedAwaitingInstall / Failed. The trunk's
  `NeedsInstallPermission` has NO macOS equivalent —
  its place is `downloadedAwaitingInstall` (D76.4):
  the verified `.dmg` / `.pkg` waits for the user to
  open it; the hand-off is NEVER automatic.
- `checkAuto` — once per launch (`didRunAutoCheck` —
  the macOS `LaunchedEffect(Unit)`), 6 h throttle
  stamped before the fetch, fully silent.
- `checkManual` — ignores throttle + skip, reports
  UpToDate or a plain-language failure.
- `downloadAndInstall` / `skip` / `dismiss` /
  `retry` / `openInstaller` / `revealDownloadInFinder`
  — the trunk's verbs in macOS form.
- `MacUpdatePrefs` — `updateSkippedTag` /
  `updateLastCheckMs` as UserDefaults keys
  `linkpoint.update.skippedTag` /
  `linkpoint.update.lastCheckMs` (LOD precedent).

### 4. Installer hand-off — `Linkpoint/MacUpdateInstaller.swift` (new)

Trunk `UpdateInstaller.kt` (blob
`065dcfb561631e3dae6b15efd884af4461f41a25`):

- `launchInstaller` — `NSWorkspace.open` of the
  downloaded `.dmg` / `.pkg`; `revealInFinder` —
  `activateFileViewerSelecting`.
- Downloads land in the container's
  `Library/Caches/Linkpoint/updates/` (D76.6 — no new
  entitlement). Entitlements: NO change (D76.7).
- No Sparkle integration invented (D76.5 — not decided).

### 5. Gate + Settings pane — `Linkpoint/MacUpdateGateView.swift` (new)

Trunk `UpdateGate.kt` (blob
`9c8aa89814ab06b0185ac14ec0054987f7f8ba37`):

- `MacUpdateGateModifier` — stacked `.alert`
  modifiers on the main window (Available: Update now
  / Skip this version / Later; Downloading:
  non-dismissible, disabled Please wait; Downloaded:
  Open Installer / Show in Finder / Later; Failed:
  Retry / Dismiss). D76.9: the Downloading alert's
  percent is a snapshot — the live percent lives in
  the Settings pane.
- `MacUpdateSettingsView` — the UPDATES tab: version
  line (`Version 1.0 (build 1)`), Check for Updates
  button (ignores throttle + skip), inline status line.

### 6. App wiring — `Linkpoint/LinkpointApp.swift` (modified)

- App-level `@StateObject updateController`
  (`ViewerHost.updates` in macOS form).
- `.task { updateController.checkAuto() }` in the
  launch task.
- `.modifier(MacUpdateGateModifier(controller:))`
  on the main window (`UpdateGate(host)` in macOS form).
- UPDATES tab after the Media tab in the Settings
  window (`UpdateSettingsRow(host)` in macOS form).

### 7. Docs

- `docs/UPDATE-MACOS.md` (new) — surface table,
  decisions D76.1–D76.10, state machine, entitlements,
  inventory, open items O76.1–O76.5.
- `docs/MIRROR-CYCLE-76.md` (this file).

pbxproj ids claimed this leg: build files + file refs
`...E8` (MacUpdateInfo.swift), `...E9`
(MacUpdateChecker.swift), `...EA`
(MacUpdateController.swift), `...EB`
(MacUpdateInstaller.swift), `...EC`
(MacUpdateGateView.swift). Live max before the leg:
build file + file ref `...E7`, plist ref `...E4`.
Tree: 140 → 145 Swift files.

## Shas

- Code commit: `17076b91f705008e8dd18732a2a34165b770f16d`
  (remote), local
  `85cd0eba00c68e6634c2fc20b2d69c00edae95de`, tree
  `d49be03e2b6ffb3bcd7eb31b796939b9d004da63`, parent =
  remote head `b43f0b9aaf781ec831e52b1ffe3b2a89df7b2f18`
  re-read fresh immediately before pushing; remote head
  tree `c6a50c440c8d48ab8bc6dd7b286007daa1e3ac5c` == local
  parent tree.
- Record commit (fill landed counts): this commit, on main
  directly after `17076b91f705008e8dd18732a2a34165b770f16d`.

## Trunk blobs (all fifteen, from committed remote `93fcd098`)

- `902a4171345dad223226ffa7d073eb78fa3a86cc` UpdateChecker.kt
- `08085c57e3a2549ff1f97fa07224e7436961bf57` UpdateController.kt
- `9c8aa89814ab06b0185ac14ec0054987f7f8ba37` UpdateGate.kt
- `4f64b67974dea89a70aae5532615978130de8b33` UpdateInfo.kt
- `065dcfb561631e3dae6b15efd884af4461f41a25` UpdateInstaller.kt
- `8c882d90b676ccfa6300b721bda302570500a744` UpdateInfoTest.kt
- `748f276357721d6068374d1242a1b3d5716e4923` Prefs.kt (update hunks only)
- `bb0a001491ae3cef5af06a18234a84ca1a402696` ViewerHost.kt (update hunk only)
- `ddfd3e3a4d9bfc0c7bd44a05c80f3f017171bb9e` MoreScreens.kt (update hunk only)
- `f8362427e7bc0fd220d5c2d9f818f850d863783c` Root.kt (update hunk only)
- `bf0fb06343971c6c7e818e439d024620ab9b3c39` AndroidManifest.xml (update hunk only)
- `858d2165713369be8df3b680690a0ee0bbd56312` file_paths.xml (update hunk only)
- `919ef294821a7e554efb47c2e2336ace6090fa4a` build.gradle.kts (update hunk only)
- `aaa52839a252cee3c9c6377ebcbff6dc34e43cc1` libs.versions.toml (update hunk only)
- `da1298668ce601f33c43847ff0c179b19b693075` README.md (update hunk only)

## Verification

- Vectors `hidden_files/cycle74-macos-vectors.py`
  (contents rewritten for cycle 76 — the file name is
  reused, no new script file: the fixed `vectors.py`
  currently holds iOS cycle-73 content and the parallel
  iOS leg may use it; clobbering it would race. Flagged
  for the coordinator to resolve the shared-vectors.py
  question): plain **131 passed, 0 failed, 4 pending**
  (the 4 pends are the --landed checks); `--landed`:
  re-run after the record push — the authoritative
  counts are in the coordinator's report + the daily log.
- R1: Python mirrors of the Swift update semantics
  (run parse / installed-run / asset pick /
  availability matrix / release-JSON parse incl.
  malformed-payload → null, skip-tag superseded by a
  newer tag, local-build run 0; download fraction /
  percent; verify-download goldens) + pins on the Swift
  logic.
- R2: all fifteen trunk blob SHAs from committed remote
  `93fcd098` (6 new + 9 modified, update hunks pinned);
  live-head ancestry check (F76.1).
- R3: balance scanner over all 145 Swift files.
- R4: pbxproj/tree/git status.
- R5: OpenSim HTTP 404.
- R6: remote tree holds the landed files.
- No Xcode compile — Apple proof pending.
- No live update leg — vectors only.

## Findings

- F76.1 Trunk moved past the anchor mid-leg: live
  Android head is now `9bceeccf` (2026-12-02T21:00:27Z,
  a merge commit, 8 ahead of `93fcd098`). Ancestry
  verified via compare (`merge_base` == `93fcd098`,
  `behind_by` 0) — the anchor stands as this cycle's
  target; the 8 ahead commits are later work, not this
  cycle's.
- F76.2 The "2.0.0." trap (real, caught before
  writing): Swift's default `split(separator:)` drops
  the empty tail, so `macRunFromVersion("2.0.0.")`
  would read 0 where the trunk reads null. Fixed with
  `omittingEmptySubsequences: false`; vectors pin it
  (R1a.4/R1a.5).
- F76.3 D76.3 divergence pinned: a three-component
  version name IS the stamp form on macOS, so "2.0.0"
  + build 1015 reads run 0, not 15 — the build fallback
  applies only to two-component names (R1a.9).
- F76.4 No live update leg: downloading + installing a
  real release is Joe-gated. Gatekeeper /
  notarization unclaimed; Sparkle undecided (O76.1);
  user-chosen download location open (O76.3); macOS
  auto-publish does not exist yet (O76.4).
- F76.5 Tooling gotchas, recurring: `gh.py` prints a
  `STATUS <code>` line before the payload — strip it
  before hashing or JSON-parsing (and its `print()`
  adds one trailing newline to decoded blobs); the
  `/git/commits/<sha>` endpoint needs the full 40-char
  sha (a short sha 404s) while `/commits/<sha>` accepts
  short shas.

## Still open

- Sparkle vs NSWorkspace hand-off (O76.1, Joe's or the design's call).
- Gatekeeper / notarization of the first macOS release (O76.2).
- User-chosen download location (O76.3).
- macOS auto-publish — stamp `1.0.<run>`, release carries a `.dmg` (O76.4).
- First Xcode build pins (O76.5): the
  `URLSessionDownloadDelegate` spellings, the stacked
  `.alert(_:isPresented:presenting:actions:message:)`
  shape, the `@MainActor` + `@Published` observation,
  and the `Task { @MainActor in ... }` progress hop.
  First Xcode build, Simulator/device login, renderer
  remainder (Filament world view replacing
  ConnectedView); O-SD-1/O-SD-2; O-MS-1/O-MS-2; Vercel
  ingest function deploy (bug-reporting delivery);
  base-seed refresh (voice-gate `5569886f`) owed to the
  main session.
- Disk: 54 GB free at close (BELOW the 55 GB floor;
  source-only, no downloads; already reported once —
  do not re-report).
- The shared `vectors.py` question: the fixed Apple
  script currently holds iOS cycle-73 content while
  both legs are told to use it — the two parallel legs
  cannot share one vectors file with different contents.
  This leg reused its existing `cycle74-macos-vectors.py`
  invocation (contents rewritten for cycle 76) — no new
  file, no new approval card, no race. Coordinator to rule.

## Gate note for the 20-min loop

Remote mac head is now
`17076b91f705008e8dd18732a2a34165b770f16d` (cycle-76 code);
the record (this commit) follows directly after it.
Remote Android head `9bceeccf` (the
cycle-76 target `93fcd098` is its ancestor); remote
base head `f251ca87` (U-67 still IN PROGRESS, NOT
landed). Re-read remote heads before any push, per the
push-race rule. The working mac tree is
`~/workspace/linkpoint-repos-work/mac-seed` (145 Swift
files, pbxproj live max `...EC`, next claim block from
`...ED`).
