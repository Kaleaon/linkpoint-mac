# Mirror cycle 676 (macOS): Settings search

Origin: Android `797e8664..59167024` (PR #1183 settings-search
localization + PR #1187 `chat_im_*` translations). The genuine
cross-platform contract is the settings search: localized
titles/subtitles/keywords, diacritic-folding normalization,
locale-aware case folding, non-Latin preservation, and
English/technical fallback tokens. The `chat_im_*` resource
translations are Android-only and were not mirrored. Apple
`b836bf0a..269d3045` is a 55-commit Stitch train that already
contains macOS-targeted work inside the Apple repo; none of it
was copied here (each model keeps its own repo).

macOS translation (`Linkpoint/MacSettingsSearch676.swift`):

- The Settings window's 31 panes gain a descriptor catalog
  (key/title/subtitle/keywords, TabView order) and selection
  tags; a new first Search pane filters the catalog as you
  type, Return opens the first match, clicking a result
  selects that pane in the same window, Clear / empty-state
  reset mirror Android's search-bar behaviour.
- Normalization matches Android exactly: locale lowercase,
  NFD decomposition, strip only U+0300...U+036F — Turkish
  dotted/dotless I fold per locale, Japanese dakuten stays
  distinct, Arabic/CJK survive, Hangul decomposes
  canonically on both sides.
- Filter is token-AND over title + subtitle + caller-supplied
  localized keywords + catalog keywords; blank query shows
  all panes. Catalog keywords include localized concept
  terms (shadows/privacy/language/accessibility) and the
  FPS/HUD/RLVa technical fallbacks.

Owed seams:

- Most mac pane titles are still hardcoded English; as panes
  gain localized titles they should feed the filter's
  provider seam (the Search pane currently searches the
  catalog titles). Full per-locale keyword resources like
  Android's are future work, not claimed here.
- Xcode run owed: Search pane layout, TabView selection
  tags, Return-to-first-match, VoiceOver labels.
  UNVERIFIED-ON-APPLE (no Xcode on this VM).
- Queued parity untouched: Find Original (#1086), Places
  adapter location-teleport verb + history feed
  (G-675-mac-1), chat-parser contract queue.
