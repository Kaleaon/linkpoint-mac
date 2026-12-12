# Mirror cycle 469 (macOS) — PR #296 transport SSRF / login redirects / HTTPS

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE. Builds on remote 2477b391 (468 record).

## Target

Android PR #296 merge 1cf86c091fa79ee770cbce799b2a791463962d47
"Harden transport SSRF, login redirects, and HTTPS security"
(70 files +1665/-371 vs first parent 66c7f33f, read exactly
via PAT): new core EndpointPolicy (PUBLIC_ONLY default,
ALLOW_LOCAL opt-in, dynamic provider; blocks loopback,
RFC1918, link-local, CGNAT 100.64/10, ULA fc00::/7,
fec0::/10, multicast, unspecified 0/8 + ::, reserved
240/4, IPv4-mapped ::ffff:0:0/96; exact loopback literals
only, spoofed names never match; resolve-and-validate
every address, connect to the validated address), both
Http transports manual bounded redirects (follow off, max
5, 301/302/303/307/308, no https->http downgrade, no
cross-origin POST redirect, Authorization/Cookie stripped
cross-host, 303 + 301/302-on-POST -> GET body dropped),
OkHttp pinning Dns, raw-socket HTTPS endpoint
identification, login requireHttpsOrLoopback +
validateLoginRedirectTarget (same registrable domain incl.
multi-label suffix table, code redirect_blocked, private
target only when initial was local), Caps seed/capability
filtering, Circuit/ViewerSession sim-address validation,
ViewerHost per-grid policy (local / explicit-local custom
only), OSgrid/Kitely built-ins to https, cleartext=false
network security config (debug loopback exception).

## macOS translation

No OkHttp / network_security_config / 10.0.2.2 copy: the
emulator alias is just private 10/8 here and stays blocked
under publicOnly. Cleartext analogue is ATS — Info.plist
has no NSAppTransportSecurity exemption and none is added.
URLSession cannot pin DNS; core Http/login/caps/circuit
seams are base-owned (U-67). MacHttpByteCaps (455) credited,
untouched.

- `MacTransportSecurityPolicy.swift` (new): pure decisions —
  IP literal parsing (v4/v6 incl. dotted mapped tail),
  non-public range tables, loopback/mapped literals,
  explicit-local URL, strict http(s) parse (userinfo/host/
  port), requireHttpsOrLoopback, resolved-address verdict,
  literal URL verdict, caps filtering, circuit verdict,
  per-grid policy selection, redirect-hop decision,
  login same-site decision + registrable domain.
- `MacTransportSecurityPolicyTestVectors.swift` (new):
  pinnedVectors469(), 46 check sites.
- Live-wired: `LinkpointGrid.osgrid/.kitely` login URLs now
  https (CoreLoginService); `MacUpdateChecker` release and
  asset URLs must pass requireHttpsOrLoopback
  (allowLoopback: false) before fetch/download.
- pbxproj IDs ...224/...225.

## Gaps

- G-469-1: resolved-address enforcement + connect-to-
  validated-address inside base transports (U-67); shell
  pins the verdict function only.
- G-469-2: URLSession redirect delegate enforcing
  redirectDecision per hop on shell-owned sessions
  (update checker today relies on ATS + https gate);
  needs Xcode to verify delegate wiring.
- G-469-3: first Xcode run executes pinnedVectors469().

Verification: swift_balance ([],0) x4 via vectors.py
import; Python mirror of the range tables PASS. Vectors
pinned, not executed.

Landed: remote 11628f3714afba81ba2bd81817e3d0892ebc39ab
(parent 2477b391, tree dd50e4dc3d205146d68abd46e29c2bd115c2b85d
== local, PATCH 200, head/commit readback verified).
