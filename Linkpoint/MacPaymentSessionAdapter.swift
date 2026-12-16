import Foundation
import Observation
import SwiftUI

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides the payment view) that
// touches the generated framework for L$ payments. It is written
// against the standard Kotlin/Native Obj-C export shapes for the
// base symbols named in docs/LINDEN-PAYMENT-MACOS.md — it has NOT
// been compiled against a built framework (no Xcode on this VM;
// base Apple targets UNVERIFIED), and no live `ViewerSession`
// exists in the shell yet, so no live session exists to construct
// this adapter with. The adapter takes the session as an attach
// parameter on purpose: it cannot be used before a session
// exists, and it never opens a UDP circuit or a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the
// module name itself is the first thing to confirm: Kotlin/Native
// derives it from the base project name `linkpoint-base`, so it
// may arrive as `LinkpointBase` or `linkpoint_base`) and
// correct, in this file only:
//   * the `import` below and every `LinkpointBase.`
//     qualification;
//   * `ViewerSession.balance.value` — a public `val` of type
//     `StateFlow<Int?>` (base ViewerSession.kt:117-118); the
//     `.value` read is the Omnifilter adapter precedent
//     (`session.filterLog.value`); confirm the nullable Kotlin
//     Int surfaces as NSNumber?;
//   * `ViewerSession.refreshBalance()` (base ViewerSession.kt:
//     4985) — a plain `fun` sending MoneyBalanceRequest (Low
//     313); confirm the generated selector;
//   * `ViewerSession.transferMoney(destId:amount:
//     transactionType:flags:description:)` (base
//     ViewerSession.kt:5061) — a plain `fun` sending
//     MoneyTransferRequest (Low 311) exactly once, requiring
//     amount > 0; confirm the generated parameter labels and
//     the Kotlin Int → Int32 mapping;
//   * `ViewerSession.selfId` (base ViewerSession.kt:719) — a
//     `Uuid?`; confirm `Uuid.toString()` surfaces as
//     `.description` (the AnimationOverride adapter's open
//     question) so the self-transfer guard compares the right
//     string;
//   * `ViewerSession.nameOf(id:)` (base ViewerSession.kt:
//     1928-1929) — the cached full name for an id, or nil;
//     confirm the generated parameter label;
//   * `LinkpointBase.Uuid.companion.fromString(string:)` — the
//     AnimationOverride adapter precedent
//     (`macAoCoreUuid`, AnimationOverrideSessionAdapter.swift:
//     398) for building a base Uuid from a Swift UUID string.
// Do NOT work around a mismatch by re-implementing the
// transfer, the balance read, or the name lookup in Swift:
// shared behaviour travels via linkpoint-base, always.
//
// BASE GAP (F77-B1, recorded in docs/LINDEN-PAYMENT-MACOS.md,
// NOT worked around here): base commonMain has NO
// requestPayPrice builder, NO PayPriceReply parse, NO
// requestObjectPayPrice, and NO submitConfirmedPayment — so
// `loadPayPrice()` cannot ask the region for an object's pay
// options yet. Until the base half lands, object targets take
// the trunk's load-failed branch (message + Retry), and
// resident transfers are the live path. The adapter never
// invents a pay price, never guesses preset buttons, and never
// sends a transfer for an object whose price it has not seen.

// MARK: - The adapter

/// The L$ payment half of the base session, behind a class the
/// payment window and the balance window drive once a session
/// is connected. Attached with the live `ViewerSession` — never
/// before one exists.
///
/// Threading: the core owns the balance, the transfer send, and
/// the name cache; this adapter adds no thread of its own. The
/// draft (step, presets, custom input, note) lives here because
/// it is shell presentation state, and the trunk's
/// `LindenPaymentModalDefaults` rules are pure — the adapter
/// evaluates them, the view renders the result.
///
/// Account: the adapter follows the login like the other
/// adapters — a new account clears the draft, the notices, and
/// the cached balance; a logout clears the live state but never
/// sends anything. A payment is never retried: the core sends
/// MoneyTransferRequest exactly once (base ViewerSession.kt:
/// 5038-5052), and this adapter never re-sends on timeout or
/// reconnect, because a retry cannot tell a lost request from a
/// lost confirmation, and guessing wrong pays twice.
///
/// NO live transfer leg exists yet: `submitConfirmedPayment`
/// calls base `transferMoney` only when a live session is
/// attached, and the shell has no live session until the
/// session cycle wires `attach` — Joe gates the first live
/// transfer. Vectors verify the gate; they never send money.
@MainActor
@Observable
final class MacPaymentSessionAdapter {

    /// The live base session, or nil until the session cycle
    /// attaches one. Every action below is a no-op (or a
    /// documented seam) while this is nil — the adapter never
    /// invents a session.
    @ObservationIgnored private var session: LinkpointBase.ViewerSession?

    /// True once `attach` has run with a live session. The
    /// views show "Not connected" behaviour while false.
    private(set) var isConnected: Bool = false

    /// The current L$ balance from the grid, or nil before the
    /// first MoneyBalanceReply. Never a zero that means
    /// "measured zero" — nil means unknown.
    private(set) var balance: Int?

    /// Session payment notices, newest first. A locally sent
    /// payment lands here at SENT; its CONFIRMED upgrade arrives
    /// with the grid's MoneyBalanceReply (first-Xcode-build
    /// wiring — see docs/LINDEN-PAYMENT-MACOS.md, F77.5).
    private(set) var notices: [MacPaymentNotice] = []

    /// Per-account L$ spend guardrails (mirror cycle 681,
    /// Android PR #1245): loaded from UserDefaults when
    /// the account is set, enforced in the CONFIRM step.
    /// Defaults keep duplicate detection on (60 s, soft
    /// warning) with no caps until the user sets them.
    private(set) var spendGuardrails =
        MacLindenSpendGuardrailConfig681()

    /// Account scope the guardrail config belongs to, or
    /// nil before `setAccount`. Never shown; one
    /// account's caps are never applied to another.
    @ObservationIgnored private var guardrailAccountScope: String?

    /// Persisted per-account L$ ledger (mirror cycle
    /// 682, G-681-mac-1): locally sent payments loaded
    /// from UserDefaults when the account is set, so
    /// the guardrail daily total survives relaunch.
    /// Newest first, capped at 500. Cleared with the
    /// session state; the stored copy is never cleared
    /// here.
    private(set) var ledgerNotices682: [MacPaymentNotice] = []

    /// Fingerprints of session notices already recorded
    /// into `ledgerNotices682`, so the merged evaluator
    /// ledger counts each send once.
    @ObservationIgnored
    private var recordedLedgerFingerprints682: Set<String> = []

    /// Signature of the guardrail alert the user has
    /// explicitly acknowledged, or nil. Keyed to amount,
    /// target, and which checks fired, so editing the
    /// draft re-arms the warning instead of reusing a
    /// stale acknowledgement.
    private var acknowledgedGuardrailSignature: String?

    /// The active payment-modal target, or nil when the modal is
    /// closed. The main window presents the modal as a sheet
    /// bound to this value.
    var paymentTarget: MacPaymentTarget?

    /// True while the L$ balance & payments window is open.
    var showBalanceSheet: Bool = false

    /// The modal's two-step state (ENTRY → CONFIRM). Reset on
    /// every `openPaymentModal`.
    private(set) var step: MacPaymentStep = .entry

    /// The object's PayPriceReply, once the region has answered.
    /// Nil for residents (no reply exists) and before the reply
    /// arrives — while nil for an object, presets and custom
    /// input stay hidden (the loading state).
    private(set) var payPrice: MacObjectPayPrice?

    /// True while an object pay-price request is in flight.
    private(set) var isLoadingPayPrice: Bool = false

    /// True when the region did not report pay options for the
    /// object (or the base half is missing — F77-B1). The modal
    /// shows the trunk's load-failed branch with Retry.
    private(set) var payPriceLoadFailed: Bool = false

    /// The selected preset amount, or nil when the custom input
    /// (or nothing) is the amount.
    private(set) var selectedPreset: Int?

    /// The digits-only custom amount text (max 9 digits).
    private(set) var customInput: String = ""

    /// The optional resident-gift note (at most 254 UTF-8 bytes
    /// after sanitising).
    var paymentNote: String = ""

    /// The last submit failure, in plain words, or nil when the
    /// last action succeeded. The modal shows this; it never
    /// shows a stack trace.
    private(set) var submitError: String?

    /// The last load/attach failure, in plain words.
    private(set) var lastError: String?

    /// The next notice id. Local only — the grid never assigns
    /// notice ids; the trunk keys notices the same way.
    @ObservationIgnored private var nextNoticeId: Int64 = 1

    /// This account's own id, read from the attached session, or
    /// nil before attach. The self-transfer guard compares
    /// against this.
    @ObservationIgnored private var selfId: UUID?

    /// Object ids the grid reported as group-owned (the trunk's
    /// `_groupOwnedObjects`; base has no such surface yet —
    /// F86-B1 — so the shell tracks it from the fetched
    /// properties the Area Search view reports via
    /// `noteGroupOwnedObject`, and clears it per session).
    @ObservationIgnored private var groupOwnedObjectIds: Set<UUID> = []

    /// Group names learned from UUIDGroupNameReply (the trunk's
    /// `groupNames` map). Empty until the base surface lands
    /// (F86-B1); fed through `noteGroupName`.
    private var groupNamesById: [UUID: String] = [:]

    /// Membership group names from `session.groups` (the trunk's
    /// `_groups` fallback in `resolveGroupNameOrNull`; base HAS
    /// this — `ViewerSession.groups`, same precedent as the
    /// group-chat adapter). Seeded at attach.
    private var membershipGroupNames: [UUID: String] = [:]

    // MARK: - Attach / detach / account

    /// Attach the live base session. Called by the session cycle
    /// once a session exists — never before. Starts the balance
    /// read; the session's own MoneyBalanceReply fills it.
    func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        isConnected = true
        // Reload the persisted ledger (cycle 682):
        // detach cleared the in-memory copy, and the
        // daily-cap total must not reset with it.
        loadLedger682()
        // flatMap, never a nil-coalesced fresh UUID: an
        // unparseable self id must leave the guard open (nil =
        // unknown), not invent a random id the guard could
        // never match.
        selfId = session.selfId.flatMap { UUID(uuidString: $0.description) }
        refreshMembershipGroupNames()
        refreshBalance()
    }

    /// Detach without a grid-side logout: the window was closed
    /// or the app is quitting. Clears the live state; the draft
    /// and notices belong to the session that produced them.
    func detach() {
        session = nil
        if isConnected != false { isConnected = false }
        selfId = nil
        groupOwnedObjectIds = []
        groupNamesById = [:]
        membershipGroupNames = [:]
        if balance != nil { balance = nil }
        if notices != [] { notices = [] }
        if ledgerNotices682 != [] { ledgerNotices682 = [] }
        recordedLedgerFingerprints682 = []
        if paymentTarget != nil { paymentTarget = nil }
        if showBalanceSheet != false { showBalanceSheet = false }
        resetDraft()
    }

    /// Clear the live state on logout (the session screen calls
    /// this with every other adapter's reset). Never sends
    /// anything; never clears the account's stored files (this
    /// adapter owns no file).
    func resetOnDisconnected() {
        detach()
    }

    /// Point the adapter at a new account. A new account clears
    /// the draft, the notices, and the cached balance — one
    /// account's payment history is never shown to the next.
    func setAccount(_ account: String?) {
        guardrailAccountScope = account
        spendGuardrails = MacLindenSpendGuardrailStore681.load(
            accountScope: account ?? "")
        loadLedger682()
        acknowledgedGuardrailSignature = nil
        groupOwnedObjectIds = []
        groupNamesById = [:]
        membershipGroupNames = [:]
        if balance != nil { balance = nil }
        if notices != [] { notices = [] }
        if paymentTarget != nil { paymentTarget = nil }
        if showBalanceSheet != false { showBalanceSheet = false }
        resetDraft()
    }

    // MARK: - Modal presentation

    /// Open the confirmed-payment modal for a resident or an
    /// in-world object (the trunk's `ViewerHost.openPaymentModal`).
    /// Resets the draft; for an object, starts the pay-price
    /// load (the trunk's `LaunchedEffect`).
    func openPaymentModal(target: MacPaymentTarget) {
        paymentTarget = target
        resetDraft()
        if target.isResident {
            if payPrice != nil { payPrice = nil }
            if isLoadingPayPrice != false { isLoadingPayPrice = false }
            if payPriceLoadFailed != false { payPriceLoadFailed = false }
        } else {
            loadPayPrice(for: target)
        }
    }

    /// Close the payment modal (the trunk's
    /// `ViewerHost.dismissPaymentModal`). The draft is discarded;
    /// nothing is sent.
    func dismissPaymentModal() {
        if paymentTarget != nil { paymentTarget = nil }
        resetDraft()
    }

    /// Open the balance & payments window (the trunk's
    /// `onOpenBalance` pill action): refresh the balance, then
    /// show the sheet.
    func openBalanceSheet() {
        refreshBalance()
        showBalanceSheet = true
    }

    func dismissBalanceSheet() {
        if showBalanceSheet != false { showBalanceSheet = false }
    }

    /// Re-open the payment modal for a notice's target — the
    /// macOS form of the trunk's tappable balance notices. A
    /// notice without a target id cannot re-open a modal and is
    /// ignored (system notices carry no target).
    func openPaymentFromNotice(_ notice: MacPaymentNotice) {
        guard let targetId = notice.targetId else { return }
        if showBalanceSheet != false { showBalanceSheet = false }
        if notice.isResident {
            openPaymentModal(target: .resident(id: targetId, name: notice.targetName))
        } else {
            openPaymentModal(target: .inWorldObject(
                id: targetId,
                name: notice.targetName,
                localId: nil,
                ownerId: nil,
                ownerName: notice.ownerName))
        }
    }

    // MARK: - Balance

    /// Ask the grid for the current L$ balance
    /// (MoneyBalanceRequest, Low 313). A no-op while no session
    /// is attached — the views show "L$ —" until the first
    /// reply.
    func refreshBalance() {
        guard let session else { return }
        session.refreshBalance()
        pollBalance()
    }

    /// Read the core's cached balance into the published value.
    /// The core updates it on every MoneyBalanceReply; the
    /// adapter polls it after a refresh and on every draft
    /// evaluation read.
    func pollBalance() {
        guard let session else { return }
        if balance != (session.balance.value as? NSNumber)?.intValue { balance = (session.balance.value as? NSNumber)?.intValue }
    }

    // MARK: - Pay price (base gap F77-B1)

    /// Load the object's PayPriceReply. BASE GAP: base commonMain
    /// has no `requestPayPrice` builder and no PayPriceReply
    /// parse (see the header note) — so this cannot send
    /// RequestPayPrice yet. Until the base half lands it takes
    /// the trunk's load-failed branch at once: loading ends,
    /// `payPriceLoadFailed` is set, and the modal offers Retry.
    /// Retry re-attempts the same call and fails the same way
    /// until the base half lands — the failure is honest, not
    /// silent, and the adapter never invents a pay price.
    func loadPayPrice(for target: MacPaymentTarget) {
        guard !target.isResident else { return }
        isLoadingPayPrice = true
        if payPriceLoadFailed != false { payPriceLoadFailed = false }
        if payPrice != nil { payPrice = nil }
        if isLoadingPayPrice != false { isLoadingPayPrice = false }
        payPriceLoadFailed = true
        lastError = "The core has no PayPriceReply surface yet (base follow-up F77-B1) — vendor prices cannot load until it lands."
    }

    /// Retry the pay-price load from the modal's load-failed
    /// branch (the trunk's `payment_retry_pay_price`).
    func retryPayPriceLoad() {
        guard let target = paymentTarget else { return }
        loadPayPrice(for: target)
    }

    // MARK: - Draft

    /// The draft's current evaluation against the cached
    /// balance and the pay price (the trunk's
    /// `LindenPaymentModalDefaults.evaluateDraft`).
    var draftEvaluation: MacPaymentDraftEvaluation? {
        guard let target = paymentTarget else { return nil }
        pollBalance()
        return MacPaymentDefaults.evaluateDraft(
            selectedPreset: selectedPreset,
            customInput: customInput,
            currentBalance: balance,
            isResident: target.isResident,
            targetId: target.targetId,
            selfId: selfId,
            payPrice: payPrice)
    }

    /// The effective amount, or nil when the draft has none.
    var effectiveAmount: Int? { draftEvaluation?.effectiveAmount }

    /// The draft's validation message, or the submit error when
    /// one is set (the trunk's `submitError ?: validationText`).
    var inlineIssue: String? {
        submitError ?? draftEvaluation.flatMap { MacPaymentDefaults.validationMessage($0.validation) }
    }

    /// True when the ENTRY step may advance to CONFIRM.
    var canAdvanceToConfirmation: Bool {
        guard let evaluation = draftEvaluation else { return false }
        return MacPaymentDefaults.canAdvanceToConfirmation(step: step, validation: evaluation.validation)
    }

    /// True when the CONFIRM step may transmit
    /// MoneyTransferRequest. Spend guardrails (cycle
    /// 681) gate this too: a hard block never transmits,
    /// and a soft warning transmits only after the
    /// user acknowledges that exact alert.
    var canTransmitMoneyTransfer: Bool {
        guard let evaluation = draftEvaluation else { return false }
        guard MacPaymentDefaults.canTransmitMoneyTransfer(step: step, validation: evaluation.validation) else {
            return false
        }
        guard let guardrails = spendGuardrailEvaluation else {
            return true
        }
        if guardrails.isHardBlocked { return false }
        if guardrails.requiresExplicitConfirmation {
            return acknowledgedGuardrailSignature
                == guardrailSignature(for: guardrails)
        }
        return true
    }

    /// Guardrail evaluation for the current draft, or
    /// nil when there is no target or no valid amount
    /// yet (nothing to guard). Evaluated over the
    /// merged ledger (cycle 682): persisted entries
    /// plus unrecorded session notices, so the daily
    /// total includes earlier sessions today.
    var spendGuardrailEvaluation: MacSpendGuardrailEvaluation681? {
        guard let target = paymentTarget,
              let amount = effectiveAmount else {
            return nil
        }
        return MacLindenSpendGuardrailEvaluator681.evaluate(
            amount: amount,
            targetId: target.targetId,
            targetName: recipientName(for: target),
            ledger: MacLindenLedger682.mergedLedger(
                session: notices,
                persisted: ledgerNotices682,
                recordedFingerprints:
                    recordedLedgerFingerprints682),
            config: spendGuardrails,
            nowMs: Int64(Date().timeIntervalSince1970 * 1000))
    }

    /// True when the current soft-warning alert has
    /// been acknowledged (the CONFIRM toggle's state).
    var guardrailAcknowledged: Bool {
        guard let guardrails = spendGuardrailEvaluation,
              guardrails.requiresExplicitConfirmation else {
            return false
        }
        return acknowledgedGuardrailSignature
            == guardrailSignature(for: guardrails)
    }

    func setGuardrailAcknowledged(_ acknowledged: Bool) {
        if acknowledged, let guardrails = spendGuardrailEvaluation {
            acknowledgedGuardrailSignature =
                guardrailSignature(for: guardrails)
        } else {
            acknowledgedGuardrailSignature = nil
        }
    }

    /// Replace + persist this account's guardrail
    /// config (clamped). The Settings pane that edits
    /// it is G-681-mac-1; enforcement reads it now.
    func updateSpendGuardrails(
        _ config: MacLindenSpendGuardrailConfig681
    ) {
        spendGuardrails = config.clamped()
        MacLindenSpendGuardrailStore681.save(
            spendGuardrails,
            accountScope: guardrailAccountScope ?? "")
        acknowledgedGuardrailSignature = nil
    }

    /// Load this account's persisted ledger and keep
    /// new notice ids past the stored ones.
    private func loadLedger682() {
        ledgerNotices682 = MacLindenLedger682.load(
            accountScope: guardrailAccountScope ?? "")
        recordedLedgerFingerprints682 = []
        if let maxId = ledgerNotices682.map(\.id).max(),
           maxId >= nextNoticeId {
            nextNoticeId = maxId + 1
        }
    }

    /// The persisted ledger as CSV for export (cycle
    /// 682). The save-panel button is G-682-mac-1.
    var ledgerCsv682: String {
        MacLindenLedger682.csv(ledgerNotices682)
    }

    private func guardrailSignature(
        for evaluation: MacSpendGuardrailEvaluation681
    ) -> String {
        [
            String(effectiveAmount ?? 0),
            paymentTarget?.targetId.uuidString ?? "",
            evaluation.exceedsDailyCap ? "daily" : "",
            evaluation.exceedsSinglePaymentThreshold
                ? "single" : "",
            evaluation.recentDuplicate.map {
                "dup\($0.id)"
            } ?? "",
        ].joined(separator: "|")
    }

    /// The Review button's label ("Review L$ X" once the draft
    /// is valid, else "Review Payment").
    var reviewButtonLabel: String {
        if case .valid(let amount) = draftEvaluation?.validation {
            return "Review L$ \(amount)"
        }
        return "Review Payment"
    }

    /// The sanitised resident-gift note (at most 254 UTF-8 bytes,
    /// cleanly truncated).
    var cleanNote: String {
        MacPaymentValidator.sanitizeDescription(paymentNote)
    }

    /// The "Balance After" line for the CONFIRM summary, or
    /// "L$ —" while the balance is unknown.
    var balanceAfterText: String {
        guard let balance, let amount = effectiveAmount else { return "L$ —" }
        return "L$ \(balance - amount)"
    }

    /// Select a preset amount (clears the custom input and the
    /// submit error — the trunk's preset chip tap).
    func selectPreset(_ amount: Int) {
        selectedPreset = amount
        if customInput != "" { customInput = "" }
        if submitError != nil { submitError = nil }
    }

    /// Set the custom amount text, digits-only, max 9 digits
    /// (the trunk's `sanitizeDigitsInput`). A non-empty custom
    /// input clears the preset selection.
    func setCustomInput(_ raw: String) {
        customInput = MacPaymentDefaults.sanitizeDigitsInput(raw)
        if !customInput.isEmpty { selectedPreset = nil }
        if submitError != nil { submitError = nil }
    }

    /// Advance ENTRY → CONFIRM. Refused unless the draft is
    /// valid — the Review button is disabled then too, so this
    /// is the belt to the button's braces.
    func advanceToConfirmation() {
        guard canAdvanceToConfirmation else { return }
        if submitError != nil { submitError = nil }
        step = .confirm
    }

    /// Return CONFIRM → ENTRY. Nothing has been sent.
    func backToEntry() {
        if submitError != nil { submitError = nil }
        if step != .entry { step = .entry }
    }

    // MARK: - Names

    /// Re-read the membership group list into the resolver's
    /// fallback map (the group-chat adapter's precedent:
    /// `session.groups.value` as NSArray of
    /// `LinkpointBase.GroupInfo`, `g.id.description` /
    /// `g.name`). Called at attach; a later membership change
    /// re-seeds on the next attach, and `noteGroupName` covers
    /// names learned in between.
    private func refreshMembershipGroupNames() {
        guard let session else { return }
        let rawGroups = (session.groups.value as? NSArray) ?? []
        var names: [UUID: String] = [:]
        for item in rawGroups {
            guard let g = item as? LinkpointBase.GroupInfo,
                  let id = UUID(uuidString: g.id.description) else { continue }
            names[id] = g.name
        }
        membershipGroupNames = names
    }

    /// Record that the grid reported this object as group-owned
    /// with this group id (the trunk's ObjectProperties arm:
    /// valid group, no valid owner). Called by the Area Search
    /// view from fetched properties until base lands the
    /// ObjectPropertiesFamily group tracking (F86-B1).
    func noteGroupOwnedObject(objectId: UUID, groupId: UUID) {
        groupOwnedObjectIds.insert(objectId)
    }

    /// Record a group name learned from the grid
    /// (UUIDGroupNameReply, once base parses it — F86-B1).
    /// Blank or placeholder ("—") names never overwrite a
    /// learned name — the trunk's `resolveGroupNameOrNull`
    /// rejects those at read time; the store keeps the same rule.
    func noteGroupName(groupId: UUID, name: String) {
        guard !name.isEmpty, name != "—" else { return }
        groupNamesById[groupId] = name
    }

    /// The recipient / object name for the modal header: the
    /// session's cached name when the grid has told us, else the
    /// target's entry-point name, else "—" (the trunk's
    /// `recipientName`).
    func recipientName(for target: MacPaymentTarget) -> String {
        if let session,
           let cached = session.nameOf(id: macCoreUuid(target.targetId)),
           !cached.isEmpty {
            return cached
        }
        return target.initialName.isEmpty ? "—" : target.initialName
    }

    /// The object-owner name for the modal header (the trunk's
    /// `knownObjectOwnerName`, PR #18). Group-owned objects
    /// resolve first: `"<Group Name> (Group)"` once the group
    /// name is known (learned names, then the membership list),
    /// `"Group-owned"` before that. Any other object takes the
    /// session's cached name for the owner id, else the entry
    /// point's owner hint (AreaSearch already resolved it),
    /// else "—". A nil or zero owner id resolves to nothing
    /// here — the hint is the fallback, never a zero UUID.
    func ownerDisplayName(for target: MacPaymentTarget) -> String {
        guard !target.isResident else { return "—" }
        if let ownerId = target.ownerId {
            let agentName: String? = {
                guard let session,
                      let cached = session.nameOf(id: macCoreUuid(ownerId)),
                      !cached.isEmpty else { return nil }
                return cached
            }()
            if let resolved = MacGroupOwnerResolution.resolveOwnerDisplayName(
                objectId: target.targetId,
                ownerId: ownerId,
                groupOwnedObjectIds: groupOwnedObjectIds,
                groupNames: groupNamesById,
                membershipNames: membershipGroupNames,
                agentName: agentName) {
                return resolved
            }
        }
        if let hint = target.ownerName, !hint.isEmpty { return hint }
        return "—"
    }

    // MARK: - Confirmed send

    /// Submit the confirmed payment (the trunk's
    /// `ViewerSession.submitConfirmedPayment`, re-expressed
    /// against the base surface that exists today). The gate is
    /// the whole point: re-validates the draft, refuses unless
    /// the step is CONFIRM and the draft is valid, refuses
    /// while disconnected — and only then calls base
    /// `transferMoney` once, with TRANS_GIFT (5001) for a
    /// resident or TRANS_PAY_OBJECT (5008) for an object. The
    /// sent payment lands in `notices` at SENT and the modal
    /// closes; a rejection lands as `submitError` and the modal
    /// stays open. Never retried, never sent on a single click.
    func submitConfirmedPayment() {
        guard let target = paymentTarget,
              let evaluation = draftEvaluation,
              let session else {
            submitError = "Disconnected from simulator. Payment was not sent."
            return
        }
        guard step == .confirm,
              case .valid(let amount) = evaluation.validation else {
            submitError = MacPaymentDefaults.validationMessage(evaluation.validation)
                ?? "Payment rejected locally."
            return
        }
        // Spend-guardrail belt (cycle 681): the Confirm
        // button is already disabled in these states;
        // refuse here too so no path sends around it.
        if let guardrails = spendGuardrailEvaluation,
           guardrails.isHardBlocked
            || (guardrails.requiresExplicitConfirmation
                && !guardrailAcknowledged) {
            submitError = guardrails.isHardBlocked
                ? "Blocked by your spend guardrails. Payment was not sent."
                : "Acknowledge the spend warning first. Payment was not sent."
            return
        }
        let transactionType = target.isResident
            ? MacPaymentValidator.transGift
            : MacPaymentValidator.transPayObject
        session.transferMoney(
            destId: macCoreUuid(target.targetId),
            amount: Int32(amount),
            transactionType: Int32(transactionType),
            flags: 0,
            description: cleanNote)
        let notice = MacPaymentNotice(
            id: nextNoticeId,
            direction: .outgoing,
            status: .sent,
            targetId: target.targetId,
            targetName: recipientName(for: target),
            isResident: target.isResident,
            ownerName: target.isResident ? nil : ownerDisplayName(for: target),
            amount: amount,
            description: cleanNote,
            simulatorMessage: "",
            balanceAfter: balance.map { $0 - amount },
            timestampMs: Int64(Date().timeIntervalSince1970 * 1000))
        nextNoticeId += 1
        notices.insert(notice, at: 0)
        // Record into the persisted ledger (cycle 682)
        // so this send counts toward the daily cap in
        // later sessions too.
        ledgerNotices682 = MacLindenLedger682.appending(
            notice, to: ledgerNotices682)
        recordedLedgerFingerprints682.insert(
            MacLindenLedger682.fingerprint(notice))
        MacLindenLedger682.save(
            ledgerNotices682,
            accountScope: guardrailAccountScope ?? "")
        dismissPaymentModal()
    }

    // MARK: - Private

    private func resetDraft() {
        if step != .entry { step = .entry }
        if payPrice != nil { payPrice = nil }
        if isLoadingPayPrice != false { isLoadingPayPrice = false }
        if payPriceLoadFailed != false { payPriceLoadFailed = false }
        if selectedPreset != nil { selectedPreset = nil }
        if customInput != "" { customInput = "" }
        if paymentNote != "" { paymentNote = "" }
        if submitError != nil { submitError = nil }
    }
}

/// Build a base `Uuid` from a Swift UUID string (the
/// AnimationOverride adapter precedent, `macAoCoreUuid`).
private func macCoreUuid(_ uuid: UUID) -> LinkpointBase.Uuid {
    LinkpointBase.Uuid.companion.fromString(string: uuid.uuidString)
}
