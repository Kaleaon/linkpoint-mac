# Mirror cycle 510 (macOS): focus-ring tokens

Android PR #368 "feat(a11y): add contrast-verified
focus ring tokens and shared focus modifiers"
(merge 5486102b = Android head, head 13bc4bb0, base
3b4a2710, 17 files +341/-75), read exactly via PAT
gh.py (GH_LIMIT=1000000, STATUS 200).

Semantics (diff, not PR body): ResolvedLook gains
focusRingColor/focusRingHaloColor via
resolveFocusRingPair — ring >= 3:1 against card,
panel, and header when one colour can satisfy all
three, else anchored >= 4.5:1 on cardSurface; halo
is cardSurface pushed to 9:1 against the ring.
AccessibleControls gains linkpointFocusRing (2 dp
ring over a ring+2 dp halo stroke, drawWithContent,
zero layout shift), linkpointFocusable, and
linkpointFocusableHeader (focusRequester + heading
semantics). Call sites: all SkinSlider NavChrome
thumb branches (16 ring applications, shape-matched),
3 interactive canvases (texture preview, radar,
minimap), 4 headers (tool panel, minimap, MCP HUD,
script dialog). Tests pin contrast over 62 palettes
x 21 packs (1,302 combos) and reject bare
.focusable() under viewer/ui.

Prior mac credit, untouched: MacColorContrast
(cycle 35), MacAccessibleControls (cycle 90),
MacLiveRegionFocus497 (panel focus/headings),
MacShellChromePolicy header slots. No focus-ring
tokens, pair resolver, or ring geometry existed —
that was the gap. ensureMinContrastAgainstAll is
new here (mac had only the Both variant).

Landed: MacFocusRing510 policy + 24 pinned vectors
(pbxproj 296/297), translated to macOS parameters:
ring shows for keyboard/programmatic focus in the
key window only (mouse keeps native appearance,
non-key windows never paint, VoiceOver cursor is
system-drawn); Increase Contrast widens ring 2->3 pt;
native sliders/controls keep the AppKit ring, themed
thumbs/canvases/headers carry the shared ring;
headers get @FocusState target ids + heading trait.
Policy-only: no SwiftUI modifier wiring faked. No
entitlement change.

Defects recorded, not copied: (1) Android's
two-colour guarantee is palette-bound — halo derives
from cardSurface only, and the exact algorithm fails
max(ring,halo) >= 3:1 on 210/20,000 random surface
triples (worst 2.30:1); here the pair is verified
against all surfaces with a black/white extreme-pair
fallback (provably >= 4.58:1 two-colour anywhere;
fixed sweep 0/5,000 fails, witness pinned in
vectors). (2) The guardrail regex rejects only
empty-paren .focusable(); .focusable(enabled=...)
without a ring slips through — catalog here is by
surface kind. (3) drawWithContent cannot prevent
ancestor clipping; halo extends 2 pt past bounds,
carried here as explicit overflow allowance.

Verification: swift_balance ([],0) x2 via vectors.py
import; python mirror of the resolver + sweeps PASS.
UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: live wiring (theme token resolution from
MacPalettes surfaces, SwiftUI ring modifier on themed
sliders/canvases/headers, key-window focus tracking);
first Xcode run executes pinnedVectors510().

Remote: 058742a08326cfda0866bd46a7b8662a625a0dc0
(parent ab6a3d4b fresh-read, tree 301ebb12 verified
equal local/remote, PATCH 200, readback 4 files
+506/-0, tmp ref deleted).
