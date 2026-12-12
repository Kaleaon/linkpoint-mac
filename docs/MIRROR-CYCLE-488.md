# Mirror cycle 488 (macOS): appearance wire + legacy bake sync

Android PR #148 "Fix appearance wire encoding, legacy bake
sync, and AvatarAppearance decoding" (merge
`f512f59a0fde9764a4469a9d38d883051d80bdbd`, 8 files
+556/-68), read exactly via PAT `gh.py`
(`pulls/148`, `pulls/148/files`, GH_LIMIT=1000000).

## Credited / genuine gap

Cycle 422/423 COF + AgentWearablesUpdate parse (msg
381/382/383), cycle 479 SSA/legacy branch, cycle 487 shape
editor already on macOS. #148 residual: zerocoded
AgentSetAppearance (Low 84) + WearableData, avatar size
estimate, baked-index slot map, client never sends
AgentWearablesUpdate (382 Trusted simulator-only),
once-per-login AgentWearablesRequest latch, legacy bake
handshake (AgentCachedTextureResponse Low 385, NULL
preservation, waiter vs direct appearance send), shared
send decision (params fallback, TextureEntry byte
preservation), AvatarAppearance (Low 158) decode guards
(9/12/17 B items, AttachmentBlock), empty-wearables rebake
shortcut. Note cycle 423's outbound-382 description is
superseded by #148: 382 is simulator-only, client sends
AgentIsNowWearing (383) only.

## Landed (macOS translation, not a copy)

- `Linkpoint/MacAppearanceWirePolicy488.swift` — pure
  policy above; desktop parameters: Appearance window +
  menu-bar status, Cmd-R rebake under the same rule,
  multi-window inspectors share one request latch.
- `Linkpoint/MacAppearanceWirePolicy488TestVectors.swift`
  — 16 pinned vector groups. pbxproj IDs 256/257.
- UNVERIFIED-ON-APPLE (no Xcode); swift_balance `([],0)`
  x2 via vectors.py import form.

## Defects / body inaccuracies recorded, not copied

1. PR body claims AgentCachedTextureResponse decode and
   WearableData were added by #148; the patch shows both
   pre-existed (guard tightened 18->17 B, hostname made
   optional). Mirrored the patch, not the body.
2. `estimateAvatarSize` (1.10-2.40 m linear) coexists with
   `computeAvatarSize`; the shared send path uses the
   bounding-size helper, not the new estimator — flagged
   for base unification (U-67), both pinned here.

## Catch-up

Host/base wiring: circuit zerocoded send, session latch +
handshake verbs (U-67), Appearance window status; Xcode
vector run.

Remote: 424cf1603e45721c37c7b3f240d89a1a616a4eb2, tree 2bbfaee63d5152d5188d55791d8664fbb98f77e7 (verified equal local/remote, parent 650d549a, 4 files, tmp ref deleted 404).
