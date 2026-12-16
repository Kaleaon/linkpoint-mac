# Mirror cycle 668 (macOS)

Origin: Apple 39597f27..08918c75 is the s1385
dispatcher-remainder CI fix inside
Linkpoint-Apple (SocialChatStore apply* verbs,
AppContentDispatcherView, gate split) —
Apple-internal conformance, nothing to mirror
to macOS, no iOS shell copied.

Landed instead: the queued c667 follow-up,
`MacUiCuePerformer668` + test vectors
(pbxproj IDs 491/492). Every c667 cue maps to
one synthesized tone (toggle-on rises,
toggle-off/panel-close fall, tap/tick/tab
fixed pitch), plans are sequential and
non-overlapping at the c667 effective volume
(zero/NaN volume or empty cues = silence;
master mute still does not silence the mute
cue), and `MacUiCuePlayer668` schedules
generated PCM buffers on one app-global
AVAudioPlayerNode, engine started lazily on
first audible cue. First call site wired: the
c662 Sound panel spatial toggle performs the
plain toggle cue through the c667 policy.

macOS parameters: one performer for the app,
key-window decision stays at the call site,
no iOS audio-session categories, system
default output route.

Verification: Swift balance via vectors.py
import and a python replica of the plan
checks PASS. No Xcode on this VM —
UNVERIFIED-ON-APPLE.

Catch-up/next: panel-close / Window-menu /
master-mute call sites, preference-key
binding for ui-sound settings, renderer
frame-loop call site, per-voice sound / PHASE
attach, Xcode compile.
