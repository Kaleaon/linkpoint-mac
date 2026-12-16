# Mirror cycle 663 (macOS): sound-engine core

Queued target: Xcode/sound engine G-553-mac-1,
next bounded subset after c662 MacSoundPanel662
(3355b69f). The panel stored preferences and
reported the engine pending; this lands the pure
lifecycle core an output adapter will drive.

## Landed

- `MacSoundEngine663.swift` (+ vectors, pbxproj
  481/482): explicit stopped/running/suspended
  lifecycle (double-start and resume-from-stopped
  are false no-ops), voices survive route
  hot-swap and suspend/resume, only stop clears
  them, routing reuses MacSpatialRouting553
  verbatim (8 spatial voices, stereo fallback,
  inactive = all stereo, suspended/stopped routes
  nothing), gain clamped 0...1 with non-finite
  rejected, voice-focus duck x0.25 restoring
  exactly without mutating stored gain.
- `MacSoundPanel662.swift`: engine row now says
  the lifecycle core landed (c663) with output
  attach pending; row state stays pending — no
  AVAudioEngine/PHASE claim.

## Not fixed here

- AVAudioEngine/PHASE/CoreAudio attach, output
  route monitoring, and channel feed remain
  G-553-mac-1; renderer begin/complete sites
  still queued.
- UNVERIFIED-ON-APPLE: no Xcode on this VM;
  balance + replica proof only. First Xcode
  build runs the vectors.
