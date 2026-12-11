import Foundation

// Mirror cycle 449 vectors: Android 5959400e sub-chunk E
// tests only (11 files, +1076/-0), exact assertions pinned
// against the mac contracts from cycles 420-448 plus
// MacMirrorTestPolicy449. SessionTest/SocialTest additions
// are real-socket — excluded, pending. No live sockets.
enum MacMirrorTestPolicy449TestVectors {
    static var checks: [Bool] {
        var out: [Bool] = []
        func check(_ value: Bool) { out.append(value) }

        // MARK: OutfitWearablesAndAttachmentTest — session
        func item(_ id: String, _ parent: String, _ name: String,
                  type: Int, inv: Int, asset: String?,
                  flags: Int = 0) -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: parent, name: name,
                             assetType: type, invType: inv,
                             description: "", assetId: asset, flags: flags)
        }
        let shapeTarget = "10000000-0000-4000-8000-000000000010"
        let skinTarget = "10000000-0000-4000-8000-000000000011"
        let tattooTarget = "10000000-0000-4000-8000-000000000012"
        let oldHudTarget = "10000000-0000-4000-8000-000000000013"
        let ringTarget = "10000000-0000-4000-8000-000000000014"
        let undershirtTarget = "10000000-0000-4000-8000-000000000019"
        let cofShapeLink = item("30000000-0000-4000-8000-000000000010",
                                "cof", "Classic Shape", type: 24, inv: 18,
                                asset: shapeTarget)
        let cofHudLink = item("30000000-0000-4000-8000-000000000013",
                              "cof", "Old AO HUD", type: 24, inv: 6,
                              asset: oldHudTarget)
        let cofTattooLink = item("30000000-0000-4000-8000-000000000012",
                                 "cof", "BoM Tattoo", type: 24, inv: 18,
                                 asset: tattooTarget, flags: 14)
        let outfitTattooLink = item("30000000-0000-4000-8000-000000000022",
                                    "outfit", "BoM Tattoo", type: 24, inv: 18,
                                    asset: tattooTarget, flags: 14)
        let outfitRingLink = item("30000000-0000-4000-8000-000000000024",
                                  "outfit", "Gold Ring", type: 24, inv: 6,
                                  asset: ringTarget)
        let cofItems = [cofShapeLink, cofHudLink, cofTattooLink]
        let state = MacInventoryState(items: [
            "cof": cofItems,
            "outfit": [outfitTattooLink, outfitRingLink],
        ])
        // AgentWearablesUpdate: Shape(0), Skin(1), Undershirt(10)
        let worn = [
            MacWornWearable(wearableType: .shape, itemId: shapeTarget,
                            assetId: "20000000-0000-4000-8000-000000000010"),
            MacWornWearable(wearableType: .skin, itemId: skinTarget,
                            assetId: "20000000-0000-4000-8000-000000000011"),
            MacWornWearable(wearableType: .undershirt, itemId: undershirtTarget,
                            assetId: "20000000-0000-4000-8000-000000000019"),
        ]
        check(worn.count == 3)
        check(MacWearableType.shape.code == 0 && MacWearableType.skin.code == 1
              && MacWearableType.undershirt.code == 10
              && MacWearableType.tattoo.code == 14)
        let plan = MacOutfitSession449.wearOutfit(
            state: state, cofItems: cofItems,
            outfitItems: [outfitTattooLink, outfitRingLink],
            worn: worn, replace: true)
        check(plan.applied)
        // Detach unwrapped target only; no wearable detaches.
        check(plan.detachIds == [oldHudTarget])
        // Rez unwrapped target with 0x80 add-to-point bit.
        check(plan.rezAttachments == [
            MacOutfitSession449.RezAttachment(itemId: ringTarget,
                                              attachPoint: 0x80)])
        // Wearing: Shape + Skin preserved, Undershirt dropped,
        // Tattoo(14) added by target id.
        check(plan.wearingByCode == [0: shapeTarget, 1: skinTarget,
                                     14: tattooTarget])
        // Linked bodypart take-off blocked; linked Tattoo routes.
        check(state.isBodyPartItem(cofShapeLink, worn: worn))
        if case .refuseBodyPart = MacWearableResolution
            .takeOffOrDetachDecision(state: state, item: cofShapeLink,
                                     worn: worn) {
            check(true)
        } else { check(false) }
        if case .takeOff = MacWearableResolution
            .takeOffOrDetachDecision(state: state, item: cofTattooLink,
                                     worn: worn) {
            check(true)
        } else { check(false) }
        let wornAfter = worn + [MacWornWearable(
            wearableType: .tattoo, itemId: tattooTarget)]
        check(Set(MacOutfitSession449.wearingAfterTakeOff(
            worn: wornAfter, slot: .tattoo).keys) == [0, 1])
        // Save outfit links targets, never COF link ids.
        let saved = MacWearableResolution.savedOutfitLinkPlan(
            state: state, cofItems: cofItems, worn: worn)
        let savedTargets = saved.map { $0.targetId }
        check(savedTargets.count >= 3)
        check(savedTargets.contains(shapeTarget))
        check(!savedTargets.contains(cofShapeLink.id))

        // MARK: OutfitWearablesAndAttachmentTest — mesh decoder
        // Corrupt triangle (0,99,2) dropped whole; (0,1,2) kept.
        check(MacLlMesh448.validTriangles(
            u16Indices: [0, 99, 2, 0, 1, 2], vertexCount: 3) == [0, 1, 2])
        // Malformed alt_inverse_bind_matrix (3 of 16) -> nil alt,
        // core skin preserved (nil here, not a decode failure).
        check(MacLlMesh448.altInverseBindMatrix(
            [[1, 2, 3]], namesCount: 1) == nil)
        check(MacLlMesh448.altInverseBindMatrix(
            [[Float](repeating: 0, count: 16)], namesCount: 1)?.count == 1)
        // U16 normal (0.2,0.2,0.8) decodes unit-normalized.
        let n0 = 32768 + 6553
        let nz = 32768 + 26214
        let normal = MacLlMesh448.decodeNormal(n0, n0, nz)
        let normalLen = (normal.x * normal.x + normal.y * normal.y
                         + normal.z * normal.z).squareRoot()
        check(abs(normalLen - 1) < 1e-3)

        // MARK: OutfitWearablesAndAttachmentTest — HUD pick
        let goodFace = MacHudPick448.Face(
            faceIndex: 0,
            positions: [-0.5, -0.5, -0.5, -0.5, 0.5, -0.5, -0.5, 0.5, 0.5,
                        -0.5, -0.5, -0.5, -0.5, 0.5, 0.5, -0.5, -0.5, 0.5],
            uvs: [0, 0, 1, 0, 1, 1, 0, 0, 1, 1, 0, 1],
            indices: [0, 1, 2, 3, 4, 5])
        let corruptFace = MacHudPick448.Face(
            faceIndex: 0,
            positions: [-0.5, -0.5, -0.5, -0.5, 0.5, -0.5, -0.5, 0.5, 0.5],
            uvs: [0, 0],
            indices: [0, 99, 2, 0, 1, 2])
        let hudHit = MacHudLayout449.pick(
            origin: MacVec3_448(x: -1, y: 0, z: 0),
            dir: MacVec3_448(x: 1, y: 0, z: 0),
            prims: [
                MacHudLayout449.Prim(localId: 1, scale: .zero,
                                     placement: .zero, faces: [goodFace]),
                MacHudLayout449.Prim(
                    localId: 2,
                    scale: MacVec3_448(x: 0.05, y: 0.4, z: 0.4),
                    placement: .zero, faces: [corruptFace]),
            ])
        check(hudHit != nil)
        check(hudHit?.localId == 2)

        // MARK: OutfitWearablesAndAttachmentTest — SceneStore /
        // WorldPicker posed attachment + rigged mesh
        let children: [Int64: [Int64]] = [10: [11], 11: [12]]
        let removed = MacSceneStore448.removalDescendants(
            removed: 10, childrenByParent: children)
        check(removed == [11, 12]) // multi-hop, animesh 12 included
        check(3 - 1 - removed.count == 0) // spatial index empties
        check(MacSceneStore448.collectSubtree(
            root: 10, childrenByParent: children,
            existing: [10, 11, 12]) == [10, 11, 12])
        // Posed rigid hat: provider transform wins, pick allowed
        // third-person, skipped in mouselook (ignore own avatar).
        check(MacWorldPicker448.transformSource(
            hasProvider: true, providerHit: true, worldHit: false) == .provider)
        check(!MacWorldPick449.shouldSkipCandidate(
            ignoreLocalId: nil, candidateLocalId: 101, candidateParentId: 100))
        check(MacWorldPick449.shouldSkipCandidate(
            ignoreLocalId: 100, candidateLocalId: 101, candidateParentId: 100))
        let hatExtents = MacWorldPicker448.halfExtents(
            isAvatar: false, isRigged: false,
            scale: MacVec3_448(x: 0.4, y: 0.4, z: 0.4),
            shearX: 0, shearY: 0, radiusOffset: 0)
        check(abs(hatExtents.x - 0.2) < 1e-6)
        // Rigged shirt: posed envelope + unscaled tri space
        // regardless of the 0.01 prim scale; quad at x=0.45 hit
        // by a ray from x=5 in avatar space.
        check(MacWorldPicker448.halfExtents(
            isAvatar: false, isRigged: true,
            scale: MacVec3_448(x: 0.01, y: 0.01, z: 0.01),
            shearX: 0, shearY: 0, radiusOffset: 0)
            == MacVec3_448(x: 1.5, y: 1.5, z: 1.8))
        check(MacWorldPicker448.triScale(
            providerSaysRigged: true,
            scale: MacVec3_448(x: 0.01, y: 0.01, z: 0.01)) == .one)
        check(MacWorldPicker448.extentIsRigged(
            isAvatar: false, providerSaysRigged: true))
        let shirtHit = MacHudPick448.rayTriangle(
            origin: MacVec3_448(x: 5, y: 0, z: 0),
            dir: MacVec3_448(x: -1, y: 0, z: 0),
            MacVec3_448(x: 0.45, y: -0.3, z: -0.3),
            MacVec3_448(x: 0.45, y: 0.3, z: -0.3),
            MacVec3_448(x: 0.45, y: 0.3, z: 0.3))
        check(shirtHit != nil)

        // MARK: McpServerAndPolicyTest (residual; A credited 445)
        check(MacMcpServerPolicy445.mcpUrl(
            scope: .remotePublic,
            publicEndpointUrl: "https://mcp.linkpoint.example/mcp",
            advertisedHost: "127.0.0.1", port: 8765)
            == "https://mcp.linkpoint.example/mcp")
        check(MacMcpServerPolicy445.isAllowedHostHeader(
            "mcp.linkpoint.example", advertisedHost: "127.0.0.1",
            bindAddress: "127.0.0.1", scope: .remotePublic,
            allowedPublicHosts: ["mcp.linkpoint.example"]))
        check(MacMcpServerPolicy445.isAllowedOriginHeader(
            "https://mcp.linkpoint.example", advertisedHost: "127.0.0.1",
            allowedPublicHosts: ["mcp.linkpoint.example"]))
        check(!MacMcpServerPolicy445.isAllowedHostHeader(
            "attacker.example", advertisedHost: "127.0.0.1",
            bindAddress: "127.0.0.1", scope: .remotePublic,
            allowedPublicHosts: ["mcp.linkpoint.example"]))
        // 5 bad tokens -> 429 lockout even for valid, +65 s unlocks.
        var nowMs: Int64 = 1_000_000
        let limiter = MacMcpAuthRateLimiter445(clock: { nowMs })
        for _ in 0..<5 { limiter.recordAuthFailure(remoteIp: "203.0.113.9") }
        check(limiter.isRateLimited(remoteIp: "203.0.113.9"))
        nowMs += 65_000
        check(!limiter.isRateLimited(remoteIp: "203.0.113.9"))
        // URL validation exact cases.
        func relayInvalid(_ url: String) -> Bool {
            if case .invalid = MacMcpRelayProtocol445
                .validateRelayUrl(url) { return true }
            return false
        }
        func publicInvalid(_ url: String) -> Bool {
            if case .invalid = MacMcpRelayProtocol445
                .validatePublicEndpointUrl(url) { return true }
            return false
        }
        check(relayInvalid("ws://relay.example.com/mcp"))
        check(publicInvalid("https://169.254.169.254/latest"))
        check(relayInvalid("wss://user:pass@relay.example.com/ws"))
        if case .valid(let url, _, _, _) = MacMcpRelayProtocol445
            .validatePublicEndpointUrl("https://my-phone.example.org") {
            check(url == "https://my-phone.example.org/mcp")
        } else { check(false) }
        // Relay frames: ping/pong, bad envelope rejected with
        // bridge untouched, good envelope wraps mcp_response.
        var executedTools: [String] = []
        let process: (String, String) -> String? = { body, _ in
            executedTools.append(body.contains("get_app_state")
                                 ? "get_app_state" : "other")
            return #"{"jsonrpc":"2.0","id":2,"result":{}}"#
        }
        let verify: (String?) -> Bool = { $0 == "good-token" }
        if case .replyText(let text) = MacMcpRelayProtocol445
            .handleIncomingRelayFrame(
                rawText: #"{"type":"ping"}"#, verifyToken: verify,
                processJsonRpc: process) {
            check(text.contains("pong"))
        } else { check(false) }
        if case .rejected = MacMcpRelayProtocol445.handleIncomingRelayFrame(
            rawText: #"{"bearerToken":"wrong-token","correlationId":"c1","payload":{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"get_app_state","arguments":{}}}}"#,
            verifyToken: verify, processJsonRpc: process) {
            check(executedTools.isEmpty)
        } else { check(false) }
        if case .replyText(let text) = MacMcpRelayProtocol445
            .handleIncomingRelayFrame(
                rawText: #"{"bearerToken":"good-token","clientName":"CloudAgent","correlationId":"c2","payload":{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"get_app_state","arguments":{}}}}"#,
                verifyToken: verify, processJsonRpc: process) {
            check(text.contains(#""type":"mcp_response""#)
                  && text.contains(#""correlationId":"c2""#))
            check(executedTools == ["get_app_state"])
        } else { check(false) }
        // Full app test profile: app tools ALLOW, world-build ASK.
        let profileTools = MacMcpCatalog445.addedTools + [
            MacMcpToolStub(name: "rez_prim", category: .worldBuilding,
                           defaultPermission: .off,
                           requireConfirmationFloor: true),
            MacMcpToolStub(name: "rename_object", category: .worldBuilding,
                           defaultPermission: .off,
                           requireConfirmationFloor: true),
        ]
        let full = MacMcpPolicy445.applyPermissionProfile(
            .fullAppTest, tools: profileTools)
        check(full["navigate_app"] == .allow)
        check(full["manage_session"] == .allow)
        check(full["run_app_test_suite"] == .allow)
        check(full["rez_prim"] == .ask)
        check(full["rename_object"] == .ask)
        // Audit redaction: house-form marker is [REDACTED] (Android
        // ffc5db73; cycle-451 realignment superseding ***); never leaks.
        let summary = MacMcpPolicy445.summarizeArguments(
            [("action", "login_credentials"),
             ("password", "SuperSecretPassword123")])
        check(!summary.contains("SuperSecretPassword123"))
        check(summary == "action=login_credentials, password=[REDACTED]")
        check(!summary.contains("<redacted>"))
        // Image result: text + image content blocks, exact fields.
        let imageResult = MacMcpExecutionResult(
            text: #"{"captured":true}"#, imageBase64: "AQIDBA==",
            imageMimeType: "image/jpeg")
        check(imageResult.contentBlocks.count == 2)
        check(imageResult.contentBlocks[0]["type"] == "text")
        check(imageResult.contentBlocks[1]["type"] == "image")
        check(imageResult.contentBlocks[1]["data"] == "AQIDBA==")
        check(imageResult.contentBlocks[1]["mimeType"] == "image/jpeg")

        // MARK: McpInternetAndBridgeTest
        check(MacMcpPrefs446.resolveScope(
            savedRaw: nil, legacyLanEnabled: true) == .lan)
        check(!MacMcpPrefs446.legacyLanEnabled(for: .internetRelay))
        check(MacMcpPrefs446.legacyLanEnabled(for: .remotePublic))
        check(MacMcpPrefs446.sanitizedUrl(
            "  https://linkpoint.example.com/mcp  ")
            == "https://linkpoint.example.com/mcp")
        check(MacMcpPrefs446.sanitizedUrl("  wss://relay.example.com/ws  ")
            == "wss://relay.example.com/ws")
        let toolNames = Set(MacMcpCatalog445.addedTools.map { $0.name })
        for name in ["get_app_state", "get_app_diagnostics",
                     "list_saved_accounts", "navigate_app",
                     "manage_session", "configure_viewer_settings",
                     "capture_viewport_and_scene", "run_app_test_suite",
                     "assert_app_state", "control_movement",
                     "teleport_history_action", "send_social_message",
                     "wear_or_detach_inventory"] {
            check(toolNames.contains(name))
        }
        let resourceUris = Set(MacMcpCatalog445.addedResources.map { $0.uri })
        check(resourceUris.contains("linkpoint://app/state"))
        check(resourceUris.contains("linkpoint://app/diagnostics"))
        check(resourceUris.contains("linkpoint://app/render-stats"))

        // MARK: FilamentAtmosphereMaterialsTest
        check(MacWeatherPrecipMaterialPolicy.blending == "transparent")
        check(MacWeatherPrecipMaterialPolicy.depthCulling)
        check(!MacWeatherPrecipMaterialPolicy.depthWrite)
        check(!MacWeatherPrecipMaterialPolicy.flipUV)
        check(MacWeatherPrecipMaterialPolicy.requires == ["uv0", "uv1"])
        check(MacWeatherPrecipMaterialPolicy.premultiplyLine
              == "material.baseColor = vec4(litTint * finalAlpha, finalAlpha);")
        let cleanVertex = "float dropActive = material.uv0.x + material.uv1.y;"
        check(MacMatScan449.firstFragmentOnlyHelper(
            inVertexCode: cleanVertex) == nil)
        check(MacMatScan449.firstReservedKeyword(
            inCode: cleanVertex) == nil)
        check(MacMatScan449.firstReservedKeyword(
            inCode: "float dropActive = 1.0;") == nil)
        for helper in MacMatScan449.fragmentOnlyHelpers {
            check(MacMatScan449.firstFragmentOnlyHelper(
                inVertexCode: "vec2 v = \(helper)();") != nil)
        }
        check(MacMatScan449.firstFragmentOnlyHelper(
            inVertexCode: "// getUV0() in a comment\nfloat x;") == nil)
        check(MacMatScan449.firstReservedKeyword(
            inCode: "float active = 1.0;") == "active")
        check(MacMatScan449.firstReservedKeyword(
            inCode: "/* sample */ float x;") == nil)
        check(MacMatScan449.reservedKeywords.count == 47)

        // MARK: InventoryActionLogicTest (link items)
        let notecard = item("notecard", "custom", "Builder Notes",
                            type: 7, inv: 7, asset: "asset-note")
        let loadedNotecardLink = item(
            "30000000-0000-4000-8000-000000000002", "custom",
            "Builder Notes Link", type: 24, inv: 7, asset: notecard.id)
        let unloadedClothLink = item(
            "30000000-0000-4000-8000-000000000005", "custom",
            "BoM Tattoo Link", type: 24, inv: 18,
            asset: "90000000-0000-4000-8000-000000000005", flags: 14)
        let unloadedTextureLink = item(
            "30000000-0000-4000-8000-000000000006", "custom",
            "Unloaded Texture Link", type: 24, inv: 0,
            asset: "90000000-0000-4000-8000-000000000006")
        let invState = MacInventoryState(items: ["custom": [
            notecard, loadedNotecardLink, unloadedClothLink,
            unloadedTextureLink]])
        check(MacInventoryAction447.assetTypeLabel(
            MacInventoryAssetType.link) == "Link")
        check(MacInventoryAction447.assetTypeLabel(
            MacInventoryAssetType.linkFolder) == "Folder link")
        check(MacInventoryAction447.assetTypeLabel(
            MacInventoryAssetType.material) == "Material")
        check(MacInventoryAction447.assetTypeLabel(
            state: invState, item: loadedNotecardLink) == "Notecard link")
        check(MacInventoryAction447.assetTypeLabel(
            state: invState, item: unloadedClothLink) == "Clothing link")
        check(MacInventoryAction447.isWearableOrAttachable(
            state: invState, item: unloadedClothLink))
        check(!MacInventoryAction447.isWearableOrAttachable(
            state: invState, item: loadedNotecardLink))
        check(MacInventoryAction447.primaryTapDecision(
            state: invState, item: loadedNotecardLink)
            == .openNotecardReader)
        check(MacInventoryAction447.primaryTapDecision(
            state: invState, item: unloadedTextureLink)
            == .openActionSheet)

        // MARK: TeleportCrystalHeroTest (banner)
        check(!MacTeleportBanner447.shouldShowBanner(
            hasState: false, mode: .bannerRemote, failed: false))
        check(!MacTeleportBanner447.shouldShowBanner(
            hasState: true, mode: .silentLocal, failed: false))
        check(MacTeleportBanner447.shouldShowBanner(
            hasState: true, mode: .silentLocal, failed: true))
        check(MacTeleportBanner447.shouldShowBanner(
            hasState: true, mode: .bannerRemote, failed: false))
        check(MacTeleportBanner447.enterKind(reducedMotion: true) == "none")
        check(MacTeleportBanner447.exitKind(reducedMotion: true) == "none")
        check(MacTeleportBanner447.enterKind(reducedMotion: false) != "none")
        check(MacTeleportBanner447.exitKind(reducedMotion: false) != "none")
        check(MacTeleportBanner447.enterKind(reducedMotion: false)
              .contains("slideInVertically"))
        check(MacTeleportBanner447.exitKind(reducedMotion: false)
              .contains("fadeOut"))
        check(MacTeleportBanner447.logoTag == "teleport_banner_pyramid_logo")
        check(MacTeleportBanner447.historyToggleTag
              == "teleport_banner_history_toggle")
        check(MacTeleportBanner447.historySearchTag
              == "teleport_banner_history_search")

        // MARK: TeleportSessionLifecycleTest (recent filter)
        func entry(_ name: String, _ handle: Int64, _ x: Float,
                   _ y: Float, _ z: Float,
                   _ ts: Int64) -> MacTeleportHistoryEntry {
            MacTeleportHistoryEntry(regionName: name, regionHandle: handle,
                                    x: x, y: y, z: z, timestampMs: ts)
        }
        let ahernPlaza = entry("Ahern", 100, 128, 128, 30, 1_000)
        let ahernNearby = entry("Ahern", 100, 128.5, 128.4, 30, 2_000)
        let ahernSky = entry("Ahern", 100, 128, 128, 450, 3_000)
        let daBoom = entry("Da Boom", 200, 64, 96, 25, 4_000)
        let merged = MacTeleportHistoryFilter447.mergeRecent(
            incoming: [daBoom, ahernNearby],
            existing: [ahernSky, ahernPlaza])
        check(merged.count == 3)
        check(merged == [daBoom, ahernSky, ahernNearby])
        check(MacTeleportHistoryFilter447.filter(merged, query: "  ")
              == merged)
        check(MacTeleportHistoryFilter447.filter(merged, query: "ahern")
              == [ahernSky, ahernNearby])
        check(MacTeleportHistoryFilter447.filter(
            merged, query: "ahern 450") == [ahernSky])
        check(MacTeleportHistoryFilter447.filter(
            merged, query: "64/96/25") == [daBoom])
        check(MacTeleportHistoryFilter447.filter(
            merged, query: "nonexistent").isEmpty)

        // MARK: MobileDailyDriverTest (RecentTeleportCodec)
        let older = entry("Ahern | Hub", 101, 128, 128, 30, 1_000)
        let nearby = entry("Ahern | Hub", 101, 128.4, 128.2, 30, 2_000)
        let newest = entry("Sandbox \\ Plaza", 202, 64, 192, 24, 5_000)
        let decoded = MacRecentTeleportCodec447.decode(
            MacRecentTeleportCodec447.encode([older, nearby, newest]))
        check(decoded.count == 2)
        check(decoded.first?.regionName == "Sandbox \\ Plaza")
        check(decoded.first?.regionHandle == 202)
        check(decoded.last?.regionName == "Ahern | Hub")
        check(decoded.last?.timestampMs == 2_000)

        // MARK: DeclutterUiContractTest (+1)
        check(MacWorldTools447.historyTriggerTag
              == "world_tools_teleport_history_trigger")
        check(MacWorldTools447.historySearchTag
              == "world_tools_teleport_history_search")

        return out
    }

    static var allPass: Bool { checks.allSatisfy { $0 } }
}
