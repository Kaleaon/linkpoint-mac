# Mirror cycle 505 (macOS): DNS-rebinding pinning

Android PR #369 "Pin validated IP addresses in
UrlConnectionHttp to prevent DNS rebinding" (merge
8f6955cd, feature 0c3739fc parent bfc2a50d, in
delta 30a0456e..44013776; EndpointPolicy.kt
+53/-20, Http.kt +135/-100, new
UrlConnectionHttpDnsRebindingTest.kt +242), read
exactly via PAT (GH_LIMIT=1000000, uppercase GET).
Rest of delta (#329/#345/#352/#363/#374) outside
this bounded chunk.

Semantics: EndpointPolicy gains an injectable
hostResolver + internal withResolver test seam;
resolveAndValidate resolves once, blocks
loopback/mapped literals pre-resolve under
public-only, validates every address, returns the
list. UrlConnectionHttp drops HttpURLConnection
(which re-resolved after validation — the
rebinding hole; old raw fallback also re-resolved,
first address only): every verb now connects via
pinnedSocketRequest to the validated list only.
Exactly one lookup per hop — redirect hops carry
validateRedirectHop's returned addresses. Connect
tries addresses in resolver order (no dedupe),
full timeout each, only connect failures fall
through, all-fail rethrows the last error.
TLS peer name and Host header derive from the
original host (IPv6 bracketed, default port
omitted), never the pinned IP. Request head:
caller Host/Connection/Content-Length dropped,
default Content-Type only with a body,
Content-Length only with a body or POST/PUT/
PATCH. Interim 1xx except 101 skipped; redirects
301/302/303/307/308, max 5, blank Location final,
cross-host strips Authorization+Cookie, 303 and
301/302-on-POST rewrite to GET.

Landed: MacDnsPinning505 policy + 24 pinned
vectors (pbxproj 286/287), reusing cycle-469
MacTransportSecurity469 ranges/redirect decision
(credited, untouched). URLSession cannot pin DNS
and the core Http seam is base-owned (U-67), so
this pins the pure decisions + a scripted
simulator mirroring Android's rebinding tests;
live pinned transport is base/Network-framework
work. No ATS exemption or entitlement change.

Defects recorded, not copied: unsanitised caller
headers/method/path allow CRLF injection (now
every verb, not just the old fallback) — rejected
here; EndpointPolicy.dynamic drops a custom
resolver; per-address full timeouts have no
aggregate deadline (live transport owes one).

Catch-up: owed bfc2a50d..bca61a0a slice;
#384/#375/#362/#358, #377/#343, rest of
30a0456e..44013776 (#329/#345/#352/#363/#374);
live pinned transport + base U-66/U-67.

Verification: swift_balance via vectors.py import;
python mirror PASS. UNVERIFIED-ON-APPLE.

Remote: 09be5e163d0d8c6afa6413c094597477327b04de
(parent b2b9043f fresh-read x2, tree d23d2b6a
verified, PATCH 200, readback 4 files).
