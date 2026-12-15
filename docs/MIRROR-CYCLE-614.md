# Mirror cycle 614 (macOS) — Apple PR #216 viewport delta

Origin: Linkpoint-Apple PR #216, merge `845786a4` (head
`4750e13c`, 14 files +355/-93), follow-up to PR #208
already mirrored on macOS in cycle 604 (`3425b6a7`).
Most of the #216 body restates #208; genuine delta here:

- Staged engine selection (`MacViewportConsolidation614`):
  stable Metal default at selected tier (never forced
  reduced); experimental Filament only full tier +
  persisted opt-in `linkpoint.experimentalFilamentEngine`;
  init failure falls back to reduced Metal, banner owed;
  per-window remount key includes the opt-in.
- Typed combined view-effects plan: exact SSAO table
  (low LOW/LOW/LOW 0.5, medium MEDIUM/MEDIUM/LOW 0.5,
  high HIGH/HIGH/HIGH 1.0), exclusive FXAA/TAA/MSAA-4x,
  SSR; merges over live options, never resets them.
- Avatar-excluded LOD histogram in the cycle-604 path
  (`isAvatar` on `SceneObjectRef`, default false).
- Ingest shape none/single/batch; cycle-604 reset
  already covers #216's clear-reset.

Defects not copied: dead opt-in setter and dead combined
bridge method (typed entry points here, wiring
G-614-mac-1); opt-in toggle not remounting iOS host;
non-iOS forced-reduced branch and iOS-repo placeholder
viewport (48 pt touch, safe areas, hardcoded English);
raw-int coercion and AO reset; invented z=22 camera eye;
post-unlock transform reads and non-finite bucketing.
HUD change is a pure refactor; Appetize Filament
download removal is iOS CI only.

macOS: checkmarked View-menu/Settings opt-in, per-window
decisions in resizable multi-window shells, no new
entitlement, macosArm64/macosX64 base frameworks.
UNVERIFIED-ON-APPLE. Catch-up G-614-mac-1 live wiring,
G-614-mac-2 Xcode.
