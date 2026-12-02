import Foundation

// MARK: - Confirmed L$ payment model (mirror cycle 77)
//
// Swift translation of the trunk's payment model — Linkpoint-Android
// remote main a5a82c21 (Merge PR #3, "feat(payments): add confirmed
// L$ payment modal, PayPriceReply support, and tappable balance
// notices"): `core/model/Models.kt` (+145: ObjectPayPrice,
// PaymentValidationResult, PaymentValidator, PaymentDirection,
// PaymentStatus, PaymentNotice, PaymentSubmissionResult — blob
// 9f8312b0b616de3491e619422c6509353a4ce3f7) and
// `LindenPaymentModal.kt` (PaymentTarget, PaymentModalStep,
// LindenPaymentModalDefaults — blob
// 0c47ef92bc796b4278e3504adf290aa6788b2b1f). All three trunk blobs were
// re-fetched from the committed remote and SHA-verified by
// recomputation before translating (see docs/LINDEN-PAYMENT-
// MACOS.md, F77.1).
//
// CORRECTION to the cycle-77 brief: the brief says these model
// types are "pre-existing in trunk core, NOT new in PR #3". They
// are not — the PR #3 compare (c5522739...68f1c3a2) shows
// Models.kt +145 adding every one of them. The translation below
// follows the PR #3 text, not the brief's premise.
//
// Reference: official viewer `llfloaterpay.cpp` / `llpayinfo.h`
// (PAY_HIDE = -1, PAY_DEFAULT = -2, resident presets [1, 5, 10,
// 20]); `lltransactiontypes.h` (TRANS_GIFT = 5001,
// TRANS_PAY_OBJECT = 5008). Wire numbers: RequestPayPrice Low
// 161, PayPriceReply Low 162, MoneyTransferRequest Low 311,
// MoneyBalanceRequest Low 313, MoneyBalanceReply Low 314.
//
// BASE SURFACE (read-only; base-seed, U-67 in flight — do NOT
// touch base-seed): base commonMain HAS the wire numbers
// (Msg.RequestPayPrice Low 161, Msg.PayPriceReply Low 162,
// MoneyTransferRequest Low 311, MoneyBalanceRequest Low 313,
// MoneyBalanceReply Low 314), MoneyTransactionType (GIFT 5001,
// PAY_OBJECT 5008), TransactionFlags, MoneyTransaction,
// TransactionHistory, and ViewerSession.balance /
// refreshBalance() / transferMoney(...) / moneyTransactions.
// Base does NOT have ObjectPayPrice, PaymentValidator,
// PaymentValidationResult, PaymentNotice, PaymentDirection,
// PaymentStatus, PaymentSubmissionResult, requestPayPrice,
// PayPriceReply parsing, requestObjectPayPrice, or
// submitConfirmedPayment — so this file carries the model
// locally and the adapter calls base's transferMoney /
// refreshBalance / balance directly. The missing base half is
// recorded as follow-up F77-B1 in docs/LINDEN-PAYMENT-MACOS.md
// (NOT claimed here — U-67 is in flight).

// MARK: - Wire / transaction constants

/// The wire numbers this feature speaks, from the trunk's
/// `Wire.kt` (base commonMain already carries all five —
//  `Msg.RequestPayPrice` Low 161, `Msg.PayPriceReply` Low 162,
/// `Msg.MoneyTransferRequest` Low 311, `Msg.MoneyBalanceRequest`
/// Low 313, `Msg.MoneyBalanceReply` Low 314 — so these are
/// documentation, not new claims).
enum MacPaymentWire {
    static let requestPayPrice = 161
    static let payPriceReply = 162
    static let moneyTransferRequest = 311
    static let moneyBalanceRequest = 313
    static let moneyBalanceReply = 314
}

// MARK: - Target

/// Target of an in-viewer L$ transfer opened via the payment
/// adapter's `openPaymentModal` (the trunk's
/// `ViewerHost.openPaymentModal` + `PaymentTarget`).
enum MacPaymentTarget: Identifiable, Equatable {
    /// `ownerName` is a display-only hint from the entry point
    /// (AreaSearch already resolved the owner's name; the trunk
    /// resolves it via ObjectPropertiesFamily instead). It is
    /// never a protocol fact — the owner *id* is.
    case resident(id: UUID, name: String)
    case inWorldObject(id: UUID, name: String, localId: Int64?, ownerId: UUID?, ownerName: String?)

    var id: UUID {
        switch self {
        case .resident(let id, _): return id
        case .inWorldObject(let id, _, _, _, _): return id
        }
    }

    var targetId: UUID { id }

    var initialName: String {
        switch self {
        case .resident(_, let name): return name
        case .inWorldObject(_, let name, _, _, _): return name
        }
    }

    var isResident: Bool {
        if case .resident = self { return true }
        return false
    }

    var localId: Int64? {
        if case .inWorldObject(_, _, let localId, _, _) = self { return localId }
        return nil
    }

    var ownerId: UUID? {
        if case .inWorldObject(_, _, _, let ownerId, _) = self { return ownerId }
        return nil
    }

    var ownerName: String? {
        if case .inWorldObject(_, _, _, _, let ownerName) = self { return ownerName }
        return nil
    }
}

/// Explicit two-step flow so `MoneyTransferRequest` is never
/// sent on a single click (the trunk's `PaymentModalStep`).
enum MacPaymentStep {
    case entry
    case confirm
}

// MARK: - Pay price (PayPriceReply)

/// Scripted object pay-price configuration from `PayPriceReply`
/// (Low 162, `llSetPayPrice`), matching official viewer
/// `llfloaterpay.cpp` / `llpayinfo.h` (the trunk's
/// `ObjectPayPrice` in `Models.kt`, verbatim semantics).
struct MacObjectPayPrice: Equatable {
    let objectId: UUID
    let defaultPayPrice: Int
    let rawButtons: [Int]

    static let payHide = -1
    static let payDefault = -2
    static let maxPayButtons = 4
    static let defaultButtons: [Int] = [1, 5, 10, 20]

    /// True unless `defaultPayPrice == PAY_HIDE` (-1).
    var allowCustomAmount: Bool { defaultPayPrice != Self.payHide }

    /// Pre-filled positive custom amount when
    /// `defaultPayPrice > 0`, else nil.
    var suggestedCustomAmount: Int? {
        defaultPayPrice > 0 ? defaultPayPrice : nil
    }

    /// Resolved quick-pay preset amounts in wire order
    /// (`llfloaterpay.cpp` `processPayPriceReply`): slots marked
    /// PAY_HIDE (-1) or non-positive are omitted; slots marked
    /// PAY_DEFAULT (-2) resolve to DEFAULT_BUTTONS at the same
    /// index.
    var visiblePresetButtons: [Int] {
        Array(rawButtons.prefix(Self.maxPayButtons).enumerated().compactMap { index, raw in
            if raw == Self.payHide { return nil }
            if raw == Self.payDefault { return Self.defaultButtons[safe: index] }
            if raw > 0 { return raw }
            return nil
        })
    }

    /// True when at least one preset button or custom amount
    /// entry is available.
    var isPayable: Bool { allowCustomAmount || !visiblePresetButtons.isEmpty }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - Validation

/// Local pre-flight validation result for an L$ transfer
/// before enabling confirmation or sending packets (the
/// trunk's `PaymentValidationResult`).
enum MacPaymentValidationResult: Equatable {
    case valid(amount: Int)
    case emptyAmount
    case invalidAmount
    case balanceUnavailable
    case insufficientBalance(available: Int, requested: Int)
    case selfTransferNotAllowed
    case customAmountHidden
    case objectNotPayable
}

enum MacPaymentDirection {
    case outgoing
    case incoming
    case system
}

enum MacPaymentStatus {
    case sent
    case confirmed
    case received
    case failed
}

/// Session-scoped record of an L$ transfer or simulator
/// `MoneyBalanceReply` payment notice (the trunk's
/// `PaymentNotice`).
struct MacPaymentNotice: Identifiable, Equatable {
    let id: Int64
    let direction: MacPaymentDirection
    let status: MacPaymentStatus
    let targetId: UUID?
    let targetName: String
    let isResident: Bool
    let ownerName: String?
    let amount: Int
    let description: String
    let simulatorMessage: String
    let balanceAfter: Int?
    let timestampMs: Int64
}

/// Outcome of a confirmed payment submission (the trunk's
/// `PaymentSubmissionResult`).
enum MacPaymentSubmissionResult {
    case sent(notice: MacPaymentNotice)
    case rejected(reason: MacPaymentValidationResult)
    case disconnected
}

/// Pure validation rules for L$ payments (the trunk's
/// `PaymentValidator` in `Models.kt`, verbatim semantics).
enum MacPaymentValidator {
    /// Official viewer `MoneyTransferRequest` transaction types
    /// (`lltransactiontypes.h`).
    static let transGift = 5001
    static let transPayObject = 5008

    /// Variable 1 UTF-8 budget excluding the trailing NUL byte
    /// written by `WireWriter.str1`.
    static let maxDescriptionBytes = 254

    /// Parse a strictly positive integer L$ amount (>= 1),
    /// rejecting zero, negatives, decimals, and overflow.
    static func parsePositiveAmount(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.allSatisfy({ $0.isNumber }) else { return nil }
        guard let value = Int(trimmed) else { return nil }
        return value >= 1 ? value : nil
    }

    /// Validate a proposed L$ payment against the current session
    /// balance and optional `PayPriceReply` rules. Check order is
    /// the trunk's: self-transfer, then object payability /
    /// custom-hidden, then amount shape, then balance presence,
    /// then balance sufficiency.
    static func validate(
        amount: Int?,
        rawInputEmpty: Bool = false,
        currentBalance: Int?,
        isResident: Bool,
        targetId: UUID,
        selfId: UUID?,
        payPrice: MacObjectPayPrice? = nil,
        usingCustomInput: Bool = false
    ) -> MacPaymentValidationResult {
        if isResident, let selfId, targetId == selfId {
            return .selfTransferNotAllowed
        }
        if !isResident, let payPrice {
            if !payPrice.isPayable { return .objectNotPayable }
            if usingCustomInput && !payPrice.allowCustomAmount { return .customAmountHidden }
        }
        guard let amount else {
            return rawInputEmpty ? .emptyAmount : .invalidAmount
        }
        if amount < 1 { return .invalidAmount }
        guard let currentBalance else { return .balanceUnavailable }
        if amount > currentBalance {
            return .insufficientBalance(available: currentBalance, requested: amount)
        }
        return .valid(amount: amount)
    }

    /// Truncate a UTF-8 description cleanly on character
    /// boundaries within `maxBytes` (the trunk's
    /// `sanitizeDescription`; a 4-byte emoji is never split).
    static func sanitizeDescription(_ description: String, maxBytes: Int = maxDescriptionBytes) -> String {
        let trimmed = description.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "" }
        guard trimmed.utf8.count > maxBytes else { return trimmed }
        var used = 0
        var end = trimmed.startIndex
        for character in trimmed {
            let bytes = String(character).utf8.count
            if used + bytes > maxBytes { break }
            used += bytes
            end = trimmed.index(after: end)
        }
        return String(trimmed[..<end])
    }
}

// MARK: - Draft evaluation + presentation rules

struct MacPaymentDraftEvaluation {
    let effectiveAmount: Int?
    let usingCustomInput: Bool
    let validation: MacPaymentValidationResult
}

/// Pure presentation & guardrail rules for the payment modal
/// (the trunk's `LindenPaymentModalDefaults`).
enum MacPaymentDefaults {
    static func visiblePresetAmounts(isResident: Bool, payPrice: MacObjectPayPrice?) -> [Int] {
        if isResident { return MacObjectPayPrice.defaultButtons }
        return payPrice?.visiblePresetButtons ?? []
    }

    static func isCustomInputVisible(isResident: Bool, payPrice: MacObjectPayPrice?) -> Bool {
        if isResident { return true }
        return payPrice?.allowCustomAmount == true
    }

    static func initialCustomInput(isResident: Bool, payPrice: MacObjectPayPrice?) -> String {
        if isResident { return "" }
        return payPrice?.suggestedCustomAmount.map(String.init) ?? ""
    }

    static func sanitizeDigitsInput(_ raw: String, maxDigits: Int = 9) -> String {
        String(raw.filter({ $0.isNumber }).prefix(maxDigits))
    }

    static func evaluateDraft(
        selectedPreset: Int?,
        customInput: String,
        currentBalance: Int?,
        isResident: Bool,
        targetId: UUID,
        selfId: UUID?,
        payPrice: MacObjectPayPrice?
    ) -> MacPaymentDraftEvaluation {
        let trimmedCustom = customInput.trimmingCharacters(in: .whitespaces)
        let usingCustom = selectedPreset == nil || !trimmedCustom.isEmpty
        let parsedAmount: Int? = usingCustom
            ? MacPaymentValidator.parsePositiveAmount(trimmedCustom)
            : selectedPreset
        let rawEmpty = usingCustom && trimmedCustom.isEmpty
        let validation = MacPaymentValidator.validate(
            amount: parsedAmount,
            rawInputEmpty: rawEmpty,
            currentBalance: currentBalance,
            isResident: isResident,
            targetId: targetId,
            selfId: selfId,
            payPrice: payPrice,
            usingCustomInput: usingCustom)
        return MacPaymentDraftEvaluation(
            effectiveAmount: parsedAmount,
            usingCustomInput: usingCustom,
            validation: validation)
    }

    static func validationMessage(_ validation: MacPaymentValidationResult) -> String? {
        switch validation {
        case .valid: return nil
        case .emptyAmount: return nil
        case .invalidAmount: return "Enter a whole-number amount of at least L$ 1."
        case .balanceUnavailable: return "Waiting for your L$ balance from the grid. Tap Refresh to retry."
        case .insufficientBalance(let available, let requested):
            return "Insufficient balance: L$ \(requested) exceeds your available L$ \(available)."
        case .selfTransferNotAllowed: return "You cannot send L$ to yourself."
        case .customAmountHidden: return "This vendor only accepts its preset L$ buttons."
        case .objectNotPayable: return "This object has disabled all L$ payment options."
        }
    }

    static func canAdvanceToConfirmation(step: MacPaymentStep, validation: MacPaymentValidationResult) -> Bool {
        guard step == .entry else { return false }
        if case .valid = validation { return true }
        return false
    }

    static func canTransmitMoneyTransfer(step: MacPaymentStep, validation: MacPaymentValidationResult) -> Bool {
        guard step == .confirm else { return false }
        if case .valid = validation { return true }
        return false
    }
}
