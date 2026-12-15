# Mirror cycle 613 (macOS) — Apple PR #207 social/profile/contacts/llTextBox

Origin: Kaleaon/Linkpoint-Apple PR #207, commit 722483d7
(16 files, +2299/-310 at merge 2c8cad21), Apple head c319a87d.
Audited at linkpoint-mac bbd72fea: no ResidentProfile,
ContactsDirectory, SocialChatStore, FriendRow, LocalContact,
replyForText, AgentProfile, or requestProfile anywhere in the
mac tree (code search 0 each); llTextBox validation existed
(ScriptDialog.swift marker + 254-byte cap) but valid text was
blockedOnBase (O-SCR-1).

Landed (macOS parameters — resizable auxiliary window /
inspector + menu-bar People commands, mouse+keyboard, desktop
contacts table; never iOS touch/sheet/safe-area copies):

- `Linkpoint/MacSocialProfile613.swift`: profile model
  (details/picks/groups/edit draft/muted entry, nilUUID
  unresolved identity, nil-image dropping), builder name/group/
  bio resolution, initial/refresh load-state mapping,
  generation-guarded fetch application, profile action set
  (self edit+copy; other message/copy/add-remove/pay/offer/
  mute-unmute; nilUUID none), pending-gateway honesty
  (disconnected = failed, no live verb = unsupported, verbatim
  origin messages), live-only optimistic mutations,
  AgentProfile LLSD codec + capability URL, allow_publish
  bit + 12-pick cap, unified contacts merger (UUID-then-name
  match consumed once, friend/online/name sort, query over
  name/UUID/notes/SLurl), llTextBox reply outcome
  (sent/refused, dequeue only on sent, marker substitution).
- `ScriptDialogSessionAdapter.answerDialogText` now validates
  through that policy (mac refusal wording preserved); valid
  text still returns blockedOnBase until the base
  PendingOffer reconstruction constructor is confirmed on
  first Xcode build (G-613-1) — no ChatFromViewer substitute.
- `Linkpoint/MacSocialProfile613TestVectors.swift`, pbxproj.

Origin defects not copied: nilUUID profile stuck in .loading
(refresh early-returns); fetch completion guarded by id only
(stale same-id overwrite); test mock capabilityStatus typed
CapabilityStatus vs protocol CapabilityAvailability.

Catch-ups: G-613-1 live base wiring (requestProfile/picks,
friend/teleport/mute verbs, muteStore collector, AgentProfile
PUT, PendingOffer text reconstruction + respond, profile
window + contacts table surfaces, asset-image fetch honoring
No-Asset-Fetch); G-613-2 Xcode/Appetize + on-device proof.
UNVERIFIED-ON-APPLE (no Xcode in this sandbox).
