# Mirror cycle 553 (macOS) — Android PR #568 head-tracked spatial audio

Target: Android PR #568 "feat(audio): add Android 13+
head-tracked spatial audio with 5.1 Spatializer", merge
44ab1157ccdcfde518fc181e091afabf418ef0a9, head b5963b71,
base eb0323c8, 14 files +1965/-61. Verified from the PR diff:
core ChannelSpatialState + channelSpatialState listener-local
projection, SoundScene out-of-lock per-channel spatial dispatch,
SpatializerStatus all-conditions gate (user preference default
on), constant-power 5.1 VBAP ring (FL -30, FC 0, FR +30,
BR +120, BL -120, LFE silent) with sub-1 m omni blend, 8-voice
cap with stereo fallback, hot-swap re-routing. Not previously
on macOS (no spatial-audio contract at c796b00b; MacSpatialOctree
is scene indexing, prior voice stack credited and untouched).

Landed as a pure contract slice in macOS parameters (desktop
output route — head-tracked headphones / 5.1 device / stereo —
menu-bar + Settings toggle with keyboard shortcut, app-global
audio following the key window's listener, output-device
hot-swap preserving the channel set; never an Android/iOS copy):

- `Linkpoint/MacSpatialAudio553.swift` — validated
  listener-local transform, status gate, energy-normalised
  5.1 panning, deterministic 8-voice routing/fallback,
  settings descriptors with stable localization keys.
- `Linkpoint/MacSpatialAudio553TestVectors.swift` — goldens.
- `Linkpoint.xcodeproj/project.pbxproj` — both files
  registered (A1B2C3D4...2E4/2E5).

Defects not copied: caller-supplied distance that could
disagree with the source delta (computed here); attenuation fed
from pan-scaled loudness despite a pre-pan contract (pure scalar
here); forward parallel to up collapsing the basis to zero
(fallback basis here); NaN inputs propagating into gains
(rejected here); relativeUp ignored by the panner (elevation
fades directionality here); linear omni blend dipping total
energy mid-blend (energy-normalised here).

Verification: swift_balance ([], 0) on both Swift files
(vectors.py import), python replica PASS (front/right/behind/
omni/close/elevated goldens + 360-degree azimuth sweep energy),
pbxproj IDs unique. No Xcode here — UNVERIFIED-ON-APPLE.

Catch-up: G-553-mac-1 live wiring (AVAudioEngine/PHASE or
CoreAudio spatial rendering, output-route monitoring, SoundScene
channel feed, menu/Settings UI), G-553-mac-2 Xcode/Appetize
proof. Shared-core candidate: listener-local transform + panning
belong in linkpoint-base commonMain eventually (not claimed,
U-67 in flight; base untouched). c511 + c519 flagged items
untouched; mac-seed checkout untouched (API landing).

Landed: fb13b96d5c02b9e27e53b5a276a4bd26d84e6f18 (parent c796b00bd67c4d36044d2cd235682a57d2ba81ce, tree 0106512f0c7842055e7597a78d60bfd758321663 verified, 4 files +558/-0, compare ahead 1/behind 0).
