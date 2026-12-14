# Mirror cycle 556 (macOS) — design D627 Appendix C.8 spatial-audio status

Target: design D627 (dccbfb197) Appendix C.8 head-tracked
spatial-audio status contract, design->app (Android PR
#568 origin, merge 44ab1157; mac c552/c553 fb13b96d).

Verified c553 coverage first: MacSpatialStatus553 already
carries the six gates (OS, preference default-on, route
available, system enabled, head tracker, multichannel)
with derived isActive, 5.1 panning, 8-voice routing with
stereo fallback, menu-bar/Settings descriptors + shortcut.
Delta filled only, in macOS parameters (mouse+keyboard,
multi-window one app-global status, menu-bar checkmark +
Settings window row; never an iOS/Android copy):

- `Linkpoint/MacSpatialAudioStatus556.swift` — derived
  status in app precedence (unsupported ->
  off-headphones-ready -> off -> active -> system-off ->
  waiting), six-gate AND active, 5.1 SPATIALIZER /
  STEREO FALLBACK route chip, every summary ends
  "Object sounds only — voice is not rerouted", polite
  atomic VoiceOver announcement equivalent (change-only,
  once app-globally, never assertive), crossfade-not-
  restart hot-swap (250 ms equal-power, channel set and
  playback position preserved, voice excluded).
- `Linkpoint/MacSpatialAudioStatus556TestVectors.swift`
  — goldens (gate drops, precedence, chip, scope suffix
  on all six summaries, announcement, crossfade gains).
- `Linkpoint.xcodeproj/project.pbxproj` — both files
  registered (A1B2C3D4...2EA/2EB).

Voice stays separate (VoiceGate/MacVoiceEngine credited,
untouched); this contract reroutes object sounds only.

Verification: swift_balance ([], 0) on both Swift files
(vectors.py import), python replica PASS over all 64
gate combinations (active iff six-gate AND, precedence
matches design spatialAudioStatus), pbxproj diff vs
remote e1029a28 is additions only. No Xcode here —
UNVERIFIED-ON-APPLE.

Catch-up: G-556-mac-1 live wiring (output-route
monitoring feeding the six gates, Settings/menu UI
binding, VoiceOver announcement posting, AVAudioEngine/
CoreAudio crossfade execution; folds into G-553-mac-1),
G-556-mac-2 Xcode/Appetize proof. mac-seed checkout
untouched (API landing); shared Apple STATE not edited
(iOS leg in flight).

Landed: defdff137798b9cd49b37754f491296c480ac720 (parent
e1029a2841773cd8b909efda1315af1f1b53816d fresh-asserted
and re-read before PATCH, tree
96c3c15767ac635932b341e26f26547f436a9ec0 verified,
4 files +496/-0, compare ahead 1/behind 0).
