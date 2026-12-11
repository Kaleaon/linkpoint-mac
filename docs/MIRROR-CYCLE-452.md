# Mirror cycle 452 (macOS) — version / release-metadata integrity audit

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base untouched
(U-67). No Xcode on this VM — Apple proof pending,
UNVERIFIED-ON-APPLE.

## Audit findings (remote head e50cbcc3, tree e72bad5b = local)

- **pbxproj:** `MARKETING_VERSION = 1.0`,
  `CURRENT_PROJECT_VERSION = 1` in both Debug and Release —
  consistent with each other.
- **Info.plist (DEFECT):** no `CFBundleShortVersionString` /
  `CFBundleVersion` keys at all, with
  `GENERATE_INFOPLIST_FILE = NO`. Xcode stamps only keys present
  in the file, expanding build settings; the old comment claiming
  "the build system still fills in the … version … keys" was
  wrong. A built bundle would carry no version keys, so every
  in-app version read fell back to a literal.
- **In-app fallbacks (DEFECT):** the literals disagreed —
  About/login `2.0.0` (CoreLoginService, via
  `MacLoginParameters.viewerVersion`), Updates / diagnostics /
  session summary / update-check User-Agent `1.0`, bug reports
  `""`. One unstamped bundle, three versions.
- **README:** "Current release: none published yet" is accurate
  (releases API returns `[]`, checked 2026-12-11); no in-tree
  version claim existed to contradict the pbxproj. Filament
  1.81.0 mentions are the renderer pin, not the app version.

## Fix (bounded, own repo only)

Canonical chain, now enforced in one place:

```
pbxproj MARKETING_VERSION / CURRENT_PROJECT_VERSION (1.0 / 1)
  -> Info.plist CFBundleShortVersionString / CFBundleVersion
     ($(MARKETING_VERSION) / $(CURRENT_PROJECT_VERSION))
  -> Bundle.main.infoDictionary, read only via MacVersionPolicy
```

- `Linkpoint/Info.plist`: version keys added with build-setting
  expansion; misleading comment corrected.
- `Linkpoint/MacVersionPolicy.swift` (new): canonical keys,
  single fallback pair (`1.0` / `1`, must equal pbxproj),
  pure `marketingVersion(info:)` / `buildNumber(info:)` /
  `loginWireVersion(info:)` / `displayLine(info:)`; blank,
  malformed, and unexpanded `$(…)` stamps rejected to fallback.
  The login-wire fallback stays `2.0.0` (base
  `ViewerIdentity.VERSION`, a protocol identity) as its own
  named constant — never a display version.
- Call sites rewired to the policy (no `Bundle.main` version
  reads remain outside it): CoreLoginService (login wire +
  build), MacAboutSettingsView (now `displayLine()`, not the
  login-wire version), MacUpdateController, MacUpdateChecker,
  Diagnostics, SessionView, MacAutoBugReporter (bug reports now
  carry the fallback version instead of `""`).
- `Linkpoint/MacVersionPolicyTestVectors.swift` (new):
  `pinnedVectors452()`, 10 vectors pinning keys, fallback pair
  vs pbxproj, stamped/unstamped/blank/unexpanded/padded/
  malformed/partial resolution, and the deliberate
  login-wire/display distinction.
- `project.pbxproj`: two new files at fresh IDs `…195` / `…196`
  (buildFile `A1B2C3D40001000100000195/196`, fileRef
  `A1B2C3D40003000300000195/196`); next fresh suffix `…197`.
  Post-fix audit: 617 defs / 616 unique (sole repeat = native
  target ID as TargetAttributes key, legitimate, as cycle 450),
  296 Swift on disk = 296 buildFiles, no mismatches.
- `README.md`: in-tree build version stated (1.0, build 1)
  beside the still-accurate "none published yet".

## Verification

- Python mirror of the 10 vectors: 10/10 PASS, including the
  fallback-pair-vs-pbxproj check read from the live pbxproj.
- `swift_balance` (vectors.py import form) `([], 0)` on all 9
  touched Swift files.
- Info.plist parses; version keys read back as
  `$(MARKETING_VERSION)` / `$(CURRENT_PROJECT_VERSION)`.
- No live-socket tests; no protocol behaviour invented or
  changed (login wire value unchanged when stamped or not).

## Gaps

- G-452-1: first Xcode build must confirm the stamped bundle
  actually carries `CFBundleShortVersionString = 1.0` /
  `CFBundleVersion = 1` and About shows "Version 1.0 (build 1)".
- G-452-2: when a macOS release pipeline lands, MARKETING_VERSION
  stamping (run component, D76.3) and the policy fallback pair
  must move together; the vectors fail first if they drift.

Remote: 0ad6857fdf2b1acb522bca08503acbbcbd39b687, tree
e4e0e2ef2f6416cf4b8b822d1ab95d025de6284d (verified equal
local/remote, parent e50cbcc382f1a108823c2c215b31cce0a4006d74).
Vectors 10/10 python mirror PASS; swift_balance ([],0) x9
via vectors.py import form. Apple proof pending —
UNVERIFIED-ON-APPLE.
