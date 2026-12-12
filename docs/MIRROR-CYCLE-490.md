# Mirror cycle 490 (macOS): PR #177(a) confirm-destructive + 5s Undo

Android origin read fresh via `gh.py` (GH_LIMIT=1000000):
merge `f9413493` (31 files, shipped v2.0.0.346) =
"Confirm irreversible server/cache actions, add 5s Undo
for local resets, and gate parcel admin permissions".
Split (a) mirrored here; (b) parcel-admin gating is the
next cycle and is excluded, including its return-objects
confirm buttons.

## Android (a) semantics pinned

- `ConfirmDestructiveDialog`: standard modal for
  irreversible server/session/credential/cache-root
  actions; error-coloured confirm, Cancel dismiss,
  48dp buttons. Call sites: logout (Root), delete
  object (WorldActionSheet, BuildStudioSheet), cache
  root switch + clears (CacheSettingsSection), audio
  bucket clear (SoundScreen), shader cache clear
  (BugReportUi), delete AO set (WorldAoDrawer), rotate
  MCP token + clear audit log (McpControlCenterScreen),
  remove saved account (PresenceAndLogsUi), custom pose
  delete (PoserDrawer).
- `showUndoSnackbar`: `UNDO_SNACKBAR_TIMEOUT_MS = 5_000`;
  snapshot-before-reset, Undo restores; call sites:
  contact delete (`saveContact(removed)`), bug-report
  clear (`snapshotReports`/`restoreReports`, round-trip
  tested incl. re-persistence), controls Clear Pad +
  Reset Defaults, shape reset-to-neutral, poser Reset
  All (`restoreAvatarPose`). Shell-level host so the
  offer survives recomposition; 48dp Undo target.
- Defects recorded, not copied: the timeout job
  dismisses whatever snackbar is current when it fires
  (a stale timer can kill a newer offer); the default
  Undo label is a hardcoded English string despite a
  `shell_undo_action` resource; no dismiss action;
  guard tests are largely source-string contracts.

## macOS credit (already present, not duplicated)

Clear-all-caches and clear-saved-passwords already
confirm with destructive + Cancel alerts
(MacCacheSettings); inventory permanent-delete and
chat-log clear already confirm; object-contents remove
already carries cannot-be-undone copy. Poser/Director
undo stacks (64/100 steps) are editor undo, a different
surface from the 5s reset offer.

## Gap landed this cycle

- `MacConfirmUndoPolicy490` + test vectors (pbxproj
  suffixes 258/259): guarded-action / undoable-reset
  classification (11 + 6, unknown keys fail safe to
  confirm), 5.0s window, desktop parameters — confirm
  is never the default action (Return cannot confirm),
  Cancel is cancel-role (Escape), Undo banner is
  bottom-trailing of the OWNING window with Command-Z
  scoped to that window while live (multi-window: no
  app-global snackbar host, another window's Command-Z
  never consumes the offer), 28pt pointer floor instead
  of Android's 48dp touch rule. `MacUndoOfferState490`
  is the per-window state machine: one pending offer,
  replacement kills the old offer, generation-checked
  expiry (stale-timer defect fixed), undo at/past the
  deadline refused.
- Live confirm wiring where macOS had none: saved-
  account removal (context menu + Remove selected
  profile, names account + grid + Keychain hash),
  per-bucket cache Clear, pose-file Delete, account-hub
  Log Out (also drops its `.defaultAction` shortcut —
  Return used to log out), and menu-bar Log Out
  (alert on the main window, Android logout copy).
- Live Undo wiring: Game Controller "Reset to viewer
  defaults" (the macOS controls-reset analogue)
  snapshots settings, resets, and offers the 5s
  bottom-trailing Undo banner + Command-Z; expiry is
  generation-checked and drops the snapshot.

Catch-up: remaining Android (a) surfaces with no macOS
counterpart yet (delete object, AO-set delete, MCP
rotate/audit, shader-cache clear, contact delete,
bug-report clear, shape-neutral and poser-reset Undo)
adopt this policy when those surfaces land; shell
wiring for the other reset panes; Xcode build proof.

UNVERIFIED-ON-APPLE (no Xcode); swift_balance via
vectors.py import + python mirror vectors only. Base
untouched (U-67). Classic TE slots from c2f3c3bc
(Apple s1126) verified present and not regressed —
local seed synced to that tree before this cycle's
commit.

Remote: 5d996a6a75bf74e3a103db669bc8d30488856c9d, tree 97e229d81c9aa84962022d5a235226d7bf95e130 (verified equal local/remote, parent c2f3c3bc, 10 files, tmp ref deleted 404).
