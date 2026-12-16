# Mirror cycle 670 (macOS)

Target: queued parity — bell/selection/tab cue
sites (c669 landed 41c484b1
MacUiCueCallSites669 settings/coalescing
panel-close/menu; bell/selection/tab stayed
catch-up).

Landed: `MacUiCueCallSites670` + test vectors
(pbxproj IDs 495/496). Origin-aware cue
mapping over the c667 policy: only a user
gesture in the key window cues; programmatic
changes (restore, raise, badge refresh) and
background-window changes are silent; master
mute still does not gate interaction cues.

Call sites wired in `DockedSessionWindow`:
- Bell: macOS has no notification-bell button;
  its translation is the Messages raise —
  Panels launcher / menu-bar Panels menu
  funnel opening `chat.im` emits one
  button-tap. Closing Messages emits only the
  c669 panel-close cue, never stacked.
- Selection: layout-pack picker emits
  selection-tick compared before/after the
  switch, so a rejected pack stays silent.
- Tab: legacy-strip TabView and the
  LOCAL/IM/GROUP chat-mode segmented picker
  emit tab-switch on actual change only;
  programmatic `raisePanel` / `showChatMode`
  selection bypasses the bindings, silent.

macOS parameters: mouse/keyboard/menu
triggers, AppKit key-window fact and bound
preference settings from the c669 facade,
c668 performer, no iOS shell/audio-session
copy.

Verification: Swift balance via vectors.py
import and a python replica of the
bell/selection/tab checks PASS. No Xcode on
this VM — UNVERIFIED-ON-APPLE.

Catch-up/next: volume slider row, renderer
frame-loop call site, per-voice sound /
PHASE attach, notification filter surface
(no macOS filter UI exists yet), Xcode
compile.
