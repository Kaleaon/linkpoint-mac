import Foundation

// Mirror cycle 562 (macOS) — Android PR #508 "Consolidate
// inventory sheet actions and ViewerSession give paths"
// (merge e00c5c5b, 21 files +163/-122, read exactly via PAT
// gh.py GH_LIMIT=1000000). Origin semantics: ONE give path.
// ViewerSession.shareInventoryItem is canonical;
// giveInventoryItem now delegates to it and the duplicate
// giveInventory (notice-and-return-false, login!!/circuit!!
// force-unwraps) is deleted. The canonical path rejects
// links, trashed items, no-transfer items (owner mask) and
// null/self recipients, mints a FRESH transaction UUID per
// offer (the old giveInventoryItem reused the item id as
// the IM session id), falls back login fullName -> selfName
// -> "", guards a missing circuit explicitly, and removes
// no-copy items locally after sending where no-copy is
// !canOwnerCopy (owner mask), not the next-owner/base mask.
// Inventory properties gains a localised copied-UUID notice
// ("Copied %1$s to clipboard.", 9 locales); the adaptive
// compact nav modifier becomes a composed modifier so the
// selected/focused item is brought into view when scrollable
// and weighted equally when not; sheet attach labels are
// owned by the inventory sheet, picker mode labels by the
// picker. Prefs-key reorder and test-hygiene files carry no
// behaviour and are recorded as verified no-ops for macOS.
//
// Credited, not duplicated: cycle-499 canGive/isNoCopy
// (already owner-mask), give decision, post-send transition,
// resident suggestions, Cmd-Shift-G; cycle-473 permission
// masks. The gap this file closes: cycle-499 still encoded
// sessionIdForIm = item.id (the exact defect PR #508 fixes),
// had no single-path/retired-alias contract, no transaction
// freshness guarantee, no fromName fallback, and no
// copied-UUID notice or nav bring-into-view policy.
//
// macOS translation (DIFFERENT PARAMETERS RULE): menu-bar
// Inventory > Give to Resident... (Cmd-Shift-G), row context
// menu, and drag-onto-resident all route to the one canonical
// plan; Edit > Copy UUID (Cmd-C in the properties inspector)
// writes NSPasteboard.general; toolbar/sidebar overflow
// scrolls the keyboard-focused/selected item into view in
// its own window (multi-window state stays per-window).
// Never Android's bottom sheet, never an iOS copy. Wire
// sending stays base/session-owed; plans stop at the shell
// boundary. UNVERIFIED-ON-APPLE.

public enum MacInventoryGiveConsolidation562 {

    // MARK: - Single canonical path

    public enum EntryPoint562: String, CaseIterable, Equatable {
        case menuBar = "inventory.give.menuBar"
        case contextMenu = "inventory.give.contextMenu"
        case dragOntoResident = "inventory.give.drag"
        case keyboardShortcut = "inventory.give.shortcut"
        /// Every entry point resolves to the same plan
        /// builder; there is no per-entry session semantics.
        public var canonicalPath: String { "shareInventoryItem" }
        public var shortcut: String? {
            self == .keyboardShortcut || self == .menuBar
                ? "Cmd-Shift-G" : nil
        }
    }

    /// Legacy names retired by PR #508. They may survive as
    /// call-site aliases only if they delegate unchanged;
    /// a second implementation is a parity defect.
    public static let retiredDuplicatePaths562: [String] = [
        "giveInventoryItem(sessionIdForIm: itemId)",
        "giveInventory(noticeAndReturnFalse)",
    ]

    public static func resolvesToCanonicalPath562(
        entry: EntryPoint562) -> Bool {
        entry.canonicalPath == "shareInventoryItem"
    }

    // MARK: - Give plan

    public struct GivePlan562: Equatable {
        public let dialog: Int            // INVENTORY_OFFERED
        public let transactionId: String  // fresh, never item id
        public let bucketAssetType: Int
        public let bucketObjectId: String
        public let text: String           // item name
        public let fromName: String
        public let recipientId: String
        public let removeLocallyAfterSend: Bool
        public let requiresNoCopyConfirm: Bool
    }

    public enum GiveDecision562: Equatable {
        case allowed(GivePlan562)
        case blocked(code: String, reason: String)
    }

    /// First non-blank of login name, self name, else "".
    /// Android's `login?.fullName ?: selfName ?: ""` lets a
    /// blank login name shadow a real self name; not copied.
    public static func fromName562(loginFullName: String?,
                                   selfName: String?) -> String {
        for candidate in [loginFullName, selfName] {
            if let candidate,
               !candidate.trimmingCharacters(
                   in: .whitespacesAndNewlines).isEmpty {
                return candidate
            }
        }
        return ""
    }

    /// Mint a transaction id from injected candidates
    /// (UUID() in production, a fixed sequence in vectors).
    /// Bounded: at most 8 candidates; a candidate equal to
    /// the item id, the null UUID, or any prior transaction
    /// id in this session is rejected, so freshness is a
    /// guarantee, not a probability. Nil = minting failed;
    /// the caller must not fall back to the item id.
    public static func mintTransactionId562(
        itemId: String, priorTransactionIds: Set<String>,
        candidates: [String]) -> String? {
        for candidate in candidates.prefix(8) {
            let c = candidate.lowercased()
            guard UUID(uuidString: c) != nil,
                  c != itemId.lowercased(),
                  c != MacInventoryItem.nullUuid,
                  !priorTransactionIds.contains(c)
            else { continue }
            return c
        }
        return nil
    }

    /// Canonical guard order (Android shareInventoryItem):
    /// connected, recipient, link, owner-transfer, trash,
    /// circuit, then mint. Messages are Android's share-path
    /// strings where the patch shows them.
    public static func giveDecision562(
        state: MacInventoryState, item: MacInventoryItem,
        recipientId: String, selfId: String,
        connected: Bool, circuitPresent: Bool,
        loginFullName: String?, selfName: String?,
        priorTransactionIds: Set<String> = [],
        transactionCandidates: [String]) -> GiveDecision562 {
        if !connected {
            return .blocked(code: "notConnected",
                reason: "Not connected to a simulator.")
        }
        if recipientId.isEmpty
            || recipientId == MacInventoryItem.nullUuid
            || recipientId == selfId {
            return .blocked(code: "badRecipient",
                reason: "Choose another resident to receive this item.")
        }
        if item.isLink {
            return .blocked(code: "link",
                reason: "Inventory links cannot be shared directly.")
        }
        if !MacInventoryPermissions473.canOwnerTransfer(item) {
            return .blocked(code: "noTransfer",
                reason: "This item is not transferable.")
        }
        if state.isItemInTrash(item) {
            return .blocked(code: "inTrash",
                reason: "Move this item out of Trash before sharing it.")
        }
        if !circuitPresent {
            return .blocked(code: "noCircuit",
                reason: "Not connected to a simulator.")
        }
        guard let txn = mintTransactionId562(
            itemId: item.id,
            priorTransactionIds: priorTransactionIds,
            candidates: transactionCandidates) else {
            return .blocked(code: "transactionMintFailed",
                reason: "Could not share item.")
        }
        let noCopy = !MacInventoryPermissions473.canOwnerCopy(item)
        return .allowed(GivePlan562(
            dialog: 4, transactionId: txn,
            bucketAssetType: item.assetType,
            bucketObjectId: item.id, text: item.name,
            fromName: fromName562(loginFullName: loginFullName,
                                  selfName: selfName),
            recipientId: recipientId,
            removeLocallyAfterSend: noCopy,
            requiresNoCopyConfirm: noCopy))
    }

    /// Post-send transition for one window. Only a sent
    /// no-copy offer removes the item (from every folder
    /// list); a failed send or a copyable item changes
    /// nothing. Selection clears only in the window that
    /// sent, and only if it pointed at the removed item —
    /// other inventory windows keep their own selection.
    public struct WindowOutcome562: Equatable {
        public let state: MacInventoryState
        public let selectedItemId: String?
        public let removed: Bool
    }

    public static func applyingSendOutcome562(
        state: MacInventoryState, plan: GivePlan562,
        sent: Bool, selectedItemId: String?) -> WindowOutcome562 {
        guard sent, plan.removeLocallyAfterSend else {
            return WindowOutcome562(state: state,
                selectedItemId: selectedItemId, removed: false)
        }
        var items = state.items
        for key in items.keys {
            items[key] = items[key]?.filter {
                $0.id != plan.bucketObjectId
            }
        }
        let next = MacInventoryState(rootId: state.rootId,
            folders: state.folders, items: items,
            loaded: state.loaded)
        return WindowOutcome562(state: next,
            selectedItemId: selectedItemId == plan.bucketObjectId
                ? nil : selectedItemId,
            removed: true)
    }

    // MARK: - Copied-UUID notice

    /// Localised template key added by PR #508 in en/ar/de/
    /// es/fr/ja/ko/pt-BR/zh-CN. macOS resolves it through
    /// the string catalog; an unresolved locale falls back
    /// to the English template, never to a hardcoded
    /// sentence built by concatenation.
    public static let copiedUuidTemplateKey562 =
        "inventory_properties_copied_uuid"
    public static let copiedUuidFallbackTemplate562 =
        "Copied %1$s to clipboard."
    public static let copiedUuidLocales562: [String] = [
        "en", "ar", "de", "es", "fr", "ja", "ko", "pt-BR", "zh-CN",
    ]

    /// Single-pass substitution of %1$s (or a bare %s from a
    /// locale that dropped the positional marker). A label
    /// containing "%s" is inserted literally, never
    /// re-substituted; a template with no placeholder is
    /// returned unchanged rather than trapping.
    public static func copiedUuidNotice562(
        template: String, label: String) -> String {
        for marker in ["%1$s", "%s"] {
            if let range = template.range(of: marker) {
                return template.replacingCharacters(
                    in: range, with: label)
            }
        }
        return template
    }

    public struct CopyUuidCommand562: Equatable {
        public let menuPath: String
        public let shortcut: String
        public let pasteboard: String
    }

    public static let copyUuidCommand562 = CopyUuidCommand562(
        menuPath: "Edit > Copy UUID", shortcut: "Cmd-C",
        pasteboard: "NSPasteboard.general")

    // MARK: - Sheet action ownership

    /// PR #508's sheet consolidation, as ownership: the
    /// inventory sheet owns attach-slot/add/wear labels, the
    /// attachment picker owns its mode labels. A label
    /// defined in both places is the drift the PR removed.
    public static let sheetOwnedLabels562: [String] = [
        "inventory_sheet_attach_slot",
        "inventory_sheet_add_attachment",
        "inventory_sheet_wear_attachment",
    ]
    public static let pickerOwnedLabels562: [String] = [
        "attach_picker_mode_add",
        "attach_picker_mode_replace",
    ]

    public static func labelOwnershipIsDisjoint562() -> Bool {
        Set(sheetOwnedLabels562)
            .isDisjoint(with: Set(pickerOwnedLabels562))
    }

    // MARK: - Adaptive nav bring-into-view

    /// macOS translation of the composed-modifier fix: in a
    /// scrollable toolbar/sidebar strip, selecting or
    /// keyboard-focusing an item scrolls it into view; in a
    /// non-scrollable strip items share width equally and
    /// nothing scrolls. Reduced Motion disables animation,
    /// never the visibility guarantee itself.
    public struct NavItemPlan562: Equatable {
        public let bringIntoView: Bool
        public let animated: Bool
        public let equalWeight: Bool
        public let minWidthPt: Double
    }

    public static func navItemPlan562(
        scrollable: Bool, selected: Bool, keyboardFocused: Bool,
        reduceMotion: Bool) -> NavItemPlan562 {
        let reveal = scrollable && (selected || keyboardFocused)
        return NavItemPlan562(
            bringIntoView: reveal,
            animated: reveal && !reduceMotion,
            equalWeight: !scrollable,
            minWidthPt: scrollable ? 28 : 0)
    }
}
