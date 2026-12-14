// Test vectors for MacEepSettings564 (mirror cycle 564).
// Pure Foundation; runAll() returns failure labels, empty = pass.
// UNVERIFIED-ON-APPLE (G-564-mac-2): no Xcode in this sandbox;
// balance-checked and replica-verified on Linux instead.

import Foundation

public enum MacEepSettings564TestVectors {
    private static func uuid(_ suffix: String) -> UUID {
        UUID(uuidString: "10000000-0000-4000-8000-0000000000" + suffix)!
    }

    private static func item(_ id: String, name: String, type: Int = 56,
                             flags: Int = 0, trash: Bool = false,
                             asset: String? = "aa", link: Bool = false,
                             resolvedName: String? = nil,
                             description: String = "") -> MacEepSettingsItem564 {
        MacEepSettingsItem564(
            itemID: uuid(id), resolvedItemID: uuid(id), name: name,
            itemDescription: description,
            resolvedName: resolvedName ?? name, resolvedDescription: description,
            effectiveAssetType: type, isLink: link, inTrash: trash,
            flags: flags, assetID: asset.map { uuid($0) })
    }

    private static func parseInput(
        bytes: Int = 512, angle: Bool = true, isMap: Bool = true,
        keys: Int = 4, type: String? = "sky", envelope: Bool = false,
        frames: Bool = false, tracks: Bool = false, waterKeys: Bool = false,
        skyKeys: Bool = true, params: Int = 2, name: String? = " Alpine ",
        dayLength: Double? = nil, dayOffset: Double? = nil
    ) -> MacEepParseInput564 {
        MacEepParseInput564(
            payloadByteCount: bytes, trimmedStartsWithAngleBracket: angle,
            rootIsMap: isMap, rootKeyCount: keys, declaredType: type,
            hasEnvelopeDayCycle: envelope, hasFrames: frames,
            hasTrackEntries: tracks, hasWaterKeys: waterKeys,
            hasSkyKeys: skyKeys, parameterCountBeyondTypeAndName: params,
            rawName: name, dayLength: dayLength, dayOffset: dayOffset)
    }

    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ label: String, _ condition: Bool) {
            if !condition { failures.append(label) }
        }

        // Collect: type filter, trash, search, dedupe, sort + tie-break.
        let sky = item("01", name: "Alpine Sunset Sky", description: "Warm")
        let link = item("02", name: "Favorite Link", link: true,
                        resolvedName: "Alpine Sunset Sky")
        let cycle = item("03", name: "Full Day Cycle", flags: 2)
        let trashed = item("04", name: "Trashed Sky", trash: true)
        let landmark = item("05", name: "Alpine Landmark", type: 3)
        let all = [cycle, landmark, trashed, link, sky, sky]
        check("collect-all",
              MacEepSettings564.collectSettingsItems(all).map(\.name)
                == ["Alpine Sunset Sky", "Favorite Link", "Full Day Cycle"])
        check("collect-query-resolved",
              MacEepSettings564.collectSettingsItems(all, query: " alpine ")
                .map(\.name) == ["Alpine Sunset Sky", "Favorite Link"])
        check("collect-trash-included",
              MacEepSettings564.collectSettingsItems(all, excludeTrash: false)
                .contains { $0.name == "Trashed Sky" })

        // Kind inference: subtype, unknown, cached identity.
        check("kind-sky", MacEepSettings564.inferKind(item: sky) == .sky)
        check("kind-water",
              MacEepSettings564.inferKind(item: item("06", name: "W", flags: 1)) == .water)
        check("kind-day",
              MacEepSettings564.inferKind(item: cycle) == .dayCycle)
        check("kind-unknown-nil",
              MacEepSettings564.inferKind(item: item("07", name: "X", flags: 7)) == nil)
        check("kind-cached-same-asset",
              MacEepSettings564.inferKind(item: sky, cachedKind: .water,
                                           cachedAssetID: sky.assetID) == .water)
        check("kind-cached-other-asset-ignored",
              MacEepSettings564.inferKind(item: sky, cachedKind: .water,
                                           cachedAssetID: uuid("bb")) == .sky)

        // Active marking rejects zero asset ids.
        check("active-match",
              MacEepSettings564.isActive(item: sky, activeAssetID: sky.assetID,
                                         fixedAssetID: nil))
        let zeroItem = MacEepSettingsItem564(
            itemID: uuid("08"), resolvedItemID: uuid("08"), name: "Zero",
            itemDescription: "", resolvedName: "Zero", resolvedDescription: "",
            effectiveAssetType: 56, isLink: false, inTrash: false, flags: 0,
            assetID: MacEepSettings564.zeroUUID)
        check("active-zero-never",
              !MacEepSettings564.isActive(item: zeroItem,
                                          activeAssetID: MacEepSettings564.zeroUUID,
                                          fixedAssetID: nil))

        // Fetch plan validation.
        let cap = "https://sim.example/asset?cap=1"
        if case .success(let plan) = MacEepSettings564.fetchPlan(
            assetID: sky.assetID, capability: cap) {
            check("fetch-url", plan.url.contains("settings_id=") && plan.url.contains("cap=1"))
            check("fetch-accept", plan.acceptHeader == "application/llsd+xml")
            check("fetch-defaults", plan.maxConcurrent == 4
                  && plan.cacheBudgetBytes == 2 * 1024 * 1024
                  && plan.timeoutSeconds == 30)
        } else { failures.append("fetch-plan-success") }
        check("fetch-zero",
              MacEepSettings564.fetchPlan(assetID: MacEepSettings564.zeroUUID,
                                          capability: cap) == .failure(.zeroAssetID))
        check("fetch-missing-cap",
              MacEepSettings564.fetchPlan(assetID: sky.assetID, capability: "  ")
                == .failure(.capabilityMissing))
        check("fetch-bad-scheme",
              MacEepSettings564.fetchPlan(assetID: sky.assetID,
                                          capability: "file:///etc/passwd")
                == .failure(.capabilityMalformed))
        check("fetch-duplicate-param",
              MacEepSettings564.fetchPlan(
                assetID: sky.assetID,
                capability: "https://sim.example/a?settings_id=x")
                == .failure(.capabilityAlreadyHasSettingsID))
        check("fetch-concurrency",
              MacEepSettings564.fetchPlan(assetID: sky.assetID, capability: cap,
                                          maxConcurrent: 0)
                == .failure(.concurrencyOutOfRange))
        check("fetch-budget",
              MacEepSettings564.fetchPlan(assetID: sky.assetID, capability: cap,
                                          cacheBudgetBytes: 0)
                == .failure(.budgetOutOfRange))

        // Cache estimate counts tracks and name, saturates.
        check("estimate-sky",
              MacEepSettings564.estimatedCacheBytes(kind: .sky, name: "abc") == 2_051)
        check("estimate-day-tracks",
              MacEepSettings564.estimatedCacheBytes(
                kind: .dayCycle, name: "", frameCount: 4, trackEntryCount: 10)
                == 1_024 + 4 * 2_048 + 10 * 256)
        check("estimate-saturates",
              MacEepSettings564.estimatedCacheBytes(
                kind: .dayCycle, name: "", frameCount: Int.max,
                trackEntryCount: Int.max) > 0)

        // Parser validation.
        if case .success(let header) = MacEepSettings564.validateParsed(parseInput()) {
            check("parse-sky", header.kind == .sky && header.name == "Alpine")
            check("parse-defaults", header.dayLength == 14_400
                  && header.dayOffset == 57_600.truncatingRemainder(dividingBy: 14_400))
        } else { failures.append("parse-sky-success") }
        check("parse-empty",
              MacEepSettings564.validateParsed(parseInput(bytes: 0)) == .failure(.emptyPayload))
        check("parse-too-large",
              MacEepSettings564.validateParsed(
                parseInput(bytes: MacEepSettings564.maxPayloadBytes + 1))
                == .failure(.payloadTooLarge))
        check("parse-not-xml",
              MacEepSettings564.validateParsed(parseInput(angle: false)) == .failure(.notXML))
        check("parse-no-params",
              MacEepSettings564.validateParsed(parseInput(params: 0)) == .failure(.noParameters))
        check("parse-envelope-conflict",
              MacEepSettings564.validateParsed(
                parseInput(type: "sky", envelope: true, frames: true))
                == .failure(.envelopeTypeConflict))
        if case .success(let header) = MacEepSettings564.validateParsed(
            parseInput(type: nil, frames: true, skyKeys: false, name: "  ",
                       dayLength: 7_200, dayOffset: -3_600)) {
            check("parse-infer-day-frames-only", header.kind == .dayCycle)
            check("parse-default-name", header.name == "Linkpoint Day Cycle")
            check("parse-offset-normalised", header.dayOffset == 3_600)
        } else { failures.append("parse-day-success") }
        check("parse-bad-day-length",
              MacEepSettings564.validateParsed(parseInput(dayLength: -1))
                == .failure(.invalidDayLength))
        check("parse-frameless-day",
              MacEepSettings564.validateParsed(
                parseInput(type: "day_cycle", skyKeys: false))
                == .failure(.noFramesOrTracks))
        check("parse-unknown-type",
              MacEepSettings564.validateParsed(parseInput(type: "aurora"))
                == .failure(.unrecognisedKind))

        // Apply plans.
        func plan(_ action: MacEepAction564, _ it: MacEepSettingsItem564?,
                  kind: MacEepSettingsKind564? = .sky, connected: Bool = true,
                  rlva: Bool = true, parcel: Int? = 42,
                  permission: Bool = true, confirmed: Bool = true,
                  loading: Bool = false)
            -> Result<MacEepApplyPlan564, MacEepApplyRejection564> {
            MacEepSettings564.applyPlan(
                action: action, item: it, kind: kind, connected: connected,
                rlvaCanSetEnvironment: rlva, parcelLocalID: parcel,
                hasGridPermission: permission, confirmed: confirmed,
                alreadyLoading: loading)
        }
        if case .success(let p) = plan(.applyLocally, sky, kind: .sky) {
            check("apply-sky-preserves-water", p.preservesCurrentWater && !p.preservesCurrentSky)
            check("apply-revalidates", p.revalidateAfterFetch)
        } else { failures.append("apply-local-success") }
        if case .success(let p) = plan(.applyLocally, cycle, kind: .dayCycle) {
            check("apply-day-installs", p.installsLocalDayCycle)
        } else { failures.append("apply-day-success") }
        check("apply-zero-asset",
              plan(.applyLocally, zeroItem) == .failure(.zeroAssetID))
        check("apply-rlva-locked",
              plan(.applyLocally, sky, rlva: false) == .failure(.environmentLockedByRlva))
        check("use-shared-locked-mutates-nothing",
              plan(.useShared, nil, rlva: false) == .failure(.environmentLockedByRlva))
        if case .success(let p) = plan(.useShared, nil) {
            check("use-shared-clears", p.clearsLocalOverride)
        } else { failures.append("use-shared-success") }
        check("parcel-needs-confirmation",
              plan(.applyToParcel, sky, confirmed: false) == .failure(.confirmationRequired))
        check("parcel-needs-permission",
              plan(.applyToParcel, sky, permission: false) == .failure(.noGridPermission))
        check("parcel-needs-parcel",
              plan(.applyToParcel, sky, parcel: nil) == .failure(.missingParcel))
        check("region-needs-connection",
              plan(.applyToRegion, sky, connected: false) == .failure(.notConnected))
        check("editor-validates-item",
              plan(.openInEditor, landmark) == .failure(.notSettingsItem))
        check("loading-guard",
              plan(.applyLocally, sky, loading: true) == .failure(.alreadyLoading))

        // Picker window state: filter + row enablement, per window.
        var window = MacEepPickerWindowState564()
        window.filter = .dayCycle
        let collected = MacEepSettings564.collectSettingsItems(all)
        check("picker-filter",
              window.visibleItems(from: collected) {
                  MacEepSettings564.inferKind(item: $0)
              }.map(\.name) == ["Full Day Cycle"])
        check("picker-rows-enabled", window.rowsEnabled(rlvaCanSetEnvironment: true))
        window.loadingItemID = sky.itemID
        check("picker-rows-loading", !window.rowsEnabled(rlvaCanSetEnvironment: true))
        check("picker-rows-rlva",
              !MacEepPickerWindowState564().rowsEnabled(rlvaCanSetEnvironment: false))

        return failures
    }
}
