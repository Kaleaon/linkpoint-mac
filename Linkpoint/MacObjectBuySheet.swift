import Foundation
import SwiftUI

// Mirror cycle 463 (macOS): Android PR #117B shell half of
// feature c99b1162bce17093b26f8553a67c8a32b4bda3db "Stream
// live inventory packets with dedicated shopping sheets and
// safe unpacking" — shell files only (ObjectBuySheet.kt new,
// ViewerHost.kt unpack verification, InventoryShoppingToolsUi
// Unconfirmed banner, WorldActionSheet buy/pay entry points,
// InfoScreens refresh + Rez in World, BuildStudioSheet
// CONTENTS copy/copy-and-wear/per-item copy/delete confirm,
// ShoppingSheetsAndUnpackTest.kt). Read exactly via PAT.
//
// Credited, not duplicated: cycle-461 macOS core landing
// (remote 53906a17 record; MacInventoryStreaming buyObjectPlan/
// buyObjectAsyncPlan, inventory delivery event, CRC) and the
// cycle-342 MacInventoryShoppingTools unpack banner/state.
// This chunk is the shell over that core.
//
// macOS translation, never an iOS/Android copy: the Material
// modal bottom sheet becomes a resizable macOS sheet in the
// session window (mouse + keyboard: Return confirms, Escape
// cancels, no 48pt touch floor); testTags become accessibility
// identifiers with the same names; linkpointPoliteStatus
// becomes .accessibilityLiveRegion(.polite); Material icons
// become SF Symbols; theme colours become system semantic
// colours (no hardcoded hex, Android test contract kept).
//
// Wiring honesty: macOS has no world-action / object-details /
// build-studio surface yet and base exposes no shell verb for
// requestTaskInventory / buyObjectAsync / deleteObject /
// copyTaskInventoryToFolder / rezInventoryItem (gaps G-463-*
// in docs/MIRROR-CYCLE-463.md). The sheet therefore takes
// callbacks the session adapter will fulfil; nothing here
// invents wire behaviour. Live-wired this cycle: the
// Unconfirmed unpack banner + Delete Box row, and the
// inventory folder Refresh button (force-refresh bypassing
// the loaded guard) over the existing base fetch verb.
// Apple proof pending: no Xcode/swiftc, UNVERIFIED-ON-APPLE.

/// One contained task-inventory row in the buy preview
/// (Android `TaskInventoryItem` fields the sheet reads).
public struct MacBuySheetContentsItem: Equatable, Identifiable {
    public let itemId: String
    public let name: String
    public let assetType: Int
    public let nextOwnerMask: UInt32

    public var id: String { itemId }

    public init(itemId: String, name: String, assetType: Int,
                nextOwnerMask: UInt32) {
        self.itemId = itemId
        self.name = name
        self.assetType = assetType
        self.nextOwnerMask = nextOwnerMask
    }
}

/// Pure logic for the buy sheet (Android `ObjectBuySheetLogic`,
/// verbatim) plus the sheet's copy/state decisions.
public enum MacObjectBuySheetLogic {
    public static let permTransfer: UInt32 = 0x00002000
    public static let permModify: UInt32 = 0x00004000
    public static let permCopy: UInt32 = 0x00008000

    /// US integer grouping (Android `NumberFormat` Locale.US):
    /// 1420 -> "1,420", negatives keep their sign.
    public static func formatLinden(_ amount: Int) -> String {
        let negative = amount < 0
        var digits = String(amount.magnitude)
        var grouped = ""
        while digits.count > 3 {
            grouped = "," + String(digits.suffix(3)) + grouped
            digits = String(digits.dropLast(3))
        }
        return (negative ? "-" : "") + digits + grouped
    }

    public static func remainingBalance(balance: Int?, price: Int) -> Int? {
        balance.map { $0 - price }
    }

    /// Free items and unknown balance are not blocked locally.
    public static func isUnaffordable(balance: Int?, price: Int) -> Bool {
        price > 0 && balance != nil && balance! < price
    }

    public static func formatNextOwnerPerms(mask: UInt32) -> String {
        var parts: [String] = []
        if mask & permCopy != 0 { parts.append("Copy") }
        if mask & permModify != 0 { parts.append("Modify") }
        if mask & permTransfer != 0 { parts.append("Transfer") }
        return parts.isEmpty ? "No transfer" : parts.joined(separator: " · ")
    }

    public static func deliverySummary(saleType: Int, objectName: String) -> String {
        switch saleType {
        case 1: return "Transfers original object in-world"
        case 3:
            let name = objectName.trimmingCharacters(in: .whitespaces).isEmpty
                ? "Purchased Contents" : objectName
            return "Delivers live to \"\(name)\" folder"
        default: return "Delivers live to Received Items folder"
        }
    }

    /// Sale-type label the header shows (Android
    /// `props.saleTypeLabel` values for 1/2/3).
    public static func saleTypeLabel(_ saleType: Int) -> String {
        switch saleType {
        case 1: return "Original"
        case 2: return "Copy"
        case 3: return "Contents"
        default: return "Not for sale"
        }
    }

    public static func contentsLabel(count: Int?) -> String {
        switch count {
        case nil: return "Contents (loading…)"
        case 1: return "Contents (1 item)"
        case let n?: return "Contents (\(n) items)"
        }
    }

    public static func emptyContentsText(saleType: Int) -> String {
        saleType == 3
            ? "No contained items reported for this object."
            : "No extra items inside; purchases the object itself."
    }

    public static func priceText(price: Int) -> String {
        "L$\(formatLinden(max(0, price)))"
    }

    public static func balanceText(balance: Int?) -> String {
        balance.map { "L$\(formatLinden($0))" } ?? "—"
    }

    public static func remainingText(balance: Int?, price: Int) -> String {
        guard let remaining = remainingBalance(balance: balance, price: price)
        else { return "—" }
        return remaining < 0
            ? "-L$\(formatLinden(-remaining))"
            : "L$\(formatLinden(remaining))"
    }

    public static func insufficientText(balance: Int, price: Int) -> String {
        "Insufficient balance: you need \(priceText(price: price)) but have \(balanceText(balance: balance))."
    }

    public static func confirmLabel(submitting: Bool, price: Int) -> String {
        submitting ? "Processing…" : "Confirm Buy \(priceText(price: price))"
    }

    public static func purchasedMessage(name: String, price: Int) -> String {
        "Purchased \(name) (\(priceText(price: price)))"
    }

    /// Confirm is enabled unless unaffordable or submitting;
    /// Cancel unless submitting (Android footer rules).
    public static func confirmEnabled(balance: Int?, price: Int,
                                      submitting: Bool) -> Bool {
        !isUnaffordable(balance: balance, price: price) && !submitting
    }

    /// Feedback line for a buy outcome; nil on Sent (the sheet
    /// dismisses with `purchasedMessage` instead). Text is
    /// Android's, verbatim.
    public static func feedbackText(result: MacBuyObjectResult) -> String? {
        switch result {
        case .sent: return nil
        case .insufficientBalance(let balance, let price):
            return "Insufficient balance (have L$\(balance), need L$\(price))."
        case .invalidSale(let reason): return reason
        case .disconnected: return "Not connected to simulator."
        }
    }

    /// SF Symbol for a contained item (Android `taskItemIcon`
    /// asset-type table, translated).
    public static func contentsItemSymbol(assetType: Int) -> String {
        switch assetType {
        case 0: return "photo"
        case 1: return "waveform"
        case 3: return "mappin"
        case 5, 13: return "tshirt"
        case 6, 49: return "cube"
        case 7: return "doc.text"
        case 10: return "chevron.left.forwardslash.chevron.right"
        default: return "slider.horizontal.3"
        }
    }
}

/// Safe-unpacking policy (Android `ViewerHost.unpackBoxItem`
/// 117B half): never delete the temporary rezzed box unless
/// the simulator confirms delivery into the destination
/// folder via live inventory deliveries.
public enum MacSafeUnpackPolicy {
    public static let copyStepDelayMs = 60
    public static let verifyTimeoutMs = 8_000
    public static let verifyPollMs = 250
    public static let stableTicksRequired = 3

    /// Ids confirmed by delivery events: delivered into the
    /// destination folder and not pre-existing there.
    public static func confirmedIds(
        events: [MacInventoryDeliveryEvent],
        destFolderId: String,
        preExistingIds: Set<String>
    ) -> Set<String> {
        var confirmed: Set<String> = []
        for event in events {
            for item in event.items
            where item.parentId == destFolderId
                && !preExistingIds.contains(item.id) {
                confirmed.insert(item.id)
            }
        }
        return confirmed
    }

    public enum VerifyAction: Equatable {
        case keepWaiting(lastArrivalCount: Int, stableTicks: Int)
        case stopWaiting
    }

    /// One 250 ms verification tick (Android loop body):
    /// stop when all expected arrived, or when a non-zero
    /// arrival count is stable for 3 consecutive ticks.
    public static func verifyTick(
        arrived: Int, expectedCount: Int,
        lastArrivalCount: Int, stableTicks: Int
    ) -> VerifyAction {
        if arrived >= expectedCount { return .stopWaiting }
        if arrived > 0 {
            if arrived == lastArrivalCount {
                let ticks = stableTicks + 1
                if ticks >= stableTicksRequired { return .stopWaiting }
                return .keepWaiting(lastArrivalCount: lastArrivalCount,
                                    stableTicks: ticks)
            }
            return .keepWaiting(lastArrivalCount: arrived, stableTicks: 0)
        }
        return .keepWaiting(lastArrivalCount: lastArrivalCount,
                            stableTicks: stableTicks)
    }

    public static func verifyingLabel(copied: Int) -> String {
        "Verifying \(copied) copied item\(copied == 1 ? "" : "s") from simulator…"
    }

    public static func unconfirmedReason(boxName: String) -> String {
        "Simulator did not confirm delivery into \"\(boxName)\" yet. Kept the box in-world so no-copy items are safe."
    }

    public enum Outcome: Equatable {
        /// Zero confirmed: keep the box, surface Unconfirmed.
        case unconfirmed(itemName: String, reason: String, boxLocalId: UInt32)
        /// Some/all confirmed: delete box, refetch folder, Done.
        case done(itemName: String, summary: String)
    }

    public static func outcome(
        boxName: String, boxLocalId: UInt32,
        copied: Int, confirmedCount: Int
    ) -> Outcome {
        if confirmedCount == 0 {
            return .unconfirmed(
                itemName: boxName,
                reason: unconfirmedReason(boxName: boxName),
                boxLocalId: boxLocalId)
        }
        return .done(
            itemName: boxName,
            summary: "Verified \(confirmedCount) of \(copied) item\(copied == 1 ? "" : "s") in \"\(boxName)\".")
    }

    /// Manual Delete Box (Android `deleteUnpackedBox`): send
    /// the delete only while connected; the banner always
    /// returns to Idle either way.
    public static func deleteBoxPlan(connected: Bool)
        -> (sendDelete: Bool, resetToIdle: Bool) {
        (sendDelete: connected, resetToIdle: true)
    }
}

/// Build-studio CONTENTS + inventory-shell policy (Android
/// BuildStudioSheet / InfoScreens 117B deltas) as pure values
/// for the macOS surfaces when they land (G-463-3).
public enum MacContentsCopyPolicy {
    public static let copyStepDelayMs = 50
    public static let wearWaitTimeoutMs = 3_000
    public static let wearWaitPollMs = 200

    public static func containerName(inspectName: String?,
                                     localId: UInt32) -> String {
        if let name = inspectName,
           !name.trimmingCharacters(in: .whitespaces).isEmpty {
            return name
        }
        return "Prim #\(localId)"
    }

    public static func copyingLabel(count: Int) -> String {
        "Copying \(count) item\(count == 1 ? "" : "s") to inventory…"
    }

    public static func copiedLabel(count: Int, containerName: String) -> String {
        "Copied \(count) item\(count == 1 ? "" : "s") into \"\(containerName)\""
    }

    public static let copyingAndWearLabel = "Copying contents and preparing to wear…"

    /// Wear wait ends when the destination holds at least the
    /// copied count; an empty folder is refetched first.
    public static func wearWaitSatisfied(destCount: Int, expected: Int) -> Bool {
        destCount >= expected
    }

    public static func shouldFetchBeforeWear(destCount: Int) -> Bool {
        destCount == 0
    }

    public static func copyAndWearLabel(containerName: String, worn: Int) -> String {
        worn > 0
            ? "Copied into \"\(containerName)\" and wearing \(worn) item\(worn == 1 ? "" : "s")"
            : "Copied into \"\(containerName)\" (no wearable items ready yet)"
    }

    public static func copiedItemLabel(name: String) -> String {
        "Copied \(name) to inventory"
    }

    public static let deleteConfirmTitle = "Remove from Object?"

    public static func deleteConfirmText(name: String) -> String {
        "Remove \"\(name)\" from this object's contents? This cannot be undone for no-copy items."
    }

    // InfoScreens: forced refresh bypasses the loaded guard.
    public static func isForcedRefresh(nonce: Int, lastHandledNonce: Int) -> Bool {
        nonce != lastHandledNonce
    }

    public static func shouldFetchFolder(forcedRefresh: Bool,
                                         alreadyLoaded: Bool) -> Bool {
        forcedRefresh || !alreadyLoaded
    }

    public static func refreshEnabled(loading: Bool, mutationBusy: Bool,
                                      isGlobalSearch: Bool) -> Bool {
        !loading && !mutationBusy && !isGlobalSearch
    }

    public static let rezInWorldTitle = "Rez in World"
    public static let rezInWorldDetail =
        "Places this object 2 m in front of your avatar"
    public static let unpackDetail =
        "Rezzes box, copies contents into a folder, then verifies arrival before cleanup"
}

/// Dedicated purchase-preview sheet (Android `ObjectBuySheet`,
/// shared by the world-action and object-details entry points;
/// macOS: a resizable sheet, Return confirms, Escape cancels).
/// On open it asks the adapter to request task inventory and
/// refresh the live balance; Confirm dispatches the async buy
/// over the cycle-461 core plan via `onConfirmBuy`.
public struct MacObjectBuySheet: View {
    public let objectName: String
    public let displayName: String
    public let saleType: Int
    public let salePrice: Int
    public let balance: Int?
    /// nil while task inventory is loading.
    public let contents: [MacBuySheetContentsItem]?
    public let onOpen: () -> Void
    public let onConfirmBuy: () async -> MacBuyObjectResult
    public let onDismiss: () -> Void
    public let onPurchased: (String) -> Void

    @State private var submitting = false
    @State private var feedbackError: String?

    public init(objectName: String, displayName: String, saleType: Int,
                salePrice: Int, balance: Int?,
                contents: [MacBuySheetContentsItem]?,
                onOpen: @escaping () -> Void,
                onConfirmBuy: @escaping () async -> MacBuyObjectResult,
                onDismiss: @escaping () -> Void,
                onPurchased: @escaping (String) -> Void) {
        self.objectName = objectName
        self.displayName = displayName
        self.saleType = saleType
        self.salePrice = salePrice
        self.balance = balance
        self.contents = contents
        self.onOpen = onOpen
        self.onConfirmBuy = onConfirmBuy
        self.onDismiss = onDismiss
        self.onPurchased = onPurchased
    }

    private var resolvedName: String {
        objectName.trimmingCharacters(in: .whitespaces).isEmpty
            ? displayName : objectName
    }
    private var price: Int { max(0, salePrice) }
    private var unaffordable: Bool {
        MacObjectBuySheetLogic.isUnaffordable(balance: balance, price: price)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(resolvedName)
                        .font(.title2.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    HStack(spacing: 4) {
                        Text("Sale type: \(MacObjectBuySheetLogic.saleTypeLabel(saleType)) · ")
                            .foregroundStyle(.secondary)
                        Text(MacObjectBuySheetLogic.priceText(price: price))
                            .fontWeight(.semibold)
                            .foregroundStyle(unaffordable ? Color.red : Color.accentColor)
                    }
                }
                Spacer()
                Button {
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.borderless)
                .help("Close purchase preview")
                .accessibilityLabel("Close purchase preview")
                .accessibilityIdentifier("object_buy_close")
            }

            Divider()
            HStack {
                Text("Your balance: ")
                    .foregroundStyle(.secondary)
                Text(MacObjectBuySheetLogic.balanceText(balance: balance))
                    .fontWeight(.semibold)
                Spacer()
                Text("Remaining: ")
                    .foregroundStyle(.secondary)
                Text(MacObjectBuySheetLogic.remainingText(balance: balance, price: price))
                    .fontWeight(.semibold)
                    .foregroundStyle(unaffordable ? Color.red : Color.accentColor)
            }
            .accessibilityLiveRegion(.polite)
            .accessibilityIdentifier("object_buy_balance_strip")
            Divider()

            Text(MacObjectBuySheetLogic.contentsLabel(count: contents?.count))
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Divider()
            contentsSection
            Divider()

            HStack(spacing: 8) {
                Image(systemName: "shippingbox")
                    .foregroundStyle(.secondary)
                Text(MacObjectBuySheetLogic.deliverySummary(
                    saleType: saleType, objectName: resolvedName))
                    .foregroundStyle(.secondary)
            }

            if unaffordable, let balance {
                Text(MacObjectBuySheetLogic.insufficientText(
                    balance: balance, price: price))
                    .foregroundStyle(.red)
                    .padding(8)
                    .background(Color.red.opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 6))
                    .accessibilityLiveRegion(.polite)
                    .accessibilityIdentifier("object_buy_insufficient_balance")
            }
            if let feedbackError {
                Text(feedbackError)
                    .foregroundStyle(.red)
                    .accessibilityLiveRegion(.polite)
            }

            HStack(spacing: 12) {
                Button("Cancel") { onDismiss() }
                    .disabled(submitting)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("object_buy_cancel")
                Spacer()
                Button(MacObjectBuySheetLogic.confirmLabel(
                    submitting: submitting, price: price)) {
                    guard !submitting && !unaffordable else { return }
                    submitting = true
                    feedbackError = nil
                    Task {
                        let result = await onConfirmBuy()
                        submitting = false
                        if let feedback = MacObjectBuySheetLogic.feedbackText(result: result) {
                            feedbackError = feedback
                        } else {
                            onPurchased(MacObjectBuySheetLogic.purchasedMessage(
                                name: resolvedName, price: price))
                            onDismiss()
                        }
                    }
                }
                .disabled(!MacObjectBuySheetLogic.confirmEnabled(
                    balance: balance, price: price, submitting: submitting))
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("object_buy_confirm")
            }
        }
        .padding(20)
        .frame(minWidth: 420, idealWidth: 480)
        .accessibilityIdentifier("object_buy_sheet")
        .onAppear { onOpen() }
    }

    @ViewBuilder
    private var contentsSection: some View {
        if let contents {
            if contents.isEmpty {
                Text(MacObjectBuySheetLogic.emptyContentsText(saleType: saleType))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(contents.enumerated()), id: \.element.id) { index, item in
                            HStack(spacing: 12) {
                                Image(systemName: MacObjectBuySheetLogic
                                    .contentsItemSymbol(assetType: item.assetType))
                                    .frame(width: 32, height: 32)
                                    .background(Color(nsColor: .controlBackgroundColor),
                                                in: RoundedRectangle(cornerRadius: 6))
                                    .accessibilityLabel(macInventoryAssetTypeLabel(item.assetType))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Text("\(macInventoryAssetTypeLabel(item.assetType)) · \(MacObjectBuySheetLogic.formatNextOwnerPerms(mask: item.nextOwnerMask))")
                                        .font(.callout)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 6)
                            if index < contents.count - 1 { Divider() }
                        }
                    }
                }
                .frame(maxHeight: 260)
            }
        } else {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading object contents…")
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
            .accessibilityLiveRegion(.polite)
        }
    }
}
