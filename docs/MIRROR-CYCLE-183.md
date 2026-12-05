# Mirror cycle 183 (macOS): signer-match gate before install

Target: Android commit `76a562ab0df46ced4bb3e2e26dba1c6e054aac75`
"feat(update): signer-match gate before install (TeleFlip parity)"
(authored 2026-12-05T17:00:01Z, parent exactly
`24c0ee3d15400dcffae0caa6d9c50744781fa69e`, +204/-1, 3 files;
ancestor of remote head `591704cf`). Verified live from the
remote commit object via `gh.py` (STATUS 200) — message,
parent, stats, and all three file patches re-read, not
taken from the brief.

## Target semantics (from the remote commit)

- `UpdateSigner.kt` (new, +98): `sha256Hex` lower-case hex
  SHA-256; `signaturesMatch(installed, apk)`: true only when
  both sides non-empty AND the SETS of SHA-256 digests of
  raw signature bytes are equal (order-insensitive;
  subset/superset never match; duplicates collapse);
  `apkMatchesInstalledSigner`: fail-closed, never throws —
  any failure returns false. API split:
  `GET_SIGNING_CERTIFICATES` (API 28+); `GET_SIGNATURES`
  fallback for API 26/27.
- `UpdateController.kt`: gate runs right after download,
  before install; mismatch → `file.delete()` + plain-language
  Failed state ("The downloaded update isn't signed with
  Linkpoint's key, so it wasn't installed.").
- `UpdateSignerTest.kt`: 7 tests (SHA-256 known vectors
  empty `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`
  and "abc" `ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad`;
  identical matches; different does not; order-insensitive
  multi-signer; subset/superset does not; empty side never
  matches; duplicates collapse).

## Correction to the brief premise

The brief said "the macOS shell has NO updater yet" and
asked for the gate "marked PENDING-UNTIL-FIRST-UPDATER".
That is stale: mirror cycle 76 already landed the macOS
updater (`MacUpdateController` + `MacUpdateChecker` +
`MacUpdateInstaller` + `MacUpdateGateView`, see
`docs/UPDATE-MACOS.md`). So the gate is WIRED LIVE into
`downloadAndInstall` — the trunk's exact placement —
not parked as a spec. What is genuinely pending is
narrower and is recorded under Open below: first Xcode
build, first real update leg (no macOS release exists
yet), and the downloaded-side `SecStaticCode` read
against a real signed `.dmg`.

## macOS parameters (translation, never an Android copy)

- Mouse + keyboard input, multi-window resizable desktop
  UI, menu bar, macOS entitlements/sandbox and
  file-access conventions — the gate lives in the
  `@MainActor ObservableObject` controller and the
  Settings UPDATES pane observes the same `Failed` state
  the popup gate does. No iOS code was copied and no
  iOS leg work was used (DIFFERENT PARAMETERS RULE).
- D183.1 digest-set comparison verbatim (CryptoKit
  SHA-256 for `java.security.MessageDigest`, the D75.1
  precedent).
- D183.2 certificate read is the Security framework
  (`SecStaticCodeCreateWithPath` +
  `SecCodeCopySigningInformation` +
  `kSecCodeInfoCertificates` + `SecCertificateCopyData`);
  no Android API-split equivalent. The Developer ID
  match IS the digest-set match — no separate Team ID
  string comparison invented.
- D183.3 fail-closed, never throws; mismatch deletes the
  file and surfaces the trunk's plain-language failure
  verbatim.
- D183.4 Gatekeeper / notarization is the system backstop
  for the current install path and is NOT replaced: the
  user opens the downloaded `.dmg` / `.pkg` themselves
  (D76.4 — never automatic); Gatekeeper checks quarantine
  + notarization at that point. This gate is defence in
  depth before the hand-off.
- D183.5 no Sparkle integration invented (O76.1 still
  open); the hand-off stays `NSWorkspace.open`.

## What landed

- `Linkpoint/MacUpdateSigner.swift` (new): `MacUpdateSigner`
  enum — `sha256Hex`, `signaturesMatch`, fail-closed
  `downloadMatchesInstalledSigner(downloadedFile:)`,
  private `signingCertificateData(for:)` via the Security
  framework.
- `Linkpoint/MacUpdateController.swift`: `downloadAndInstall`
  runs the gate right after `checker.download` succeeds
  and before `downloadedAwaitingInstall`; mismatch →
  `FileManager.removeItem` + `.failed` with the trunk's
  message verbatim.
- `Linkpoint.xcodeproj/project.pbxproj`: `MacUpdateSigner.swift`
  file ref + build file (next free IDs `...00000139`) +
  group child + Sources entry, beside the other update
  files.
- `docs/UPDATE-MACOS.md`: surface-table rows for
  `UpdateSigner.kt` / the controller hunk /
  `UpdateSignerTest.kt`, decisions D183.1–D183.3, O76.2
  extended with the gate + first-update-leg item.
- `vectors.py` R62 (`run_r62_macos_signer_gate` +
  `run_r62_macos_landed`): Python mirror of the pure
  comparison + the 7 vectors V183-1..7 (same seeds as the
  trunk: "linkpoint-key", "someone-elses-key", "key-a",
  "key-b") + landed tree/blob checks after the push.
- This file is the cycle record.

## Verification (actually run)

- Android commit re-read live via `gh.py` (STATUS 200):
  sha, parent `24c0ee3d…`, +204/-1, all three patches.
- Swift balance scanner (the macOS cycle-73 stack
  machine, via `vectors.py`): `MacUpdateSigner.swift`
  (0, 0, 0, 0, True, '') and `MacUpdateController.swift`
  (0, 0, 0, 0, True, '') — balanced.
- pbxproj referential validation: all 216 build files
  resolve to a file ref with a matching name; the new
  `...00000139` pair resolves in all four places
  (build file, file ref, group child, Sources entry).
  PRE-EXISTING finding (in HEAD, not this cycle): the
  ID `...0000012E` is shared by TWO files —
  `AdaptiveQuality.swift` and
  `ChatModernisationSessionAdapter.swift` (8 occurrences
  in the HEAD pbxproj) — a duplicate-ID defect from an
  earlier cycle. Left untouched: fixing it is outside
  this cycle's bounded chunk and changes build
  behaviour; recorded here for a loop session.
- `vectors.py` R62 plain run: **26 passed, 0 failed,
  0 pending** (standalone `run_r62_macos_signer_gate()`
  run; the trunk-commit pin was a live `gh.py` read).
- `vectors.py` R62 `--landed` run: **TBD — fill after
  the push**.
- No Xcode compile here — Apple proof pending. No
  live-socket tests; no localhost server opened
  (port 18777 not needed). No downloads.
- Disk 58 GB free (above the 55 GB floor).
- Apple loop session 672 COMPLETE ~15:20 CST — the
  shared Apple `STATE.md` was NOT touched this cycle
  (append race with the parallel iOS leg); this file is
  the cycle's record.
- Stranded macOS record `c40ef47` stays HELD — not pushed,
  not re-asked.
- Base-seed NOT touched (U-67 in flight; flag-blocked).

## Push shas (verified by API readback)

- Code: local `6f75debdadcd3b96f7838fd32f07a16f8cba432c` →
  remote `739955e7f20df3af6d99dbeec07fa88999884670`, parent
  exactly `1c6d05ed6672a2d916f5a940f832e7dade56aa66`, tree
  `a5615f6153a91c31c04e90e28c4ec122d57298b5` == local (5 files;
  remote head re-verified after the ref PATCH).
- Record fill: local `f770ab600929d0ae49908a442f3b5ca3e472505c` →
  remote `44473b28b13d44f7608de12f86f0e743ac521b87`
  (this file).

## Open (carried)

- O183-1 first Xcode build pins: the
  `SecStaticCodeCreateWithPath` /
  `SecCodeCopySigningInformation` /
  `SecCertificateCopyData` spellings and the
  `kSecCodeInfoCertificates` dictionary key are
  correct-in-this-file-only until Xcode opens the
  project.
- O183-2 first update leg: the downloaded-side
  `SecStaticCode` read against a real signed `.dmg` is
  verified when the first macOS release exists (no
  macOS release exists yet — zero releases on
  `Kaleaon/linkpoint-mac`, verified cycle 182). Until
  then the gate is fail-closed.
- O183-3 pre-existing pbxproj duplicate ID `...0000012E`
  (AdaptiveQuality vs ChatModernisationSessionAdapter)
  — a loop session's fix, not this cycle's.
- O183-4 no XCTest target exists in the macOS project:
  the 7 vectors run as the `vectors.py` R62 Python
  mirror (the established macOS-cycle pattern); an Xcode
  test target is first-Xcode-build work, not this cycle's.
- O183-5 prior open items carried from cycle 182 (first
  Xcode build, world-view wiring, session adapter,
  live night-sky check, PhotoTools placement; base
  follow-ups F181-B1..B6).
