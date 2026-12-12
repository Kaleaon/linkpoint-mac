# Mirror cycle 496 (macOS): PR #232 avatar_lad + AgentPreferences hover

Android PR #232 "Use static avatar_lad table and
AgentPreferences hover height" (merge cc6ee392, head
0ea57787, base 5bdff57c, 15 files), read exactly via PAT
gh.py (pulls/232 + pulls/232/files, GH_LIMIT=1000000).

Body vs patch: body claims count 218->254, 17 curated
sliders, IDX_HOVER removed. Patch: STANDARD_PARAM_COUNT
stays 249, IDX_HOVER stays 248 (id 11001), byte 50 is Hair
Sides (id 134), TRANSMITTED_PARAM_IDS built from existing
wire-params table, IDX_WAIST_HEIGHT=IDX_HIP_LENGTH=200
(id 842), extraHoverZ decode removed, rig hover =
AppearanceHover only, hover POSTs {hover_height} LLSD XML
to AgentPreferences cap (Caps.WANTED += AgentPreferences),
never AgentSetAppearance, teardown clears override + cancels
pending job, actual bounding size in AgentSetAppearance,
serverVisualParamsReceived + authoritative flag, reactive
editor adoption, shape-tab hover slider -0.50..0.50 snap
<0.015, reset enabled >0.004. Mirrored the patch.

Credited, not duplicated: cycle 487 shape editor, 488
appearance wire, 489 IDX_HEIGHT=25/id 33 + baked slots,
QuickPrefs hover persistence/clamp.

## Landed (macOS translation)

- `MacHoverAgentPreferences496` + vectors (pbxproj 270/271):
  hover decision (clamp ±0.5, post/local/pending/rejected),
  generation supersede, pending flush, failure retention,
  teardown clear, slider snap/reset, rig hover ±2 single
  source, bounding-size resolve (actual > computed >
  default 0.45/0.6/1.75, validated), transmitted-param
  table as exact 249-permutation with lookup,
  serverVisualParamsReceived stickiness, adoption guard +
  normalize to exactly 249.
- Desktop: session-actor-owned policy shared by resizable
  Appearance windows/inspectors + menu-bar Avatar menu,
  slider+stepper/keyboard intents, Cmd-0 reset. No iOS copy.

## Defects not copied

1. NaN survives coerceIn — non-finite rejected.
2. Override set before selfId check — no self, no override.
3. Cap-absent/POST failure silently drops sync — pending
   retained for retry, local offset kept.
4. Transmitted table enumeration vs declared wireIndex
   unvalidated — exact permutation or rejected whole.
5. Bounding size unbounded above — implausible falls back.
6. Adoption keyed only on dirtySlots — any local edit blocks.
7. Incoming params >249 kept long — normalized to 249.

Catch-up: live AgentPreferences POST + Appearance window
wiring (base U-67), Xcode build/vector run.

UNVERIFIED-ON-APPLE (no Xcode); swift_balance ([],0) x2
(vectors.py import form). Disk 65 GB free. Base untouched.

Remote: 2d00acd537559814b10c0d4fbe105279c52aeceb, tree cdc339205576e6d755087048d9669a6c3d9c79b5 verified equal to local c6ffeca tree, PATCH main 200, parent ff465310, tmp ref deleted 404.
