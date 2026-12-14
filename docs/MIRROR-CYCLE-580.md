# Mirror cycle 580 (macOS) — Android PR #588 ground snap

Target: Android PR #588 "Snap grounded avatars to terrain
surface in LocalWorldSession", merge 507f9c0c (2 files,
WorldSession.kt +40/-20, WorldSessionTest.kt +136/-4).

Origin semantics: wasGrounded = grounded && !fly captured
before tangent movement; jump only from wasGrounded, with
position clamped up to groundR before the JUMP_SPEED (4.5)
impulse; wasGrounded && !jump && !fly projects position onto
groundR, radialVel = 0, grounded = true; gravity 9.81 applies
airborne (including the jump tick); landing clamps underground
travel and grounds only when radialVel <= 0 && !fly. Walk 6,
fly 14 (lift 0.6x), dt clamped 0...0.1, dt == 0 no-op.

macOS translation (mouse+keyboard, multi-window, menu bar;
Swift+SwiftUI, Filament/Metal; never an iOS copy): pure
stateless Double step shared by every window; focused window
supplies WASD/arrow axes, Space jump, fly toggle (key or menu
command) and the mouse-look tangent frame; terrain height
injected from base. No touch/safe-area/lifecycle surface.

- `Linkpoint/MacGroundSnap580.swift` — vec/state/input types
  and the step contract in origin order.
- `Linkpoint/MacGroundSnap580TestVectors.swift` — synthetic
  slope terrain checks mirroring origin tests: 60/120 FPS
  grounded slope walking (on-surface to 1e-9, uphill+downhill
  seen), downhill/uphill jump taps, downhill landing, fly-off
  smooth fall + landing, flying along terrain never grounded
  and never underground, underground jump clamp, dt==0 no-op.
- `Linkpoint.xcodeproj/project.pbxproj` — both files
  registered (A1B2C3D4...324/325), additions only.

Origin defects not copied: non-finite dt/axes sanitised
(origin propagated NaN into position).

Verification: python replica PASS (all checks above),
brace/paren/bracket balance 0 both Swift files, pbxproj diff
vs remote head additions only (8 lines). No Xcode —
UNVERIFIED-ON-APPLE.

Catch-up: G-580-mac-1 live wiring (mac world-session tick +
keyboard/menu input + base heightAt), G-580-mac-2 Xcode proof.
Parked c511/c519 untouched; base untouched.
