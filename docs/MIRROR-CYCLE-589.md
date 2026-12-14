# Mirror cycle 589 (macOS) — production transport boundary

Owed Android PR #756 leg (merge `2ece76dc`, 11 files
+563/-557; Win/iOS/Linux landed it cycle 588, macOS took
#694 then). `OkHttpAisTransport` deleted from production
`AisClient.kt`, reappears as `FakeAisTransport` in core
tests; `UrlConnectionHttp` (477 lines) deleted from
production `Http.kt`, now in core `testFixtures`;
`EndpointPolicy` doc lists only live transports.
Contract: one production HTTP stack, live AIS bridges
it (30 s), fake/legacy transports compile only where
tests do, in any build configuration. Mirrored to
Kaleaon/linkpoint-mac only; iOS shell code/settings not
copied.

macOS audit at `640b21ce`: no Fake/Mock/Stub transport
files in the tree (992 paths). Credited:
`MacTransportSecurityPolicy` (c469 endpoint/redirect/ATS
decisions), `MacHttpByteCaps` (c455),
`MacAisCofBatchPolicy`.

## Landed

`MacProductionTransportBoundary589` + test vectors
(pbxproj ids 342/343): transport kinds/targets,
honest-name rule, deterministic sorted manifest
violations, single-production-stack rule, endpoint-
policy subjects live-only, one shared AIS status
mapping (405/501 capability-unavailable, non-2xx error
with bounded Retry-After).

## macOS parameters

Mouse + keyboard, resizable multi-window: the boundary
is app-global — one URLSession stack per process shared
by every window; windows own session state, never their
own stack or double. Failure retry in the key window at
a 28 pt pointer target, keyboard-focusable, Return
activates; menu bar Connection > Retry (Cmd-R),
present-but-disabled when no retry is pending.
Sandbox: existing `app-sandbox` + `network.client` +
`network.server` (circuit UDP) +
`files.user-selected.read-only` entitlements are the
whole set — the boundary adds none, claims no ATS
exemption, and LAN/OpenSim goes through the explicit
ALLOW_LOCAL opt-in, never a raw-socket fallback. No
test target exists in this repo yet, so doubles have no
home here today; in-app TestVectors are pure checks,
not transports. Manifest file access, if ever wired,
goes through a user-selected panel.

## Defects not copied

A fake named for a live stack (`OkHttpAisTransport` was
a closure double) — doubles must carry honest
Fake/Mock/Stub names, production types must not.
Duplicated AIS status mapping in fake and live bridge —
one shared mapping here.

## Verification / catch-up

swift_balance ([],0) on both new files via vectors.py
import; python replica of the vector logic PASS.
UNVERIFIED-ON-APPLE (no Xcode here).

- G-589-mac-1: live wiring — manifest audit in CI/build,
  AIS bridge consumes the shared mapping, key-window
  retry + menu item.
- G-589-mac-2: Xcode build + macOS run.
- #540 remainder: closed on macOS at contract level in
  cycle 577 (`732f6d15`); nothing still owed there.
