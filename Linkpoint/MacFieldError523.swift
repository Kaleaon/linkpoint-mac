import Foundation

// MARK: - Themed text-field error semantics (cycle 523)
//
// Android PR #359 "Add errorMessage to ThemedTextField and
// enforce error semantics" (merge 0f22728e, head ed503376,
// base fea8865c, 13 files +272/-32; 2 files are unrelated
// SharedTextureCacheCoordinator/NativeBufferPool churn).
// Semantics: optional errorMessage on ThemedTextField,
// effectiveIsError = isError || !errorMessage.isNullOrBlank(),
// SemanticsProperties.Error attached when non-blank, default
// polite-live-region supportingText when the caller supplied
// none, caller supportingText preserved; 11 validated call
// sites across 7 screens migrated (RLVA trusted owner,
// contact link, Build Studio UUIDs, MCP URLs, sound stream
// URL, cache limit GB/MB, profile display name, bug-report
// endpoint); source-scanning guardrail requires every
// validated ThemedTextField to pass errorMessage or chain
// the field-error modifier. WCAG 3.3.1 / 1.4.1 / 4.1.2.
//
// Prior mac credit, untouched: MacAccessibleControls
// (polite/assertive announcements, switch/checkbox/radio/
// slider rows, status badges), MacFocusRing510 (keyboard-
// only focus ring), MacLiveRegionFocus497. No themed text
// field / field-error surface existed on macOS — that is
// the gap; this file is the pure policy a future
// MacThemedTextField wires to.
//
// macOS translation (never an iOS/Android copy):
// - Error is never colour alone: border + warning glyph +
//   visible text under the field (1.4.1), in the field's
//   own window; state is per-field-instance, so a second
//   window editing the same setting shows its own error.
// - VoiceOver: the message rides the field's accessibility
//   value/help and is announced once when it changes, not
//   on every redraw; the error text itself is not a Tab
//   stop (mouse + Full Keyboard Access parameters).
// - Focus is never stolen on error appearance or clearing;
//   Tab order is unchanged whether or not an error shows.
// - Menu bar unclaimed; no entitlement change.
//
// Defects in the Android slice, recorded, not copied:
// (1) isError=true with a blank message renders the error
//     colour with no semantics and no text — colour-only
//     error, the exact 1.4.1 failure the PR targets. Here
//     a bare isError with no message is a caller bug the
//     policy flags, and presentation requires a message.
// (2) The default supportingText renders the message
//     untrimmed, so "  bad  " announces with padding; here
//     the message is trimmed once at resolution.
// (3) Caller supportingText silently suppresses the visible
//     error copy while semantics still fire, so sighted and
//     TalkBack users can be told different things; here the
//     plan names that divergence explicitly instead of
//     hiding it.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacFieldError523 {

    /// Resolved presentation for one field instance.
    struct Plan: Equatable {
        /// Error styling/semantics active.
        var isError: Bool
        /// Trimmed message, nil when none/blank.
        var message: String?
        /// Visible supporting text under the field.
        var supportingText: String?
        /// True when caller supporting text hides the visible
        /// error copy (defect 3, surfaced not hidden).
        var visibleCopySuppressed: Bool
        /// True for isError with no message (defect 1).
        var bareErrorFlag: Bool
        /// VoiceOver announcement owed, only on change.
        var announcement: String?
    }

    static func resolve(
        isError: Bool,
        errorMessage: String?,
        callerSupportingText: String?,
        previousMessage: String?
    ) -> Plan {
        let trimmed = errorMessage?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let message = (trimmed?.isEmpty == false) ? trimmed : nil
        let effective = isError || message != nil
        let caller = callerSupportingText.flatMap {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
                .isEmpty ? nil : $0
        }
        let supporting = caller ?? message
        return Plan(
            isError: effective,
            message: message,
            supportingText: supporting,
            visibleCopySuppressed: message != nil
                && caller != nil && caller != message,
            bareErrorFlag: isError && message == nil,
            announcement: message != previousMessage
                ? message : nil)
    }

    /// Guardrail translation: a validated field call site is
    /// compliant iff it passes an error message or chains
    /// the field-error modifier; a bare isError alone is not.
    static func callSiteCompliant(
        validated: Bool,
        passesErrorMessage: Bool,
        chainsFieldErrorModifier: Bool
    ) -> Bool {
        !validated || passesErrorMessage
            || chainsFieldErrorModifier
    }

    /// The 11 migrated Android call sites, as the macOS
    /// adoption checklist (same fields, mac parameters).
    static let adoptionChecklist = [
        "settings_rlva_trusted_owner_input",
        "contact_link_input",
        "build_legacy_tex_uuid",
        "build_pbr_base_uuid",
        "build_texture_input",
        "mcp_public_url_input",
        "mcp_relay_url_input",
        "sound_custom_stream_input",
        "settings_cache_limit_input",
        "profile_display_name_input",
        "bug_endpoint_input",
    ]
}
