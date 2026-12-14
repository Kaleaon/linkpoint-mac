// Linkpoint for macOS — unified EEP Settings fetcher, inventory
// actions, and My Environments picker (mirror cycle 564).
//
// Translation of Android PR #538 "Add unified EEP Settings fetcher,
// inventory actions, and My Environments picker" (merge 8e18e321,
// 26 files +1987/-23) into macOS parameters: mouse + keyboard,
// multi-window resizable desktop UI (the picker is a resizable
// panel/window with a sidebar filter and a keyboard-navigable list,
// reachable from the Environment menu and toolbar — never a phone
// bottom sheet), menu bar, macOS sandbox file conventions (disk
// cache under Application Support). Never iOS touch/single-window/
// safe-area parameters, never Android shell code.
//
// Contract mirrored at policy level:
//  * Settings assets are AssetType 56; the fetcher downloads them
//    from the region ViewerAsset capability as
//    `?settings_id=<uuid>` with `Accept: application/llsd+xml`,
//    30 s timeout, at most 4 concurrent, RAM + optional disk cache
//    budgeted at 2 MiB, key prefix "settings", with a monotonic
//    completion revision for UI observers, peek/failure/trim/clear.
//  * Parsed settings are typed Sky / Water / Day Cycle. The parser
//    unwraps the ExtEnvironment envelope (environment -> day_cycle),
//    infers kind from known keys when `type` is absent, defaults
//    dayLength 14400 / dayOffset 57600, and rejects empty, non-XML,
//    non-map, empty-map, parameter-less sky/water, and frameless
//    day-cycle payloads.
//  * Inventory gains a Settings filter (chip + asset filter, link
//    items unwrapped to their effective type), collect-settings
//    (trash excluded by default, name/description search over link
//    and resolved item, name-sorted), and kind inference: cached
//    parsed kind first, else II_FLAGS_SUBTYPE_MASK 0xFF
//    (0 Sky, 1 Water, 2 Day Cycle).
//  * Inventory actions for a Settings item: Apply Locally, Apply
//    to Parcel (confirmation first), Open in EEP Editor, Use
//    Shared Environment. The picker (Phototools / Quick Prefs /
//    EEP Editor entry points on Android; Environment menu, toolbar,
//    and EEP editor window on macOS) offers All/Sky/Water/Day
//    Cycle filters, search, active-item marking, loading and error
//    states, an empty state, RLVa lockout, and Use Shared.
//  * Apply locally preserves the counterpart: a Sky keeps the
//    current Water, a Water keeps the current Sky, a Day Cycle
//    installs a local animated environment carrying the asset id.
//    Apply to grid pushes via ExtEnvironment to parcel or region,
//    carrying dayLength/dayOffset for day cycles. RLVa environment
//    lock is checked before AND after the fetch. Session teardown
//    and memory trim clear/trim the fetcher cache.
//
// Origin defects NOT copied (validated here instead):
//  1. Unknown subtype flags (3...255) silently became Sky. Here
//     they yield no kind; the row shows as unclassified and is
//     excluded from kind filters rather than mislabelled.
//  2. Cached-kind inference did not check the cached asset's
//     identity. Here a cached kind counts only when its asset id
//     equals the item's (non-zero) asset id.
//  3. Zero UUIDs slipped through: the picker checked only for a
//     missing asset id and the session apply path never rejected
//     the zero UUID. Here zero is rejected at every entry point.
//  4. Use Shared cleared the fixed environment before checking
//     the RLVa lock (only the preset reset was conditional). Here
//     a locked Use Shared mutates nothing.
//  5. Apply-to-grid had no RLVa/permission gate and did not
//     re-check connection after the fetch. Here parcel/region
//     apply requires explicit permission + confirmation and the
//     plan mandates revalidation after the fetch.
//  6. Parser leniencies: untrimmed names, any finite dayOffset
//     (negative/huge), silent fallback for an invalid dayLength,
//     envelope silently overriding a conflicting top-level type,
//     kind inference demanding frames AND tracks while the day
//     cycle parser accepts either, sky/water with only type+name
//     passing as parameterised, and no payload size cap. Here:
//     names trimmed/capped, offset normalised into [0, dayLength),
//     present-but-invalid dayLength rejected, envelope/type
//     conflict rejected, inference accepts frames or tracks,
//     parameters beyond type/name required, payload capped.
//  7. Cache size estimate ignored track entries and name length,
//     under-counting large day cycles against the 2 MiB budget.
//     Here tracks and name bytes count, with saturating math.
//  8. Fetcher parameters (concurrency, budget, capability URL)
//     were unvalidated. Here they are range/URL-checked, and a
//     capability already carrying settings_id is refused.
//  9. Picker sort had no tie-break and duplicate item ids could
//     repeat; raw exception messages were shown to the user.
//     Here sorting tie-breaks deterministically, exact duplicate
//     ids collapse, and errors map to localisation keys only.
// 10. Open-in-editor silently did nothing under RLVa lock and
//     never validated the item. Here every rejection is explicit.
//
// UNVERIFIED-ON-APPLE (G-564-mac-1 live wiring, G-564-mac-2
// Xcode/Appetize). Policy + vectors only; no live call sites yet.

import Foundation

// MARK: - Kinds and items

public enum MacEepSettingsKind564: String, CaseIterable, Equatable {
    case sky
    case water
    case dayCycle

    /// II_FLAGS_SUBTYPE_MASK (0xFF) value, or nil when unknown.
    public init?(subtypeFlags flags: Int) {
        switch flags & 0xFF {
        case 0: self = .sky
        case 1: self = .water
        case 2: self = .dayCycle
        default: return nil
        }
    }

    public var defaultName: String {
        switch self {
        case .sky: return "Linkpoint Sky"
        case .water: return "Linkpoint Water"
        case .dayCycle: return "Linkpoint Day Cycle"
        }
    }

    public var localisationKey: String {
        switch self {
        case .sky: return "my_environments_kind_sky"
        case .water: return "my_environments_kind_water"
        case .dayCycle: return "my_environments_kind_day_cycle"
        }
    }
}

/// One inventory row as the picker/collector sees it. `effectiveAssetType`
/// is already link-unwrapped by the base inventory model; `isLink`
/// records that this row is an AT_LINK to `resolvedItemID`.
public struct MacEepSettingsItem564: Equatable {
    public var itemID: UUID
    public var resolvedItemID: UUID
    public var name: String
    public var itemDescription: String
    public var resolvedName: String
    public var resolvedDescription: String
    public var effectiveAssetType: Int
    public var isLink: Bool
    public var inTrash: Bool
    public var flags: Int
    public var assetID: UUID?

    public init(itemID: UUID, resolvedItemID: UUID, name: String,
                itemDescription: String, resolvedName: String,
                resolvedDescription: String, effectiveAssetType: Int,
                isLink: Bool, inTrash: Bool, flags: Int, assetID: UUID?) {
        self.itemID = itemID
        self.resolvedItemID = resolvedItemID
        self.name = name
        self.itemDescription = itemDescription
        self.resolvedName = resolvedName
        self.resolvedDescription = resolvedDescription
        self.effectiveAssetType = effectiveAssetType
        self.isLink = isLink
        self.inTrash = inTrash
        self.flags = flags
        self.assetID = assetID
    }
}

public enum MacEepSettings564 {
    public static let assetTypeSettings = 56
    public static let zeroUUID = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    public static func isUsableAssetID(_ id: UUID?) -> Bool {
        guard let id else { return false }
        return id != zeroUUID
    }

    // MARK: Collect + search (picker source list)

    /// Settings items only (effective type 56, links unwrapped),
    /// trash excluded unless asked, optional case-insensitive
    /// search over link and resolved name/description, exact
    /// duplicate item ids collapsed, sorted by name with a
    /// deterministic tie-break.
    public static func collectSettingsItems(
        _ items: [MacEepSettingsItem564],
        query: String = "",
        excludeTrash: Bool = true
    ) -> [MacEepSettingsItem564] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var seen = Set<UUID>()
        var out: [MacEepSettingsItem564] = []
        for item in items {
            guard item.effectiveAssetType == assetTypeSettings else { continue }
            if excludeTrash && item.inTrash { continue }
            guard seen.insert(item.itemID).inserted else { continue }
            if !needle.isEmpty {
                let fields = [item.name, item.resolvedName,
                              item.itemDescription, item.resolvedDescription]
                guard fields.contains(where: { $0.lowercased().contains(needle) }) else { continue }
            }
            out.append(item)
        }
        return out.sorted {
            let a = $0.name.lowercased(), b = $1.name.lowercased()
            if a != b { return a < b }
            let ra = $0.resolvedName.lowercased(), rb = $1.resolvedName.lowercased()
            if ra != rb { return ra < rb }
            return $0.itemID.uuidString < $1.itemID.uuidString
        }
    }

    /// Cached parsed kind wins only for the same asset; otherwise
    /// the subtype flags decide; unknown subtype -> nil.
    public static func inferKind(
        item: MacEepSettingsItem564,
        cachedKind: MacEepSettingsKind564? = nil,
        cachedAssetID: UUID? = nil
    ) -> MacEepSettingsKind564? {
        if let cachedKind, isUsableAssetID(item.assetID), cachedAssetID == item.assetID {
            return cachedKind
        }
        return MacEepSettingsKind564(subtypeFlags: item.flags)
    }

    /// Active marking: the row's asset is the applied/fixed asset.
    public static func isActive(item: MacEepSettingsItem564,
                                activeAssetID: UUID?,
                                fixedAssetID: UUID?) -> Bool {
        guard isUsableAssetID(item.assetID) else { return false }
        return item.assetID == activeAssetID || item.assetID == fixedAssetID
    }
}

// MARK: - Fetcher plan

public enum MacEepFetchRejection564: Equatable {
    case missingAssetID
    case zeroAssetID
    case capabilityMissing
    case capabilityMalformed
    case capabilityAlreadyHasSettingsID
    case concurrencyOutOfRange
    case budgetOutOfRange
}

public struct MacEepFetchPlan564: Equatable {
    public var url: String
    public var acceptHeader: String
    public var timeoutSeconds: Double
    public var maxConcurrent: Int
    public var cacheBudgetBytes: Int
    public var cacheKey: String
    /// macOS sandbox: disk cache lives under Application Support,
    /// never a user-visible folder.
    public var diskCacheSubdirectory: String
}

public extension MacEepSettings564 {
    static let defaultMaxConcurrent = 4
    static let maxConcurrentLimit = 16
    static let defaultCacheBudgetBytes = 2 * 1024 * 1024
    static let fetchTimeoutSeconds = 30.0

    static func fetchPlan(assetID: UUID?,
                          capability: String?,
                          maxConcurrent: Int = defaultMaxConcurrent,
                          cacheBudgetBytes: Int = defaultCacheBudgetBytes)
        -> Result<MacEepFetchPlan564, MacEepFetchRejection564> {
        guard let assetID else { return .failure(.missingAssetID) }
        guard assetID != zeroUUID else { return .failure(.zeroAssetID) }
        guard (1...maxConcurrentLimit).contains(maxConcurrent) else {
            return .failure(.concurrencyOutOfRange)
        }
        guard cacheBudgetBytes > 0 else { return .failure(.budgetOutOfRange) }
        guard let capability,
              !capability.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .failure(.capabilityMissing)
        }
        guard var components = URLComponents(string: capability),
              let scheme = components.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = components.host, !host.isEmpty,
              components.fragment == nil else {
            return .failure(.capabilityMalformed)
        }
        let existing = components.queryItems ?? []
        guard !existing.contains(where: { $0.name == "settings_id" }) else {
            return .failure(.capabilityAlreadyHasSettingsID)
        }
        components.queryItems = existing + [
            URLQueryItem(name: "settings_id", value: assetID.uuidString.lowercased())
        ]
        guard let url = components.string else { return .failure(.capabilityMalformed) }
        return .success(MacEepFetchPlan564(
            url: url,
            acceptHeader: "application/llsd+xml",
            timeoutSeconds: fetchTimeoutSeconds,
            maxConcurrent: maxConcurrent,
            cacheBudgetBytes: cacheBudgetBytes,
            cacheKey: "settings/" + assetID.uuidString.lowercased(),
            diskCacheSubdirectory: "Linkpoint/SettingsAssetCache"))
    }

    /// Cache accounting: base per kind plus name bytes; day cycles
    /// count frames and track entries. Saturating, never negative.
    static func estimatedCacheBytes(kind: MacEepSettingsKind564,
                                    name: String,
                                    frameCount: Int = 0,
                                    trackEntryCount: Int = 0) -> Int {
        func capped(_ value: Int, _ cap: Int) -> Int { min(max(value, 0), cap) }
        let nameBytes = capped(name.utf8.count, 65_536)
        switch kind {
        case .sky:
            return 2_048 + nameBytes
        case .water:
            return 1_024 + nameBytes
        case .dayCycle:
            let frames = capped(frameCount, 10_000)
            let tracks = capped(trackEntryCount, 100_000)
            return 1_024 + max(frames, 1) * 2_048 + tracks * 256 + nameBytes
        }
    }
}

// MARK: - Parser validation plan

public enum MacEepParseRejection564: Equatable {
    case emptyPayload
    case payloadTooLarge
    case notXML
    case rootNotMap
    case emptyMap
    case unrecognisedKind
    case envelopeTypeConflict
    case noParameters
    case noFramesOrTracks
    case invalidDayLength
    case invalidDayOffset
}

public struct MacEepParsedHeader564: Equatable {
    public var kind: MacEepSettingsKind564
    public var name: String
    public var dayLength: Double
    public var dayOffset: Double
}

/// The header facts the base LLSD parser reports; this policy
/// decides acceptance and normalisation so every shell agrees.
public struct MacEepParseInput564 {
    public var payloadByteCount: Int
    public var trimmedStartsWithAngleBracket: Bool
    public var rootIsMap: Bool
    public var rootKeyCount: Int
    public var declaredType: String?
    public var hasEnvelopeDayCycle: Bool
    public var hasFrames: Bool
    public var hasTrackEntries: Bool
    public var hasWaterKeys: Bool
    public var hasSkyKeys: Bool
    public var parameterCountBeyondTypeAndName: Int
    public var rawName: String?
    public var dayLength: Double?
    public var dayOffset: Double?

    public init(payloadByteCount: Int, trimmedStartsWithAngleBracket: Bool,
                rootIsMap: Bool, rootKeyCount: Int, declaredType: String?,
                hasEnvelopeDayCycle: Bool, hasFrames: Bool,
                hasTrackEntries: Bool, hasWaterKeys: Bool, hasSkyKeys: Bool,
                parameterCountBeyondTypeAndName: Int, rawName: String?,
                dayLength: Double?, dayOffset: Double?) {
        self.payloadByteCount = payloadByteCount
        self.trimmedStartsWithAngleBracket = trimmedStartsWithAngleBracket
        self.rootIsMap = rootIsMap
        self.rootKeyCount = rootKeyCount
        self.declaredType = declaredType
        self.hasEnvelopeDayCycle = hasEnvelopeDayCycle
        self.hasFrames = hasFrames
        self.hasTrackEntries = hasTrackEntries
        self.hasWaterKeys = hasWaterKeys
        self.hasSkyKeys = hasSkyKeys
        self.parameterCountBeyondTypeAndName = parameterCountBeyondTypeAndName
        self.rawName = rawName
        self.dayLength = dayLength
        self.dayOffset = dayOffset
    }
}

public extension MacEepSettings564 {
    static let maxPayloadBytes = 4 * 1024 * 1024
    static let defaultDayLength = 14_400.0
    static let defaultDayOffset = 57_600.0
    static let maxNameLength = 255

    static func validateParsed(_ input: MacEepParseInput564)
        -> Result<MacEepParsedHeader564, MacEepParseRejection564> {
        guard input.payloadByteCount > 0 else { return .failure(.emptyPayload) }
        guard input.payloadByteCount <= maxPayloadBytes else { return .failure(.payloadTooLarge) }
        guard input.trimmedStartsWithAngleBracket else { return .failure(.notXML) }
        guard input.rootIsMap else { return .failure(.rootNotMap) }
        guard input.rootKeyCount > 0 else { return .failure(.emptyMap) }

        let declared = input.declaredType?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let declaredKind: MacEepSettingsKind564?
        switch declared {
        case nil, "": declaredKind = nil
        case "sky": declaredKind = .sky
        case "water": declaredKind = .water
        case "daycycle", "day_cycle": declaredKind = .dayCycle
        default: return .failure(.unrecognisedKind)
        }

        let kind: MacEepSettingsKind564
        if input.hasEnvelopeDayCycle {
            if let declaredKind, declaredKind != .dayCycle {
                return .failure(.envelopeTypeConflict)
            }
            kind = .dayCycle
        } else if let declaredKind {
            kind = declaredKind
        } else if input.hasFrames || input.hasTrackEntries {
            kind = .dayCycle
        } else if input.hasWaterKeys {
            kind = .water
        } else if input.hasSkyKeys {
            kind = .sky
        } else {
            return .failure(.unrecognisedKind)
        }

        switch kind {
        case .sky, .water:
            guard input.parameterCountBeyondTypeAndName > 0 else {
                return .failure(.noParameters)
            }
        case .dayCycle:
            guard input.hasFrames || input.hasTrackEntries else {
                return .failure(.noFramesOrTracks)
            }
        }

        let dayLength: Double
        if let raw = input.dayLength {
            guard raw.isFinite, raw > 0 else { return .failure(.invalidDayLength) }
            dayLength = raw
        } else {
            dayLength = defaultDayLength
        }
        let rawOffset: Double
        if let raw = input.dayOffset {
            guard raw.isFinite else { return .failure(.invalidDayOffset) }
            rawOffset = raw
        } else {
            rawOffset = defaultDayOffset
        }
        var offset = rawOffset.truncatingRemainder(dividingBy: dayLength)
        if offset < 0 { offset += dayLength }

        let trimmedName = input.rawName?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let name = trimmedName.isEmpty
            ? kind.defaultName
            : String(trimmedName.prefix(maxNameLength))

        return .success(MacEepParsedHeader564(
            kind: kind, name: name, dayLength: dayLength, dayOffset: offset))
    }
}

// MARK: - Apply / inventory-action plan

public enum MacEepAction564: String, CaseIterable, Equatable {
    case applyLocally
    case applyToParcel
    case applyToRegion
    case openInEditor
    case useShared

    public var localisationKey: String {
        switch self {
        case .applyLocally: return "inventory_settings_apply_local"
        case .applyToParcel: return "inventory_settings_apply_parcel"
        case .applyToRegion: return "inventory_settings_apply_region"
        case .openInEditor: return "inventory_settings_open_eep"
        case .useShared: return "inventory_settings_use_shared"
        }
    }

    /// Grid-facing actions confirm first (parcel in the origin;
    /// region likewise here).
    public var requiresConfirmation: Bool {
        self == .applyToParcel || self == .applyToRegion
    }
}

public enum MacEepApplyRejection564: Equatable {
    case notSettingsItem
    case missingAssetID
    case zeroAssetID
    case notConnected
    case environmentLockedByRlva
    case missingParcel
    case noGridPermission
    case confirmationRequired
    case alreadyLoading
}

public struct MacEepApplyPlan564: Equatable {
    public var action: MacEepAction564
    /// Sky keeps current Water, Water keeps current Sky, Day Cycle
    /// replaces both with a local animated environment.
    public var preservesCurrentSky: Bool
    public var preservesCurrentWater: Bool
    public var installsLocalDayCycle: Bool
    /// Connection, RLVa lock, and grid permission are re-checked
    /// after the fetch completes, before any mutation.
    public var revalidateAfterFetch: Bool
    public var clearsLocalOverride: Bool
}

public extension MacEepSettings564 {
    static func applyPlan(action: MacEepAction564,
                          item: MacEepSettingsItem564?,
                          kind: MacEepSettingsKind564?,
                          connected: Bool,
                          rlvaCanSetEnvironment: Bool,
                          parcelLocalID: Int?,
                          hasGridPermission: Bool,
                          confirmed: Bool,
                          alreadyLoading: Bool)
        -> Result<MacEepApplyPlan564, MacEepApplyRejection564> {
        if alreadyLoading { return .failure(.alreadyLoading) }
        if action == .useShared {
            // Lock checked before any mutation (origin cleared first).
            guard rlvaCanSetEnvironment else { return .failure(.environmentLockedByRlva) }
            return .success(MacEepApplyPlan564(
                action: action, preservesCurrentSky: false,
                preservesCurrentWater: false, installsLocalDayCycle: false,
                revalidateAfterFetch: false, clearsLocalOverride: true))
        }
        guard let item, item.effectiveAssetType == assetTypeSettings else {
            return .failure(.notSettingsItem)
        }
        guard let assetID = item.assetID else { return .failure(.missingAssetID) }
        guard assetID != zeroUUID else { return .failure(.zeroAssetID) }
        guard rlvaCanSetEnvironment else { return .failure(.environmentLockedByRlva) }
        switch action {
        case .applyLocally, .openInEditor:
            break
        case .applyToParcel:
            guard connected else { return .failure(.notConnected) }
            guard let parcelLocalID, parcelLocalID > 0 else { return .failure(.missingParcel) }
            guard hasGridPermission else { return .failure(.noGridPermission) }
            guard confirmed else { return .failure(.confirmationRequired) }
        case .applyToRegion:
            guard connected else { return .failure(.notConnected) }
            guard hasGridPermission else { return .failure(.noGridPermission) }
            guard confirmed else { return .failure(.confirmationRequired) }
        case .useShared:
            break // handled above
        }
        return .success(MacEepApplyPlan564(
            action: action,
            preservesCurrentSky: kind == .water,
            preservesCurrentWater: kind == .sky,
            installsLocalDayCycle: kind == .dayCycle && action == .applyLocally,
            revalidateAfterFetch: action != .openInEditor,
            clearsLocalOverride: false))
    }

    /// User-facing errors are localisation keys, never raw
    /// exception or server text.
    static func errorLocalisationKey(for rejection: MacEepApplyRejection564) -> String {
        switch rejection {
        case .notSettingsItem: return "my_environments_error_not_settings"
        case .missingAssetID, .zeroAssetID: return "my_environments_missing_asset_id"
        case .notConnected: return "my_environments_error_not_connected"
        case .environmentLockedByRlva: return "world_phototools_sky_env_locked_rlva"
        case .missingParcel: return "my_environments_error_no_parcel"
        case .noGridPermission: return "my_environments_error_no_permission"
        case .confirmationRequired: return "inventory_settings_confirm_parcel_title"
        case .alreadyLoading: return "my_environments_loading"
        }
    }
}

// MARK: - Picker presentation (macOS parameters)

public enum MacEepPickerFilter564: String, CaseIterable, Equatable {
    case all
    case sky
    case water
    case dayCycle

    public var kind: MacEepSettingsKind564? {
        switch self {
        case .all: return nil
        case .sky: return .sky
        case .water: return .water
        case .dayCycle: return .dayCycle
        }
    }

    public var localisationKey: String {
        switch self {
        case .all: return "my_environments_filter_all"
        case .sky: return "my_environments_filter_sky"
        case .water: return "my_environments_filter_water"
        case .dayCycle: return "my_environments_filter_day_cycle"
        }
    }
}

/// Per-window picker state: two world windows may hold independent
/// search/filter/loading state while sharing the one fetcher cache.
public struct MacEepPickerWindowState564: Equatable {
    public var query: String = ""
    public var filter: MacEepPickerFilter564 = .all
    public var loadingItemID: UUID?
    public var errorLocalisationKey: String?
    public var showUseShared: Bool = true

    public init() {}

    public func visibleItems(
        from collected: [MacEepSettingsItem564],
        kindFor: (MacEepSettingsItem564) -> MacEepSettingsKind564?
    ) -> [MacEepSettingsItem564] {
        guard let wanted = filter.kind else { return collected }
        return collected.filter { kindFor($0) == wanted }
    }

    /// Rows are disabled while this window loads or RLVa locks the
    /// environment; keyboard Return applies the selected row.
    public func rowsEnabled(rlvaCanSetEnvironment: Bool) -> Bool {
        loadingItemID == nil && rlvaCanSetEnvironment
    }
}

public enum MacEepPickerSurface564 {
    /// macOS entry points and chrome, recorded so live wiring
    /// cannot drift into phone parameters.
    public static let entryPoints = [
        "menu:Environment>My Environments…",
        "toolbar:environment",
        "window:eep-editor",
        "context-menu:inventory-settings-item",
    ]
    public static let chrome = [
        "resizable-panel", "sidebar-filter", "search-field",
        "keyboard-navigable-list", "context-menu-actions",
        "active-row-checkmark", "empty-state", "loading-row",
        "error-banner-localised",
    ]
    public static let inventoryFilterChipAssetType = MacEepSettings564.assetTypeSettings
    public static let inventoryFilterLocalisationKey = "inventory_filter_settings"
}
