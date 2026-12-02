# Mirror cycle 70 — macOS leg (U-32 voice media engine)

## Target

U-32 voice media engine (design §6), mirrored from Linkpoint-Android
remote main `aee881cb` (sessions 272/273, COMPLETE ~10:45 CST):
the spec + the pure APM resolver. The `AndroidVoiceEngine` adapter
itself is NOT written yet (no WebRTC AAR on disk) — this leg mirrors
exactly that scope on macOS: spec + pure-Swift resolver + the
engine-boundary contract for the macOS WebRTC SDK.

## Result: LANDED + PUSHED

Remote head now b101402aacdac800ec788b4d89e055acb9d25ccd (code commit b101402aacdac800ec788b4d89e055acb9d25ccd; local cd562f88ed4c39f9790b288216e49aee6f3bb071).
Chain: code b101402aacdac800ec788b4d89e055acb9d25ccd → record dde19641566dca748ce24556467542c1a0182b30 → note-shas 7656894cf6cd0e18de2e1f2412964bf527e7bc73 (all pushes verified by independent gh.py readback: head + parent + tree).

## What landed (5 files, +584/−0)

- `Linkpoint/MacVoiceApmConfig.swift` (new): pure-Swift APM-plan
  resolver mirroring trunk `VoiceApmConfig` — settings → native APM
  config values, from the U-62 `MacVoiceProcessingSettings` model; no
  WebRTC type referenced in the resolver itself.
- `Linkpoint/MacVoiceEngineContract.swift` (new): engine-boundary
  contract for the macOS WebRTC SDK — verified framework defaults
  (bundle BALANCED / RTCP mux REQUIRE / SDP semantics UNIFIED_PLAN,
  read from WebRTC main tip-of-tree Dec 2, 2026, blobs `12f5d248` /
  `6f5b1752` / `b75ac6cf`) + the required engine-set values
  (bundlePolicy `.maxBundle` explicitly; RTCP mux + SDP semantics set
  explicitly at their defaults) + 8 first-engine-build TODO pins.
- `Linkpoint.xcodeproj/project.pbxproj`: 2 build files + 2 file refs
  (`...DA`/`...DB` build, `...DB`/`...DC` refs).
- `docs/U32-VOICE-ENGINE-MACOS.md` (new): parity spec.
- `docs/MIRROR-CYCLE-70.md` (new): this record.

## Trunk pins verified

- `VoiceApmConfig.kt` @ `aee881cb`, blob
  `4c4ee9b1bdf4f7319281b49e7d582a73340ee919` (5690 bytes).
- `VoiceApmConfigTest.kt` @ `aee881cb`, blob
  `f2b5793c95d88ccfd538c85c5d6e19cfd200caaf` (5749 bytes).
- `VoiceEngine.kt` @ `aee881cb`, blob
  `f9327cbf3f3c939cfc3cdb37d9b728dec8e5d8d2` (4677 bytes).
- All three fetched via the authenticated GitHub API route; snapshot
  in `hidden_files/cycle70-macos-voice-engine-trunk/` with `.sha`
  sidecars; R2 re-verifies the blob SHAs from the snapshot bytes.
- Base has NO APM plan / no engine half (base remote main `f251ca87`);
  base-seed NOT touched (Windows-loop Session 2 flag blocks base-seed
  ops). NO WORK-QUEUE claim.

## Deliberate deviations / non-transfers

- The bundle-policy trap is JAVA-SDK-specific in its wording — but
  the underlying native default transfers: verified from the macOS
  framework itself (ObjC `RTCConfiguration.init` copies the native
  C++ defaults and forces only Unified Plan), so the engine must set
  `.maxBundle` explicitly on macOS too. Recorded as a verified pin,
  not an assumption.
- The SunShadowOptions `FloatArray` `equals()` KDoc note in the
  session-272 capture is trunk-only, NOT a mirror item.
- The iOS leg this cycle lands its own U-32 piece — used as
  translation reference ONLY, never copied; this leg was written from
  the trunk semantics directly (own Swift, own contract constants).

## Verification

Vectors: `hidden_files/cycle70-macos-voice-engine-vectors.py` —
plain 56/0/3; `--landed` 59/0/0 (the pre-follow-up run was 58/1/0 with
R4.9 alone failing on the two placeholders this commit removes; the
final re-run after this push confirms 59/0/0).
Balance scanner over all 130 Swift files; pbxproj referential
validation; OpenSim HTTP 404. No Xcode compile — Apple proof pending.
No live voice leg, no device, no framework on disk.

## Lock

Session 456 carries a completion line (~10:36 CST) — the lock did
not apply; landed normally. No session-407 flag on mac-seed.

## Gate note for the 20-min loop

Remote mac head is now b101402aacdac800ec788b4d89e055acb9d25ccd (was `3bf3b7eb` when this leg started);
other remotes at leg start: base `f251ca87`, Android `aee881cb`,
pc `d823bf1e`, Apple `f795623c7`, linux `6778b64c` (coordinator's
fresh read). Re-read remote heads before any push, per the
push-race rule. Disk: 50 GB free (BELOW the 55 GB floor; source-only,
no downloads).

## Still open

- The engine adapter (U-32's remaining half): factory/ADM/APM
  construction per the 8 TODOs, once the WebRTC framework lands.
- First Xcode build (items in the adapter banners); live session
  attach (`MacViewerSession` has no `connect()` yet).
- U-67 IN PROGRESS (main session); cycle 69 open (coordinator's —
  Windows voice leg pending).
