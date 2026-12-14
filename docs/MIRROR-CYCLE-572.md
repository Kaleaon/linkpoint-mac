# Mirror cycle 572 (macOS) — #572 localized-context principle (fallback)

Newest Android landing `ae322363d1b71fad3138933037cc43464ea3dea4`
(from `16c066df`) is PR #283, a Dependabot `actions/cache` bump in
three workflow files — non-substantive, nothing to mirror. Fallback
per brief: queued Android PR #572 localized context, merge
`d0c46e0410ce51bb6c9bcf0bf19e33079b3b552c` (head 291380e8, 35 files),
read via PAT API (`LocalizedContextProvider.kt`,
`LocaleRefreshCoordinator.kt` in full; file list for the rest).
Contract: per-app locale resolution ladder, comma-joined tag
normalization, persist-then-refresh, fault-isolated refresh of every
surface outside the main window, shell/social strings in ten locales.

Landed in Kaleaon/linkpoint-mac only:
`Linkpoint/MacLocalizedContext572.swift` +
`MacLocalizedContext572TestVectors.swift` (pbxproj 308/309),
contract/policy slice over the existing LanguageSettings /
MacLocalizationPolicy / Localizable.xcstrings (credited, not
replaced). UNVERIFIED-ON-APPLE (no Xcode; balance + python replica
only).

macOS parameters: system per-app override (AppleLanguages) > stored
in-app selection > bundle preferred > system default > `und`;
refresh surfaces are menu bar (main + Dock menu), all open windows,
Settings scene, notification categories, Dock badge, status item —
no channels/widgets/tiles; in-app updates immediate, system
per-app override change flagged relaunch-required for full apply;
VoiceOver announcement key-window only.

Defects not copied: unvalidated/duplicate/case-variant tags passing
through; unconditional refresh on unchanged selection; refresh
failures swallowed invisibly (now per-surface retryable report);
mid-refresh re-entry (now coalesced to one trailing refresh).

Catch-ups: G-572-mac-1 live wiring (LanguageSettings/Settings scene
adoption, menu-bar/window/notification/Dock refresh executors,
string-catalog coverage for the ten-locale shell/social set);
G-572-mac-2 Xcode/Appetize proof. Still owed, not folded in: #540
transactions/offline/routes remainder, #573, #487, and AO docked
alignment (Android head docked; MacDockedViewport569 modal).
