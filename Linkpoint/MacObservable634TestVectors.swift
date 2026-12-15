import Foundation

// Mirror cycle 634 test vectors: @Observable batch 16
// (4 session adapters). No network, no session attach:
// every adapter is exercised detached — resets, repeated
// clears and no-session verbs only.

@MainActor
enum MacObservable634TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy634.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy634.migratedAfterBatch == 63)
        check("remaining-approx",
            MacObservablePolicy634.remainingApprox == 33)
        check("suppress-equal",
            MacObservablePolicy634.maySuppressAssignment(
                newEqualsCurrent: true))
        check("no-suppress-unequal",
            !MacObservablePolicy634.maySuppressAssignment(
                newEqualsCurrent: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy634.mayIgnore(
                isReadByView: true))

        // Chat modernisation: detached, account clears and
        // repeated detach hold the no-session state; mention
        // detection has no name to match against.
        let chatMod = MacChatModernisationSessionAdapter()
        check("chatmod-detached",
            chatMod.fullName == nil
                && !chatMod.isSessionAttached)
        chatMod.setAccount(nil)
        chatMod.detach()
        chatMod.detach()
        check("chatmod-repeat-detach",
            chatMod.fullName == nil
                && !chatMod.isSessionAttached)

        // Game control: no session, gate fails closed,
        // repeated detach/reset settle to the empty readout.
        let game = MacGameControlSessionAdapter()
        check("game-detached",
            !game.isConnected
                && !game.gameControlEnabled
                && !game.isRunning
                && game.lastError == nil)
        game.detach()
        game.resetOnDisconnected()
        check("game-repeat-detach",
            !game.isConnected
                && game.livePressedButtons.isEmpty
                && game.yawAmplitude == 0
                && game.pitchAmplitude == 0)

        // Group chat: detached refresh invents no groups;
        // repeated detach holds the no-session status.
        let groups = MacGroupChatSessionAdapter()
        check("groups-detached",
            groups.sessions.isEmpty
                && groups.selectedGroupId == nil
                && groups.lines.isEmpty
                && !groups.isSessionAttached)
        groups.refreshFromCore()
        groups.detach()
        groups.resetOnDisconnected()
        check("groups-repeat-detach",
            groups.sessions.isEmpty
                && groups.notices.isEmpty
                && groups.offers.isEmpty
                && groups.statusLine.hasPrefix("No session"))

        // Payment: detached, balance unknown (nil, never a
        // measured zero), modal/sheet closed, repeated
        // detach/reset clear the draft without sending.
        let payment = MacPaymentSessionAdapter()
        check("payment-detached",
            !payment.isConnected
                && payment.balance == nil
                && payment.notices.isEmpty
                && payment.paymentTarget == nil
                && !payment.showBalanceSheet)
        payment.refreshBalance()
        payment.detach()
        payment.resetOnDisconnected()
        check("payment-repeat-detach",
            payment.balance == nil
                && payment.step == .entry
                && payment.customInput.isEmpty
                && payment.paymentNote.isEmpty
                && payment.submitError == nil)
        return failures
    }
}
