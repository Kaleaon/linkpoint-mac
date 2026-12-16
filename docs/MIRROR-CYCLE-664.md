# Mirror cycle 664 (macOS): AVAudioEngine attach

Queued target: G-553-mac-1 next subset after the
c663 sound-engine lifecycle core (23dd43f3). The
core was pure and unattached; this binds it to a
real AVAudioEngine graph.

## Landed

- `MacSoundOutput664.swift` (+ vectors, pbxproj
  483/484): pure `MacSoundOutput664Policy`
  (start only from stopped, resume only from
  suspended, configuration change suspends only
  a running engine, master volume clamped with
  non-finite = silence and c663 focus duck) and,
  under `canImport(AVFoundation)`, the adapter:
  one `AVAudioMixerNode` attached once and
  connected to the main mixer, hardware-first
  start/resume (a throwing `engine.start()`
  leaves the core untouched), pause on route
  loss keeping voices, `AVAudioEngine`
  configuration-change observer suspending a
  running engine, master volume applied to the
  mixer. Vectors test the policy only, never
  instantiate the engine.
- `MacSoundPanel662.swift`: engine row now says
  core + output attach landed, channel feed +
  PHASE pending; row state stays pending — no
  audible-sound claim.

## Not fixed here

- Per-voice source nodes / channel feed, PHASE
  spatial sources, and graph format
  renegotiation on hot-swap remain G-553-mac-1;
  renderer begin/complete sites still queued.
- UNVERIFIED-ON-APPLE: no Xcode or audio
  hardware on this VM; balance + replica proof
  only. First Xcode build runs the vectors.
