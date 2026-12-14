# Mirror cycle 571 (macOS) — Android PR #523 async state

Origin: Android PR #523, merge `cdd4c49b827b36de0bc9eb12e39d4ef19d948291`
(head 36120857, base e00c5c5b, 25 files), read via PAT API.
`AsyncUiState.kt` (AsyncLoadState idle/loading/loaded/empty/timedOut/error,
AsyncActionFeedback idle/running/success/error, grid-search and
inventory-picker resolvers), `LinkpointAsyncStateView.kt` (container +
inline banner, polite live region, 48dp targets, resolveMessage),
core `GridSearchState.timedOut` (set on no-reply, cleared on retry),
19 strings × 10 locales, adoption in grid search / profile extras /
voice / chat / inventory dialogs / info screens / Build Studio.

Landed in Kaleaon/linkpoint-mac only: `Linkpoint/MacAsyncState571.swift`
+ `MacAsyncState571TestVectors.swift` (pbxproj 306/307), contract/policy
slice. UNVERIFIED-ON-APPLE (no Xcode; balance + python replica only).

macOS parameters: per-window/per-tool state in the multi-window shell,
VoiceOver announcements key-window only, 28pt pointer targets (not
48dp touch), Cmd-R retry / Esc dismiss / Cmd-. cancel, status-area
banners never modal sheets, Reduce Motion static progress, semantic
colours under Increase Contrast, in-memory only (no sandbox change).

Defects not copied: blank/untrimmed resolveMessage fallback; blank
Success/Error banner text; grid resolver had no Error outcome (failed
search read as Empty — explicit `failed` input added); stale results
masking a timeout (now `staleAfterTimeout` badge flag).

Catch-ups: G-571-mac-1 live wiring (SwiftUI container/banner in the
seven adopting workflows, per-window state stores, VoiceOver posting,
string catalog); G-571-mac-2 Xcode/Appetize proof. mac #540 remainder
still owed, not folded in.
