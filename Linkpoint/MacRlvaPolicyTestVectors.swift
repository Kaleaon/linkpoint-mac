import Foundation

// Mirror cycle 456 (macOS): Android PR #114 RLVa vectors.
// Pins MacRlvaPolicy against the Android feature semantics
// (ec4793eb, HEAD form 5cec0993). Apple proof pending,
// UNVERIFIED-ON-APPLE.

enum MacRlvaPolicyTestVectors {
    static func pinnedVectors456() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func near(_ a: Float, _ b: Float) -> Bool {
            abs(a - b) < 0.0001
        }
        let obj = "11111111-1111-1111-1111-111111111111"
        let obj2 = "22222222-2222-2222-2222-222222222222"

        // Disabled by default: no-op + unrestricted.
        let off = MacRlvaEngine()
        check("disabledNoop",
              off.processCommand(objectId: obj, objectName: "x",
                                 rawMessage: "@showinv=n").isEmpty
              && off.canOpenInventory() && off.activeCount == 0
              && off.restrictionKeySet.isEmpty
              && off.maxCameraDistanceMeters() == nil
              && !off.visionSphereState().active)
        check("isCommand", off.isRlvaCommand("@sit=n")
              && !off.isRlvaCommand("sit=n")
              && !off.isRlvaCommand("@"))

        let e = MacRlvaEngine(enabled: true)
        // Version replies.
        check("versionReplies",
              e.processCommand(objectId: obj, objectName: "",
                               rawMessage: "@version=2222")
                  == [.replyOnChannel(channel: 2222,
                                      message: MacRlvaEngine.rlvVersionString)]
              && e.processCommand(objectId: obj, objectName: "",
                                  rawMessage: "@versionnum=7")
                  == [.replyOnChannel(channel: 7, message: "2092800")]
              && e.processCommand(objectId: obj, objectName: "",
                                  rawMessage: "@version=0").isEmpty)
        // Gates + opt-in exceptions (tplure/sendim/recvim).
        e.processCommand(objectId: obj, objectName: "Collar",
                         rawMessage: "@showinv=n,showworldmap=n,showloc=n,shownames=n,setenv=n,tplure=n,tplure:\(obj2)=add")
        check("uiGates",
              !e.canOpenInventory() && !e.canOpenWorldMap()
              && !e.canShowLocation() && !e.canShowNames()
              && !e.canSetEnvironment()
              && MacRlvaUiGates.inventoryBlocked(e)
              && MacRlvaUiGates.displayName(e, name: "Joe") == "A resident"
              && MacRlvaUiGates.coordinatesText(e, x: 1, y: 2, z: 3)
                  == "(—, —, —)")
        check("tplureException",
              !e.canAcceptTeleportLure()
              && e.canAcceptTeleportLure(senderId: obj2)
              && !e.canAcceptTeleportLure(senderId: obj)
              && MacRlvaUiGates.lureBlocked(e, senderId: obj)
              && !MacRlvaUiGates.lureBlocked(e, senderId: obj2))
        check("statusChips",
              MacRlvaUiGates.statusChips(e).contains("Inventory locked")
              && MacRlvaUiGates.statusChips(e).contains("Env locked")
              && MacRlvaUiGates.statusChips(e).contains("TP lures blocked"))
        // getstatus + clear-by-option + release.
        check("getStatus",
              e.processCommand(objectId: obj, objectName: "",
                               rawMessage: "@getstatus:show=9")
                  == [.replyOnChannel(
                      channel: 9,
                      message: "/showinv/showloc/shownames/showworldmap")])
        e.processCommand(objectId: obj, objectName: "",
                         rawMessage: "@clear:showinv")
        check("clearOption", e.canOpenInventory()
              && !e.canOpenWorldMap())
        // Force effects, case-insensitive force.
        check("forceEffects",
              e.processCommand(objectId: obj, objectName: "",
                               rawMessage: "@sit:\(obj2)=FORCE,unsit=force,tpto:10/20/30=force,setrot:1.5=force")
                  == [.forceSit(targetId: obj2), .forceUnsit,
                      .forceTeleport(x: 10, y: 20, z: 30),
                      .forceYaw(yawRadians: 1.5)])
        // Shared-folder command effects + lock mapping.
        check("folderEffects",
              e.processCommand(objectId: obj, objectName: "",
                               rawMessage: "@getinv:Outfits=5,getinvworn=6,findfolder:red&&dress=7,attach:Outfits=force,attachover:Outfits=force,attachall:Outfits=force,attachallover:Outfits=force,detach:Outfits=force,detachall:Outfits=force")
                  == [.querySharedFolder(channel: 5, subPath: "Outfits",
                                         includeWornState: false),
                      .querySharedFolder(channel: 6, subPath: "",
                                         includeWornState: true),
                      .findSharedFolder(channel: 7,
                                        criteria: "red&&dress"),
                      .attachSharedFolder(subPath: "Outfits",
                                          recursive: false,
                                          replaceExisting: true),
                      .attachSharedFolder(subPath: "Outfits",
                                          recursive: false,
                                          replaceExisting: false),
                      .attachSharedFolder(subPath: "Outfits",
                                          recursive: true,
                                          replaceExisting: true),
                      .attachSharedFolder(subPath: "Outfits",
                                          recursive: true,
                                          replaceExisting: false),
                      .detachSharedFolder(subPath: "Outfits",
                                          recursive: false),
                      .detachSharedFolder(subPath: "Outfits",
                                          recursive: true)])
        let locks = MacRlvaEngine(enabled: true)
        locks.processCommand(objectId: obj, objectName: "",
                             rawMessage: "@attach:Outfits/Red=n,sharedunwear:Outfits=n")
        check("folderLocks",
              !locks.canAttachSharedFolder("Outfits/Red/Dress")
              && locks.canAttachSharedFolder("Outfits/Blue")
              && !locks.canDetachSharedFolder("Outfits/Blue")
              && locks.isFolderLocked("Outfits")
              && MacRlvaUiGates.sharedAttachPoint(replaceExisting: true) == 0
              && MacRlvaUiGates.sharedAttachPoint(replaceExisting: false) == 0x80)
        // Camera limits: min-of-max, max-of-min, 0 allowed.
        let cam = MacRlvaEngine(enabled: true)
        cam.processCommand(objectId: obj, objectName: "",
                           rawMessage: "@camdistmax:8=n,camzoommax:5=n,camdistmin:2=n,camzoommin:3=n,fartouch=n")
        check("cameraLimits",
              cam.maxCameraDistanceMeters() == 5
              && cam.minCameraDistanceMeters() == 3
              && cam.maxTouchDistanceMeters() == 1.5)
        var clamp = MacRlvaCameraClamp(distance: 7.5)
        clamp.applyDistanceLimits(minMeters: 3, maxMeters: 5)
        check("cameraClamp", clamp.distance == 5
              && clamp.effectiveMinDistance == 3
              && clamp.clamped(1) == 3 && clamp.clamped(99) == 5)
        clamp.zoom(deltaMeters: -10)
        check("zoomFloorNoMouselook", clamp.distance == 3
              && !clamp.mouselook)
        var free = MacRlvaCameraClamp(distance: 1.3)
        free.zoom(deltaMeters: -1)
        check("zoomMouselookEntry", free.mouselook)
        free.applyDistanceLimits(minMeters: nil, maxMeters: 0)
        check("mouselookExitBlockedAtZeroMax",
              !free.zoom(deltaMeters: 1) && free.mouselook)
        // Vision sphere: params, alpha, aggregate, clear.
        let sph = MacRlvaEngine(enabled: true)
        sph.processCommand(objectId: obj, objectName: "",
                           rawMessage: "@setsphere:2/6=n,setsphere_tint:1/0.5/0=force,setsphere_mode:9=force,setsphere_valuemin:0.2=force")
        let vs = sph.visionSphereState()
        check("visionSphere", vs.active
              && near(vs.distMinMeters, 2) && near(vs.distMaxMeters, 6)
              && near(vs.tintGreen, 0.5) && vs.mode == 2
              && near(vs.overlayAlpha(cameraDistanceMeters: 2), 0.2)
              && near(vs.overlayAlpha(cameraDistanceMeters: 6), 0.94)
              && near(vs.overlayAlpha(cameraDistanceMeters: 0), 0.2)
              && MacRlvaUiGates.statusChips(sph).contains("Vision sphere"))
        check("visionGradient",
              near(vs.gradientAlphas(cameraDistanceMeters: 6).edge, 0.94)
              && near(MacRlvaVisionSphereState.inactive
                          .overlayAlpha(cameraDistanceMeters: 3), 0))
        sph.processCommand(objectId: obj, objectName: "",
                           rawMessage: "@setsphere=y")
        check("visionCleared", !sph.visionSphereState().active)
        // fartouch decision + HUD exemption.
        check("fartouch",
              !MacRlvaUiGates.touchAllowed(cam, distanceMeters: 2,
                                           isHudOrSelfAttached: false)
              && MacRlvaUiGates.touchAllowed(cam, distanceMeters: 2,
                                             isHudOrSelfAttached: true)
              && MacRlvaUiGates.touchAllowed(cam, distanceMeters: 1.5005,
                                             isHudOrSelfAttached: false)
              && MacRlvaUiGates.isHudAttachmentPoint(31)
              && MacRlvaUiGates.isHudAttachmentPoint(38)
              && !MacRlvaUiGates.isHudAttachmentPoint(39))
        // Teleport home needs tploc AND tplm.
        let tp = MacRlvaEngine(enabled: true)
        tp.processCommand(objectId: obj, objectName: "",
                          rawMessage: "@tplm=n")
        check("teleportHome", MacRlvaUiGates.teleportHomeBlocked(tp))

        // #RLV tree: dot folders invisible, worn masks,
        // findfolder BFS, collect recursive.
        func folder(_ id: String, _ parent: String?,
                    _ name: String) -> MacInventoryFolder {
            MacInventoryFolder(id: id, parentId: parent, name: name,
                               typeDefault: -1, version: 1)
        }
        func item(_ id: String, _ parent: String,
                  _ type: Int) -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: parent, name: id,
                             assetType: type, invType: 0,
                             description: "", assetId: nil)
        }
        let inv = MacInventoryState(
            rootId: "root",
            folders: [
                "root": folder("root", nil, "Inventory"),
                "rlv": folder("rlv", "root", "#RLV"),
                "out": folder("out", "rlv", "Outfits"),
                "red": folder("red", "out", "Red Dress"),
                "hid": folder("hid", "rlv", ".hidden"),
                "sec": folder("sec", "hid", "Secret"),
            ],
            items: [
                "out": [item("shirt", "out", 5),
                        item("note", "out", 7)],
                "red": [item("dress", "red", 5),
                        item("shoes", "red", 6)],
            ])
        let eng = MacRlvaEngine(enabled: true)
        check("sharedResolve",
              eng.resolveSharedFolder(inv, subPath: "")?.id == "rlv"
              && eng.resolveSharedFolder(inv, subPath: "outfits/red dress")?.id == "red"
              && eng.resolveSharedFolder(inv, subPath: ".hidden") == nil
              && eng.resolveSharedFolder(inv, subPath: "nope") == nil)
        check("getinvReply",
              eng.querySharedFolderReply(inv, subPath: "",
                                         includeWornState: false,
                                         wornItemIds: []) == "Outfits"
              && eng.querySharedFolderReply(inv, subPath: "missing",
                                            includeWornState: false,
                                            wornItemIds: []) == "")
        check("getinvwornMask",
              eng.querySharedFolderReply(
                  inv, subPath: "", includeWornState: true,
                  wornItemIds: ["shirt", "dress"])
                  == "|02,Outfits|32")
        check("findFolder",
              eng.findSharedFolderPath(inv, criteria: "red&&dress")
                  == "Outfits/Red Dress"
              && eng.findSharedFolderPath(inv, criteria: "secret") == ""
              && eng.findSharedFolderPath(inv, criteria: "") == "")
        check("collectItems",
              eng.collectSharedFolderItems(inv, subPath: "Outfits",
                                           recursive: false).count == 1
              && eng.collectSharedFolderItems(inv, subPath: "Outfits",
                                              recursive: true).count == 3
              && eng.collectSharedFolderItems(
                      inv, subPath: "Outfits", recursive: true)
                      .map { $0.0 }
                      == ["outfits", "outfits/red dress",
                          "outfits/red dress"])
        check("formatReply",
              eng.formatSharedFolderReply(
                  subFolderNames: ["B", ".dot", " A "],
                  includeWornState: true) == "|00,A|00,B|00")
        // Worn snapshot: wearables + attached + COF links.
        check("wornSnapshot",
              MacRlvaUiGates.wornItemIdsSnapshot(
                  wornWearableItemIds: ["shirt"],
                  attachedItemIds: ["shoes"], inv: inv,
                  currentOutfitFolderId: "out")
                  == ["shirt", "shoes", "note"])
        // Bridge into existing MacInventory outfit guards.
        let bridge = MacRlvaEngine(enabled: true)
        bridge.processCommand(objectId: obj, objectName: "",
                              rawMessage: "@addoutfit:shirt=n")
        check("restrictionBridge",
              bridge.restrictionKeySet == ["addoutfit:shirt"]
              && !MacAgentWearablesFoundation.canAddOutfit(
                      restrictions: bridge.restrictionKeySet,
                      layerName: "shirt")
              && MacAgentWearablesFoundation.canAddOutfit(
                      restrictions: bridge.restrictionKeySet,
                      layerName: "pants")
              && bridge.activeCount == 1
              && bridge.activeRestrictions().first?.behaviour
                  == "addoutfit")
        bridge.releaseObject(obj)
        check("releaseObject", bridge.activeCount == 0
              && bridge.canAddOutfit(layerName: "shirt"))
        check("emergencyReachable",
              MacRlvaUiGates.emergencyReleaseAlwaysReachable)

        return failures
    }
}
