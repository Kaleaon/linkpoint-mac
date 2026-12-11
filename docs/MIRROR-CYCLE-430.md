# Mirror cycle 430 (macOS) — capability-gone (seed/ExtEnvironment 404/410)

Target: Android `4fb59a32d6fb8802cef253ec697e024f4da0313d`
fix(caps): seed/ExtEnvironment 404/410 = capability-gone,
not retryable. Disk 67 GB free. Base untouched (U-67).

## Contract (Android 4fb59a32)

- Seed / ExtEnvironment HTTP 404/410 = capability gone, not
  a transient failure: typed `CapabilityGoneException`.
- Classified PermanentFailure: non-retryable, exactly one
  attempt, one `*_GONE` telemetry event, no bug report.
- Supervisor drops stale caps, re-probes the seed with
  doubling backoff, and disconnects for auto-relogin if the
  seed is still gone.
- Gone ExtEnvironment: reported once, forgotten, never
  disconnects.
- Teardown clears cap URLs.

## Landed (macOS translation)

- `Linkpoint/MacViewerSession.swift` (already in project,
  no pbxproj change; shared fileRef ...12E defect noted,
  untouched): `MacCapabilityKind430` (seed / extEnvironment
  / other), `MacCapabilityGoneException430` (constructible
  only on 404/410), `MacCapabilityGone430` PermanentFailure
  pins (non-retryable, maxAttempts 1, no bug report),
  exact telemetry codes (CAPS_FETCH_GONE /
  ENV_FETCH_GONE / generic "<taskCode>_GONE"), doubling seed
  re-probe backoff (base*2^probe, probe from 1: 2s..64s at
  1s base, MAX_SEED_GONE_PROBES=6, disconnect on the 7th
  gone answer; constants cross-checked against the iOS
  leg's exact Android read), restoring/disconnected notices, per-window `Supervisor`
  (seed gone drops all stale cap URLs -> bounded re-probes
  -> disconnect-for-auto-relogin into the cycle-426
  last-location relogin; ExtEnvironment gone forgotten once,
  only its URL dropped, never disconnects, repeats ignored;
  other caps drop only themselves; successful re-probe
  installs fresh caps and resets budget; teardown clears
  all cap URLs + flags), 17 pinned vectors.
- macOS parameters: per-window/session state, disconnect
  surfaces in that session's login window with the cycle-424
  persistent notice, menu-bar reconnecting status; no modal
  storm, no iOS copy.
- Contract/policy only: live caps supervision stays
  base-verb-gated (U-67 — no caps-supervisor verb in base
  yet); no live re-probe faked.

## Verification

- swift_balance ([], 0) on MacViewerSession.swift
  (vectors.py imported as module, swift_balance called
  directly).
- Policy cross-checked in a Python mirror (8/8).
- No Xcode/swiftc — Apple proof pending, UNVERIFIED-ON-APPLE.

## Catch-up

- Wire Supervisor into the live caps/session path when base
  lands the caps-supervisor verb (U-67); retire shell copy
  then. Compile + run vectors under Xcode on a Mac.

Landed: remote `c70f190a51b06fb184e5ac510a06bf740c474213`
(parent `2919835c`, tree
`e0eaf552d70bf64c3f70d2344b65e579614ae48c` == local tree),
verified by fresh branch readback.
