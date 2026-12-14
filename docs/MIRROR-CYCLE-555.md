# Mirror cycle 555 (macOS) — design follow-up D625: planet hold pads, total release + polite status + one label table

Target: oldest open design -> app follow-up in the design
sync ledger (DESIGN-CHECK-STATE.md): D625 (linkpoint-design
95bfa0a3, DESIGN_LANGUAGE Appendix C.7). The design loop
brought Android PR #574's planet hold pads into
linkpoint-design and improved them there; this leg lands
the improvements back in the macOS shell, extending cycle
552's MacPlanetHold552 (db43149e) rather than duplicating
it. Pad catalogue, axis values (yaw +/-0.03, pitch
+/-0.02, strafe/forward +/-1), the 180 ms assistive pulse
and Leave/Fly-outlined + Jump-filled routing are credited
from 552 unchanged.

D625 contract landed, in macOS parameters (mouse +
keyboard/VoiceOver, resizable multi-window desktop, menu
bar; never an iOS copy):

- `Linkpoint/MacPlanetHold555.swift` —
  - ONE label table (`MacPlanetLabelTable555`): every pad
    and action name, the Held/Released status templates
    and the HELD sublabel as key + English fallback rows;
    integrity check proves exactly one non-blank row per
    catalogue pad, unique tags/keys.
  - TOTAL release (`MacPlanetReleaseTrigger555`): pointer
    up/leave/cancel and key up release their pad; window
    blur (resign-key), focus loss, minimise, panel close
    (dispose) and LEAVE/FLY/JUMP release ALL pads — no
    pad sticks held. Key repeat is ignored outright.
  - Polite atomic status region that exists before its
    first change, never assertive, announcing
    "Held: <pad>" / "Released: <pad>" on real transitions
    only; LEAVE/FLY/JUMP release everything first, then
    the action label is the final status (JUMP -> "Jump",
    nothing held, per the design probe).
  - Every pad named (design names: Yaw left, Move
    forward, ...) with a visible HELD sublabel while
    held; per-window controller instances keep windows
    isolated.
- `Linkpoint/MacPlanetHold555TestVectors.swift` — goldens
  for the table, every release trigger, repeat/stale-pulse
  silence, action status, pulse kill on blur, isolation.
- `Linkpoint.xcodeproj/project.pbxproj` — both files
  registered (A1B2C3D4...2E8/2E9).

Defects in Android PR #574 not copied (per D625): the
pulse finally-cancel race (552's generation token reused;
stale expiry announces nothing), no dispose release
(panelClose is a release-all trigger and kills live
pulses), scattered hardcoded English (one label table),
blank pad names / focus-loss sticking (table validation;
blur and focus loss release everything).

Verification: swift_balance ([], 0) on both Swift files
(vectors.py import), python replica of the pad/controller
semantics PASS (20 checks), pbxproj IDs unique. No Xcode
here — UNVERIFIED-ON-APPLE.

Catch-up: G-555-mac-1 live wiring (planet panel consuming
the controller: pointer/key handlers, window notifications,
VoiceOver status region, menu-bar LEAVE/FLY/JUMP),
G-555-mac-2 Xcode/Appetize proof. Base untouched (U-67).
c511 + c519 parked chains untouched; mac-seed checkout
untouched (API landing).

Landed: ff6f96a7daf74846108fae24fb2a6574388442ef (parent
89b07e6d61d397b110dea702151e1bdfb702040f, tree
7421aa6da7bb55629e06ca0c5fa33fd218eb3a86 verified,
compare ahead 1/0, 4 files +574/-0).
