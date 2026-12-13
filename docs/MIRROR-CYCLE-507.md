# Mirror cycle 507 (macOS): disconnect ordering

Android PR #380 "Fix disconnect ordering, retry
cancellation, and FGS sync" (merge b90f15c1 =
Android head, 8 files), read exactly via PAT
(GH_LIMIT=1000000, uppercase GET pulls/380/files).

Semantics (diff, not PR body): KickUser notice
emitted BEFORE teardown (blank reason defaults to
"You were disconnected by the simulator"); kicked
notice sets lastDisconnectWasKick, clears
userWantsConnected, cancels auto-reconnect, stops
the foreground service (retained credentials kept
for manual reconnect); retainedRemember retained
with grid/name/secret, replayed on reconnect
(was hardcoded true), cleared on logout/switch;
canAutoReconnectCredentials incl. LOCAL grid +
active local secret; awaitReconnectAttempt 45 s /
500 ms (CONNECTED wins, NeedsMfa aborts + stops
service, Failed+DISCONNECTED retries, timeout or
revoked intent cleans up login job/session/loginUi
then retries); explicit clearStatusText/
clearNowPlaying/clearVoiceCallLabel so stale
labels never resurrect; wake-lock reasons
reference-counted.

Prior mac credit: cycle-426 MacBackgroundSession426
(retained login, 45 s relogin wait, auto-reconnect
gate) and cycle-424 disconnect notice — both
untouched; #380's kick ordering, kick-stops-
reconnect, remember retention, LOCAL credential
arm, cleanup-on-timeout, explicit-clear labels,
and refcounted reasons were the gap. No live
disconnect seam exists in the mac shell yet
(424/426 are policy-only), so no fake wiring.

Landed: MacDisconnectOrdering507 policy + 35
pinned vectors (pbxproj 290/291; 391 Swift = 391
buildFiles, 790 pbxproj defs unique), translated
to macOS parameters: menu-bar/Dock status labels
with explicit clear, NSProcessInfo activity
assertion refcounting, notice to the owning
session window before its teardown. No ATS,
entitlement, or sandbox change. Base KickUser/
notice seam untouched (U-67).

Defects recorded, not copied: unvalidated
timeout/poll (poll <= 0 can spin forever — here
invalid timing resolves to cleanup+retry); MFA
arriving at exactly the timeout ignored by
Android's loop exit (here MFA checked first);
unmatched wake-lock release dropping the
underlying lock and acquire counting on factory
failure (here unmatched release is a no-op);
kick leaving retainedSecret in memory
indefinitely (kept for parity, base follow-up).

Verification: swift_balance ([],0) x2 via
vectors.py import; python mirror PASS.
UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: base must emit KickUser notice before
teardown and expose kick/remember/LOCAL-secret
seams (U-67); live shell wiring when a disconnect
seam lands; first Xcode run executes
pinnedVectors507().

Remote: a976572ed2985ba72a6b9a52c62f694eae2fff4a
(parent 4a2bb0e5 fresh-read, tree e4560e6c
verified equal local/remote, PATCH 200, compare
readback ahead 1, 4 files +523/-0).
