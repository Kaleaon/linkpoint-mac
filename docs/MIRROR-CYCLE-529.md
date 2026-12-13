# Mirror cycle 529 — macOS leg

Origin: Android PR #388 "Add temporary and permanent object/avatar
derender with Asset Blacklist manager" (merge 2969e570, head 3efaaac5,
base 5486102b; 19 files, +1518/-36). Core `AssetBlacklistStore`:
typed Object/Avatar/Texture/Sound entries, temporary session-only vs
permanent persisted per account/grid, self-avatar + zero-UUID
rejection, permanent shadows temp, promote temp->permanent, restore
removes both scopes, temp cleared on logout/disconnect/region-handle
change, permanent reloaded on CONNECTED, JSON codec (5000 cap,
160/120-char name/region caps), parent-chain derender check to depth
8 feeding scene culling and picking, manager screen with
All/Temporary/Permanent scope + type + search filters and Restore.

Existing macOS coverage credited: AreaSearch `isDerendered` flag,
`MacAssetBlacklistFile` (UUID-only Application Support text file),
AreaSearchSessionAdapter load/save. Typed entries, temp/permanent
split, metadata, codec, chain check, and manager filter model were
missing.

Landed: `Linkpoint/MacAssetBlacklistPolicy529.swift` +
`MacAssetBlacklistPolicy529TestVectors.swift` (pinnedVectors529)
+ pbxproj entries (IDs ...2B8/...2B9, defs unique verified).

macOS translation: value-type store for an @MainActor observable
wrapper, right-click/menu-bar context actions (Derender (Temp) /
Derender (Perm) / Restore), resizable manager-window row model,
Application Support per-account file stem. No iOS/Android shell copied.

Origin defects recorded, not copied: unknown type wire key silently
defaults to OBJECT (here: parse nil, codec drops the row); malformed
persisted JSON silently decodes empty, so a later save would wipe the
blacklist (here: `malformed` flag + dropped-row count for the host to
surface); store init filters zero but not self (here: self filtered);
version/publish bumps on duplicate overwrites and no-op reloads,
invalidating renderer caches for nothing (here: change-only bumps);
store itself uncapped while the codec truncates at 5000 (here: cap
enforced in the store); timestamp-only sort leaves ties to map order
(here: deterministic tie-breaks); parent walk relies on the depth cap
alone against cycles (here: visited set).

Shared-core candidate (base untouched, U-67): typed blacklist
entry/snapshot/codec + chain check belong in linkpoint-base
commonMain once U-67 lands; this shell policy is the macOS contract
until then.

Landed head: fb0dac4d48312ce0301d3459adceaeaa0c6a9d83
(record-filled s1185; Xcode/Appetize verdict still owed,
G-529-2 open on macOS).

Catch-up: G-529-1 live wiring (observable store wrapper, context-menu
actions in the world window, manager window, culling/picking/particle
consumers, Application Support persistence replacing/extending the
UUID-only file); G-529-2 Xcode/Appetize verdict. UNVERIFIED-ON-APPLE.
