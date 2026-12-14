import Foundation

// Mirror cycle 562 (macOS) test vectors for
// MacInventoryGiveConsolidation562. Pure value checks;
// run by the shell test harness, not on Apple hardware
// here. UNVERIFIED-ON-APPLE.

public enum MacInventoryGiveConsolidation562TestVectors {
    public typealias P = MacInventoryGiveConsolidation562

    static let selfId = "11111111-1111-4111-8111-111111111111"
    static let recipient = "22222222-2222-4222-8222-222222222222"
    static let itemId = "33333333-3333-4333-8333-333333333333"
    static let txn1 = "44444444-4444-4444-8444-444444444444"
    static let txn2 = "55555555-5555-4555-8555-555555555555"
    static let rootId = "66666666-6666-4666-8666-666666666666"
    static let trashId = "77777777-7777-4777-8777-777777777777"

    static func item(ownerMask: UInt32,
                     nextOwnerMask: UInt32 = 0x7FFF_FFFF,
                     assetType: Int = 6,
                     parentId: String = rootId) -> MacInventoryItem {
        MacInventoryItem(id: itemId, parentId: parentId,
            name: "Gift Landmark", assetType: assetType,
            invType: assetType, description: "", assetId: nil,
            ownerMask: ownerMask, nextOwnerMask: nextOwnerMask)
    }

    static func state(with it: MacInventoryItem) -> MacInventoryState {
        MacInventoryState(rootId: rootId,
            folders: [
                rootId: MacInventoryFolder(id: rootId,
                    parentId: nil, name: "My Inventory",
                    typeDefault: 8, version: 1),
                trashId: MacInventoryFolder(id: trashId,
                    parentId: rootId, name: "Trash",
                    typeDefault: 14, version: 1),
            ],
            items: [it.parentId: [it]], loaded: [rootId])
    }

    static func decide(_ it: MacInventoryItem,
                       recipientId: String = recipient,
                       connected: Bool = true,
                       circuit: Bool = true,
                       login: String? = "Tester Resident",
                       selfName: String? = nil,
                       prior: Set<String> = [],
                       candidates: [String] = [txn1])
        -> P.GiveDecision562 {
        P.giveDecision562(state: state(with: it), item: it,
            recipientId: recipientId, selfId: selfId,
            connected: connected, circuitPresent: circuit,
            loginFullName: login, selfName: selfName,
            priorTransactionIds: prior,
            transactionCandidates: candidates)
    }

    static func plan(_ d: P.GiveDecision562) -> P.GivePlan562? {
        if case .allowed(let p) = d { return p }
        return nil
    }

    static func code(_ d: P.GiveDecision562) -> String? {
        if case .blocked(let c, _) = d { return c }
        return nil
    }

    public static func checks() -> [(String, Bool)] {
        let copy = MacInventoryPermissions473.copy
        let transfer = MacInventoryPermissions473.transfer
        let copyable = item(ownerMask: copy | transfer)
        let noCopy = item(ownerMask: transfer)
        var out: [(String, Bool)] = []

        // Single canonical path for every entry point.
        out.append(("all entries canonical",
            P.EntryPoint562.allCases.allSatisfy {
                P.resolvesToCanonicalPath562(entry: $0)
            }))
        out.append(("retired paths recorded",
            P.retiredDuplicatePaths562.count == 2))
        out.append(("menu shortcut",
            P.EntryPoint562.menuBar.shortcut == "Cmd-Shift-G"))

        // Happy path: fresh txn, bucket, dialog, text.
        let p1 = plan(decide(copyable))
        out.append(("copyable allowed", p1 != nil))
        out.append(("dialog offered", p1?.dialog == 4))
        out.append(("txn fresh not item",
            p1?.transactionId == txn1
                && p1?.transactionId != itemId))
        out.append(("bucket object is item",
            p1?.bucketObjectId == itemId
                && p1?.bucketAssetType == 6))
        out.append(("text is item name",
            p1?.text == "Gift Landmark"))
        out.append(("copyable stays",
            p1?.removeLocallyAfterSend == false
                && p1?.requiresNoCopyConfirm == false))

        // Second offer must differ from the first.
        let p2 = plan(decide(copyable, prior: [txn1],
                             candidates: [txn1, txn2]))
        out.append(("second txn distinct",
            p2?.transactionId == txn2))

        // Minting rejects item id, null, garbage, priors;
        // exhaustion blocks instead of reusing the item id.
        out.append(("mint skips item id",
            P.mintTransactionId562(itemId: itemId,
                priorTransactionIds: [],
                candidates: [itemId, txn1]) == txn1))
        out.append(("mint skips null and garbage",
            P.mintTransactionId562(itemId: itemId,
                priorTransactionIds: [],
                candidates: [MacInventoryItem.nullUuid,
                             "not-a-uuid", txn2]) == txn2))
        out.append(("mint exhausted nil",
            P.mintTransactionId562(itemId: itemId,
                priorTransactionIds: [txn1],
                candidates: [txn1]) == nil))
        out.append(("mint failure blocks",
            code(decide(copyable, candidates: [itemId]))
                == "transactionMintFailed"))

        // No-copy is the OWNER mask: owner-copy/next-no-copy
        // stays; owner-no-copy/next-copy is removed.
        let ownerCopyNextNo = item(ownerMask: copy | transfer,
                                   nextOwnerMask: transfer)
        out.append(("owner copy stays despite next no-copy",
            plan(decide(ownerCopyNextNo))?
                .removeLocallyAfterSend == false))
        let ownerNoNextCopy = item(ownerMask: transfer,
                                   nextOwnerMask: copy | transfer)
        let pNo = plan(decide(ownerNoNextCopy))
        out.append(("owner no-copy removed despite next copy",
            pNo?.removeLocallyAfterSend == true
                && pNo?.requiresNoCopyConfirm == true))

        // Guards, in order, with Android share messages.
        out.append(("disconnected blocks",
            code(decide(copyable, connected: false))
                == "notConnected"))
        out.append(("null recipient blocks",
            code(decide(copyable,
                        recipientId: MacInventoryItem.nullUuid))
                == "badRecipient"))
        out.append(("self recipient blocks",
            code(decide(copyable, recipientId: selfId))
                == "badRecipient"))
        out.append(("link blocks",
            code(decide(item(ownerMask: copy | transfer,
                             assetType: 24))) == "link"))
        out.append(("no transfer blocks",
            code(decide(item(ownerMask: copy))) == "noTransfer"))
        out.append(("trash blocks",
            code(decide(item(ownerMask: copy | transfer,
                             parentId: trashId))) == "inTrash"))
        out.append(("missing circuit blocks",
            code(decide(copyable, circuit: false)) == "noCircuit"))
        out.append(("guard order link before transfer",
            code(decide(item(ownerMask: copy,
                             assetType: 25))) == "link"))

        // fromName fallback, blank login does not shadow.
        out.append(("fromName login",
            P.fromName562(loginFullName: "A B",
                          selfName: "C D") == "A B"))
        out.append(("fromName blank login falls through",
            P.fromName562(loginFullName: "  ",
                          selfName: "C D") == "C D"))
        out.append(("fromName nil falls through",
            P.fromName562(loginFullName: nil,
                          selfName: "C D") == "C D"))
        out.append(("fromName empty last resort",
            P.fromName562(loginFullName: nil,
                          selfName: nil) == ""))

        // Send outcome: sent no-copy removes + clears only
        // the sending window's selection; failed/copyable
        // change nothing.
        if let pNo {
            let st = state(with: ownerNoNextCopy)
            let sent = P.applyingSendOutcome562(state: st,
                plan: pNo, sent: true, selectedItemId: itemId)
            out.append(("sent no-copy removed",
                sent.removed
                    && (sent.state.items[rootId] ?? []).isEmpty))
            out.append(("selection cleared in sending window",
                sent.selectedItemId == nil))
            let other = P.applyingSendOutcome562(state: st,
                plan: pNo, sent: true,
                selectedItemId: recipient)
            out.append(("other selection kept",
                other.selectedItemId == recipient))
            let failed = P.applyingSendOutcome562(state: st,
                plan: pNo, sent: false, selectedItemId: itemId)
            out.append(("failed send keeps item",
                !failed.removed
                    && failed.state.items[rootId]?.count == 1
                    && failed.selectedItemId == itemId))
        }
        if let p1 {
            let st = state(with: copyable)
            let sent = P.applyingSendOutcome562(state: st,
                plan: p1, sent: true, selectedItemId: itemId)
            out.append(("sent copyable kept",
                !sent.removed
                    && sent.state.items[rootId]?.count == 1))
        }

        // Copied-UUID notice: positional, bare, literal
        // label, missing placeholder, locale catalog.
        out.append(("copied notice positional",
            P.copiedUuidNotice562(
                template: P.copiedUuidFallbackTemplate562,
                label: "Item UUID")
                == "Copied Item UUID to clipboard."))
        out.append(("copied notice bare marker",
            P.copiedUuidNotice562(template: "Copied %s.",
                                  label: "X") == "Copied X."))
        out.append(("copied notice label literal",
            P.copiedUuidNotice562(template: "Copied %1$s.",
                                  label: "%s")
                == "Copied %s."))
        out.append(("copied notice no placeholder",
            P.copiedUuidNotice562(template: "Copied.",
                                  label: "X") == "Copied."))
        out.append(("copied locales nine",
            P.copiedUuidLocales562.count == 9
                && P.copiedUuidLocales562.contains("pt-BR")))
        out.append(("copy command mac parameters",
            P.copyUuidCommand562.shortcut == "Cmd-C"
                && P.copyUuidCommand562.pasteboard
                    == "NSPasteboard.general"))

        // Sheet/picker label ownership is disjoint.
        out.append(("label ownership disjoint",
            P.labelOwnershipIsDisjoint562()))

        // Nav bring-into-view translation.
        let sel = P.navItemPlan562(scrollable: true,
            selected: true, keyboardFocused: false,
            reduceMotion: false)
        out.append(("scrollable selected reveals animated",
            sel.bringIntoView && sel.animated
                && !sel.equalWeight && sel.minWidthPt == 28))
        let foc = P.navItemPlan562(scrollable: true,
            selected: false, keyboardFocused: true,
            reduceMotion: true)
        out.append(("focused reveals, reduced motion unanimated",
            foc.bringIntoView && !foc.animated))
        let idle = P.navItemPlan562(scrollable: true,
            selected: false, keyboardFocused: false,
            reduceMotion: false)
        out.append(("idle scrollable does not reveal",
            !idle.bringIntoView))
        let fixed = P.navItemPlan562(scrollable: false,
            selected: true, keyboardFocused: true,
            reduceMotion: false)
        out.append(("non-scrollable equal weight no scroll",
            fixed.equalWeight && !fixed.bringIntoView
                && fixed.minWidthPt == 0))

        return out
    }

    public static func allPass() -> Bool {
        checks().allSatisfy { $0.1 }
    }
}
