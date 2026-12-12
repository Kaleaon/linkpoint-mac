# Mirror cycle 477 (macOS) — entity-qualified controls + status badges

Target: Android delta `e8b0e834..d92d55df`, read via PAT
gh.py (GH_LIMIT=10000000; ahead 77, 55 files). Four PR merges:
#182 a11y `97ce9b90` (feat `87e497d6` inline entity-qualified
controls, non-color status badges, geometric radar markers),
#235 design-token codegen `5de466d5`, #304 SSA shape save
`259a70ea`, #259 AISv3 batch/COF `d92d55df`. ONE bounded
sub-chunk: #182's entity controls + status badges. Base
untouched (U-67). Disk 66 GB. UNVERIFIED-ON-APPLE.
Shared Apple STATE.md not edited (prior mac legs' pattern).

## Landed (macOS translation, MacAccessibleControls.swift)

- `formatEntityActionLabel`: visible action first (WCAG 2.5.3
  Label in Name), then entity; blank/em-dash entity falls
  back; dedupe when action already ends with entity.
- `statusSemantics`: label nil when blank, trimmed state as
  VoiceOver value (SC 4.1.2).
- `MacStatusBadgeTone`/`MacStatusBadgeColors` +
  `resolveStatusBadgeColors` (neutral surfaceVariant blend
  0.35, tones accent blend 0.16; text >=4.5:1, icon/border
  >=3.0:1, border vs surface AND effective background;
  translucent container composited opaque, cycle-90 D-R90-1)
  + theme convenience over MacResolvedTheme.
- Views: `MacEntityActionButton` (native button styles),
  `MacEntityIconButton` (SF Symbol, 48pt), 
  `MacEntityFilterChip` (non-color checkmark + isSelected
  trait/value), `MacStatusBadge` (capsule, border, decorative
  symbol, label/value). All: spoken label = tooltip (`.help`),
  visible text hidden from VoiceOver, keyboard-focusable.
- Live-wired: grid-search parcel/event inspector Owner/Host
  Profile + Teleport buttons now carry entity-qualified
  VoiceOver labels + tooltips (MacGridSearchActions.swift).
- `MacEntityControls477TestVectors`: Android's pinned label
  cases verbatim + corrections below + badge contrast over
  the whole compiled-in palette x layout catalogue, all tones.
- Credited prior macOS: cycle 90 accessible controls (this
  file), cycle 35 MacColorContrast/MacTheme, radar summary in
  MacMapRadarLogoAccessibility.

## Defects in Android delta, recorded not copied

- Bare-suffix dedupe collapses "Remove Alice" + entity "ice";
  macOS requires a word boundary.
- Fallback entity "—" unfiltered on Android; filtered here.
- New statusBadgeColors test asserts stale 56x17 catalogue
  while sibling tests moved to 62x21; macOS vectors pin ratios
  only, no catalogue counts (mac catalogue still 56x17 until
  #235's token/palette expansion is mirrored).

## Catch-up queued (rest of delta)

- #182 remainder: geometric radar markers (friend diamond /
  resident circle / blocked crossed-square, blocked-over-
  friend precedence, shape legend) into MacRadarMap +
  MacRadarAccessibility; PeopleScreens/AreaSearch/etc.
  inline-control adoption sweep.
- #235: design-token codegen, 62 palettes x 21 layouts,
  canonical packs/shells.
- #304: SSA shape save + live bake status.
- #259: AISv3 batch link creation + bounded-parallel COF sync.
- Earlier queue stands (#144/#174/#261/#292 remainders).

## Verification

swift_balance ([], 0) on both edited files via fixed Apple
vectors.py import; git diff --check clean. No Xcode/swiftc
on this VM: UNVERIFIED-ON-APPLE, vectors pinned not executed.

Landed: linkpoint-mac main `9c15d00eda3b8c4add8ae72e460476342c7a054c`
(parent e0553323, tree 680176e3 == local, PATCH 200, readback
verified, tmp ref deleted 404-confirmed; includes cycle-476
record-fill lines).
