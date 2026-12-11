# Mirror cycle 445 (macOS) — 5959400e sub-chunk A (core MCP)

Target: Android `5959400e1f409846bf418f3b11eb1c38b9743f84`
sub-chunk A ONLY (core McpRelayProtocol +268 new, McpProtocol
+316/-106, McpLocalServer +123/-22, McpPolicyController +37/-2).
NOT B-E (app relay/test-runner/bridge/UI/scene). PR80 lifecycle
(cycle 436) credited, not re-mirrored. Extracted via PAT patch.

## Landed
- `MacMcpCorePolicy.swift`: McpAccessScope (4, labels exact,
  summaries mac-translated), McpPermissionProfile (3, exact),
  APP_CONTROL/TESTING categories, execution-result
  imageBase64/imageMimeType content blocks (jpeg default),
  SERVER_VERSION 1.1.0, prop/objectSchema/emptyObjectSchema
  helpers, 13 added tools + 3 resources + run_full_app_qa;
  relay/public URL validation (wss/https enforcement, loopback
  ws, private-LAN http 10/172.16-31/192.168, userinfo block,
  metadata hosts 169.254.169.254/metadata.google.internal/
  metadata.goog/100.100.100.200/fd00:ec2::254 + 169.254/16
  link-local, /mcp normalization, default ports 443/80);
  relay frame envelope (ping->pong, pong/relay_ack no-reply,
  bearer verify, correlationId mcp_response wrap, -32700/
  -32001 errors, clientName trim/cap 48, unenveloped gate);
  server policy (scope/allowedPublicHosts/publicEndpointUrl
  mcpUrl, auth rate limit 5 failures/60 s per IP, verifyRawToken
  constant-time, Host/Origin allowlists, /health fields);
  applyPermissionProfile (floors: Guided->OFF, Full->ASK,
  stop_movement/read-only ALLOW) + audit redaction
  (password/token -> ***, 48/160 caps).
- `MacMcpCorePolicyTestVectors.swift`: pure vectors mirroring
  Android test additions (socket cases excluded, no live
  sockets). pbxproj IDs ...184/...185 unique (...12E untouched).
- Live-wired: MacMcpBridgeLifecycle start request + controller
  carry accessScope (menu-bar surface reads it); transport
  itself dormant — no MCP server in mac shell yet, honestly
  labelled, nothing auto-starts.

## Verification
- swift_balance ([],0) x3 via vectors.py import.
- Python mirror of LAN/profile/redaction logic.
- Apple proof pending — no Xcode compile on this VM.

## Catch-up
- G-445-1: base McpLocalServer/catalog consumption (U-67) +
  Settings/menu-bar scope/profile UI + relay client (B/C).
- G-445-2: Xcode/device proof, XCTest target for vectors.
- G-445-3: sub-chunks B-E in later cycles.

Remote: 817b6617cce95e177364dcd01860339bb76a2bd1, tree 5c612a14d9adc40cc7d094554b9e9bca353bdfe5 (verified equal local/remote, parent 6a6d8da8).
