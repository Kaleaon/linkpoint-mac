# Mirror cycle 560 (macOS) — Android PR #542 binaural HRTF close-out

Target: PR #542 software binaural HRTF mixer close-out. macOS
landed cycle 559 (record 305a20bf) with the pose/coefficient
contract. Verified this cycle at remote head 305a20bf against
the Android origin (PR #542 merge 302396f0, 8 files +2410/-60;
Android main has since moved to e6935042 — noted for cycle
561, target not switched). Tree search at 305a20bf: no render
state, delay ring, pinna biquad, decoder or head-tracker files
— the genuine remaining mixer gap was the render state. That
slice is landed here; no 559 code duplicated.

- `Linkpoint/MacBinauralRender560.swift` — pinna peaking
  biquad (Q 3.5, RBJ form from the 559 notch Hz/dB), per-source
  renderer (64-sample fractional delay ring, head-shadow +
  pinna filter histories, per-block gain/delay ramping, PCM
  play position, loop/one-shot lifecycle with 64-frame tail
  drain), app-global mixer (same-channel reuse / first-free /
  steal-quietest admission via the 559 allocator, explicit-pose
  gating of stereo fallback, listener/head-rotation dispatch
  with near-field scaling applied once, block mixdown, soft-
  limiter PCM16 quantisation, finished-channel reporting).
- `Linkpoint/MacBinauralRender560TestVectors.swift` — pinna
  goldens, front-impulse and loop mix goldens, tail-drain,
  NaN-PCM, quantisation, admission/steal, rate-switch checks.
- `Linkpoint.xcodeproj/project.pbxproj` — both files
  registered (A1B2C3D4...2F2/2F3), additions only.

macOS translation (never iOS/Android copy): one app-global
mixer shared across windows (audio is not per-window; menu-bar
/ keyboard focus changes do not move the listener or reset
filter state), menu-bar/Sound-settings status summary, explicit
per-block sample rate so a CoreAudio device switch
(44.1 <-> 48 kHz) resets only sample-domain state while play
position/channel/pose/gain survive, no sandbox change.
Credited: MacBinauralHrtf559, MacSpatialAudio553,
MacSpatialAudioStatus556, MacAudioFocus520.

Origin defects not copied: non-finite/out-of-range PCM
sanitised per sample (origin poisons both IIR histories);
one-shot tail drains 64 silent frames before finished (origin
clears the slot at the end of the block its PCM ran out);
clear() resets all DSP state (origin left ring/filter
histories); maxSources validated 1...16 (origin indexed
slots[0] at <= 0, unbounded above); invalid frameCount/rate
returns nil instead of throwing on the audio path.

Verification: python replica PASS (pinna goldens, front
impulse, loop, drain timing, NaN sanitisation, quantisation),
swift_balance ([],0) both Swift files via vectors.py import,
pbxproj diff vs remote head additions only (8 lines). No
Xcode/Appetize proof for this head — UNVERIFIED-ON-APPLE.

Catch-up: G-559-mac-1 live wiring (AVAudioEngine render
callback, .ogg decode via AVFoundation + PCM cache bounds,
SoundScene pose dispatch, backend channel lifecycle,
head-tracker device input), G-559-mac-2 Xcode/Appetize +
on-device headphone check. Base untouched (U-67).

Landed: code commit 18e919254e21e2dc6382414a34e1b8725ef1500f
(parent 305a20bf372b1c44ea7b89a14643c5ab3554abbc, tree
1cabd3c04dfe48ecc69339806d242aa1445424cb, verified via API
compare: ahead 1/0, 4 files, additions only).
