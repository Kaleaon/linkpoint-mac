# Mirror cycle 506 (macOS): login HTTP reply size limit

Android PR #376 "Fix new-user login failure on large
HTTP XML-RPC replies" (merge 3b4a2710, feature
7ccdf21e on base 28352ca3, 7 files +384/-60), read
exactly via PAT (GH_LIMIT=1000000, uppercase GET).

Semantics (diff, not PR body): cap values were
already raised by ce10de8b (login 16 MiB,
seed/EventQueueGet 8 MiB; mirrored cycle 503 on
cycle 455 MacHttpByteCaps, both credited untouched).
#376 changes no cap value — its body claim "Caps
1 MiB -> 4 MiB" is absent from the diff and not
copied (it would regress the 8 MiB pins). New:
typed HttpResponseTooLargeException (maxBytes +
declaredLength, -1 unknown; declared/streamed/
chunked/cached-hit wordings exact) thrown by
readBoundedBytes, UrlConnectionHttp fixed+chunked,
CachingHttp (OkHttp inherits via readBoundedBytes);
LoginClient.login maxResponseBytes parameter
(default 16 MiB, require >= 0, threaded every
indeterminate hop) mapping the typed error to
LoginFailure reason=code="response_too_large",
mfaRequired=false, message naming the formatted
limit; Caps.fetchWithFeatures/fetch/EventQueue
maxResponseBytes parameters defaulting to the
8 MiB pins; grid-info/small caps stay 1 MiB.

Landed: MacLoginReplyCap506 policy (typed error,
cap resolution, bounded-read decision delegating
to 455/503, structured failure keeping metadata,
formatByteLimit) + 40 pinned vectors (pbxproj
288/289; 389 Swift = 389 buildFiles, 786 pbxproj
defs unique), and live shell wiring:
LoginError.responseTooLarge + mapFailure
"response_too_large" arm, so the desktop login
window surfaces it once base carries #376. Base
Http/login seam untouched (U-67); no ATS,
entitlement, or sandbox change.

Defects recorded, not copied: Caps/EventQueue
parameters unchecked for negative caps and any
parameter may raise past the pinned ceiling
(here: invalid on every surface; shrink/zero
legal); streamed overflow drops known
declaredLength; LoginFailure drops metadata and
conflates the 64 KiB error-shrunk effective cap
with the requested cap (kept distinct here);
formatByteLimit renders 1536 as raw bytes (1.5 KiB
here); only the login POST maps structured —
kept.

Verification: swift_balance ([],0) x4 via
vectors.py import; python mirror PASS (14 checks).
UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: base actual must throw the typed error /
pass these caps (U-67); first Xcode run executes
pinnedVectors506().

Remote: 036257830670e2f6192a0ffd04082b08de1511d2
(parent 36cfe730 fresh-read x2, tree bd930b79
verified equal local/remote, PATCH 200, compare
readback ahead 1, 6 files +570/-0).
