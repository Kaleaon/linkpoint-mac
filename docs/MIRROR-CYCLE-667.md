# Mirror cycle 667 (macOS)

Origin: Android 57b49fe2..228613a3 (PR #1083,
"Fix drawer close, mute, and control UI audio
cues"). Genuine shell behaviour: drawer close
emits only the close cue (no stacked button
tap), master-mute cue direction inverts
(falling on mute, rising on unmute), bell /
settings buttons tap, do-not-disturb toggles,
filter selection ticks and post-disconnect
tab-switch fire only on actual change, Zen
toggle rises/falls, and quick prefs expose the
interaction-cues switch (default on, enabled
only while UI sounds are on; the interaction
gate ignores masterMuted so the mute cue stays
audible).

Landed: `MacUiCuePolicy667` + test vectors,
wired into project.pbxproj (IDs 489/490), in
macOS parameters: docked/floating panel close
by mouse, Esc, Cmd-W or Window menu yields
exactly one panel-close cue, programmatic
teardown is silent, only the key window cues.
Pure policy — the cue performer seam over the
c664 AVAudioEngine output is not claimed wired;
no protocol behaviour invented, no iOS code
copied.

Verification: Swift brace/paren/bracket balance
and a python replica of the cue checks PASS.
No Xcode on this VM — UNVERIFIED-ON-APPLE.

Catch-up/next: performer wiring at panel /
menu / sound-panel call sites, renderer
frame-loop call site, per-voice sound / PHASE
attach, Xcode compile.
