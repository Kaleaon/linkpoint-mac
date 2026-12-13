# Mirror cycle 523 (macOS) — field error semantics

Android PR #359 "Add errorMessage to ThemedTextField and
enforce error semantics" (merge 0f22728e, head ed503376,
base fea8865c, 13 files +272/-32; PAT-read exactly via
gh.py GH_LIMIT=1000000). Optional errorMessage,
effectiveIsError = isError || non-blank message,
SemanticsProperties.Error, default polite supportingText,
caller supportingText preserved; 11 validated call sites
across 7 screens migrated; source-scanning guardrail.
WCAG 3.3.1 / 1.4.1 / 4.1.2.

Landed (cycle 526, with 522/524): Linkpoint/MacFieldError523.swift
+ MacFieldError523TestVectors.swift.
Prior credit untouched: MacAccessibleControls,
MacFocusRing510, MacLiveRegionFocus497. No themed text
field existed on macOS; this is the pure policy a future
MacThemedTextField wires to (per-field-instance state,
border+glyph+text never colour alone, VoiceOver announce
on change only, error text not a Tab stop, focus never
stolen, menu bar unclaimed, no entitlement change).

Defects recorded, not copied: (1) bare isError with blank
message = colour-only error — flagged as caller bug.
(2) untrimmed message rendered — trimmed at resolution.
(3) caller supportingText silently suppressing visible
error copy — divergence named in the plan.

Verification: swift_balance via vectors.py import clean
([], 0) all four staged files (522 pair re-verified this
cycle too); python replica PASS. UNVERIFIED-ON-APPLE.

Landed cycle 526 via PAT Git Database API tree built on
remote bc981405 (tree a66925fb) — no synced checkout,
no git inside flagged scratch trees; pbxproj suffixes
02B0/02B1. Local mac-seed remains stale ce947fe (cycle-511
staged queue untouched); cycle-519 record-fill still
flag-held. UNVERIFIED-ON-APPLE.

Catch-up: MacThemedTextField wiring + 11-field adoption
checklist in MacFieldError523; first Xcode run executes
pinnedVectors522()/523().

Remote: 6dd5c237 (tree cd9b9f9d), parent bc981405,
readback verified (landed cycle 526 with 522+523+524).
