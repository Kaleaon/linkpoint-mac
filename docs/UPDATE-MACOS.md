# Self-update — macOS leg (mirror cycle 76)

## Target

Linkpoint-Android remote main `93fcd098`
(2026-12-02T20:42:45Z = 14:42:45 CST; parent `ccfab4bf`, tree
`c6e3c276cbbeee8713cc7a530b5d7647315e6adf` — "feat:
self-update — GitHub-release update popup with download +
installer hand-off"). All six focal blob SHAs re-fetched
from the committed remote and SHA-verified by
recomputation (see `docs/MIRROR-CYCLE-76.md` § R2).

## Surface table (trunk → macOS)

| Trunk (`update/` package) | macOS | Notes |
|---|---|---|
| `UpdateInfo.kt` (`4f64b679…`) | `Linkpoint/MacUpdateInfo.swift` | Verbatim semantics; asset pick + version rule translated (D76.1, D76.3) |
| `UpdateChecker.kt` (`902a4171…`) | `Linkpoint/MacUpdateChecker.swift` | URLSession + delegate download task + CryptoKit (no OkHttp) |
| `UpdateController.kt` (`08085c57…`) | `Linkpoint/MacUpdateController.swift` | `@MainActor ObservableObject`; `NeedsInstallPermission` → `downloadedAwaitingInstall` (D76.4) |
| `UpdateInstaller.kt` (`065dcfb5…`) | `Linkpoint/MacUpdateInstaller.swift` | `NSWorkspace.open` of the `.dmg` / `.pkg`; no permission detour |
| `UpdateGate.kt` (`9c8aa898…`) | `Linkpoint/MacUpdateGateView.swift` | Stacked `.alert` modifiers on the main window + the Settings UPDATES pane |
| `UpdateSigner.kt` (`1b6633f2…`, cycle 183, remote `76a562ab`) | `Linkpoint/MacUpdateSigner.swift` | Digest-set comparison verbatim (D183.1); certificate read via the Security framework (D183.2); fail-closed, never throws (D183.3) |
| `UpdateController.kt` signer hunk (`36247712…`, cycle 183) | `MacUpdateController.swift` `downloadAndInstall` | Gate runs right after download, before `downloadedAwaitingInstall`; mismatch deletes the file + plain-language Failed (D183.3) |
| `UpdateSignerTest.kt` (`301c3c13…`, cycle 183) | `vectors.py` R62 | 7 vectors ported verbatim (V183-1..7); no XCTest target exists in the macOS project — the vectors.py Python mirror is the test |
| `UpdateInfoTest.kt` (`8c882d90…`) | `cycle74-macos-vectors.py` R1a | Test vectors ported (parse / run-compare / availability matrix) |
| `Prefs.kt` update hunks (`748f2763…`) | `MacUpdatePrefs` (in `MacUpdateController.swift`) | `updateSkippedTag` / `updateLastCheckMs` → UserDefaults keys `linkpoint.update.skippedTag` / `linkpoint.update.lastCheckMs` (LOD precedent) |
| `ViewerHost.kt` update hunk (`bb0a0014…`) | `LinkpointApp.swift` | `host.updates` → app-level `@StateObject updateController` |
| `Root.kt` update hunk (`f8362427…`) | `LinkpointApp.swift` | `UpdateGate(host)` → `.modifier(MacUpdateGateModifier(controller:))` on the main window |
| `MoreScreens.kt` update hunk (`ddfd3e3a…`) | `LinkpointApp.swift` | `UpdateSettingsRow(host)` → the UPDATES tab (`MacUpdateSettingsView`) in the Settings window |
| `AndroidManifest.xml` (`bf0fb063…`) | — | `REQUEST_INSTALL_PACKAGES` has no macOS form — nothing to mirror |
| `file_paths.xml` (`858d2165…`) | — | The `updates/` FileProvider path is Android-only; macOS downloads to the container Caches (D76.6) |
| `build.gradle.kts` / `libs.versions.toml` (`919ef294…` / `aaa52839…`) | — | OkHttp / org.json are Android dependencies; macOS uses URLSession + JSONSerialization (stdlib) |
| `README.md` (`da129866…`) | — | The Android auto-publish paragraph is Android-only; macOS has no auto-publish yet (open item O76.4) |

## Decisions

- **D76.1 Asset pick.** The trunk takes the first `.apk`
  (case-insensitive). macOS takes the first `.dmg`
  (case-insensitive), else the first `.pkg`, else
  nothing. A `.dmg` is the macOS distribution norm (drag
  to Applications); a `.pkg` is the installer-package
  alternative. No macOS release asset exists yet — the
  rule is pinned for when a macOS auto-publish lands, not
  for a release that exists.
- **D76.2 Releases URL is per-platform.**
  `https://api.github.com/repos/Kaleaon/linkpoint-mac/releases/latest`
  — never Android's. The checker and the installer share
  the one constant (`MacUpdateInstaller.latestReleaseURL`).
- **D76.3 Version rule.** The trunk's `installedRun`
  reads the CI stamp `2.0.0.<run>` / versionCode
  `1000+<run>`. macOS has no CI stamp yet
  (MARKETING_VERSION `1.0`, CURRENT_PROJECT_VERSION `1`):
  `macInstalledRun` takes the last dotted component of
  CFBundleShortVersionString when it carries a run
  (`1.0.<run>`, >= 2 dots), else the build number minus
  1000 when the build is >= 1000, else 0. The installed
  `1.0` / build `1` is run 0, so every published macOS
  release counts as newer — the same honesty as an
  Android dev build. The macOS marketing version is
  two-component by convention (`1.0`), so a
  three-component versionName (`1.0.<run>`) is a run
  stamp by construction; a three-component name with a
  zero run (`2.0.0`) reads run 0 even when the build is
  >= 1000 — the build fallback applies only to
  two-component names. Release tags parse unchanged:
  `v1.0.<run>` -> `<run>` via `macRunFromVersion`
  (the trunk's `runFromVersion`, unchanged).
- **D76.4 No install-permission state on macOS.** The
  trunk's `NeedsInstallPermission` (Android's per-app
  "Install unknown apps" grant) has no macOS form. Its
  place is taken by `downloadedAwaitingInstall` — the
  `.dmg` / `.pkg` is downloaded and verified, and waits
  for the user to open it. The hand-off is NEVER
  automatic: opening a downloaded installer without the
  user asking would mount / open it behind their back.
  The two exits are Open Installer (`NSWorkspace.open`)
  and Show in Finder.
- **D76.5 No Sparkle.** No Sparkle integration is
  invented — Sparkle is not decided (open item O76.1).
  The hand-off is `NSWorkspace.open` of the downloaded
  file. If Joe picks Sparkle later, the checker /
  controller / gate stay; only `MacUpdateInstaller`
  changes.
- **D76.6 Download location.** The container's
  `Library/Caches/Linkpoint/updates/` — per-install, not
  per-account (updates belong to the install, like the
  trunk's `cacheDir/updates`). `FileManager.cachesDirectory`
  resolves inside the container for a sandboxed app, so
  no new entitlement is needed. A user-chosen location
  outside the container would need user-selected
  read-write; the app is currently entitled read-only
  only — recorded open (O76.3), not claimed.
- **D76.7 Entitlements: NO change.**
  `com.apple.security.network.client` (already entitled)
  covers the releases fetch + the download;
  `NSWorkspace.open` needs no entitlement. No new
  entitlement is written by this leg.
- **D76.8 Throttle / skip / states verbatim.** 6 h
  automatic throttle (stamped before the fetch, so a
  re-run inside the window is a no-op), skip-this-version
  by exact tag (a newer tag still pops), auto checks
  silent on failure, manual checks report UpToDate or a
  plain-language failure. States: Idle / Checking /
  UpToDate / Available / Downloading /
  DownloadedAwaitingInstall / Failed.
- **D183.1 Digest-set comparison verbatim.** The trunk's
  `signaturesMatch` (sets of lower-case hex SHA-256 digests
  of the raw signature bytes, both sides non-empty) is the
  macOS `MacUpdateSigner.signaturesMatch` unchanged —
  CryptoKit SHA-256 replaces `java.security.MessageDigest`
  (the D75.1 precedent). Order-insensitive; subset /
  superset never matches; duplicates collapse. The 7
  `UpdateSignerTest` vectors are ported verbatim (V183-1..7,
  `vectors.py` R62).
- **D183.2 Certificate read is the Security framework.**
  `SecStaticCodeCreateWithPath` +
  `SecCodeCopySigningInformation` (`kSecCSSigningInformation`)
  + `kSecCodeInfoCertificates`, DER bytes from
  `SecCertificateCopyData`. Installed side reads
  `Bundle.main.bundleURL`; downloaded side reads the
  downloaded `.dmg` / `.pkg` path. No Android API-split
  equivalent — one read covers every supported macOS
  version. The Developer ID match IS the digest-set match:
  the same Developer ID certificate (and chain) yields the
  same digest set; no separate Team ID string comparison
  is invented.
- **D183.3 Fail-closed, wired into the controller.** The
  gate runs in `downloadAndInstall` right after the
  download succeeds and before `downloadedAwaitingInstall`
  — the trunk's exact placement. A mismatch (or any read
  failure) deletes the file and surfaces the trunk's
  plain-language failure verbatim: "The downloaded update
  isn't signed with Linkpoint's key, so it wasn't
  installed." Gatekeeper / notarization (O76.2) is the
  system backstop at the user's own open of the file, NOT
  replaced by this gate.
- **D76.9 Gate is a multi-window alert; the pane carries
  live progress.** The popup is a stack of `.alert`
  modifiers on the main window (the trunk's
  `AlertDialog` in macOS form). A macOS alert does not
  live-update its message while presented, so the
  Downloading alert's percent is a snapshot — the live
  percent lives in the Settings pane's inline status
  line. A determinate progress bar inside a macOS alert
  is not a native shape; the percent text is the honest
  form. The Settings pane is the UPDATES tab of the
  menu-bar Settings window (⌘,) — keyboard-first Tab
  order, Return / Space activates, Escape closes
  (standard macOS behaviour).
- **D76.10 Download verification shape.** The trunk
  verifies size + SHA-256 while streaming and deletes
  the partial on failure. macOS verifies-then-moves: the
  delegate download task lands in a temp file, size +
  SHA-256 are verified over the temp file in 64 KiB
  chunks, and only then is the file moved into the
  updates directory. Same guarantee (a bad file never
  lands in the updates directory) in the shape the
  download task gives us. A streaming
  `URLSession.bytes` loop was NOT used: it iterates one
  byte per async hop, the wrong cost for a ~50 MB disk
  image.

## State machine (macOS)

| State | Enters from | Exits to |
|---|---|---|
| Idle | launch, dismiss, skip, installer opened | Checking (manual), Downloading (Update now) |
| Checking | manual check | UpToDate / Available / Failed |
| UpToDate(versionName) | manual check, installed is latest | Idle (dismiss), Checking (re-check) |
| Available(release, current) | auto check, manual check | Downloading (Update now), Idle (Skip → records tag; Later → no record) |
| Downloading(release, downloaded, total) | Update now | DownloadedAwaitingInstall (verified), Failed (any mismatch) |
| DownloadedAwaitingInstall(release, file) | download verified | Idle (installer opened), Failed (open refused), Idle (Later) |
| Failed(message, release?) | fetch / download / open failure | Downloading (Retry, when a release is attached), Checking (Retry, else), Idle (Dismiss) |

## Entitlements

No change by this leg. The updater needs `network.client`
(present) for the releases fetch + download, and nothing
else: the download directory is inside the sandbox
container (D76.6), and `NSWorkspace.open` needs no
entitlement. Gatekeeper / notarization of the downloaded
file is NOT claimed — the first real macOS release leg
is Joe-gated (no live update leg this cycle).

## Inventory — NOT mirrored (later cycles / other owners)

- The Android README / AUTO-PUBLISH paragraph (the
  trunk's `README.md` hunk): Android-only. macOS has no
  auto-publish; see O76.4.
- `REQUEST_INSTALL_PACKAGES`, `file_paths.xml`,
  OkHttp / org.json: Android-only, no macOS form (see the
  surface table).
- PR #5 (group chat), PR #7 (map/radar/logo a11y),
  stream reliability (`4917ec97`), PR #1 (`5d46e3ea`),
  PR #2 (`da320b7f`): later cycles' targets, explicitly
  NOT this cycle's.
- Base `core/update` package: none exists — the update
  logic is shell-side on Android and stays shell-side on
  macOS until a base claim is made (U-67 in flight;
  base-seed is read-only this cycle). A shared
  release-JSON parser in `commonMain` is a base
  follow-up, not this leg.

## Open items

- **O76.1 Sparkle or NSWorkspace?** The hand-off
  mechanism choice is Joe's (or the design's) — this
  leg ships the `NSWorkspace.open` hand-off and records
  Sparkle as undecided, not invented.
- **O76.2 Gatekeeper / notarization.** The downloaded
  `.dmg` / `.pkg` is opened by the system; whether the
  first macOS release is notarized (and what the
  Gatekeeper prompt says) is decided when the first
  macOS release exists. No live update leg this cycle.
  Cycle 183 adds the in-app signer-match gate
  (`MacUpdateSigner`, D183.1–D183.3) as defence in depth
  BEFORE the hand-off — it does not replace Gatekeeper.
  FIRST UPDATE LEG item: the downloaded-side
  `SecStaticCode` read against a real signed `.dmg` is
  verified when the first macOS release exists; until
  then the gate is fail-closed, so an unreadable
  download refuses rather than installs.
- **O76.3 User-chosen download location.** Needs
  user-selected read-write; currently only read-only is
  entitled. Not built — downloads stay in the container.
- **O76.4 macOS auto-publish.** No CI stamps macOS
  releases yet, so `installedRun` is 0 and the tag rule
  (`v1.0.<run>`) is a pin, not a live fact. When
  auto-publish lands for mac, the stamp must be
  `1.0.<run>` (D76.3) and the release must carry a
  `.dmg` (D76.1).
- **O76.5 First Xcode build pins.** The
  `URLSessionDownloadDelegate` spellings, the stacked
  `.alert(_:isPresented:presenting:actions:message:)`
  shape, the `@MainActor` + `@Published` observation,
  and the `Task { @MainActor in ... }` progress hop are
  correct-in-this-file-only until Xcode opens the
  project. No live update leg (downloading + installing
  a real release is Joe-gated).

## Verification

Vectors `hidden_files/cycle74-macos-vectors.py`
(contents rewritten for cycle 76 — the file name is
reused, no new script file). Plain run: **131 passed, 0
failed, 4 pending** (the 4 pends are the --landed
checks). `--landed` run: re-run after the record push —
the authoritative counts are in the coordinator's report
+ the daily log. No Xcode compile — Apple proof pending. No
live update leg — vectors only. No live-socket MockGrid
tests. Local OpenSim probe only at
`http://127.0.0.1:9000/` (HTTP 404 = grid listening).
