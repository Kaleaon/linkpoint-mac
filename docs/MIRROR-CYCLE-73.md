# Mirror cycle 73 — macOS leg (Studio landing: media + diagnostics telemetry)

## Target

The Studio landing on Kaleaon/Linkpoint-Android remote main
`cb2c91d2` (committed 2026-12-02T18:14:01Z = 12:14:01 CST; parent
`bc6b3526`, tree `89e769aaad237fadac117f197960764df5a87b5d`):
"feat: add media support and diagnostic telemetry — Media3 and
WebRTC dependencies for A/V handling; Manifest mic + media
playback service permissions; AutoBugReporter for crash/ANR
monitoring; compileSdk downgraded to 36 with an AAR metadata
waiver; Filament material compiler and input device tracking."
53 files added + 45 changed. All other remotes unchanged since
cycle 72 closed (base `f251ca87`, pc `b3d5f60a`, Apple `2dd4cf27`,
mac `2c2d19c7`, linux `ce455376`). U-67 NOT landed in base — not
claimed. The avatar/animation/UI pile in the landing is INVENTORY ONLY this cycle, not landed.

Remote heads re-read fresh at leg start via gh.py (STATUS 200):
Android `cb2c91d2` (tree `89e769aa`, message + date match the
brief), mac `2c2d19c7` (tree `2ce3abd7` == local HEAD tree —
local HEAD `52c01c5` is the same content, recreated-sha from the
API push). Lock: shared Apple STATE.md session 460 COMPLETE
~12:15 CST — clear at leg start; no Apple loop session in flight.

## What landed (2 Swift files + 3 docs, pbxproj E0/E1)

### 1. U-32 adapter contract — `Linkpoint/MacWebRtcVoiceEngine.swift` (new)

The concrete adapter construction contract, translated
step-by-step from the trunk's landed `AndroidWebRtcVoiceEngine.kt`
(blob `55dd9ece9a1030adba25d6b537d0b03826087f42`), in macOS
parameters — the boundary it implements is `VoiceEngine.kt`
(blob `93b54db8eaca3e67d41e7ab8b70c5f44d142e648`, already mirrored
as `MacVoiceEngine.swift` in cycle 69). String pins only — no WebRTC type imported, no
engine binary; the adapter itself is the next chunk once the
framework lands. Companion to cycle-69 `MacVoiceEngine.swift`
(boundary) and cycle-70 `MacVoiceEngineContract.swift` (framework
defaults + TODO-1..8); this file adds TODO-A1..A9, the
adapter-specific work list.

Pinned from the trunk adapter: factory initialise-once
(synchronised, memoised); ADM = framework default CoreAudio
(hardware AEC/NS/AGC OFF — software APM only); `applyVoiceProcessing`
re-applies the `MacVoiceApmConfig` plan; configuration
UNIFIED_PLAN / MAXBUNDLE / REQUIRE / GATHER_ONCE with `.maxBundle`
explicit (framework defaults BALANCED — the trap transfers);
permission gate first with a LISTEN-ONLY branch (trunk
`RECORD_AUDIO` -> macOS TCC mic authorisation, no capture track,
offer still receives audio); APM values as the `MacVoiceApmConfig`
plan, not `goog*` strings; track/stream ids `ARDAMSa0` /
`ARDAMS` verbatim; offer `OfferToReceiveAudio` true /
`OfferToReceiveVideo` false; data channel ordered + not
negotiated, "SLData", binary frames ignored, text UTF-8; SDP
callbacks bridged to `async throws` (`MacVoiceError`); `close()`
disposal order (listener nil, data channel, audio track, audio
source, peer connection), idempotent, per-step failure-isolated.

macOS-only findings, recorded not hidden:

- **Audio mode: NO equivalent.** The trunk saves/restores
  `AudioManager.MODE_IN_COMMUNICATION`; macOS has nothing to
  save or restore, and the engine must NOT emulate one (§7).
- **Audio-input entitlement MISSING.** `com.apple.security.device.audio-input`
  is NOT in `Linkpoint.entitlements` today (verified this cycle —
  the file has app-sandbox, network.client, network.server,
  files.user-selected.read-only only). TODO-A2: the first engine
  build adds it; without it the sandboxed app cannot capture the
  mic at all and listen-only is the only path. The entitlement
  file itself is NOT edited by this leg.
- **Continual-gathering ObjC spelling unpinned** (TODO-A6):
  value `gatherOnce` pinned, spelling not guessed.

The compileSdk 36 downgrade + AAR metadata waiver is
Android-toolchain-only — NOT copied. No iOS code was read or
copied; written from the trunk semantics directly. Spec section
appended to `docs/U32-VOICE-ENGINE-MACOS.md`.

### 2. Diagnostics surface — `Linkpoint/MacAutoBugReporter.swift` (new)

The macOS mirror of `AutoBugReporter.kt` (blob `b25450bfae63f2da9d38c3f7c41ab2659e9c5f63`) +
`BugReportModels.kt` (blob `5223db02081ccc0e410a4684e1fa1e23902dac81`): breadcrumbs (60),
SHA-256 fingerprint dedup, Filament material-compile records,
pending-crash prompt, endpoint rule (https or loopback http),
share/copy payloads, and the Android report schema itself
(`MacAutoBugReport`), field for field, with macOS values
(`macOSVersion`, `arch`).

NOT a second reporter: persistence + upload stay the ONE existing
implementation (`MacDiagnosticsCenter`, base schema v1). This
reporter adapts onto it — each capture also hands the event to
the center as a base-v1 report; the Android-schema JSON is never
posted. Full divergence table in `docs/DIAGNOSTICS-MACOS.md`
(cycle-73 section): two schemas (Android richer than base v1;
ingest acceptance of the Android schema UNVERIFIED), two
redactors (Android sanitizer wider — mfa/pass/cookie/circuit
keys, Bearer, email, URL creds, IPv4), fingerprint frame-format
fallback (Swift traces have no "at " prefix — falls back to the
title, the trunk's own fallback), previous-run exit inspection
NOT available on macOS (no `getHistoricalProcessExitReasons`
equivalent; `.ips` inspection is spec-only; the live path is the
crash-time signal handler), material records start empty (no
macOS compiler hook yet), share shape is macOS (Markdown file
for NSSharingService / save panel + NSPasteboard copy).

Compared against the staged base diagnostics package
(`bug-reporting-core/commonMain/diagnostics/` — read-only):
base `BugReport` is schema v1 (kind CRASH/ERROR/MANUAL,
detail/logTail/context); base `ReportRedactor` is two regexes.
The Android shell schema/sanitizer are the wider pair; macOS
mirrors each at its own layer and merges neither. Entitlements
UNCHANGED.

### 3. XR step-2 contract — `docs/U33-XR-STEP2-MACOS.md` (new, doc only)

The `OpenXrSessionManager.kt` surface (blob `c3db268a2940c357e95c363a01d16479dcdec1a5`) as a
contract/spec doc. The honest headline: the trunk surface is a
runtime probe + Android IMU head tracker, NOT a session — no
`xrCreateInstance`, no swapchain, no frame loop anywhere in the
file. The doc maps probe / startTracking / stopTracking /
recenter / sensor callback onto macOS (probe returns Absent —
no OpenXR runtime ships for macOS; no rotation-vector sensor —
tracking stays inactive, never a crash) and records session
creation, swapchain, and frame loop as ABSENT from the trunk
surface, not as work to invent. NO native code, no macOS XR
runtime decision (UNDECIDED — Joe's call, if ever), no design
treatment. The cycle-71 seam files are unchanged.

## Verification

Vectors: `hidden_files/cycle73-macos-vectors.py` — plain run
76/0/3 ALL PASS (3 pending are the `--landed` checks); `--landed`
run 78/0/1 ALL PASS (1 pending is R2.7 — the leg-start head pin,
superseded by the push; remote head `f8ae5dfc`, local `88bcd6a`,
tree `c01686bf`, verified after the push). R1: adapter
pins (track/stream ids, offer pair, ordered/not-negotiated,
disposal order, MAXBUNDLE, listen-only, audio-mode N/A),
diagnostics pins (schema fields, 60/50 caps, endpoint rule,
fingerprint fallback, five sanitizer patterns, previous-run
unavailable), XR pins (probe + IMU surface, three absent
pieces, runtime undecided). R2: trunk blob shas + Android head
`cb2c91d2` / tree `89e769aa`. R3: landed-Swift checks incl. the
balance scanner over every Swift file in the tree + scanner
self-tests. R4: pbxproj E0/E1 (live max re-verified: build files
DF, file refs DF) + tree discipline (133 + 2 = 135 Swift files).
R5: OpenSim probe (HTTP 404 = grid listening).

No Xcode compile on this VM — Apple proof pending. No live voice
leg, no engine framework, no live session attach
(`MacViewerSession` has no `connect()` yet), macOS XR runtime
undecided. Disk 39 GB free at leg start (BELOW the 55 GB floor;
source-only, no downloads; already reported once — do not
re-report). No direct localhost connection was opened by this
leg (OpenSim probe is the vectors script's HTTP GET to the
grid's fixed 9000; no 18777 bind needed).

## Still open

- U-32 engine adapter (the next chunk, once the WebRTC framework
  lands): TODO-A1..A9, incl. the audio-input entitlement
  (TODO-A2) and the framework pin (TODO-A8).
- First Xcode build; live session attach; U-67 IN PROGRESS
  (main session); Vercel ingest function deploy (bug-reporting
  delivery — incl. the open question whether the ingest accepts
  the Android schema).
- macOS XR runtime undecided; `.ips` previous-run inspection is
  spec-only; macOS material-compiler records hook unwired.
