import Foundation

// Mirror cycle 523 (macOS): Android PR #359 field error
// semantics, translated to a per-field macOS policy.
// Vectors pin effective-error derivation, trimming,
// supporting-text precedence + suppression flag, bare-error
// flag, announce-on-change only, and the guardrail rule.
// UNVERIFIED-ON-APPLE (no Xcode).

enum MacFieldError523TestVectors {
    static func pinnedVectors523() -> [String: Bool] {
        typealias P = MacFieldError523
        var out: [String: Bool] = [:]

        let clean = P.resolve(
            isError: false, errorMessage: nil,
            callerSupportingText: nil, previousMessage: nil)
        out["cleanNoError"] = !clean.isError
            && clean.supportingText == nil
            && clean.announcement == nil

        let blank = P.resolve(
            isError: false, errorMessage: "   ",
            callerSupportingText: nil, previousMessage: nil)
        out["blankMessageNoError"] = !blank.isError
            && blank.message == nil

        let err = P.resolve(
            isError: false, errorMessage: "  Invalid UUID  ",
            callerSupportingText: nil, previousMessage: nil)
        out["messageImpliesErrorTrimmed"] = err.isError
            && err.message == "Invalid UUID"
            && err.supportingText == "Invalid UUID"
            && err.announcement == "Invalid UUID"
            && !err.visibleCopySuppressed
            && !err.bareErrorFlag

        let same = P.resolve(
            isError: false, errorMessage: "Invalid UUID",
            callerSupportingText: nil,
            previousMessage: "Invalid UUID")
        out["noReannounceUnchanged"] = same.announcement == nil

        let cleared = P.resolve(
            isError: false, errorMessage: nil,
            callerSupportingText: nil,
            previousMessage: "Invalid UUID")
        out["clearingAnnouncesNothing"] =
            cleared.announcement == nil && !cleared.isError

        let bare = P.resolve(
            isError: true, errorMessage: nil,
            callerSupportingText: nil, previousMessage: nil)
        out["bareErrorFlagged"] = bare.isError
            && bare.bareErrorFlag && bare.message == nil

        let suppressed = P.resolve(
            isError: false, errorMessage: "Too large",
            callerSupportingText: "Maximum 8 GB",
            previousMessage: nil)
        out["callerTextWinsSuppressionNamed"] =
            suppressed.supportingText == "Maximum 8 GB"
            && suppressed.visibleCopySuppressed
            && suppressed.message == "Too large"

        let matching = P.resolve(
            isError: false, errorMessage: "Maximum 8 GB",
            callerSupportingText: "Maximum 8 GB",
            previousMessage: nil)
        out["matchingCallerTextNotSuppressed"] =
            !matching.visibleCopySuppressed

        out["guardrail"] =
            P.callSiteCompliant(
                validated: true, passesErrorMessage: true,
                chainsFieldErrorModifier: false)
            && P.callSiteCompliant(
                validated: true, passesErrorMessage: false,
                chainsFieldErrorModifier: true)
            && !P.callSiteCompliant(
                validated: true, passesErrorMessage: false,
                chainsFieldErrorModifier: false)
            && P.callSiteCompliant(
                validated: false, passesErrorMessage: false,
                chainsFieldErrorModifier: false)

        out["checklist11"] = P.adoptionChecklist.count == 11
            && Set(P.adoptionChecklist).count == 11

        return out
    }
}
