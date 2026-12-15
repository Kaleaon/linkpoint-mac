# Mirror cycle 599 (macOS) — canonical catalog order

Target: Android PR #773, merge b91e7bcd "Enforce
canonical string sorting and split top 4 Kotlin hub
files" (115 files, +38776/-37012): deterministic
alphabetical sorting of all 66 strings*.xml catalogs
with a sort/check tool wired into pre-commit and CI
guardrails, dynamic catalog discovery in
UiLocalizationCoverageTest, and signature-preserving
splits of ViewerHost / MoreScreens / LoginScreen /
Prefs into sibling files.

Residue audit (only genuine behaviour mirrored):
the hub splits are moves with lazy delegation
wrappers — nothing to mirror. The HUD overlay keys
were only relocated inside PrefsKeyRegistry (already
registered at the PR base); the it/ru
world_planet_leave* translations already existed at
the base; the claimed AndroidManifest dedup,
MapScreen snapshotAgentZ change, and
ViewerHostShoppingUnpackerController do not appear
in the diff. The sole behavioural residue is the
ordering guardrail itself.

macOS translation (mouse+keyboard, multi-window
resizable, menu bar, sandbox; Swift+SwiftUI,
Filament/Metal; never an iOS copy): bundled
Localizable.xcstrings plus dynamically discovered
sibling .xcstrings in bundle Resources (sandbox-
safe, read-only), Unicode-scalar key order (no
locale collation), plural variations tagged like
Android <plurals>, per-bundle audit shared across
windows, menu-bar status label. Credited untouched:
MacLocaleCatalog586 (per-locale completeness),
MacLocalizationPolicy (duplicate/plural checks) —
neither enforces key order or discovers catalogs.
Live catalog already canonical at landing (1,889
keys, en complete, fr/ja 348 each): contract lands,
no re-sort churn.

- `Linkpoint/MacStringCatalogOrder599.swift` —
  scalar-order comparator, adjacent-inversion
  violations in Android format, duplicate detection,
  canonical sequence, check==fix isCanonical, exact-
  suffix dynamic discovery with required-catalog
  assert, whole-bundle audit, menu label.
- `Linkpoint/MacStringCatalogOrder599TestVectors.swift`
  — golden checks incl. Android test values.
- `Linkpoint.xcodeproj/project.pbxproj` — both
  files registered (ids 364/365), additions only.

Defects not copied: Android --check passes catalogs
whose comments/blank lines --fix silently deletes
(check/fix disagree); discovery accepts any
strings*.xml under any values* dir (backups,
values-night); source-scanning tests omit
NoticesScreen.kt and PrefsNotificationMigration.kt;
PR body claims (new translations, HUD registration,
manifest/MapScreen/unpacker changes) absent from
the diff.

Verification: python replica PASS (incl. live
1,889-key catalog canonical), swift_balance ([],0)
both files via vectors.py import, pbxproj diff vs
remote head additions only. No Xcode —
UNVERIFIED-ON-APPLE.

Catch-up: G-599-mac-1 live wiring (bundle Resources
scan feeds audit at launch, menu-bar label, CI
check), G-599-mac-2 Xcode proof.
