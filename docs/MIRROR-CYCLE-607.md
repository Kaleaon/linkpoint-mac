# Mirror cycle 607 — macOS leg

Target: newest Apple landing `5ffabfca..3654c92f` in
Kaleaon/Linkpoint-Apple — one commit, `3654c92f`
"Fix CommerceInventoryStore compile errors": one file
(+4/-3), `targetName` -> `initialName` at two sites and
a nonexistent folder-creation call replaced by the
guard-let handler. iOS compile names, non-substantive,
nothing to mirror. Fallback taken: close the owed
Apple PR #195 shared focus wrappers on macOS (Windows
local `c533e316` / Linux `5e6697fc` landed it in cycle
606; iOS origin, Android verified).

#195 (merge `9506d7cf`, head `cccd6ce9`, base
`b027cb3a`, 34f +892/-259): four shared wrappers
(button style, surface, header, text field) over
sanitizedWidths (non-finite -> default, ring floored
2 capped 8, halo floored 1 capped 4),
totalStrokeWidth = ring + 2*halo, default corner
radius 8, resolvedHeaderFocus = keyboard OR
accessibility focus, F78 suppression only where the
custom ring renders, check-focus-rings guardrail.
WCAG 2.2 SC 2.4.7/1.4.11/2.4.13, C40/G195, F78.
Ring pair/geometry credited to MacFocusRing510 (c510),
pane-title transfer to MacLiveRegionFocus497.

## Landed (macOS parameters)

- `Linkpoint/MacSharedFocus607.swift` — widths/total/
  radius sanitisation (radius clamped to bounds),
  provenance-preserving header focus, paint rule,
  F78 suppression gates, surface/header validity,
  zero-layout-shift, guardrail classifier, empty-
  registry failure.
- `Linkpoint/MacSharedFocus607TestVectors.swift` —
  golden checks for every rule above.
- pbxproj registration (ids 380/381), additions only.

macOS parameters, distinct from iOS — translation,
never a copy: mouse + keyboard, menu bar, multi-window
resizable desktop. The ring paints only in the key
window, only for keyboard / Full Keyboard Access /
menu-shortcut / VoiceOver provenance (a focusing mouse
click does not paint), never when disabled. Headers
are reached by VoiceOver rotor and pane-title
transfer, not by joining the Tab order. Suppression
is per-control, never app-wide, and requires the
c510 contrast pair verified plus bounds that can draw
the total stroke; otherwise the native AppKit ring
stays.

## Defects not copied

Panel onAppear stealing accessibility focus; header
losing its heading trait; non-interactive header in
the tab order; 12-line-window guardrail pairing;
unconditional suppression; pointer painting;
focusable surface with no name/keyboard activation;
unsanitised radius; tested-vs-drawn stroke divergence;
vacuous empty-registry guardrail pass; disabled state
outside the contract; provenance conflated by OR.

## Verification

UNVERIFIED-ON-APPLE: no Xcode on this VM. Swift balance
via fixed Apple `vectors.py` import (`swift_balance`),
Python replica of the policy logic, pbxproj diff vs
remote head additions-only. Disk 44 GB, below the
55 GB floor — source-only, no downloads. Shared Apple
STATE.md not edited (iOS leg race); this doc is the
record.

## Gaps / catch-up

- G-607-mac-1: live SwiftUI wrapper wiring behind this
  contract (button style / surface / header / text
  field call sites) and the guardrail in CI.
- G-607-mac-2: Xcode compile + vector run on
  macosArm64/macosX64.
