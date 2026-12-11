# Mirror cycle 449 (macOS) — 5959400e sub-chunk E (tests only)

Target: Android `5959400e1f409846bf418f3b11eb1c38b9743f84`
sub-chunk E ONLY: 11 test files, +1076/-0
(OutfitWearablesAndAttachmentTest +606,
McpServerAndPolicyTest +155, McpInternetAndBridgeTest +117,
FilamentAtmosphereMaterialsTest +52,
InventoryActionLogicTest +49, TeleportCrystalHeroTest +47,
TeleportSessionLifecycleTest +25, MobileDailyDriverTest +17,
DeclutterUiContractTest +1, SessionTest +2, SocialTest +5).
Sub-chunks A-D (cycles 445-448) credited, not re-mirrored.
Extracted via PAT patch vs parent e3118ece.

## Landed
- `MacMirrorTestPolicy449.swift`: pure decisions the E
  assertions exercise that were not already composed —
  wear-outfit session plan over the d5c1e82b decisions
  (COF attachment detach by unwrapped target only, outfit
  attachment rez target + 0x80, AgentIsNowWearing preserves
  mandatory Shape/Skin, drops replaced Undershirt, adds
  Tattoo by target; unloaded-target links classify via
  invType/flags), HUD layout pick (nearest depth wins, so
  zero-scale prim cannot shadow the valid corrupt-face prim),
  WorldPicker mouselook ignore rule (own avatar attachments
  skipped, third-person posed pick allowed), and the
  generalised .mat scan (8 fragment-only helpers barred from
  vertex stages, 47 GLSL ES reserved keywords barred from
  both stages, comments stripped, dropActive clean).
- `MacMirrorTestPolicy449TestVectors.swift`: 122 check call
  sites pinning every non-socket E assertion against the
  cycle 420-448 contracts (outfit/mesh/HUD/SceneStore
  multi-hop/WorldPicker, MCP host allowlist + 5-failure
  lockout + 65 s unlock + relay envelope + full-test profile
  floors + audit redaction + image blocks, prefs legacy
  mcp_lan_enabled migration + URL trim + catalog
  13 tools/3 resources, weather_precip flipUV/dropActive/
  premultiply + scans, inventory link labels/wearability/tap,
  teleport banner, recent filter/codec, declutter tags).
  pbxproj IDs ...192/...193 unique (...12E untouched).
- Audit redaction aligned to the E assertion:
  `password=<redacted>` (MacMcpCorePolicy + its 445 vector).
  FINDING for the Android loop: Android code still emits
  `password=***`, so its own new test assertion would fail
  as written; mac follows the test's stated contract.

## Excluded / dormant
- SessionTest (+2, FakeSim packets) and SocialTest (+5,
  recentLocations + teleportToHistoryEntry over a real
  socket) are real-socket — EXCLUDED, pending a live-session
  surface. No local socket was opened.
- No live session/scene/HUD/MCP transport in the mac shell
  yet (base U-67) — contract + vectors, honestly labelled;
  nothing auto-starts. macOS translation: outfit window/menu
  actions, mouse picking per window, Metal material bundle
  scan; no Android/iOS shell code copied.

## Verification
- swift_balance ([],0) x4 via vectors.py import form.
- Python mirror PASS: HUD depths (valid 0.975 < zero-scale
  0.99995), .mat helper/reserved scans, reserved count 47.
- Apple proof pending — no Xcode compile on this VM;
  vectors pinned, not executed.

## Catch-up
- G-449-1: live session wear verbs + scene/HUD renderer +
  MCP transport wiring when base surfaces land (U-67);
  Session/Social socket assertions then.
- G-449-2: Xcode/device proof, XCTest target for vectors.
- G-449-3: Android audit-redaction code/test mismatch
  (*** vs <redacted>) for the Android loop.

Remote: dd7971da25750ad738ea42031eb7620fc24351ee, tree 3d551e3282f6688c2d2dab3211f954ebf5c47cba (verified equal local/remote, parent d0dba309).
