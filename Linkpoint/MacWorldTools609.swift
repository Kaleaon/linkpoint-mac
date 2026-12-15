import Foundation

// Mirror cycle 609 (macOS): Apple PR #167 capability-gated
// world tools, owed on macOS (iOS origin merge 4a244ab3,
// head ff8fbdc3, base 14d840cc, 19f +3107/-124; Linux
// c607 92606321, Windows c608 local f523b5eb, Android
// spec-only). Twelve runtime base capabilities gate
// slice 1 (objects / area search / inventory commerce),
// slice 2 (parcel admin), slice 3 (mute list / asset
// blacklist). Prior macOS work credited, not re-landed:
// MacParcelAdminGate491 (parcel authorization + return
// confirmation), MacAssetBlacklistPolicy529 (blacklist
// store policy).
//
// macOS translation, never an iOS copy: mouse+keyboard,
// menu bar, multi-window resizable desktop, macOS
// sandbox/entitlements. Tools live in auxiliary windows
// (Objects, Area Search, Land, Mute List) that stay open
// beside the world window; each window holds its own
// capability snapshot tagged with the session generation
// that probed it, and only the key window's snapshot
// drives the app-global menu bar. Menu items for absent
// capabilities are present-but-disabled (macOS menu
// convention, c491), never hidden and never enabled
// into a fake success. Destructive verbs confirm in a
// window-attached sheet whose destructive button is
// never the default (Return cannot confirm; Escape
// cancels, c490/c491). Blacklist/mute persistence writes
// only inside the app container (sandbox), per account;
// no user-selected-file entitlement is requested for it.
//
// Defects in #167, NOT copied: any-of selector probing
// crediting a readable property ("objectProperties")
// as a verb; localAssetDerender hardcoded true;
// isForSale = saleType > 0 so invalid 4+ reads for-sale
// while its label says Not for Sale; reverse-substring
// area-kind matching ("a" matches every avatar); mute
// dedup ignoring flags. Policy only; no live wiring is
// faked. UNVERIFIED-ON-APPLE (no Xcode here).

enum MacWorldTools609 {
    static let originFiles = 19
    static let originAdditions = 3107
    static let originDeletions = 124
    static let muteMaxNameLength = 160

    // MARK: Capabilities (12 runtime base caps)

    enum Capability: String, CaseIterable {
        case objectProperties, taskInventory, buyObject
        case deleteObject, notecardWrite, groupPowers
        case parcelAdminMeta, updateParcelProperties
        case updateParcelAccessList, returnParcelObjects
        case muteListSync, localAssetDerender

        var isDestructive: Bool {
            self == .deleteObject || self == .returnParcelObjects
        }
    }

    struct Capabilities: Equatable {
        var live: Set<Capability> = []
        func has(_ cap: Capability) -> Bool { live.contains(cap) }
        var count: Int { live.count }
        static let none = Capabilities()
        static let allLive = Capabilities(
            live: Set(Capability.allCases))
        // Slice 1 unpack needs both halves, never either.
        var supportsSlice1Unpack: Bool {
            has(.taskInventory) && has(.deleteObject)
        }
        var supportsSlice2AnyParcelMutation: Bool {
            has(.updateParcelProperties)
                || has(.updateParcelAccessList)
                || has(.returnParcelObjects)
        }
    }

    // MARK: Probing (exact verb only)

    enum ProbeHit { case absent, propertyOnly, exactVerb }

    // A property-only hit never enables a verb (the #167
    // any-of defect); only the exact versioned verb does.
    static func verbEnabled(_ hit: ProbeHit) -> Bool {
        hit == .exactVerb
    }

    // Derender is never hardcoded: the local store must
    // actually be present in the app container.
    static func derenderEnabled(storePresentInContainer: Bool)
        -> Bool { storePresentInContainer }

    // A probe from a stale session generation (window
    // reopened after relogin) is ignored, not applied.
    static func probeAccepted(probeGeneration: Int,
                              sessionGeneration: Int) -> Bool {
        sessionGeneration > 0
            && probeGeneration == sessionGeneration
    }

    // MARK: Panel / menu state

    enum PanelState: Equatable {
        case ready
        case readOnly(reason: String)
        case pending(reason: String)
    }

    // Absent cap = honest read-only panel naming the
    // missing capability; probing not finished = pending.
    // Neither state ever reports a fake success.
    static func panelState(capability: Capability,
                           caps: Capabilities,
                           probeFinished: Bool) -> PanelState {
        if caps.has(capability) { return .ready }
        if !probeFinished {
            return .pending(
                reason: "Probing base for \(capability.rawValue)")
        }
        return .readOnly(
            reason: "Base capability \(capability.rawValue) "
                + "unavailable")
    }

    // Menu bar follows the key window only; a non-key
    // auxiliary window's snapshot never enables items.
    static func menuItemEnabled(capability: Capability,
                                keyWindowCaps: Capabilities?,
                                isKeyWindow: Bool) -> Bool {
        guard isKeyWindow, let caps = keyWindowCaps else {
            return false
        }
        return caps.has(capability)
    }

    // MARK: Destructive confirmation

    struct ConfirmationPolicy: Equatable {
        var sheetAttachedToWindow = true
        var destructiveIsDefaultAction = false
        var escapeCancels = true
        var returnConfirms = false
    }

    static let confirmationPolicy = ConfirmationPolicy()

    static func destructiveAllowed(capability: Capability,
                                   caps: Capabilities,
                                   confirmedInSheet: Bool) -> Bool {
        capability.isDestructive
            && caps.has(capability) && confirmedInSheet
    }

    // MARK: Unpack safety

    enum UnpackOutcome { case unconfirmed, deletedTempBox }

    // Temp rezzed box deleted ONLY on copy confirmation
    // != 0; 0 keeps the box and surfaces .unconfirmed.
    static func unpackOutcome(copyConfirmation: Int64)
        -> UnpackOutcome {
        copyConfirmation != 0 ? .deletedTempBox : .unconfirmed
    }

    // MARK: Sale type (invalid is never for-sale)

    static func isForSale(saleType: Int) -> Bool {
        (1...3).contains(saleType)
    }

    static func saleTypeLabel(_ saleType: Int) -> String {
        switch saleType {
        case 1: return "Original"
        case 2: return "Copy"
        case 3: return "Contents"
        default: return "Not for Sale"
        }
    }

    // MARK: Area search

    enum AreaKind { case all, objects, avatars, animesh }

    struct AreaEntry {
        var localId: Int64 = 0
        var fullId = "", name = ""
        var creatorName = "", creatorId = ""
        var ownerName = "", ownerId = ""
        var isAvatar = false, isAnimeshRoot = false
        var saleType = 0
    }

    static func normalized(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    // Kind words match only as whole tokens (the #167
    // reverse-substring defect made "a" match avatars);
    // other queries substring-match the metadata fields.
    static func areaMatches(query: String, kind: AreaKind,
                            forSaleOnly: Bool,
                            entry: AreaEntry) -> Bool {
        switch kind {
        case .all: break
        case .objects: if entry.isAvatar { return false }
        case .avatars: if !entry.isAvatar { return false }
        case .animesh: if !entry.isAnimeshRoot { return false }
        }
        if forSaleOnly && !isForSale(saleType: entry.saleType) {
            return false
        }
        let q = normalized(query)
        if q.isEmpty { return true }
        if q == "avatar" { return entry.isAvatar }
        if q == "animesh" { return entry.isAnimeshRoot }
        if q == "object" { return !entry.isAvatar }
        let fields = [String(entry.localId), entry.fullId,
                      entry.name, entry.creatorName,
                      entry.creatorId, entry.ownerName,
                      entry.ownerId]
        return fields.contains { normalized($0).contains(q) }
    }

    // MARK: Mute policy

    enum MuteType: Int {
        case byName = 0, resident, object, group, external
        static func fromWire(_ v: Int) -> MuteType {
            MuteType(rawValue: v) ?? .byName
        }
    }

    static func normalizedMuteName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(
            in: .whitespacesAndNewlines)
        return String(trimmed.prefix(muteMaxNameLength))
    }

    static func muteEntryValid(idNonZero: Bool, name: String,
                               type: MuteType,
                               isSelf: Bool) -> Bool {
        if isSelf && idNonZero { return false }
        let named = !normalizedMuteName(name).isEmpty
        if type == .byName { return named }
        return idNonZero || named
    }

    struct MuteEntry: Equatable {
        var id: String
        var name: String
        var type: MuteType
        var flags: Int = 0
    }

    // Dedup key includes flags (the #167 defect dropped
    // flag variants); sort case-insensitive name, then id.
    static func muteDeduplicatedSorted(_ input: [MuteEntry])
        -> [MuteEntry] {
        var seen: Set<String> = []
        var out: [MuteEntry] = []
        for var entry in input {
            entry.name = normalizedMuteName(entry.name)
            let key = [normalized(entry.id), normalized(entry.name),
                       String(entry.type.rawValue),
                       String(entry.flags)].joined(separator: "|")
            if seen.insert(key).inserted { out.append(entry) }
        }
        return out.sorted {
            let a = normalized($0.name.isEmpty ? $0.id : $0.name)
            let b = normalized($1.name.isEmpty ? $1.id : $1.name)
            if a != b { return a < b }
            return normalized($0.id) < normalized($1.id)
        }
    }

    // MARK: Parcel return kinds (gate credited c491)

    enum ParcelReturnKind { case others, group, owner }
    enum ParcelAdminAction {
        case returnNonGroup, returnGroupOwned, returnGroupSet
    }

    static func requiredAction(_ kind: ParcelReturnKind)
        -> ParcelAdminAction {
        switch kind {
        case .others: return .returnNonGroup
        case .group: return .returnGroupOwned
        case .owner: return .returnGroupSet
        }
    }

    // MARK: Sandbox persistence

    // Per-account mute/blacklist files live in the app
    // container only; region change re-evaluates entries.
    static func persistencePath(account: String) -> String? {
        let safe = normalized(account)
        guard !safe.isEmpty,
              !safe.contains("/"), !safe.contains("..")
        else { return nil }
        return "Library/Application Support/Linkpoint/"
            + safe + "/world-tools.json"
    }

    static func reevaluateOnRegionChange(
        previousRegion: String, newRegion: String) -> Bool {
        normalized(previousRegion) != normalized(newRegion)
            && !normalized(newRegion).isEmpty
    }
}
