import Foundation

// Mirror cycle 463 (macOS): pinned vectors transcribing
// Android ShoppingSheetsAndUnpackTest (PR #117B, c99b1162)
// plus the ViewerHost safe-unpack verification loop, the
// BuildStudio CONTENTS copy policy, and the InfoScreens
// refresh guard. Pinned, not executed here — no Xcode/swiftc,
// Apple proof pending, UNVERIFIED-ON-APPLE.

enum MacObjectBuySheetTestVectors {
    static func pinnedVectors463() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias L = MacObjectBuySheetLogic
        typealias U = MacSafeUnpackPolicy
        typealias C = MacContentsCopyPolicy

        // objectBuySheetLogicComputesAffordabilityAndRemainingBalance
        check("format1420", L.formatLinden(1420) == "1,420")
        check("format250", L.formatLinden(250) == "250")
        check("format0", L.formatLinden(0) == "0")
        check("formatMillion", L.formatLinden(1_234_567) == "1,234,567")
        check("remaining", L.remainingBalance(balance: 1420, price: 250) == 1170)
        check("affordable", !L.isUnaffordable(balance: 1420, price: 250))
        check("exactBalance", !L.isUnaffordable(balance: 250, price: 250))
        check("remainingNegative",
              L.remainingBalance(balance: 200, price: 250) == -50)
        check("unaffordable", L.isUnaffordable(balance: 200, price: 250))
        check("freeNotBlocked", !L.isUnaffordable(balance: 0, price: 0))
        check("unknownNotBlocked", !L.isUnaffordable(balance: nil, price: 250))
        check("remainingUnknown",
              L.remainingBalance(balance: nil, price: 250) == nil)

        // objectBuySheetLogicFormatsNextOwnerPermissionsAndDeliverySummary
        check("permsCopyModify", L.formatNextOwnerPerms(mask: 0x0000C000) == "Copy · Modify")
        check("permsCopy", L.formatNextOwnerPerms(mask: 0x00008000) == "Copy")
        check("permsCopyTransfer", L.formatNextOwnerPerms(mask: 0x0000A000) == "Copy · Transfer")
        check("permsAll", L.formatNextOwnerPerms(mask: 0x0000E000) == "Copy · Modify · Transfer")
        check("permsNone", L.formatNextOwnerPerms(mask: 0) == "No transfer")
        check("deliveryOriginal",
              L.deliverySummary(saleType: 1, objectName: "Vase")
                .lowercased().contains("original"))
        check("deliveryCopy",
              L.deliverySummary(saleType: 2, objectName: "Jacket")
                .contains("Received Items"))
        check("deliveryContents",
              L.deliverySummary(saleType: 3, objectName: "Cyberpunk Vendor")
                .contains("Cyberpunk Vendor"))
        check("deliveryContentsBlank",
              L.deliverySummary(saleType: 3, objectName: "  ")
                .contains("Purchased Contents"))

        // Sheet copy / state decisions
        check("contentsLoading", L.contentsLabel(count: nil) == "Contents (loading…)")
        check("contentsOne", L.contentsLabel(count: 1) == "Contents (1 item)")
        check("contentsMany", L.contentsLabel(count: 4) == "Contents (4 items)")
        check("emptyContents",
              L.emptyContentsText(saleType: 3)
                == "No contained items reported for this object.")
        check("emptyCopy",
              L.emptyContentsText(saleType: 2)
                == "No extra items inside; purchases the object itself.")
        check("priceText", L.priceText(price: 1420) == "L$1,420")
        check("priceClamped", L.priceText(price: -5) == "L$0")
        check("balanceUnknown", L.balanceText(balance: nil) == "—")
        check("remainingTextNeg",
              L.remainingText(balance: 200, price: 250) == "-L$50")
        check("insufficientText",
              L.insufficientText(balance: 200, price: 250)
                == "Insufficient balance: you need L$250 but have L$200.")
        check("confirmLabel",
              L.confirmLabel(submitting: false, price: 250) == "Confirm Buy L$250")
        check("confirmProcessing",
              L.confirmLabel(submitting: true, price: 250) == "Processing…")
        check("purchasedMsg",
              L.purchasedMessage(name: "Vase", price: 250) == "Purchased Vase (L$250)")
        check("confirmEnabled", L.confirmEnabled(balance: 1420, price: 250, submitting: false))
        check("confirmDisabledUnaffordable",
              !L.confirmEnabled(balance: 200, price: 250, submitting: false))
        check("confirmDisabledSubmitting",
              !L.confirmEnabled(balance: 1420, price: 250, submitting: true))
        check("feedbackSent",
              L.feedbackText(result: .sent(destinationFolderId: "x", notice: nil)) == nil)
        check("feedbackInsufficient",
              L.feedbackText(result: .insufficientBalance(balance: 200, price: 250))
                == "Insufficient balance (have L$200, need L$250).")
        check("feedbackInvalid",
              L.feedbackText(result: .invalidSale(reason: "Object is not validly listed for sale."))
                == "Object is not validly listed for sale.")
        check("feedbackDisconnected",
              L.feedbackText(result: .disconnected) == "Not connected to simulator.")
        check("symbolTexture", L.contentsItemSymbol(assetType: 0) == "photo")
        check("symbolScript",
              L.contentsItemSymbol(assetType: 10)
                == "chevron.left.forwardslash.chevron.right")
        check("symbolDefault", L.contentsItemSymbol(assetType: 99) == "slider.horizontal.3")
        check("saleLabels",
              L.saleTypeLabel(1) == "Original" && L.saleTypeLabel(2) == "Copy"
                && L.saleTypeLabel(3) == "Contents")

        // unpackProgressStateUnconfirmedRetainsBoxLocalIdForManualCleanup
        let unconfirmed = MacUnpackProgressState.unconfirmed(
            itemName: "Starter Box", reason: "Kept in-world", boxLocalId: 12345)
        if case .unconfirmed(let name, _, let localId) = unconfirmed {
            check("unconfirmedName", name == "Starter Box")
            check("unconfirmedBoxId", localId == 12345)
        } else {
            check("unconfirmedCase", false)
        }

        // Safe-unpack verification (ViewerHost 117B)
        check("unpackDelays",
              U.copyStepDelayMs == 60 && U.verifyTimeoutMs == 8_000
                && U.verifyPollMs == 250 && U.stableTicksRequired == 3)
        let dest = "00000000-0000-4000-8000-000000000050"
        func delivered(_ id: String, _ parent: String) -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: parent, name: "Item",
                             assetType: 6, invType: 6, description: "",
                             assetId: nil)
        }
        let event = MacInventoryDeliveryEvent(
            folderIds: [dest], folders: [],
            items: [delivered("a", dest), delivered("b", dest),
                    delivered("pre", dest), delivered("else", "other")])
        check("confirmedIds",
              U.confirmedIds(events: [event], destFolderId: dest,
                             preExistingIds: ["pre"]) == ["a", "b"])
        check("verifyAllArrived",
              U.verifyTick(arrived: 3, expectedCount: 3,
                           lastArrivalCount: 0, stableTicks: 0) == .stopWaiting)
        check("verifyNoneYet",
              U.verifyTick(arrived: 0, expectedCount: 3,
                           lastArrivalCount: 0, stableTicks: 0)
                == .keepWaiting(lastArrivalCount: 0, stableTicks: 0))
        check("verifyNewArrival",
              U.verifyTick(arrived: 1, expectedCount: 3,
                           lastArrivalCount: 0, stableTicks: 0)
                == .keepWaiting(lastArrivalCount: 1, stableTicks: 0))
        check("verifyStable1",
              U.verifyTick(arrived: 1, expectedCount: 3,
                           lastArrivalCount: 1, stableTicks: 0)
                == .keepWaiting(lastArrivalCount: 1, stableTicks: 1))
        check("verifyStableStops",
              U.verifyTick(arrived: 1, expectedCount: 3,
                           lastArrivalCount: 1, stableTicks: 2) == .stopWaiting)
        check("verifyingLabel",
              U.verifyingLabel(copied: 1)
                == "Verifying 1 copied item from simulator…")
        check("verifyingLabelPlural",
              U.verifyingLabel(copied: 3)
                == "Verifying 3 copied items from simulator…")
        check("outcomeUnconfirmed",
              U.outcome(boxName: "Starter Box", boxLocalId: 12345,
                        copied: 3, confirmedCount: 0)
                == .unconfirmed(
                    itemName: "Starter Box",
                    reason: "Simulator did not confirm delivery into \"Starter Box\" yet. Kept the box in-world so no-copy items are safe.",
                    boxLocalId: 12345))
        check("outcomeDone",
              U.outcome(boxName: "Starter Box", boxLocalId: 12345,
                        copied: 3, confirmedCount: 2)
                == .done(itemName: "Starter Box",
                         summary: "Verified 2 of 3 items in \"Starter Box\"."))
        check("outcomeDoneSingular",
              U.outcome(boxName: "Box", boxLocalId: 1,
                        copied: 1, confirmedCount: 1)
                == .done(itemName: "Box",
                         summary: "Verified 1 of 1 item in \"Box\"."))
        let deleteConnected = U.deleteBoxPlan(connected: true)
        check("deleteConnected",
              deleteConnected.sendDelete && deleteConnected.resetToIdle)
        let deleteOffline = U.deleteBoxPlan(connected: false)
        check("deleteOffline",
              !deleteOffline.sendDelete && deleteOffline.resetToIdle)

        // BuildStudio CONTENTS copy policy
        check("contentsDelays",
              C.copyStepDelayMs == 50 && C.wearWaitTimeoutMs == 3_000
                && C.wearWaitPollMs == 200)
        check("containerName",
              C.containerName(inspectName: "Vendor", localId: 42) == "Vendor")
        check("containerFallback",
              C.containerName(inspectName: nil, localId: 42) == "Prim #42")
        check("containerBlankFallback",
              C.containerName(inspectName: " ", localId: 42) == "Prim #42")
        check("copyingLabel", C.copyingLabel(count: 2) == "Copying 2 items to inventory…")
        check("copiedLabel",
              C.copiedLabel(count: 1, containerName: "Vendor")
                == "Copied 1 item into \"Vendor\"")
        check("wearWait", C.wearWaitSatisfied(destCount: 3, expected: 3)
                && !C.wearWaitSatisfied(destCount: 2, expected: 3))
        check("fetchBeforeWear", C.shouldFetchBeforeWear(destCount: 0)
                && !C.shouldFetchBeforeWear(destCount: 1))
        check("copyWearWorn",
              C.copyAndWearLabel(containerName: "Vendor", worn: 2)
                == "Copied into \"Vendor\" and wearing 2 items")
        check("copyWearNone",
              C.copyAndWearLabel(containerName: "Vendor", worn: 0)
                == "Copied into \"Vendor\" (no wearable items ready yet)")
        check("copiedItem", C.copiedItemLabel(name: "Hat") == "Copied Hat to inventory")
        check("deleteConfirm",
              C.deleteConfirmTitle == "Remove from Object?"
                && C.deleteConfirmText(name: "Hat")
                    == "Remove \"Hat\" from this object's contents? This cannot be undone for no-copy items.")

        // InfoScreens refresh guard + Rez in World copy
        check("forcedRefresh", C.isForcedRefresh(nonce: 2, lastHandledNonce: 1)
                && !C.isForcedRefresh(nonce: 1, lastHandledNonce: 1))
        check("fetchBypassesLoaded",
              C.shouldFetchFolder(forcedRefresh: true, alreadyLoaded: true))
        check("fetchSkipsLoaded",
              !C.shouldFetchFolder(forcedRefresh: false, alreadyLoaded: true))
        check("fetchUnloaded",
              C.shouldFetchFolder(forcedRefresh: false, alreadyLoaded: false))
        check("refreshEnabled",
              C.refreshEnabled(loading: false, mutationBusy: false, isGlobalSearch: false)
                && !C.refreshEnabled(loading: true, mutationBusy: false, isGlobalSearch: false)
                && !C.refreshEnabled(loading: false, mutationBusy: true, isGlobalSearch: false)
                && !C.refreshEnabled(loading: false, mutationBusy: false, isGlobalSearch: true))
        check("rezCopy",
              C.rezInWorldTitle == "Rez in World"
                && C.rezInWorldDetail == "Places this object 2 m in front of your avatar")
        check("unpackDetail",
              C.unpackDetail
                == "Rezzes box, copies contents into a folder, then verifies arrival before cleanup")

        return failures
    }
}
