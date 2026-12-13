# Mirror cycle 545 (macOS) — WebRTC ICE restart + grid-aware voice reconnect

Android PR #371 (merge 28352ca33f9d7920df752dbf8eb8920a63d156ed,
head 5d5a773b7350e5f1ff6b767bcac6b76aa3eaeafb, 10 files +745/-69),
picked by descending survey of merged Linkpoint-Android PRs:
#393-#372 and #370-#269 already mirrored/docs/CI/tooling/
dependabot/Android-only per MIRROR-STATE.md (#385/#384 weak
alternates only); #371 highest remaining substantive.

Landed contract slice (policy only, UNVERIFIED-ON-APPLE):
`Linkpoint/MacIceRestart545.swift` +
`Linkpoint/MacIceRestart545TestVectors.swift` (pbxproj 2D6/2D7).
Serialized/coalesced ICE-restart scheduling gated on CONNECTED
and session ownership, ordered restart sequence (grace, cancel
trickle, clear stale candidates, restartIce best-effort,
createOffer iceRestart, Opus munge, setLocal, reoffer to
VoiceSignalingRequest with voice_server_type "webrtc", validate
answer, same-peer check, setRemote, restart trickle/grace),
150 ms trickle / 5 s grace / 15 s gathering bound, failure
escalation to re-provision preserving mute/PTT/listen-only/
per-peer volumes (cancellation propagates), grid-aware intent:
same-grid and EventQueue-GONE_404 preserve rejoin intent, label
and multiagent call; logout/manual leave/cross-grid clear them.

macOS parameters: NWPathMonitor/sleep-wake triggers (no mobile
handover, no foreground service), one session shared across
windows with a single owner, Voice menu "Reconnect Voice"
present-but-disabled in flight, key-window status, one
VoiceOver announcement per episode.

Defects not copied: duplicate restart queued during an attempt,
unguarded grace timer failing its own reoffer, timeout <= 0
unbounding trickle + false completion sentinel, candidates
cleared after createOffer, unvalidated answer type/session/cap,
blank grid key wiping intent, unbounded preserved intent.

Credited: MacVoiceChannelSession, MacVoiceController,
MacVoiceSignaling, MacWebRtcVoiceEngine, MacVoiceMirror527,
MacVoiceDetach537, MacVoiceCallNotificationPolicy482,
MacDisconnectOrdering507.

Catch-up: G-545-1 live wiring (NWPathMonitor, RTCPeerConnection
iceRestart offer, reoffer POST, menu/status), G-545-2 Xcode/
Appetize. Base untouched (U-67). Staged c511+c519 untouched.
