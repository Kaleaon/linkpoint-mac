# Mirror cycle 671 (macOS)

Target: queued parity — volume/frame-loop/
filter cue sites (c670 landed bell/selection/
tab; volume slider row, renderer frame-loop
and the filter surface stayed catch-up).

Landed: `MacUiCueCallSites671` + test vectors
(pbxproj IDs 497/498). Origin-aware cue
mapping over the c667 policy, following the
c670 pattern: only a user gesture in the key
window cues; programmatic changes are silent;
exactly-once per adjustment/frame; the c667
interaction gate (UI sounds + interaction
cues + audible volume) is respected, and
master mute deliberately does not gate
interaction cues (Android effectiveUiOn,
c667).

Call sites wired:
- Volume: new UI-cue-volume slider row in the
  Sound panel (`MacSoundPanel662`), bound to
  the c669 `uiCues.volume` preference. One
  selection-tick on commit (drag end) at the
  new level, compared before/after; drag
  ticks, no-move commits, volume-to-zero and
  gate-off commits are silent. Preference
  restore/reset bypasses the slider, silent.
- Filter: Omnifilter rule-set picker
  (`OmnifilterView.selectedSetBinding`, driven
  only by the picker) emits selection-tick on
  an actual change; a refused change (rule
  errors) returns before any cue, and
  add/delete/import fallbacks write the store
  directly, silent. No notification-filter UI
  exists on macOS yet; Omnifilter is the
  existing filter surface.
- Frame-loop: `FrameCueGate` enqueue/drain
  seam — user cues raised mid-frame coalesce
  (duplicates to one, first-seen order) and
  drain exactly once at frame end;
  programmatic frame events never enqueue;
  gated/background drains drop and clear.
  No live renderer caller exists yet (c666:
  `beginFrame` has no renderer attach), so
  this is the attach-ready seam, not a
  claimed wiring.

macOS parameters: mouse drag + keyboard
slider steps, picker in a resizable editor
window, AppKit key-window fact and bound
preference settings from the c669 facade,
c668 performer, no iOS shell/audio-session
copy. Shared Apple STATE not edited (iOS leg
race); this doc is the record.

Verification: Swift balance via vectors.py
import and a python replica of the
volume/frame/filter checks PASS. No Xcode on
this VM — UNVERIFIED-ON-APPLE.

Catch-up/next: renderer frame-loop attach
(c666 caller), notification-filter UI,
per-voice sound / PHASE attach, Xcode
compile.
