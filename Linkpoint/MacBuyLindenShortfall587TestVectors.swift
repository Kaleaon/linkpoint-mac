// Golden checks for mirror cycle 587 (Android PR #697
// inline Buy L$ shortfall actions). Pure data +
// self-check; mirrored by the python replica run at
// landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacBuyLindenShortfall587TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias S = MacBuyLindenShortfall587
        let valid = "https://secondlife.com/my/lindex/buy.php"
        let shortfall = S.PaymentValidation
            .insufficientBalance(available: 50, requested: 250)

        // URL validation (defect not copied: predicates
        // re-validate, non-blank is not enough).
        check(S.validatedHttpsUrl(valid) == valid, "url-valid")
        check(S.validatedHttpsUrl("  \(valid)  ") == valid, "url-trim")
        check(S.validatedHttpsUrl(nil) == nil, "url-nil")
        check(S.validatedHttpsUrl("") == nil, "url-empty")
        check(S.validatedHttpsUrl("   ") == nil, "url-blank")
        check(S.validatedHttpsUrl("http://secondlife.com/buy") == nil,
              "url-http")
        check(S.validatedHttpsUrl("javascript:alert(1)") == nil, "url-js")
        check(S.validatedHttpsUrl("https://") == nil, "url-nohost")
        check(S.validatedHttpsUrl("https://user:pw@example.com/buy")
              == nil, "url-creds")
        check(S.validatedHttpsUrl("HTTPS://example.com/buy") != nil,
              "url-case")

        // Object buy predicate: Android truth table.
        check(S.shouldOfferBuyLindenObjectBuy(
            unaffordable: true, insufficientBalanceError: false,
            buyCurrencyUrl: valid), "obj-unaffordable")
        check(S.shouldOfferBuyLindenObjectBuy(
            unaffordable: false, insufficientBalanceError: true,
            buyCurrencyUrl: valid), "obj-late")
        check(S.shouldOfferBuyLindenObjectBuy(
            unaffordable: true, insufficientBalanceError: true,
            buyCurrencyUrl: valid), "obj-both")
        check(!S.shouldOfferBuyLindenObjectBuy(
            unaffordable: false, insufficientBalanceError: false,
            buyCurrencyUrl: valid), "obj-affordable")
        check(!S.shouldOfferBuyLindenObjectBuy(
            unaffordable: true, insufficientBalanceError: false,
            buyCurrencyUrl: nil), "obj-nourl")
        check(!S.shouldOfferBuyLindenObjectBuy(
            unaffordable: true, insufficientBalanceError: true,
            buyCurrencyUrl: "   "), "obj-blankurl")
        check(!S.shouldOfferBuyLindenObjectBuy(
            unaffordable: false, insufficientBalanceError: true,
            buyCurrencyUrl: nil), "obj-late-nourl")
        check(!S.shouldOfferBuyLindenObjectBuy(
            unaffordable: true, insufficientBalanceError: false,
            buyCurrencyUrl: "http://example.com/buy"), "obj-httpurl")

        // Unaffordable definition.
        check(S.isUnaffordable(balance: 50, price: 250), "unafford-yes")
        check(!S.isUnaffordable(balance: 250, price: 250), "unafford-eq")
        check(!S.isUnaffordable(balance: nil, price: 250), "unafford-nil")
        check(!S.isUnaffordable(balance: 0, price: 0), "unafford-free")

        // Late-error lifecycle.
        check(S.nextInsufficientBalanceError(
            current: false, balance: 300, price: 250,
            resubmitting: false, gotInsufficientBalanceResult: true),
            "late-set")
        check(!S.nextInsufficientBalanceError(
            current: true, balance: 50, price: 250,
            resubmitting: true, gotInsufficientBalanceResult: false),
            "late-resubmit")
        check(!S.nextInsufficientBalanceError(
            current: true, balance: 300, price: 250,
            resubmitting: false, gotInsufficientBalanceResult: false),
            "late-affordable")
        check(S.nextInsufficientBalanceError(
            current: true, balance: 50, price: 250,
            resubmitting: false, gotInsufficientBalanceResult: false),
            "late-stays")

        // Payment predicate: Android truth table.
        check(S.shouldOfferBuyLindenPayment(
            validation: shortfall, buyCurrencyUrl: valid), "pay-shortfall")
        check(!S.shouldOfferBuyLindenPayment(
            validation: shortfall, buyCurrencyUrl: nil), "pay-nourl")
        check(!S.shouldOfferBuyLindenPayment(
            validation: shortfall, buyCurrencyUrl: ""), "pay-emptyurl")
        check(!S.shouldOfferBuyLindenPayment(
            validation: shortfall, buyCurrencyUrl: "   "), "pay-blankurl")
        check(!S.shouldOfferBuyLindenPayment(
            validation: .valid(amount: 50), buyCurrencyUrl: valid),
            "pay-valid")
        check(!S.shouldOfferBuyLindenPayment(
            validation: .emptyAmount, buyCurrencyUrl: valid), "pay-empty")
        check(!S.shouldOfferBuyLindenPayment(
            validation: .invalidAmount, buyCurrencyUrl: valid),
            "pay-invalid")
        check(!S.shouldOfferBuyLindenPayment(
            validation: .balanceUnavailable, buyCurrencyUrl: valid),
            "pay-unavailable")
        check(!S.shouldOfferBuyLindenPayment(
            validation: .selfTransferNotAllowed, buyCurrencyUrl: valid),
            "pay-self")
        check(!S.shouldOfferBuyLindenPayment(
            validation: .customAmountHidden, buyCurrencyUrl: valid),
            "pay-hidden")
        check(!S.shouldOfferBuyLindenPayment(
            validation: .objectNotPayable, buyCurrencyUrl: valid),
            "pay-notpayable")
        check(!S.shouldOfferBuyLindenPayment(
            validation: nil, buyCurrencyUrl: valid), "pay-nil")

        // Placements.
        check(S.objectBuyPlacement(
            unaffordable: true, insufficientBalanceError: false,
            buyCurrencyUrl: valid) == .objectBuy, "place-obj")
        check(S.objectBuyPlacement(
            unaffordable: false, insufficientBalanceError: false,
            buyCurrencyUrl: valid) == nil, "place-obj-none")
        check(S.paymentPlacement(
            stepIsConfirm: false, validation: shortfall,
            submitRejectedReason: nil, buyCurrencyUrl: valid)
            == .paymentEntry, "place-entry")
        check(S.paymentPlacement(
            stepIsConfirm: false, validation: .valid(amount: 50),
            submitRejectedReason: shortfall, buyCurrencyUrl: valid)
            == nil, "place-entry-no-late")
        check(S.paymentPlacement(
            stepIsConfirm: true, validation: .valid(amount: 50),
            submitRejectedReason: shortfall, buyCurrencyUrl: valid)
            == .paymentConfirm, "place-confirm-late")
        check(S.paymentPlacement(
            stepIsConfirm: true, validation: shortfall,
            submitRejectedReason: nil, buyCurrencyUrl: valid)
            == .paymentConfirm, "place-confirm-live")
        check(S.paymentPlacement(
            stepIsConfirm: true, validation: .valid(amount: 50),
            submitRejectedReason: nil, buyCurrencyUrl: valid) == nil,
            "place-confirm-none")
        check(S.Placement.objectBuy.rawValue
              == "object_buy_buy_l_button", "tag-obj")
        check(S.Placement.paymentEntry.rawValue
              == "payment_entry_buy_l_button", "tag-entry")
        check(S.Placement.paymentConfirm.rawValue
              == "payment_confirm_buy_l_button", "tag-confirm")

        // Rejected-reason lifecycle.
        check(S.nextRejectedReason(
            current: nil, event: .rejected(shortfall)) == shortfall,
            "rej-set")
        check(S.nextRejectedReason(
            current: shortfall, event: .amountEdited) == nil, "rej-edit")
        check(S.nextRejectedReason(
            current: shortfall, event: .presetPicked) == nil, "rej-preset")
        check(S.nextRejectedReason(
            current: shortfall, event: .backToEntry) == nil, "rej-back")
        check(S.nextRejectedReason(
            current: shortfall, event: .biometricGateStarted) == nil,
            "rej-bio")
        check(S.nextRejectedReason(
            current: shortfall, event: .disconnected) == nil, "rej-disc")
        check(S.nextRejectedReason(
            current: shortfall, event: .sent) == nil, "rej-sent")
        // Defect not copied: balance emission alone does
        // not clear; covering balance does.
        check(S.nextRejectedReason(
            current: shortfall, event: .balanceChanged(newBalance: 50))
            == shortfall, "rej-balance-still-short")
        check(S.nextRejectedReason(
            current: shortfall, event: .balanceChanged(newBalance: nil))
            == shortfall, "rej-balance-nil")
        check(S.nextRejectedReason(
            current: shortfall, event: .balanceChanged(newBalance: 250))
            == nil, "rej-balance-covers")

        // macOS parameters.
        check(!S.offerIsDefaultButton, "mac-not-default")
        check(S.opensExternally, "mac-external")
        check(S.stateIsPerSheet, "mac-per-sheet")

        return failed
    }
}
