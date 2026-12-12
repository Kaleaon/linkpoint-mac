# Mirror cycle 468 (macOS) — PR #122 ShellChromeState / ThemedToolPanel extraction

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE. Builds on remote eacb38c9 (467 record).

## Target

Android PR #122 feature
6e7104717337a0f3e78217bec73da70e23eae13c "Extract shared
ShellChromeState, shell slots, and single-skeleton
ThemedToolPanel" (9 files +2249/-2702, merge 34ca9f65,
read exactly via PAT at HEAD form): behaviour-preserving
refactor — immutable ShellChromeState (title, subtitle,
balance, selectedTab, isWide, snack, host, 5 callbacks)
dispatched with one content slot to all 17 NavChrome
shells; shared HeaderActionIcons / ShellScaffoldFrame /
ShellHeaderRow / NavTabItem slots; ThemedToolPanel rebuilt
on a single Surface skeleton driven by PanelChromeStyle
tokens from panelChromeStyle() for all 17 packs;
ThemedToolPanelStyleTest pins close sizes (13 beveled /
18 / default 24), spine, divider, badge, top strip and
subtitle placement across the 56x17 palette matrix.

## macOS translation

Compose never copies: no Scaffold/SnackbarHost/IME hiding/
movableContentOf, no iOS touch shell. Desktop parameters:
mouse+keyboard (48pt hit floor, menu-bar/toolbar routing
of the same five actions, Cmd-W/Esc panel close),
multi-window resizable (680pt wide breakpoint per window,
each window owns its state), menu bar, macOS sandbox.
Existing MacNavChrome (17), MacLayoutPacks.all (17) and
MacDesignPackTab (6) credited, not redone. Contract-only
this cycle: wiring the existing MacDesignPackShells views
onto the state struct without an Xcode compile would be
unverifiable churn; the token/state contract lands first
(G-468-1).

- `MacShellChromePolicy.swift` (new): MacShellChromeState468
  + action/header-action intents in Android order,
  680pt wide rule, blank-subtitle suppression, 17-shell
  dispatch table bijective with MacNavChrome, scaffold
  bottom-bar rule (IME term dropped), header rules
  (heading, 1-line ellipsis), nav-tab rules (48 floor,
  nav_tab_<tab> identifier), full PanelChromeStyle token
  table for all 17 packs (shape/chamfer, container slot+
  alpha, border, elevation, outer/top-strip, spine, badge,
  header colour rule + WCAG AA floor, pinstripe, paddings,
  title kind/spacing/weight/formatters, subtitle placement/
  format, divider, close style/size, body padding/spacing),
  single-skeleton constants (1 surface, 1 close,
  tool_panel_close, 48 target, 22/1.5 beveled face),
  spine/badge geometry.
- `MacShellChromePolicyTestVectors.swift` (new):
  pinnedVectors468(), 17-pack loop mirroring
  ThemedToolPanelStyleTest plus state/dispatch/slot checks
  (~120 checks incl. per-pack).
- pbxproj IDs …222/…223 (fresh beyond …221; no duplicates).

## Gaps

- G-468-1: live wiring owed — MacDesignPackShells /
  toolbar / menu commands adopt MacShellChromeState468 and
  panels render from macPanelChromeStyle468; needs Xcode.
- G-468-2: colour slots resolve in the theme layer; WCAG
  AA header contrast (Android activeAccentForeground) must
  be re-verified there, not assumed.
- G-468-3: first Xcode run must execute pinnedVectors468();
  Apple proof pending.

Verification: swift_balance ([],0) x2 via fixed vectors.py
import form; python mirror of Android close-size sets PASS
(2 beveled / 7 icon-18 / 8 default = 17); vectors pinned
not executed, no Xcode. Disk 66 GB.

Remote: 916ec479846930d85ab8ec88773907ff9c809ace, tree
329051206f197b58a8e6dadee9a5b7b6301e6437 (verified equal
local/remote, parent eacb38c9, 4 files +932).
