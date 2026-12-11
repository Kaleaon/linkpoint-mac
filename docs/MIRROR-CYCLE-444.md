# Mirror cycle 444 (macOS) — PR68 SafeListItem narrow rows (residual)

Target: Android PR68 merge `dfa9fe26c89cfcc237f3cf00268e6c686547a6d5`
(parents 0cb89702 + 59773f46, 6 files +710/-58, Material3 ListItem
negative-width crash #46). Extracted via PAT full patch.
RESIDUAL ONLY: cycle 428 already landed SafeListItem slot budgets,
`MacSafeListRow` and the raw-row ban (MacInventoryView.swift,
`MacSafeListRowPolicy428`) — credited, not re-mirrored.

## Landed
- `MacSafeListNarrowRows.swift`: PR68 per-surface decisions —
  Chat 1/1 inline, GroupChat 1/1 conditional-badge trailing
  (absent when no notice/Live), Friends 1/1 bottom scroll row
  (32/12), Radar 1/2 bottom (8/8/2), Contacts 1/2 inline,
  Blocked 1/1 inline, Objects bottom (16/16/8); general rule
  >1 action never widens trailing. Original layout-test
  geometry over credited 428 budgets (intrinsic width, content x).
- `MacSafeListNarrowRowsTestVectors.swift`: PR68 cases 428 did
  not cover — 360 crash shape (content 0), extreme-width sweep
  0…411, unbounded intrinsic 300×68, tight height 40, normal
  budget 240 / placements 52/304 — plus spec/placement vectors.
  pbxproj IDs …182/…183 unique (duplicate …12E untouched).
- Live-wired narrow truncation: MacGroupChatView session row
  (name/preview tail, name takes remainder, badges conditional),
  MacMoreHub section rows (icon/chevron fixedSize, label/subtitle
  tail), MacChatLogView (sender/channel tail; body still wraps),
  MacPresenceViews alt-account row (name/grid tail).

## Verification
- swift_balance via vectors.py import on touched Swift files.
- Python mirror of vector math.
- Apple proof pending — no Xcode compile on this VM.

## Catch-up
- G-444-1: Friends/Radar/Objects/Contacts/Blocked list surfaces
  do not exist as macOS list views yet — specs pinned, apply
  bottom-scroll-row when those windows land.
- G-444-2: Xcode/device proof.
- G-444-3: base untouched (U-67).

Remote: c570bcfb7b8f75a4ec4594cd38cd2fc5f1028cf9, tree 957af2df951037c3465b1b6f616938f1d043d859 (verified equal local/remote, parent 333786d7).
