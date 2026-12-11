# Mirror cycle 446 (macOS) — 5959400e sub-chunk B (app shell)

Target: Android `5959400e1f409846bf418f3b11eb1c38b9743f84`
sub-chunk B ONLY (McpOkHttpRelayClient +194 new,
McpAppTestRunner +308 new, McpSessionBridgeImpl +801/-4,
McpBridgeService +119/-20, ViewerHost +193/-6). PR80
lifecycle (cycle 436) and sub-chunk A core (cycle 445)
credited, not re-mirrored. Extracted via PAT patch vs parent
e3118ece. Prefs scope/URL storage included only where
ViewerHost/BridgeService read it; teleport-history
persistence + local-grid service are contract notes (C/D).

## Landed
- `MacMcpAppShellPolicy.swift`: relay connection state
  (Off default, Off (<label>) non-relay), client constants
  (4-wide worker pool, connect 15 s, read 0, ping 25 s,
  protocol 2025-03-26, Bearer + X-Linkpoint-Mcp-Protocol
  headers, linkpoint_ready hello, close 1000), validate gate
  (invalid publishes raw URL + reason and throws), backoff
  attempt cap 5 / delay 2,2,4,8,16, failure/closing labels;
  prefs migration (mcp_access_scope over legacy
  mcp_lan_enabled, URL trim + 512 cap, port 1024–65535);
  bridge-service residual (extras mcp_scope/mcp_public_url/
  mcp_relay_url, scope precedence explicit > LAN extra >
  pref, public-URL gate REMOTE_PUBLIC-only, advertised/bind
  per scope, mode labels, stopServerAndRelay order, channel
  "MCP Agent Server"); ViewerHost navigation telemetry
  (defaults CHAT/NONE/NONE/false/NONE, one stamp per request,
  report/consume) + restart rules; test runner (PASS/FAIL/
  SKIP, report JSON, suite normalize, 12-case all plan +
  probe, shaders alias, unknown suite zero cases/allPassed,
  token ≥22, URL guards, drawn/position predicates);
  session-bridge dispatch (13 tools / 3 resources), navigate
  validation (tabs/overlays, MORE implication, NONE clears),
  manage_session/settings/capture/assert/movement/teleport/
  social/wear vocabularies, clamps (draw 32–512, duration
  50–3000, message 1024, scene markdown 16000), RLVa error
  strings, JSON key sets.
- `MacMcpAppShellPolicyTestVectors.swift`: 132 pure checks.
  pbxproj IDs ...186/...187 unique (...12E untouched).
- Live-wired: lifecycle controller carries relayState +
  runningInfo (start publishes Connecting in relay scope,
  Off (<label>) otherwise; shutdown resets both),
  updateRelayState feed; MCP menu shows scope + relay lines.
  Transport/tool execution dormant — no MCP server, relay
  socket or session-bridge host in the mac shell yet (base
  U-67), honestly labelled, nothing auto-starts.

## Verification
- swift_balance ([],0) x4 via vectors.py import.
- Python mirror of backoff + case-plan logic PASS.
- Apple proof pending — no Xcode compile on this VM.

## Catch-up
- G-446-1: base McpLocalServer/session-bridge host + real
  URLSessionWebSocketTask relay client + Settings scope/URL
  UI (U-67; sub-chunk C).
- G-446-2: test-runner execution against a live host seam;
  teleport-history persistence + local-grid service (C/D).
- G-446-3: Xcode/device proof, XCTest target for vectors.
- G-446-4: sub-chunks C-E in later cycles.

Remote: 16383fbe6b96a1e426d5c6d83b412575a2a94dcb, tree 5a04537eb7d96a2eff06f32a5bc928e5846f3f65 (verified equal local/remote, parent 863f62a6).
