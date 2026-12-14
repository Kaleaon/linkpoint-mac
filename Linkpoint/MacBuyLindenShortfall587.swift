// Mirror cycle 587 (macOS) — inline Buy L$ shortfall
// actions in commerce sheets. macOS translation of
// Android PR #697 ("Add inline Buy L$ shortfall actions
// to commerce modals", head 763fd8458c9da40abea530a2dc5
// 0f7c7974d19f4, merge 3fc17cbbb56911b9e271278c52e749f
// 938899e01, 4 files +250/-15; merged 2026-12-14, not
// in shipped v2.0.0.575 which predates the merge).
//
// Android semantics, exactly:
//  1. Object buy: offer Buy L$ iff the active grid's
//     buyCurrencyUrl validates to a non-blank HTTPS URL
//     AND (price is unaffordable up front OR a late
//     BuyObjectResult.InsufficientBalance came back).
//     Confirm stays disabled while unaffordable. The
//     late-error flag clears when balance/price make
//     the object affordable again, and on resubmit.
//  2. Linden payment: offer Buy L$ iff validated URL
//     AND validation is InsufficientBalance — shown
//     under the entry shortfall and under the confirm
//     error, the latter also for a late
//     PaymentSubmissionResult.Rejected whose reason is
//     InsufficientBalance. The rejected reason clears
//     on amount edit, preset pick, back-to-entry,
//     biometric gate, disconnect, success, and balance
//     change. No other validation state offers it.
//  3. The button reuses the existing Buy L$ label,
//     opens the validated URL externally, and never
//     transmits money itself.
//
// Credited, not redone: MacObjectBuySheet.swift (logic
// + insufficient text + confirm gating),
// MacPaymentModel.swift (PaymentValidationResult with
// insufficientBalance), MacBuyLand522.swift. This file
// adds only the #697 shortfall-offer policy; live
// wiring into those views is catch-up G-587-mac-1.
//
// Defect not copied: Android's shouldOfferBuyLinden
// predicates check only non-blank and trust the caller
// to have validated; an unvalidated http:/javascript:
// URL passed in would be offered. Here every predicate
// re-validates HTTPS itself, so no call site can offer
// an unsafe URL. Android also clears the payment
// rejected reason on ANY balance emission, which can
// hide a just-received late rejection when the balance
// refresh lands after it; here clearing on balance
// change requires the new balance to actually cover
// the requested amount.
//
// macOS parameters (mouse + keyboard, multi-window
// resizable, menu bar, sandbox/entitlements, file
// conventions; Swift + SwiftUI, Filament/Metal;
// macosArm64/macosX64; never iOS shell/settings):
//  - The offer is a real Button in the owning sheet's
//    window, reachable by Tab/arrow keys, activated by
//    Return/Space when focused; it is never the default
//    button, so Return in the amount field cannot
//    accidentally leave checkout for the browser.
//  - Opening uses NSWorkspace with the validated URL
//    (sandbox: outgoing network / browser handoff only,
//    no file access); checkout state stays put in its
//    window while the browser opens separately, and
//    other windows' sheets are unaffected — offer state
//    is per-sheet, never app-global.
//  - VoiceOver label is the Buy L$ label plus an
//    "opens in browser" hint; the shortfall text stays
//    a separate polite announcement.
//  - Menu bar: no new menu item; the action lives only
//    in the shortfall context, matching Android.

import Foundation

enum MacBuyLindenShortfall587 {
    /// Placement of the offer, mirroring Android's three
    /// test tags.
    enum Placement: String, Equatable {
        case objectBuy = "object_buy_buy_l_button"
        case paymentEntry = "payment_entry_buy_l_button"
        case paymentConfirm = "payment_confirm_buy_l_button"
    }

    /// Payment validation states, named after Android's
    /// PaymentValidationResult / MacPaymentModel cases.
    enum PaymentValidation: Equatable {
        case valid(amount: Int)
        case emptyAmount
        case invalidAmount
        case balanceUnavailable
        case insufficientBalance(available: Int, requested: Int)
        case selfTransferNotAllowed
        case customAmountHidden
        case objectNotPayable
    }

    /// Validate a grid buyCurrencyUrl: HTTPS only, real
    /// host, no embedded credentials. Returns the
    /// trimmed URL string or nil. (Android:
    /// BuyLandModalDefaults.validatedHttpsUrl over
    /// LoginClient.sanitizeOptionalHttpsUrl.)
    static func validatedHttpsUrl(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil
        else { return nil }
        return trimmed
    }

    // MARK: Object buy (Android ObjectBuySheetLogic)

    static func isUnaffordable(balance: Int?, price: Int) -> Bool {
        price > 0 && balance != nil && balance! < price
    }

    /// Offer iff validated URL and (unaffordable up
    /// front or late insufficient-balance result).
    static func shouldOfferBuyLindenObjectBuy(
        unaffordable: Bool,
        insufficientBalanceError: Bool,
        buyCurrencyUrl: String?
    ) -> Bool {
        validatedHttpsUrl(buyCurrencyUrl) != nil
            && (unaffordable || insufficientBalanceError)
    }

    /// Which object-buy placement shows: inside the
    /// shortfall card when unaffordable, below the
    /// feedback error for a late rejection; never both.
    static func objectBuyPlacement(
        unaffordable: Bool,
        insufficientBalanceError: Bool,
        buyCurrencyUrl: String?
    ) -> Placement? {
        guard shouldOfferBuyLindenObjectBuy(
            unaffordable: unaffordable,
            insufficientBalanceError: insufficientBalanceError,
            buyCurrencyUrl: buyCurrencyUrl)
        else { return nil }
        return .objectBuy
    }

    /// Late-error flag lifecycle: set only by an
    /// insufficient-balance result; cleared on resubmit
    /// and once the object is affordable again.
    static func nextInsufficientBalanceError(
        current: Bool,
        balance: Int?,
        price: Int,
        resubmitting: Bool,
        gotInsufficientBalanceResult: Bool
    ) -> Bool {
        if gotInsufficientBalanceResult { return true }
        if resubmitting { return false }
        if !isUnaffordable(balance: balance, price: price) {
            return false
        }
        return current
    }

    // MARK: Linden payment (Android LindenPaymentModalDefaults)

    static func shouldOfferBuyLindenPayment(
        validation: PaymentValidation?,
        buyCurrencyUrl: String?
    ) -> Bool {
        guard validatedHttpsUrl(buyCurrencyUrl) != nil,
              case .insufficientBalance = validation
        else { return false }
        return true
    }

    /// Entry placement: live validation only. Confirm
    /// placement: live validation OR the late rejected
    /// reason (Android's offerConfirmBuyLinden).
    static func paymentPlacement(
        stepIsConfirm: Bool,
        validation: PaymentValidation?,
        submitRejectedReason: PaymentValidation?,
        buyCurrencyUrl: String?
    ) -> Placement? {
        if stepIsConfirm {
            let offer = shouldOfferBuyLindenPayment(
                validation: validation, buyCurrencyUrl: buyCurrencyUrl)
                || shouldOfferBuyLindenPayment(
                    validation: submitRejectedReason,
                    buyCurrencyUrl: buyCurrencyUrl)
            return offer ? .paymentConfirm : nil
        }
        return shouldOfferBuyLindenPayment(
            validation: validation, buyCurrencyUrl: buyCurrencyUrl)
            ? .paymentEntry : nil
    }

    /// Events that clear the late rejected reason
    /// (Android: amount edit, preset pick, back to
    /// entry, biometric gate, disconnect, success).
    enum RejectedReasonEvent: Equatable {
        case amountEdited
        case presetPicked
        case backToEntry
        case biometricGateStarted
        case disconnected
        case sent
        case rejected(PaymentValidation)
        case balanceChanged(newBalance: Int?)
    }

    static func nextRejectedReason(
        current: PaymentValidation?,
        event: RejectedReasonEvent
    ) -> PaymentValidation? {
        switch event {
        case .rejected(let reason):
            return reason
        case .balanceChanged(let newBalance):
            // Defect not copied: Android clears on any
            // balance emission. Clear only when the new
            // balance covers the rejected request (or
            // there is no insufficient-balance reason).
            guard case .insufficientBalance(_, let requested) = current
            else { return nil }
            if let newBalance, newBalance >= requested { return nil }
            return current
        case .amountEdited, .presetPicked, .backToEntry,
             .biometricGateStarted, .disconnected, .sent:
            return nil
        }
    }

    // MARK: macOS presentation parameters

    /// The offer is never the default button: Return in
    /// a text field must not trigger a browser handoff.
    static let offerIsDefaultButton = false
    /// Opens externally via NSWorkspace; the sheet and
    /// its window stay exactly as they were.
    static let opensExternally = true
    /// Offer state is per-sheet/per-window, never
    /// app-global across windows.
    static let stateIsPerSheet = true
    static let voiceOverHint = "Opens in browser"
}
