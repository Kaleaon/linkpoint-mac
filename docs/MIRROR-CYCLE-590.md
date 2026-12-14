# Mirror cycle 590 (macOS) — script wire-ID pin

Target: Android PR #800 (merge `65dcc304`, head
`7c532e9c`) — `Msg.ScriptAnswerYes` Low 189 -> **132**
(`0xFFFF0084`, NotTrusted Unencoded) and
`Msg.ScriptControlChange` Low 193 -> **189**
(`0xFFFF00BD`, Trusted Unencoded) per the official
message template; `Msg.RevokePermissions` stays Low
193 (`0xFFFF00C1`), so the old control-change value
also collided with it. PR #800 added all three to
`master_message_template_vectors.json` for
`WireConformanceTest`.

## Audit: defect absent on macOS

At mac main `2bb6e5d8`, code search finds no
`ScriptAnswerYes`, `ScriptControlChange`,
`ScriptQuestion` or `RevokePermissions` in this repo,
and the shell has no Msg/message-ID table: the base
owns the wire (same arrangement `ScriptDialog.swift`
documents for ScriptDialog Low 190/191). Nothing to
fix — so the correct IDs are pinned as a contract
instead, in macOS parameters only (no iOS shell code
or settings copied).

## Landed

`MacScriptWireIdContract590` + test vectors (pbxproj
ids 344/345):

- Canonical pin: name, Low number, wire id
  (`0xFFFF0000 | number`), big-endian bytes, trust,
  encoding, viewer-outbound eligibility
  (ScriptControlChange inbound-only), template blocks
  (AgentData+Data / Data / AgentData+Data).
- `violations(in:)`: any future shell-side table is
  checked deterministically — stale pre-#800
  assignments flagged by name
  (`stale:ScriptAnswerYes=Low189`,
  `stale:ScriptControlChange=Low193`), wrong
  number/trust/encoding/direction flagged distinctly,
  wire-ID collisions flagged as pairs (the 193 clash).
  Unpinned messages are out of scope.
- The pin is a guard, never an encoder: the shell
  must not build these packets; the base sends
  ScriptAnswerYes/RevokePermissions and receives
  ScriptControlChange.

macOS presentation: permission question as a sheet on
the session's key window only (no duplicate sheets in
sibling windows), Return/click Allow asks the base to
answer, Escape dismisses and sends nothing (never an
implicit revoke); Scripts > Revoke Permissions...
(Cmd-Opt-R) present-but-disabled with no live grant,
confirm-first when enabled; inbound control change
drives the per-window capture indicator (28pt,
keyboard-focusable). Sandbox/entitlements unchanged —
existing network.client covers the base circuit.

Verification: `swift_balance` via fixed `vectors.py`
import, python replica of the vector checks. No Xcode
here — **UNVERIFIED-ON-APPLE**.

Catch-up: G-590-mac-1 live wiring (permission sheet +
revoke menu + capture indicator consume the contract;
base adapter surfaces grants/control state),
G-590-mac-2 Xcode/macOS run.
