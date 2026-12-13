# Mirror cycle 520 (macOS): audio focus coordination

Android PR #387 "Centralize app audio focus
coordination and voice recovery" (merge aaf71c41,
12 files, +1188/-66), read exactly via PAT gh.py
(GH_LIMIT=1000000, STATUS 200).

Semantics (diff, not PR body): new
AppAudioFocusCoordinator arbitrates Android
AudioFocus between WebRTC voice
(AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE, speech) and
parcel music/media (one shared AUDIOFOCUS_GAIN,
music). Voice active => parcel never requests gain,
ducks to 0.2, restores on normal voice release.
External transient loss pauses parcel, can-duck
ducks it, permanent loss pauses + latches (no
steal-back until explicit recovery: play toggle,
reconnect, custom URL). Voice loss suspends mic
(PTT cleared, muted); recovery reconciles mute from
listen-only/moderator/capture/PTT/open-mic intent;
unmute/PTT refused while suspended. ExoPlayer
automatic focus off (coordinator is sole arbiter);
becoming-noisy headphone pause retained.

Prior mac credit, untouched: MacVoiceEngine /
MacVoiceController / MacWebRtcVoiceEngine,
MediaPlayback, MacVoiceCallNotificationPolicy
(TCC denial -> listen-only), audio-input sandbox
entitlement (cycle 482). No voice-vs-parcel arbiter
existed — that was the gap; nothing duplicated.
Cycle 519 record-fill was flag-held; not retried.

Landed: MacAudioFocus520 policy + 24 pinned vectors
(pbxproj 2AA/2AB), translated to macOS parameters:
macOS has no system audio focus / AVAudioSession
and other apps mix freely, so arbitration is
internal only (voice over Linkpoint's own parcel
media); native interruptions are CoreAudio
device/route changes (output disconnect = pause +
latch, never blast speakers; default-device change
= re-route only; input loss/TCC/sleep/hog = mic
suspension); app-level coordinator across windows —
resign-key/deactivation is a no-op (background
listening), menu-bar/voice-window controls and
device events move state; voice ownership token so
a stale window cannot tear down the live session.
No entitlement change. Policy-only: CoreAudio
property-listener wiring is catch-up, not faked.

Defects recorded, not copied: (1) failed voice
request leaves media abandoned+ducked with no owner
to restore it — here failure restores media.
(2) non-owner abandonVoiceFocus still abandons the
current owner's focus — here ignored. (3) owner
replacement overwrites the bridge request, leaking
the first — here abandon-previous effect. (4)
permanent voice loss keeps owner/generation so a
stale GAIN revives state — here ownership ends,
stale-generation events ignored. (5) mute toggles
during suspension are swallowed and recovery
restores pre-suspension intent — here intent is
recorded and applied on recovery. (6) media-wanted
is one caller-computed boolean — here music/media
are independent sources.

Verification: swift_balance via vectors.py import
(both files clean); python mirror of the reducer
PASS (22 checks). UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: CoreAudio default-device/alive/sample-rate
listeners feeding interruption(), wiring effects
into MediaPlayback volume/pause and voice engine
mute, menu-bar resume/mute surfacing latched state;
first Xcode run executes pinnedVectors520().

Remote: (pending)
