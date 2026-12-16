# Mirror cycle 642 (macOS leg)

Target: newest Apple (iOS) landing 46409616..829cad70.
Genuine delta: one commit, `fix(ios): split Docked
toolbar + AssetBlacklist body for type-checker` — an
iOS-internal compile-time split (close/refresh toolbar
items with precomputed label/min-height/action, else-if
precedence preserved; AssetBlacklist body split into
sections/row/toolbar, keys/ids unchanged). No behaviour
change and no macOS counterpart: the mac shell has no
DockedAreaSearchPanelHost toolbar chain or
AssetBlacklistManagerView body of that shape, and copying
iOS shell structure would violate the different-
parameters rule. Nothing to mirror; this leg advances
queued mac parity instead: @Observable batch 22.

## @Observable batch 22

Migrated end to end (LinkpointApp `@State` owners x4,
plain view vars in SessionView and the chat/omnifilter/
moderation/world-tools windows, no bindings into these
stores, no environment sites):

- `MacDockedLocalChatAdapter` (@MainActor kept)
- `OmnifilterEditorModel`
- `MacVoiceModerationAdapter`
- `MacWorldTools611Adapter`

`@ObservationIgnored` only on what no view reads: the
chat session/cmdline/macro seams and poll timer, the
omnifilter session closures, the moderation handlers,
pending self-mute and staged voice-processing settings.
Tracked gates stay tracked — `isSessionAttached`,
`sessionAttached`, account/caps/`toolsWindowIsKey` (the
menu bar follows the key window) and every status line —
so multi-window invalidation matches the old
ObservableObject behaviour.

Defects fixed, not copied: repeat-call equal assignments
equality-suppressed on the 1 s local-chat poll (merged
lines + status), the filter-log poll/clear, participant
and trust-input feeds, the moderator-mute fold, and the
world-tools probe. `MacModerationContext` carries a
closure and is not Equatable, so `updateContext` keeps
its unconditional assignment deliberately.

~9 ObservableObject stores remain (c615 audit basis ~96,
87 migrated; LoginViewModel form bindings are still the
dedicated-batch candidate). UNVERIFIED-ON-APPLE
(no Xcode on this VM).

Catch-up: G-638M-1 live Friends wiring; batch 23
(~9 stores); renderer begin/complete call sites when
an engine creation site lands; first Xcode vectors run.
