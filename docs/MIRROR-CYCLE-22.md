# Mirror cycle 22 — macOS: U-67 recording-consent privacy flag

**Date:** 2026-12-01 ~03:25–03:45 CST
**Target:** U-67 recording-consent privacy flag (design §14, Tier 2,
Quick — ABSENT), mirroring the Windows session-178 spec
(`u67-recording-consent-spec.md`, §§0–14) + design §14 U-67 (:2276)
+ the session-339 survey (:3056–3110).
**Repo:** Kaleaon/linkpoint-mac, local `~/workspace/linkpoint-repos-work/mac-seed`
**Result:** LANDED — pushed to remote main (sha below).

## Shared-core result

NO base work — U-67 has no base-side landing yet (base remote
`f16bce33` is the U-63 i18n claim only); the spec consumes B8.17
C-ABI names (0 new names, freeze 152 stands). base-seed NOT
touched (U-63 in flight there; Windows-loop Session 2 flag blocks
base-seed ops). No WORK-QUEUE claim.

## Lock

Apple loop session 361 COMPLETE ~03:17 CST (U-45 survey,
design-only) — clear. Shared Apple STATE.md NOT edited (the iOS
subagent owns it this cycle); this note is the macOS cycle record.

## What landed

- `Linkpoint/RecordingConsent.swift` (new, framework-free):
  `MacRecordingConsent` (polarity mapping, default consent TRUE,
  `# linkpoint-recording-consent v1` file format, tolerant parse);
  `MacRecordingConsentStore` (per-account,
  `~/Library/Application Support/Linkpoint/Privacy/<account>/recording-consent.txt`,
  shared sanitiser, no file until first flip);
  `MacNearbyRecordingConsent` + `macOptedOutCount` /
  `macOptedOutPillText` (self row only on SL — D-U67-9);
  `macRecordingHonestLimitSentence` (verbatim, T20);
  `macCaptureRenderDecision` / `macShowNameTagInCapture`
  (mute-list HIDDEN first, never self, name tag suppressed in
  capture only, bubbles stay; grey 0.3f pinned from
  `RenderMode.kt:376`, grey4 mapping unverified G-U67-1);
  `MacRecordingConsentAdapter` (once-per-login push seam —
  closure handler, staged until B8.17 lands, never faked);
  `RecordingConsentSettingsView` (PRIVACY pane: toggle default
  OFF + the scope line verbatim, keyboard-first).
- `Linkpoint/LinkpointApp.swift`: store + adapter at app level,
  account follows login, PRIVACY tab added to the Settings window
  (sixth pane; U-54 chat-history toggle NOT moved — K-U67-9).
- `Linkpoint.xcodeproj/project.pbxproj`: RecordingConsent.swift
  wired in (PBXBuildFile `...0000002C`, PBXFileReference
  `...0000002D` — both above the verified section maxima, zero
  prior occurrences).
- `docs/RECORDING-CONSENT-MACOS.md`: the macOS landing doc.

## What was NOT built (by design)

- Director recording panel (U-66 §10, M3) — position recorded in
  the landing doc; no second panel built. The count pill +
  sentence are provided for it to consume.
- No live push: the adapter's handler is nil until B8.17 lands;
  the pane's status line says so. No live recording leg (U-73
  does not exist yet). No §12 open item decided. No iOS code.

## Verification

- Test vectors: `hidden_files/test-vectors/cycle22-macos-u67-vectors.py`
  (Apple goal) — spec T1–T20 translated + 9 file-level honesty
  checks: **60/60 PASS** (one check fix during the run: T19.3
  now inspects code lines only — the AgentUpdate refutation is a
  comment, not a wire form).
- Balance + pbxproj: `hidden_files/test-vectors/cycle22-macos-check.py`
  — proper mode-stack scanner over all 40 Swift files, **0
  errors**; pbxproj **100 definitions / 100 unique ids, 0
  duplicated, 0 dangling references**; 80 Sources entries, every
  file on disk has a Sources entry and vice versa.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening) — liveness check only. No live login leg
  (Joe-gated).
- No Xcode compile here — Apple proof pending.

## Push

- Local commit: "Mirror cycle 22: U-67 recording-consent privacy flag (macOS)".
- Remote head re-read into a variable immediately before pushing:
  `8a275a4d39edd1174dc4e095dd02bf5c96511d9c` (main), tree `b7147666`
  == local parent tree — no clobber.
- Pushed via PAT + Git Database API (`api_push_generic.py`): 5 blobs,
  remote tree `438b20dd` == local tree, ref PATCHed (no 422).
- Remote main re-verified after: head `0d194bf6320122869652ad03de89f50d30312532`,
  tree `438b20dd` == local, parent `8a275a4d` correct.
- Record commit (this note's sha lines) pushed the same way: remote
  head `f8ec1f0bc834432f8da9687d2480b394fb77929f`, tree `a85f0f5f` ==
  local. Gate note for the 20-min loop: remote head is now
  `f8ec1f0b` (re-created commit; local HEAD `8861dfd` has the same
  tree) — next session must re-read remote head before any push,
  per the push-race rule.

## Not verified (needs real Apple tooling)

- No Xcode compile here — the Settings pane + app-level wiring are
  structurally valid by the checks above, but Xcode itself has not
  loaded them. Proof pending first Xcode build. Apple-side status
  UNVERIFIED-ON-APPLE.

## Notes

- Base-seed untouched (U-63 in flight, flag-blocked) — read-only
  reference only. No WORK-QUEUE edit (no U-67 queue item exists).
- Disk: 54 GB free at start and end (BELOW the 55 GB floor; no
  downloads — source-only work).
- Catch-up: none for macOS this cycle — the U-67 piece landed.
  Next mirror target: whatever cycle 23 picks (U-68+ in rank
  order, or the next newest landing).
