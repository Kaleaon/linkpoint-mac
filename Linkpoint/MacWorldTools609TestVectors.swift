// Golden checks for mirror cycle 609 (Apple PR #167
// capability-gated world tools, macOS parameters).
// Pure data + self-check; mirrored by the python replica
// run at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacWorldTools609TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias W = MacWorldTools609

        // Capabilities: 12, none/all, slice gates.
        check(W.Capability.allCases.count == 12, "caps-12")
        check(W.Capabilities.none.count == 0, "caps-none")
        check(W.Capabilities.allLive.count == 12, "caps-all")
        check(W.Capabilities.allLive.supportsSlice1Unpack,
              "unpack-all")
        check(!W.Capabilities(live: [.taskInventory])
            .supportsSlice1Unpack, "unpack-needs-both")
        check(!W.Capabilities(live: [.deleteObject])
            .supportsSlice1Unpack, "unpack-needs-both-2")
        check(W.Capabilities(live: [.returnParcelObjects])
            .supportsSlice2AnyParcelMutation, "slice2-any")
        check(!W.Capabilities(live: [.parcelAdminMeta])
            .supportsSlice2AnyParcelMutation, "slice2-meta-no")

        // Probing: exact verb only, derender, generation.
        check(W.verbEnabled(.exactVerb), "probe-exact")
        check(!W.verbEnabled(.propertyOnly), "probe-property-no")
        check(!W.verbEnabled(.absent), "probe-absent-no")
        check(W.derenderEnabled(storePresentInContainer: true),
              "derender-store")
        check(!W.derenderEnabled(storePresentInContainer: false),
              "derender-no-store")
        check(W.probeAccepted(probeGeneration: 3,
                              sessionGeneration: 3), "gen-match")
        check(!W.probeAccepted(probeGeneration: 2,
                               sessionGeneration: 3), "gen-stale")
        check(!W.probeAccepted(probeGeneration: 0,
                               sessionGeneration: 0), "gen-zero")

        // Panel states: ready / pending / read-only named.
        check(W.panelState(capability: .buyObject,
                           caps: .allLive,
                           probeFinished: false) == .ready,
              "panel-ready")
        if case .pending = W.panelState(capability: .buyObject,
                                        caps: .none,
                                        probeFinished: false) {
        } else { check(false, "panel-pending") }
        if case .readOnly(let reason) = W.panelState(
            capability: .buyObject, caps: .none,
            probeFinished: true) {
            check(reason.contains("buyObject"),
                  "panel-readonly-named")
        } else { check(false, "panel-readonly") }

        // Menu bar: key window only, present-but-disabled.
        check(W.menuItemEnabled(capability: .buyObject,
                                keyWindowCaps: .allLive,
                                isKeyWindow: true), "menu-key")
        check(!W.menuItemEnabled(capability: .buyObject,
                                 keyWindowCaps: .allLive,
                                 isKeyWindow: false),
              "menu-nonkey-no")
        check(!W.menuItemEnabled(capability: .buyObject,
                                 keyWindowCaps: nil,
                                 isKeyWindow: true), "menu-nil-no")
        check(!W.menuItemEnabled(capability: .buyObject,
                                 keyWindowCaps: .none,
                                 isKeyWindow: true),
              "menu-absent-disabled")

        // Destructive: cap + sheet confirmation, policy.
        check(W.destructiveAllowed(capability: .deleteObject,
                                   caps: .allLive,
                                   confirmedInSheet: true),
              "destructive-ok")
        check(!W.destructiveAllowed(capability: .deleteObject,
                                    caps: .allLive,
                                    confirmedInSheet: false),
              "destructive-unconfirmed-no")
        check(!W.destructiveAllowed(
            capability: .returnParcelObjects, caps: .none,
            confirmedInSheet: true), "destructive-nocap-no")
        check(!W.destructiveAllowed(capability: .buyObject,
                                    caps: .allLive,
                                    confirmedInSheet: true),
              "nondestructive-not-in-set")
        check(W.confirmationPolicy.sheetAttachedToWindow
              && !W.confirmationPolicy.destructiveIsDefaultAction
              && W.confirmationPolicy.escapeCancels
              && !W.confirmationPolicy.returnConfirms,
              "confirmation-policy")

        // Unpack: delete temp box only on confirmation != 0.
        check(W.unpackOutcome(copyConfirmation: 1)
              == .deletedTempBox, "unpack-confirmed")
        check(W.unpackOutcome(copyConfirmation: -7)
              == .deletedTempBox, "unpack-nonzero")
        check(W.unpackOutcome(copyConfirmation: 0)
              == .unconfirmed, "unpack-zero-keeps")

        // Sale type: only 1...3 sell; invalid never does.
        check(W.isForSale(saleType: 1) && W.isForSale(saleType: 2)
              && W.isForSale(saleType: 3), "sale-123")
        check(!W.isForSale(saleType: 0) && !W.isForSale(saleType: 4)
              && !W.isForSale(saleType: -1), "sale-invalid-no")
        check(W.saleTypeLabel(1) == "Original"
              && W.saleTypeLabel(2) == "Copy"
              && W.saleTypeLabel(3) == "Contents"
              && W.saleTypeLabel(4) == "Not for Sale",
              "sale-labels")

        // Area search: kind, for-sale, whole-token, fields.
        let avatar = W.AreaEntry(localId: 42, name: "Zed",
                                 isAvatar: true, saleType: 4)
        let prim = W.AreaEntry(localId: 7, name: "Chair",
                               creatorName: "Bob", saleType: 2)
        let animesh = W.AreaEntry(name: "Pet", isAnimeshRoot: true)
        check(W.areaMatches(query: "", kind: .all,
                            forSaleOnly: false, entry: prim),
              "area-empty")
        check(!W.areaMatches(query: "", kind: .avatars,
                             forSaleOnly: false, entry: prim),
              "area-kind-avatar")
        check(W.areaMatches(query: "", kind: .animesh,
                            forSaleOnly: false, entry: animesh),
              "area-kind-animesh")
        check(!W.areaMatches(query: "", kind: .all,
                             forSaleOnly: true, entry: avatar),
              "area-forsale-invalid-no")
        check(W.areaMatches(query: "", kind: .all,
                            forSaleOnly: true, entry: prim),
              "area-forsale-ok")
        check(!W.areaMatches(query: "a", kind: .all,
                             forSaleOnly: false, entry: avatar),
              "area-no-reverse-substring")
        check(W.areaMatches(query: "avatar", kind: .all,
                            forSaleOnly: false, entry: avatar),
              "area-token-avatar")
        check(W.areaMatches(query: "bob", kind: .objects,
                            forSaleOnly: false, entry: prim),
              "area-creator-field")
        check(W.areaMatches(query: "7", kind: .all,
                            forSaleOnly: false, entry: prim),
              "area-localid-field")

        // Mute: wire, name cap, validity, dedup+flags, sort.
        check(W.MuteType.fromWire(4) == .external, "mute-wire-4")
        check(W.MuteType.fromWire(9) == .byName, "mute-wire-unknown")
        check(W.normalizedMuteName("  Ada  ") == "Ada",
              "mute-trim")
        check(W.normalizedMuteName(
            String(repeating: "x", count: 200)).count == 160,
              "mute-160")
        check(W.muteEntryValid(idNonZero: false, name: "Ada",
                               type: .byName, isSelf: false),
              "mute-byname")
        check(!W.muteEntryValid(idNonZero: true, name: "",
                                type: .byName, isSelf: false),
              "mute-byname-needs-name")
        check(!W.muteEntryValid(idNonZero: true, name: "Me",
                                type: .resident, isSelf: true),
              "mute-no-self")
        check(W.muteEntryValid(idNonZero: true, name: "",
                               type: .resident, isSelf: false),
              "mute-uuid-ok")
        let dedup = W.muteDeduplicatedSorted([
            W.MuteEntry(id: "B", name: "bob", type: .resident,
                        flags: 0),
            W.MuteEntry(id: "b", name: "Bob", type: .resident,
                        flags: 0),
            W.MuteEntry(id: "B", name: "bob", type: .resident,
                        flags: 1),
            W.MuteEntry(id: "A", name: "ada", type: .resident),
        ])
        check(dedup.count == 3, "mute-dedup-flags-kept")
        check(dedup.first?.name == "ada", "mute-sort")

        // Parcel return kinds map to gate actions (c491).
        check(W.requiredAction(.others) == .returnNonGroup,
              "return-others")
        check(W.requiredAction(.group) == .returnGroupOwned,
              "return-group")
        check(W.requiredAction(.owner) == .returnGroupSet,
              "return-owner")

        // Sandbox persistence + region re-evaluation.
        check(W.persistencePath(account: "Ada Resident")
              == "Library/Application Support/Linkpoint/"
              + "ada resident/world-tools.json",
              "persist-container")
        check(W.persistencePath(account: "../etc") == nil,
              "persist-traversal-no")
        check(W.persistencePath(account: "  ") == nil,
              "persist-empty-no")
        check(W.reevaluateOnRegionChange(previousRegion: "A",
                                         newRegion: "B"),
              "region-change")
        check(!W.reevaluateOnRegionChange(previousRegion: "A",
                                          newRegion: "a"),
              "region-same-no")

        return failed
    }
}
