# Mirror cycle 527 (macOS) — VoiceController mirror lifecycle

Android PR #346 slice `ba3b8bc1` (+39/-9, shipped v2.0.0.433):
eight mirror collectors (state, failure, participants,
hasMicrophoneCapture, listenOnly, moderatorMuted, parcelVoice,
events) launched UNDISPATCHED, each emission guarded by
session identity; detach snapshots + cancels mirror jobs and
joins them (NonCancellable, caller exempt) before resetting
controller state. The 9th channel, audioFocusSuspended, is
Android #387 separate. Uniform semantics from cycle 526
(Windows/Linux); no prior #346 lifecycle contract on macOS
main (checked ca71144b tree; MacVoiceController c69/c419
credited, untouched).

Landed: `Linkpoint/MacVoiceMirror527.swift` +
`MacVoiceMirror527TestVectors.swift` (pinnedVectors527),
pbxproj suffixes 02B4/02B5. macOS translation, never an iOS
copy: one controller per voice window, collectors are Swift
Tasks/Combine sinks on the main actor, PTT is a key-window
keyboard binding (no global grab, menu-bar item never arms),
mic capture is AVFoundation device presence, and
audioFocusSuspended becomes audioRouteSuspended (default-
device loss / system sleep — macOS has no audio focus).

Semantics: nine channels replayed synchronously in order at
attach (UNDISPATCHED translation); identity is the ABA-safe
(sessionId, generation) token, minted + jobs registered +
replay committed atomically under one lock; delivery is an
atomic check-then-commit under the same lock; side effects
(peer-volume re-apply, mic disable, self-moderator forward)
queue and drain only for the still-current generation;
attach refuses to clobber a live session; detach trace is
pinned (clearSpatialIntent, cancelRetry, invalidateToken,
snapshotJobs, cancelJobs, boundedJoin, resetState, idle),
join bounded at 250 ms/job with quarantine for over-budget
and caller channels (caller cancelled + quarantined, never
left running unlisted); mute reset exact
(`muted = pttEnabled ? true : openMicMuted`); failure not
reset on detach (Android exact). PttRearmGate: arms only on
a fresh non-repeat key-down in the key window with the app
active, no sheet/menu owning the keyboard, generation
current; focus loss/sleep/detach/route suspension disarms
and a held key never resumes.

Defects not copied: no origin guard/join tests (vectors
pinned here); unsynchronized check-then-act; inline
UNDISPATCHED side effects; unbounded NonCancellable join;
stale collectors writing after detach/reattach (ABA);
parcelVoice null ignored (null/empty now clears the active
channel URI).

Verification: swift_balance via vectors.py import clean
([], 0) x2; python replica of pinned expectations PASS.
Policy-only, UNVERIFIED-ON-APPLE. Local mac-seed remains
stale ce947fe; cycle-511 staged queue + cycle-519
record-fill untouched/flag-held.

Catch-up: wire MacVoiceMirrorController527 into
MacVoiceController session attach/detach (Task cancellation
+ 250 ms timeout race feeding noteJobOutcome), key-window
PTT binding + menu-bar state, AVFoundation route/sleep
observers; first Xcode run executes pinnedVectors527().
