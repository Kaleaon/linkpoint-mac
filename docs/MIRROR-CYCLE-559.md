# Mirror cycle 559 (macOS) — Android PR #542 binaural HRTF

Target: Apple head move 411e9ce9..3fc96152 since cycle 558
was build fixes only (reachability allowlist + a Summary
switch rename fix; 2 commits, 2 files) — not substantive,
so the deterministic fallback applied: first substantive
unmirrored Stitch-queue item #542 (merged 302396f0, head
b704b4e6, base 03e2eb6b; 8 files +2410/-60 — software
binaural HRTF mixer, spatial source pose, Ogg decode,
head tracker; on Android main, v2.0.0.435 direct-tag 404,
not shipped). No prior cycle mirrored #542 (MIRROR-STATE
grep: queue mentions only). #541/#520/#519/#517 remain
queued. One bounded slice mirrored here: the spatial
source-pose contract + per-ear HRTF DSP coefficients
(ITD, head-shadow shelf, ILD, pinna notch, rear gain),
soft limiter, stereo fallback, slot allocation and
inverse head-rotation. The render loop, Ogg decode and
head-tracker device wiring are catch-up.

Origin semantics: gain = clamped gain x master, 1 m
reference inverse rolloff, cube sound-radius fade over
outer 10% (else max-distance fade over last 25%), silent
below 0.002; azimuth 0 front / +pi/2 right, near-field
centring inside 1 m. ITD Woodworth-Schlosberg (r 0.0875 m,
c 343 m/s; 28.92 samples hard-right at 44.1 kHz), Brown-
Duda head-shadow alpha 2.0 ipsilateral / 0.1 contralateral
/ 0.756 frontal, ILD 1.311/0.529 hard side, pinna notch
7200+2600 sinEl Hz at -4.5 dB (-7 dB behind), rear gain
0.84 behind, limiter linear to 0.85 then tanh knee.

macOS translation (never iOS/Android copy): one pure
stateless contract shared app-globally across windows
(audio is not per-window; focus/menu changes do not move
the listener), explicit validated sample rate so CoreAudio
44.1/48 kHz device rates both work, no sandbox change.
Credited: MacSpatialAudio553, MacSpatialAudioStatus556,
MacAudioFocus520 — not duplicated.

- `Linkpoint/MacBinauralHrtf559.swift` — pose, ear
  coefficients, limiter, fallback, allocation, rotation.
- `Linkpoint/MacBinauralHrtf559TestVectors.swift` —
  10 pose + 7 ear goldens + 9 contract checks.
- `Linkpoint.xcodeproj/project.pbxproj` — both files
  registered (A1B2C3D4...2F0/2F1), additions only.

Origin defects not copied: NaN/infinite gain, pose,
quaternion and sample-rate inputs sanitised/rejected
(origin coerceIn passes NaN into the mixer); pinna notch
clamped below Nyquist and sample rate validated (origin
fixed-44.1k assumption); empty slot list yields nil
(origin indexed slots[0] when maxSources <= 0); near-field
azimuth scaling applied once (origin scaled at <1 m in
computeSourcePose and again at <0.5 m in the mixer from a
recomputed azimuth, discarding the pose azimuth/elevation).

Verification: python replica PASS (10 pose + 7 ear +
limiter/fallback/allocation values), swift_balance
([],0) both Swift files via vectors.py import, pbxproj
diff vs remote head additions only (8 lines). No Xcode —
UNVERIFIED-ON-APPLE.

Catch-up: G-559-mac-1 live wiring (AVAudioEngine render
callback + fractional delay rings/filter state, .ogg
decode via AVFoundation, device-rate conversion, head-
tracker input), G-559-mac-2 Xcode/Appetize + on-device
headphone check, remaining PR #542 slices (SoundScene
pose dispatch, backend channel lifecycle) in macOS
parameters. Base untouched (U-67).

Landed: code commit c0126c3f2d0871587a6dea11d162ef13efac6b8e
(parent 54d88b267099a0ae597fc1b6719efaf0383a4f3b, tree
7036fd7853566a54370cfa33d1459ad1f154aea1, verified via
API commit readback: 4 files, additions only).
