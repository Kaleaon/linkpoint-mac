import Foundation

// Mirror cycle 521 (macOS): Android PR #346 rebind-dialog
// input forwarding, translated to NSWindow-scoped local
// monitors + menu-bar Command chords + GameController
// button/axis split. Vectors pin window scoping, capture
// exemptions, consumed/unconsumed delegation, and install
// ownership. UNVERIFIED-ON-APPLE (no Xcode).

enum MacRebindForward521TestVectors {
    static func pinnedVectors521() -> [String: Bool] {
        typealias P = MacRebindForward521
        var out: [String: Bool] = [:]
        let key = { (name: String) in
            P.Input.key(name: name, command: false, isRepeat: false)
        }

        // Capture window + attached sheet forward; other
        // windows and windowless events delegate.
        out["captureWindowCaptures"] =
            P.decide(P.Context(), key("w")) == .capture
        var sheet = P.Context()
        sheet.relation = .attachedSheetOrParent
        out["sheetForwards"] = P.decide(sheet, key("w")) == .capture
        var other = P.Context()
        other.relation = .otherWindow
        out["otherWindowDelegates"] =
            P.decide(other, key("w")) == .passThrough
        var none = P.Context()
        none.relation = .noWindow
        out["noWindowDelegates"] =
            P.decide(none, key("w")) == .passThrough
        var inactive = P.Context()
        inactive.captureActive = false
        out["inactiveDelegates"] =
            P.decide(inactive, key("w")) == .passThrough

        // Exemptions: Escape cancels, Tab traverses,
        // Command chords reach the menu bar, modifiers and
        // repeats never bind.
        out["escapeCancels"] =
            P.decide(P.Context(), key("escape")) == .cancelCapture
        out["escapeOtherWindowDelegates"] =
            P.decide(other, key("escape")) == .passThrough
        out["tabTraverses"] =
            P.decide(P.Context(), key("tab")) == .passThrough
        out["commandChordMenuBar"] = P.decide(
            P.Context(),
            .key(name: "w", command: true, isRepeat: false))
            == .passThrough
        out["modifierOnlyDelegates"] =
            P.decide(P.Context(), key("shift")) == .passThrough
        out["repeatDelegates"] = P.decide(
            P.Context(),
            .key(name: "return", command: false, isRepeat: true))
            == .passThrough

        // Return/Space activate a focused dialog button;
        // without button focus they are capturable keys.
        var button = P.Context()
        button.dialogButtonFocused = true
        out["returnActivatesButton"] =
            P.decide(button, key("return")) == .passThrough
        out["spaceActivatesButton"] =
            P.decide(button, key("space")) == .passThrough
        out["spaceCapturesUnfocused"] =
            P.decide(P.Context(), key("space")) == .capture
        var text = P.Context()
        text.textFieldFocused = true
        out["textFieldTypes"] =
            P.decide(text, key("w")) == .passThrough
        out["escapeStillCancelsInText"] =
            P.decide(text, key("escape")) == .cancelCapture

        // Gamepad: discrete button captures (consumed,
        // short-circuits), axis motion delegates.
        out["gamepadButtonCaptures"] = P.decide(
            P.Context(), .gamepadButton(name: "buttonA")) == .capture
        out["gamepadAxisDelegates"] =
            P.decide(P.Context(), .gamepadAxis) == .passThrough
        out["gamepadOtherWindowDelegates"] = P.decide(
            other, .gamepadButton(name: "buttonA")) == .passThrough

        // Install ownership: no double-wrap, stale
        // uninstall never restores over a newer owner.
        out["installFresh"] =
            P.installDecision(currentOwner: nil, newOwner: 1) == .install
        out["installSameOwnerNoWrap"] =
            P.installDecision(currentOwner: 1, newOwner: 1)
            == .alreadyInstalled
        out["installNewOwnerReplaces"] =
            P.installDecision(currentOwner: 1, newOwner: 2)
            == .replaceExisting
        out["restoreOwnToken"] =
            P.shouldRestore(currentOwner: 1, uninstallingOwner: 1)
        out["staleRestoreNoOp"] =
            !P.shouldRestore(currentOwner: 2, uninstallingOwner: 1)
        out["restoreWhenNoneNoOp"] =
            !P.shouldRestore(currentOwner: nil, uninstallingOwner: 1)

        return out
    }
}
