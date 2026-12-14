# Mirror cycle 568 (macOS): language pill/picker (Android PR #569)

Origin: Android PR #569, merge
`fd60d7fb7e1e24407d171d01cfbfb93d80d00e6e` (brief's `16c066df`
is the #573 merge; corrected from the PR record). Not already
present on macOS: remote tree at `dc67662c` has the U-63
`LanguageSettings.swift` pane but no #569 pill/picker contract.
Mirrored chunk: 9-language catalog (autonyms, pill codes,
keywords, RTL), tag normalization, active resolution, searchable
picker with System default row, login pill, Settings panel
contract, persisted selection. Android mechanics (LocaleManager,
attachBaseContext, locale-config, bundle splits, bottom sheet,
48dp targets) not copied; U-63 preference not replaced.

Landed: `Linkpoint/MacLanguagePill568.swift` +
`Linkpoint/MacLanguagePill568TestVectors.swift` (pbxproj 300/301).

macOS translation only (Kaleaon/linkpoint-mac): mouse + keyboard
(toolbar pill click, arrows/Return/Escape/type-to-search),
multi-window resizable UI (app-global selection reflected in
every window's pill, picker sheet on the key window, resizable
with minimum size), menu bar (View > Language…, Settings
Command-comma Language pane, same picker), sandbox persistence
(app-container UserDefaults `app_language_tag`). Arabic mirrors
chrome RTL; viewport/minimap never mirrored. No iOS parameters.

Origin defects not copied: unknown tag silently became System
default (now nil + flagged, stored value preserved); zh-Hant/
zh-TW resolved to zh-Hans (now unsupported); RTL could follow
an unsupported system language around English text (now follows
resolved language); substring search matched "en" inside other
keywords (now exact code / word-prefix, diacritic-folded);
rememberSaveable stale query on reopen (now reset on open).

Verification: swift_balance via fixed Apple vectors.py import;
Python replica of vector logic. No Xcode here.

UNVERIFIED-ON-APPLE. Catch-ups: G-568-mac-1 live wiring (toolbar
pill, menu item, Settings pane, sheet, UserDefaults + U-63
preference bridge, RTL chrome); G-568-mac-2 Xcode/Appetize.
Still owed: #540 transactions/offline/routes/screen-parity +
LocalGrid remainder, #573 test infrastructure, #487 gyro.
