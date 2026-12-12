# Mirror cycle 491 (macOS): PR #177(b) parcel-admin gating

Android origin read fresh via PAT (`gh_commit.py` /
`gh_file.py`, merge `f9413493`, shipped v2.0.0.346;
Android head `f1e2af0f`): Models.kt `ParcelGroupPowers`
+ `canManageParcel`, ViewerSession parcel verbs,
ParcelAdminScreen, ParcelPermissionsAndSyncTest,
strings_settings.xml. Cycle 490 mirrored #177(a)
confirm/Undo; this is the excluded (b) half, including
its return-objects confirm buttons.

## Android (b) semantics pinned

- `canManageParcel(parcel, selfId, groups,
  estateOwnerId, isGodlike)`, check order: no parcel /
  `localId < 0` denies everyone; godlike passes (even
  before the self check); nil/zero self denies; estate
  owner passes (even for an unowned parcel); nil/zero
  owner denies; direct owner passes; otherwise the
  group whose id equals `ownerId` must hold ≥1 of the
  17 `MANAGE_PARCEL_MASK` powers (bits 15–23, 25–29,
  33, 34, 48; SESSION_MODERATOR 37 excluded). Powers
  decode from AgentGroupDataUpdate into `GroupInfo`.
- UI: ParcelAdminScreen tabs (General / Options /
  Access & Return / Terraform / Estate) stay navigable
  read-only — readonly banner ("Read-only: only the
  parcel owner or authorized group officers…"), fields
  readOnly, switches/buttons `enabled = canManage`.
- Session: `updateParcelProperties`,
  `updateParcelAccessList`, `returnParcelObjects`
  refuse unauthorized (return false, state untouched,
  revision unchanged — pinned by
  ParcelPermissionsAndSyncTest).
- Return objects: Others (8) / Group (4) behind the
  #177(a) ConfirmDestructiveDialog, cannot-be-undone
  copy; owner return (2) exists in the verb, no UI.

## Defects recorded, not copied

- `terraformLand` is not session-gated on Android
  (button-only). Mac guard set includes terraform.
- Session `canManageParcel()` never passes `isGodlike`
  — godlike path dead in the shipped session. Predicate
  keeps the parameter; wiring must pass it explicitly.
- Coarse mask: any one power (even LAND_ALLOW_FLY)
  grants full admin incl. ban/return. Kept for parity;
  per-action refinement is a base decision.
- Group lookup ignores `groupId`/`isGroupOwned`
  (set-not-deeded parcels grant officers nothing);
  estate managers excluded, only estate owner. Kept
  verbatim.

## macOS credit (already present, not duplicated)

Cycle 18 VoiceModeration (parcel view, group-power
lookup, SESSION_MODERATOR, recompute-never-cache rule);
cycle 464 parcel directory/inspector + teleport plan;
More-hub PARCEL destination + layout panel id "parcel"
+ root dispatcher (no panel content until now);
cycle 490 confirm policy (destructive never default).

## Gap landed this cycle

- `MacParcelAdminGate491` + test vectors (pbxproj
  suffixes 260/261): powers + 17-bit mask, authority
  classification in Android check order, 7 mutation
  surfaces sharing the one predicate, session mutation
  verdict (allowed / noParcel / notAuthorized),
  return-objects 8/4 spec with verbatim copy + confirm
  required + never default, readonly/not-authorized/
  waiting copy verbatim. Vectors mirror
  ParcelPermissionsAndSyncTest cases plus mac rules.
- Live wiring where safe: docked panel "parcel" now
  renders `MacParcelAdminGateView491` (waiting +
  readonly banner + disabled Return Others/Group,
  Android testTags as accessibility identifiers);
  menu-bar Land menu with Return Others…/Return Group…
  present-but-disabled via `landMenuItemsEnabled`
  (macOS menu convention; window opens read-only for
  everyone, mutations gate).
- Honesty: base (U-67) exposes no parcel state, group
  powers, or parcel verbs to this shell, so panel/menu
  ship in the no-parcel gate state; enablement follows
  the predicate unchanged when base lands them.

Catch-up: live parcel/group/estate inputs + verbs from
base; General/Options/Access/Terraform/Estate tab
content; return-objects confirm alert on the owning
window once the verb exists; Xcode build proof.

UNVERIFIED-ON-APPLE (no Xcode); swift_balance clean on
all 4 changed Swift files (vectors.py import), python
mirror vectors 19/19. Base untouched (U-67), iOS repo
untouched, shared Apple STATE.md untouched (iOS leg
owns it this cycle). Disk 65 GB free.

Remote: fcc3386ee585ca7a521df781f84fe2af33ae38f2, tree 64f2cf6cf97251f86c9bec69d951969508fba81f (verified equal local/remote, parent 37ea8c65, 6 files, tmp ref deleted 404).
