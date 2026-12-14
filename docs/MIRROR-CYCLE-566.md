# Mirror cycle 566 (macOS): wearable UDP persistence

Origin: Android PR #537 (merge `b66738fd`) "Unify wearable save
flows onto acknowledged UDP persistence pipeline" — ViewerSession
+512/-471 plus an 8-test WearableUdpPersistenceTest. All wearable
saves run CreateInventoryItem -> AssetUploadRequest (+ outbound
Xfer over 1000 bytes) -> UpdateInventoryItem ->
UpdateCreateInventoryItem / BulkUpdateInventory confirmation with
bounded folder-refresh fallback (1500 ms waits, 4 polls at
450/600 ms). Wearables never route to NewFileAgentInventory;
timeouts and NULL_UUID replies fail retryably, nothing fabricated.

Landed: `Linkpoint/MacWearableUdp566.swift` +
`Linkpoint/MacWearableUdp566TestVectors.swift` (pbxproj FC/FD).

macOS translation only (Kaleaon/linkpoint-mac): mouse + keyboard
(Save / Save As… menu-bar commands, Command-S / Shift-Command-S,
Return confirms the name sheet, Escape cancels sending nothing),
multi-window resizable UI (save sheet attaches to the owning
window; per-session pending registries), menu bar (commands
disabled while a save is in flight), sandbox (asset disk cache in
the app container Caches directory; no user-selected file, no
security-scoped bookmark). No iOS touch/single-window/safe-area
parameters, no Android shell code.

Contract: assetType 13 body part / 5 clothing, invType 18, exact
wearableType code; folder explicit -> Body Parts/Clothing
(typeDefault 5) -> root -> retryable failure; shared delivery
matching for creations (callbackId / transactionId) and updates
(callbackId / transactionId / (itemId, assetId)), callbackId 0
and NULL_UUID never match, pending updates capped at 64 and
cleared on logout; copy saves reset permissions (base/owner
PERM_ALL, group/everyone 0, next-owner 32-bit masked, creator =
owner = agent) and sale info; disk-cache fetch
(wearable_bodypart_/wearable_clothing_ keys, legacy wearable_
shape key) aborts retryably on missing/corrupt existing asset;
checked COF sync before wearing/baking.

Origin defects not copied: folder-refresh fallback accepting the
first new same-type item regardless of name; transactionId alone
resolving an update against any item; silent eviction of the
oldest pending update past 64; unbounded mutable timeouts/poll
counts; blank wearable names passing through.

Verification: swift_balance via fixed Apple vectors.py import;
Python replica of the vector logic. No Xcode here.

UNVERIFIED-ON-APPLE. Catch-ups: G-566-mac-1 live wiring
(ViewerSession-equivalent pipeline, menu commands, name sheet,
container cache, COF sync); G-566-mac-2 Xcode/Appetize compile +
on-device check. Still owed on macOS, not folded in: #573 test
infrastructure, #487 gyro (cycle 561, flag-blocked).
