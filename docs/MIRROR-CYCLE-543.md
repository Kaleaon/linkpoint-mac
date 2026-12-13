# Mirror cycle 543 — macOS leg (PR #363 passwordless local-simulator auto-start)

Origin: Android PR #363 "Enable passwordless local
simulator auto-start" (merge bbf7a101, head
0abf714d, base bfc2a50d, 1 commit, 4 files
+148/-10), read exactly via PAT gh.py (pulls/363 +
compare base...head) at Android head aaf71c41.
macOS remote before: ac9bd5ee (cycle-542
record-fill).

Android semantics: isPasswordOptional is exactly
gridKey == Grid.LOCAL.key, replacing the old
"local AND currently Hosting" gate — the password
is optional while the simulator is Stopped,
Starting, Hosting or Failed, the label reads
"Password (optional)", and both the submit blocker
and disconnect-reconnect honour it, so one Log in
tap starts the simulator and enters it.
ViewerHost.login resolves the endpoint only after
ensureLocalGridReady (Hosting at once; Stopped/
Failed start-then-wait; Starting waits; 10 s
timeout fails with a message; Failed aborts):
resolveLocalLoginTarget copies the Hosting
loginUrl over the preset and substitutes
activeSecret(), falling back to the entered
password when the secret is null (LAN invite
codes); non-local grids are never rewritten.
Local logins retain no secret and skip both
savePassword and clearSavedPassword; external
password/ToS/persistence unchanged; ToS never
required for LOCAL.

Credited, not duplicated: LocalRegion.swift
(cycle 180 grid key/preset/status/invite-code
Keychain/private-LAN rule), LoginViewModel +
MacMfaHardening.canSubmit, MacTosAcceptance,
MacSimulatorGate542. Code search on mac main
ac9bd5ee: passwordOptional / isPasswordOptional /
resolveLocalLoginTarget = 0 hits.

Landed: `MacLocalAutoStart543` + pinned vectors
(pbxproj 2D2/2D3) + this doc, Kaleaon/linkpoint-mac
ONLY. macOS translation: app-scoped single-flight
claim shared by windows/menu-bar Login/Return (a
second claim joins the in-flight attempt),
Save-password checkbox disabled for the local
grid, generated secret only ever sent to loopback
(or private LAN when shareable), one VoiceOver
announcement per start episode, waitingOnBase
stays honest until the base server lands (F180-B1).

Origin defects not copied: non-Hosting resolve
silently returning preset URL + entered password
(here explicit .notReady, never dispatchable);
null-only secret fallback letting an empty secret
override a typed invite code (here blank falls
back too); unvalidated Hosting loginUrl receiving
the generated secret (here scheme/host boundary
checked); status and secret read in two calls so
a restart can mispair them (here one snapshot +
epoch currency); skipping clearSavedPassword so a
pre-change saved local password lingers forever
(here stale local entry purged, never re-saved).

Verification: swift_balance ([],0) x2 via
vectors.py import, python replica PASS.
UNVERIFIED-ON-APPLE (no Xcode here).
Catch-up: G-543-1 live SwiftUI/menu wiring of the
policy into LoginView/LoginViewModel + LocalRegion
store (base hosting F180-B1 still gates the actual
server start); G-543-2 Xcode/Appetize verdict.
Policy only.

Landed remote: 03741230f9d8d31b513786b1d7cdebd3dbd9ab1f (tree 4c87a87e275fdefed50c70284efb3116bb8ab873).
