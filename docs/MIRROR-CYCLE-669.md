# Mirror cycle 669 (macOS)

Origin: Apple ffed02da..d03a3008 is the s1387
Apple-internal CI fix inside Linkpoint-Apple
(snooze ungate, capture-sheet gate, SwiftFormat
wrap) — nothing to mirror to macOS, no iOS
shell copied.

Landed instead: the queued c668 follow-up,
`MacUiCueCallSites669` + test vectors (pbxproj
IDs 493/494). Preference-key binding for the
ui-sound settings (absent key = c667 default,
non-finite stored volume falls back, finite
clamps), a coalescing panel-close dispatcher
(one user close surfacing via button/Esc/menu
and window-disappear sounds exactly one cue;
programmatic and background closes silent and
do not arm the coalescer), and the Window-menu
command mapping through the c667 policy
(master mute inverted, Zen rise/fall).

Call sites wired: docked `closePanel`
(launcher/Window-menu/keyboard funnel),
floating Close button, floating-window user
disappear (red button / Cmd-W), Zen toggle,
and the c662 Sound panel — new UI sounds /
interaction cues (disabled unless UI sounds
on) / master-mute toggles bound to the
preference keys, spatial toggle now performs
at the bound settings instead of defaults.
Key-window fact is AppKit's (app active + key
window). Performer is the c668 player.

macOS parameters: mouse/keyboard/menu
triggers, multi-window per-panel coalescing,
app-global UserDefaults, no iOS audio-session
categories.

Verification: Swift balance via vectors.py
import and a python replica of the settings /
coalescer / menu checks PASS. No Xcode on
this VM — UNVERIFIED-ON-APPLE.

Catch-up/next: bell/selection/tab call sites,
volume slider row, renderer frame-loop call
site, per-voice sound / PHASE attach, Xcode
compile.
