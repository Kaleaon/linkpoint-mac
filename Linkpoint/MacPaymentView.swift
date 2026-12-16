import SwiftUI

// MARK: - Confirmed L$ payment window (mirror cycle 77)
//
// SwiftUI translation of the trunk's `LindenPaymentModal` +
// `BalanceAndPaymentsDialog` (Linkpoint-Android a5a82c21,
// `LindenPaymentModal.kt` — blob
// 0c47ef92bc796b4278e3504adf290aa6788b2b1f, SHA-verified) into
// macOS parameters: mouse + keyboard input, keyboard-first tab
// order, Return submits (`.keyboardShortcut(.defaultAction)`),
// Escape dismisses (`.keyboardShortcut(.cancelAction)`),
// multi-window resizable desktop UI (the sheet's own minimum
// size, not full-screen), menu bar, macOS entitlements/sandbox
// and file-access conventions. Never an iOS copy: no touch
// assumptions, no 48 pt touch targets, no bottom-sheet chrome.
//
// The view owns no session state of its own: the adapter owns
// the draft (step, presets, custom input, note, pay price,
// loading flags, submit error) and the balance / notices, and
// the view renders them. The two-step ENTRY → CONFIRM gate is
// enforced in the adapter's draft evaluation — the Confirm
// button is disabled unless the step is CONFIRM and the draft
// is valid, so `MoneyTransferRequest` is never sent on a single
// click. NO real L$ transfer leg exists yet: the adapter's
// submit calls base `transferMoney` only once a live session is
// attached (the session cycle's work), and Joe gates the first
// live transfer — vectors verify the gate, never a live send.

struct MacPaymentModalView: View {
    var adapter: MacPaymentSessionAdapter

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let target = adapter.paymentTarget {
            paymentContent(target: target)
        } else {
            Text("No payment target.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(24)
                .frame(minWidth: 480, minHeight: 320)
        }
    }

    private func paymentContent(target: MacPaymentTarget) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(adapter.step == .confirm ? "Confirm L$ Payment" : "Pay L$")
                .font(.title2)
            Text(target.isResident ? "Resident Transfer" : "In-World Object Payment")
                .font(.callout)
                .foregroundStyle(.secondary)

            recipientAndBalanceCard(target: target)

            if !target.isResident && adapter.isLoadingPayPrice {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Loading vendor prices…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            } else if !target.isResident && adapter.payPriceLoadFailed && adapter.payPrice == nil {
                Text("The region did not report pay options for this object.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if let error = adapter.lastError {
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Button("Close") { adapter.dismissPaymentModal() }
                        .keyboardShortcut(.cancelAction)
                    Button("Retry") { adapter.retryPayPriceLoad() }
                        .help("Ask the region for this object's pay options again.")
                }
            } else if !target.isResident && adapter.payPrice?.isPayable == false {
                Text("This object has hidden all L$ payment buttons and custom input.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Button("Close") { adapter.dismissPaymentModal() }
                        .keyboardShortcut(.cancelAction)
                }
            } else if adapter.step == .entry {
                entryContent(target: target)
            } else {
                confirmContent(target: target)
            }
        }
        .padding(24)
        .frame(minWidth: 480, minHeight: 320)
        .navigationTitle(adapter.step == .confirm ? "Confirm L$ Payment" : "Pay L$")
    }

    // MARK: - Recipient, owner, balance card

    private func recipientAndBalanceCard(target: MacPaymentTarget) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(target.isResident ? "Recipient" : "Object")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(adapter.recipientName(for: target))
                            .font(.headline)
                            .lineLimit(2)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Your Balance")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(adapter.balance.map { "L$ \($0)" } ?? "L$ —")
                            .font(.headline)
                    }
                    Button("Refresh") { adapter.refreshBalance() }
                        .help("Ask the grid for your current L$ balance (MoneyBalanceRequest, Low 313).")
                }
                if !target.isResident {
                    Divider()
                    HStack {
                        Text("Owner")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(adapter.ownerDisplayName(for: target))
                            .font(.callout)
                    }
                }
            }
        }
    }

    // MARK: - ENTRY step

    private func entryContent(target: MacPaymentTarget) -> some View {
        Group {
            let presets = MacPaymentDefaults.visiblePresetAmounts(
                isResident: target.isResident, payPrice: adapter.payPrice)
            if !presets.isEmpty {
                Text(target.isResident ? "Quick Amounts" : "Vendor Amounts")
                    .font(.headline)
                HStack(spacing: 8) {
                    ForEach(presets, id: \.self) { amount in
                        let isSelected = adapter.selectedPreset == amount && adapter.customInput.isEmpty
                        Button("L$ \(amount)") {
                            adapter.selectPreset(amount)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(isSelected ? .accentColor : .secondary)
                        .help("Pay L$ \(amount) — still needs the Confirm step; nothing is sent yet.")
                    }
                }
            }

            if MacPaymentDefaults.isCustomInputVisible(
                isResident: target.isResident, payPrice: adapter.payPrice) {
                TextField("Custom L$ Amount", text: Binding(
                    get: { adapter.customInput },
                    set: { adapter.setCustomInput($0) }))
                    .textFieldStyle(.roundedBorder)
                    .help("A positive whole-number L$ amount (digits only, up to 9 digits).")
            }

            if target.isResident {
                TextField("Payment note (optional)", text: $adapter.paymentNote)
                    .textFieldStyle(.roundedBorder)
                    .help("Optional note sent with a resident gift (at most 254 UTF-8 bytes).")
            }

            if let issue = adapter.inlineIssue {
                Text(issue)
                    .font(.callout)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") { adapter.dismissPaymentModal() }
                    .keyboardShortcut(.cancelAction)
                Button(adapter.reviewButtonLabel) { adapter.advanceToConfirmation() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!adapter.canAdvanceToConfirmation)
                    .help("Review the exact payment before anything is sent — Return advances to Confirm.")
            }
        }
    }

    // MARK: - CONFIRM step

    private func confirmContent(target: MacPaymentTarget) -> some View {
        Group {
            GroupBox {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Please confirm exact payment details")
                        .font(.headline)
                    confirmationRow(label: target.isResident ? "Recipient" : "Object",
                                    value: adapter.recipientName(for: target))
                    if !target.isResident {
                        confirmationRow(label: "Owner", value: adapter.ownerDisplayName(for: target))
                    }
                    confirmationRow(label: "Exact Amount",
                                    value: "L$ \(adapter.effectiveAmount ?? 0)", emphasize: true)
                    confirmationRow(label: "Balance After",
                                    value: adapter.balanceAfterText)
                    if target.isResident, !adapter.cleanNote.isEmpty {
                        confirmationRow(label: "Note", value: adapter.cleanNote)
                    }
                }
            }

            if let issue = adapter.inlineIssue {
                Text(issue)
                    .font(.callout)
                    .foregroundStyle(.red)
            }

            // Spend guardrails (mirror cycle 681, Android
            // PR #1245): warning banner in the CONFIRM
            // step. Soft warnings need the tabbable
            // acknowledgement toggle before Return can
            // send; hard blocks disable Confirm outright.
            if let guardrails = adapter.spendGuardrailEvaluation,
               guardrails.hasAnyAlert {
                GroupBox {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(guardrails.isHardBlocked
                            ? "Blocked by your spend guardrails"
                            : "Spend warning")
                            .font(.headline)
                            .foregroundStyle(.red)
                        ForEach(guardrails.alertLines, id: \.self) { line in
                            Text(line)
                                .font(.callout)
                        }
                        if guardrails.isHardBlocked {
                            Text("Raise or relax the limit in your guardrail settings, or go Back and lower the amount.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        } else {
                            Toggle(
                                "I understand — send anyway",
                                isOn: Binding(
                                    get: { adapter.guardrailAcknowledged },
                                    set: { adapter.setGuardrailAcknowledged($0) }))
                                .help("Acknowledge this spend warning for exactly this payment.")
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Button("Back") { adapter.backToEntry() }
                    .help("Return to the amount step — nothing has been sent.")
                Button("Confirm Pay L$ \(adapter.effectiveAmount ?? 0)") {
                    adapter.submitConfirmedPayment()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!adapter.canTransmitMoneyTransfer)
                .help("Send MoneyTransferRequest for exactly this amount — Return confirms.")
            }
        }
    }

    private func confirmationRow(label: String, value: String, emphasize: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(emphasize ? .headline : .callout)
                .lineLimit(2)
        }
    }
}

// MARK: - Balance & payment notices

/// The session L$ balance & recent payment notices window,
/// opened by tapping the top-bar L$ pill (the trunk's
/// `BalanceAndPaymentsDialog`, opened by the `topbar_balance_pill`
/// in `Root.kt`). Tapping a notice re-opens the payment modal
/// for that notice's target — the macOS form of the trunk's
/// tappable balance notices.
struct MacBalanceAndPaymentsView: View {
    var adapter: MacPaymentSessionAdapter

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("L$ Balance & Payments")
                .font(.title2)
            Text("Live Region Balance & Session Transfers")
                .font(.callout)
                .foregroundStyle(.secondary)

            GroupBox {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Current Balance")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(adapter.balance.map { "L$ \($0)" } ?? "L$ —")
                            .font(.title)
                    }
                    Spacer()
                    Button("Refresh") { adapter.refreshBalance() }
                        .help("Ask the grid for your current L$ balance (MoneyBalanceRequest, Low 313).")
                }
            }

            Text("Session Payment Notices (\(adapter.notices.count))")
                .font(.headline)

            if adapter.notices.isEmpty {
                Text("No L$ payment notices in this session yet.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                List(adapter.notices) { notice in
                    MacPaymentNoticeRow(notice: notice) {
                        adapter.openPaymentFromNotice(notice)
                    }
                }
                .listStyle(.plain)
                .frame(minHeight: 160)
            }

            HStack {
                Spacer()
                Button("Close") { adapter.dismissBalanceSheet() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        .frame(minWidth: 480, minHeight: 320)
        .navigationTitle("L$ Balance & Payments")
    }
}

struct MacPaymentNoticeRow: View {
    let notice: MacPaymentNotice
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(notice.targetName.isEmpty ? "—" : notice.targetName)
                        .font(.body)
                    Spacer()
                    Text(signedAmount)
                        .font(.headline)
                        .foregroundStyle(notice.status == .failed ? .red : .primary)
                }
                HStack {
                    Text(statusLine)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(timeText)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                let detail = notice.description.isEmpty ? notice.simulatorMessage : notice.description
                if !detail.isEmpty {
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .buttonStyle(.plain)
        .help("Open the payment modal for this \(notice.isResident ? "resident" : "object") again.")
    }

    private var signedAmount: String {
        switch notice.direction {
        case .outgoing: return "-L$ \(notice.amount)"
        case .incoming: return "+L$ \(notice.amount)"
        case .system: return notice.amount > 0 ? "L$ \(notice.amount)" : "L$ —"
        }
    }

    private var statusLabel: String {
        switch notice.status {
        case .sent: return "Sent"
        case .confirmed: return "Confirmed"
        case .received: return "Received"
        case .failed: return "Failed"
        }
    }

    private var statusLine: String {
        var line = statusLabel
        if !notice.isResident, let owner = notice.ownerName, !owner.isEmpty {
            line += " · Owner: \(owner)"
        }
        if let after = notice.balanceAfter {
            line += " · Bal: L$ \(after)"
        }
        return line
    }

    private var timeText: String {
        let date = Date(timeIntervalSince1970: TimeInterval(notice.timestampMs) / 1000)
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
}
