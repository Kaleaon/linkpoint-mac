import Foundation

// Mirror cycle 456 (macOS): Android PR #114 RLVa (merge
// ed89d920, feature ec4793eb on abbdd3dd, 17 files
// +1417/-74) — #RLV shared folders, UI/session gates,
// camera clamp, vision sphere. HEAD form checked at
// Android 5cec0993: RlvaEngine.kt untouched since the
// feature; later CameraRig touches (052ce1a2 bookmark
// codec, 4bb38177 FOV clamp) do not alter the RLVa clamp.
//
// macOS audit: the shell had only flat restriction-set
// outfit guards (MacInventory.swift, PR #59) — no RLVa
// engine, no session dispatch, camera rig is base-owned.
// So this is the honest contract: the full engine/policy
// semantics in macOS parameters (multi-window desktop:
// locked placeholders keep emergency release reachable,
// menu-bar/window surfaces consult the same gates), over
// the shell's MacInventoryState, with a restriction-key
// bridge feeding the existing outfit guards. Live session
// wiring (owner-say intake, channel replies, attach/detach
// dispatch, viewport vignette, base CameraRig limits) is
// the catch-up — base untouched (U-67). No Xcode here:
// Apple proof pending, UNVERIFIED-ON-APPLE.

/// One active RLVa restriction entry owned by an object.
public struct MacRlvaRestriction: Equatable {
    public let objectId: String
    public let objectName: String
    public let behaviour: String
    public let option: String
    public init(objectId: String, objectName: String,
                behaviour: String, option: String = "") {
        self.objectId = objectId
        self.objectName = objectName
        self.behaviour = behaviour
        self.option = option
    }
}

/// Active `@setsphere` vision-sphere state (Firestorm
/// `RlvSphereEffect` via Android `RlvaVisionSphereState`).
public struct MacRlvaVisionSphereState: Equatable {
    public var active: Bool
    public var distMinMeters: Float
    public var distMaxMeters: Float
    public var valueMin: Float
    public var valueMax: Float
    public var tintRed: Float
    public var tintGreen: Float
    public var tintBlue: Float
    public var mode: Int

    public static let defaultDistMin: Float = 0
    public static let defaultDistMax: Float = 10
    public static let inactive = MacRlvaVisionSphereState(active: false)

    public init(active: Bool = false,
                distMinMeters: Float = MacRlvaVisionSphereState.defaultDistMin,
                distMaxMeters: Float = MacRlvaVisionSphereState.defaultDistMax,
                valueMin: Float = 0, valueMax: Float = 1,
                tintRed: Float = 0, tintGreen: Float = 0,
                tintBlue: Float = 0, mode: Int = 0) {
        self.active = active
        self.distMinMeters = distMinMeters
        self.distMaxMeters = distMaxMeters
        self.valueMin = valueMin
        self.valueMax = valueMax
        self.tintRed = tintRed
        self.tintGreen = tintGreen
        self.tintBlue = tintBlue
        self.mode = mode
    }

    /// Vignette alpha [0, 0.94] at a camera distance;
    /// 0 when inactive (viewport unobstructed).
    public func overlayAlpha(cameraDistanceMeters: Float) -> Float {
        if !active { return 0 }
        let dMin = max(distMinMeters, 0)
        let dMax = max(distMaxMeters, dMin + 0.01)
        let t = min(max((cameraDistanceMeters - dMin) / (dMax - dMin), 0), 1)
        let vMin = min(max(valueMin, 0), 1)
        let vMax = min(max(valueMax, 0), 1)
        return min(max(vMin + (vMax - vMin) * t, 0), 0.94)
    }

    /// Radial-gradient stops the Android viewport draws:
    /// centre alpha*0.45 capped 0.85, edge at least 0.25
    /// capped 0.94. Only drawn while active + enabled.
    public func gradientAlphas(cameraDistanceMeters: Float)
        -> (center: Float, edge: Float) {
        let a = overlayAlpha(cameraDistanceMeters: cameraDistanceMeters)
        return (min(max(a * 0.45, 0), 0.85),
                min(max(max(a, 0.25), 0), 0.94))
    }
}

/// Side effect the session must dispatch for a command.
public enum MacRlvaEffect: Equatable {
    case replyOnChannel(channel: Int, message: String)
    case forceSit(targetId: String)
    case forceUnsit
    case forceTeleport(x: Float, y: Float, z: Float)
    case forceYaw(yawRadians: Float)
    case querySharedFolder(channel: Int, subPath: String,
                           includeWornState: Bool)
    case findSharedFolder(channel: Int, criteria: String)
    case attachSharedFolder(subPath: String, recursive: Bool,
                            replaceExisting: Bool)
    case detachSharedFolder(subPath: String, recursive: Bool)
}

/// Firestorm-compatible RLVa parser + restriction tracker.
/// Disabled by default: processCommand is a strict no-op
/// and every gate returns true while disabled.
public final class MacRlvaEngine {
    public var enabled: Bool
    private var byObject: [String: Set<String>] = [:]
    private var objectNames: [String: String] = [:]
    private var sphereParamsByObject: [String: MacRlvaVisionSphereState] = [:]

    public static let sharedRootName = "#RLV"
    public static let rlvVersionString =
        "RestrainedLove viewer v2.9.28 (Linkpoint RLVa 2.4.2)"
    public static let rlvaVersionNewString =
        "RestrainedLove viewer v2.9.28 (Linkpoint RLVa 2.4.2.0)"
    public static let rlvaVersionNum = "2092800"

    public init(enabled: Bool = false) { self.enabled = enabled }

    public func isRlvaCommand(_ rawMessage: String) -> Bool {
        rawMessage.count >= 2 && rawMessage.hasPrefix("@")
    }

    @discardableResult
    public func processCommand(objectId: String, objectName: String,
                               rawMessage: String) -> [MacRlvaEffect] {
        if !enabled || !isRlvaCommand(rawMessage) { return [] }
        if !objectName.trimmingCharacters(in: .whitespaces).isEmpty {
            objectNames[objectId] = objectName
        }
        var effects: [MacRlvaEffect] = []
        let tokens = String(rawMessage.dropFirst())
            .components(separatedBy: ",")
        for rawToken in tokens {
            let token = rawToken.trimmingCharacters(in: .whitespaces)
            if token.isEmpty { continue }
            let eq = token.firstIndex(of: "=")
            let lhs = eq.map { String(token[..<$0]) }
                .map { $0.trimmingCharacters(in: .whitespaces) } ?? token
            let param = eq.map {
                String(token[token.index(after: $0)...])
                    .trimmingCharacters(in: .whitespaces)
            } ?? ""
            let colon = lhs.firstIndex(of: ":")
            let behaviour = (colon.map { String(lhs[..<$0]) } ?? lhs)
                .lowercased()
            let option = colon.map {
                String(lhs[lhs.index(after: $0)...])
                    .trimmingCharacters(in: .whitespaces)
            } ?? ""
            let force = param.lowercased() == "force"

            switch behaviour {
            case "clear":
                if option.isEmpty {
                    byObject.removeValue(forKey: objectId)
                    sphereParamsByObject.removeValue(forKey: objectId)
                } else {
                    byObject[objectId] = byObject[objectId]?.filter {
                        !$0.lowercased().contains(option.lowercased())
                    }
                    if byObject[objectId]?.isEmpty == true {
                        byObject.removeValue(forKey: objectId)
                    }
                    let o = option.lowercased()
                    if o.contains("setsphere") || o.contains("sphere") {
                        sphereParamsByObject.removeValue(forKey: objectId)
                    }
                }
            case "version", "versionnew", "versionnum":
                if let ch = Int(param), ch > 0 {
                    let msg = behaviour == "version"
                        ? MacRlvaEngine.rlvVersionString
                        : behaviour == "versionnew"
                            ? MacRlvaEngine.rlvaVersionNewString
                            : MacRlvaEngine.rlvaVersionNum
                    effects.append(.replyOnChannel(channel: ch, message: msg))
                }
            case "getstatus", "getstatusall":
                if let ch = Int(param), ch > 0 {
                    let filter = option.lowercased()
                    let pool: [String] = behaviour == "getstatus"
                        ? Array(byObject[objectId] ?? [])
                        : Array(Set(byObject.values.flatMap { $0 }))
                    let list = pool
                        .filter { filter.isEmpty || $0.contains(filter) }
                        .sorted()
                    effects.append(.replyOnChannel(
                        channel: ch,
                        message: list.isEmpty
                            ? "/" : "/" + list.joined(separator: "/")))
                }
            case "sit":
                if force && !option.isEmpty {
                    if let uuid = UUID(uuidString: option) {
                        effects.append(.forceSit(
                            targetId: uuid.uuidString.lowercased()))
                    }
                } else {
                    applyRestriction(objectId, behaviour, option, param)
                }
            case "unsit":
                if force {
                    effects.append(.forceUnsit)
                } else {
                    applyRestriction(objectId, behaviour, option, param)
                }
            case "tpto":
                if force && !option.isEmpty {
                    let parts = option.components(separatedBy: "/")
                        .compactMap { Float($0) }
                    if parts.count >= 3 {
                        effects.append(.forceTeleport(
                            x: parts[0], y: parts[1], z: parts[2]))
                    }
                }
            case "setrot":
                if force && !option.isEmpty, let rad = Float(option) {
                    effects.append(.forceYaw(yawRadians: rad))
                }
            case "getinv", "getinvworn":
                if let ch = Int(param), ch > 0 {
                    effects.append(.querySharedFolder(
                        channel: ch, subPath: option,
                        includeWornState: behaviour == "getinvworn"))
                }
            case "findfolder":
                if let ch = Int(param), ch > 0 {
                    effects.append(.findSharedFolder(
                        channel: ch, criteria: option))
                }
            case "attach", "attachover", "attachall", "attachallover":
                if force {
                    effects.append(.attachSharedFolder(
                        subPath: option,
                        recursive: behaviour == "attachall"
                            || behaviour == "attachallover",
                        replaceExisting: behaviour == "attach"
                            || behaviour == "attachall"))
                } else {
                    applyRestriction(objectId, "attach", option, param)
                }
            case "detach", "detachall":
                if force {
                    effects.append(.detachSharedFolder(
                        subPath: option,
                        recursive: behaviour == "detachall"))
                } else {
                    applyRestriction(objectId, "detach", option, param)
                }
            case "setsphere":
                handleSetSphereCommand(objectId, option, param)
            case "setsphere_distmin", "setsphere_distmax",
                 "setsphere_valuemin", "setsphere_valuemax",
                 "setsphere_tint", "setsphere_mode":
                handleSetSphereParam(objectId, behaviour, option, param)
            default:
                applyRestriction(objectId, behaviour, option, param)
            }
        }
        return effects
    }

    private func handleSetSphereCommand(_ objectId: String,
                                        _ option: String,
                                        _ param: String) {
        switch param.lowercased() {
        case "n", "add":
            applyRestriction(objectId, "setsphere", "", "n")
            var updated = sphereParamsByObject[objectId]
                ?? MacRlvaVisionSphereState(active: true)
            updated.active = true
            if !option.isEmpty {
                let parts = option.components(separatedBy: "/")
                    .compactMap { Float($0) }
                if parts.count >= 2 {
                    updated.distMinMeters = max(parts[0], 0)
                    updated.distMaxMeters =
                        max(parts[1], max(parts[0], 0))
                } else if parts.count == 1 {
                    updated.distMaxMeters = max(parts[0], 0.1)
                }
            }
            sphereParamsByObject[objectId] = updated
        case "y", "rem":
            byObject[objectId] = byObject[objectId]?.filter {
                $0 != "setsphere" && !$0.hasPrefix("setsphere:")
            }
            if byObject[objectId]?.isEmpty == true {
                byObject.removeValue(forKey: objectId)
            }
            sphereParamsByObject.removeValue(forKey: objectId)
        default:
            break
        }
    }

    private func handleSetSphereParam(_ objectId: String,
                                      _ behaviour: String,
                                      _ option: String,
                                      _ param: String) {
        let p = param.lowercased()
        if p != "force" && p != "n" && p != "add" { return }
        var cur = sphereParamsByObject[objectId]
            ?? MacRlvaVisionSphereState(active: true)
        switch behaviour {
        case "setsphere_distmin":
            if let v = Float(option) { cur.distMinMeters = max(v, 0) }
        case "setsphere_distmax":
            if let v = Float(option) { cur.distMaxMeters = max(v, 0) }
        case "setsphere_valuemin":
            if let v = Float(option) {
                cur.valueMin = min(max(v, 0), 1)
            }
        case "setsphere_valuemax":
            if let v = Float(option) {
                cur.valueMax = min(max(v, 0), 1)
            }
        case "setsphere_mode":
            if let v = Int(option) { cur.mode = min(max(v, 0), 2) }
        case "setsphere_tint":
            let rgb = option.components(separatedBy: "/")
                .compactMap { Float($0) }
            if rgb.count >= 3 {
                cur.tintRed = min(max(rgb[0], 0), 1)
                cur.tintGreen = min(max(rgb[1], 0), 1)
                cur.tintBlue = min(max(rgb[2], 0), 1)
            }
        default:
            break
        }
        sphereParamsByObject[objectId] = cur
    }

    private func applyRestriction(_ objectId: String,
                                  _ behaviour: String,
                                  _ option: String,
                                  _ param: String) {
        let norm = MacRlvaEngine.normalizeOption(option)
        let key = norm.isEmpty ? behaviour : "\(behaviour):\(norm)"
        switch param.lowercased() {
        case "n", "add":
            byObject[objectId, default: []].insert(key)
        case "y", "rem":
            byObject[objectId]?.remove(key)
            if byObject[objectId]?.isEmpty == true {
                byObject.removeValue(forKey: objectId)
            }
        default:
            break
        }
    }

    public static func normalizeOption(_ option: String) -> String {
        var s = option.trimmingCharacters(in: .whitespaces)
        while s.hasPrefix("/") { s.removeFirst() }
        while s.hasSuffix("/") { s.removeLast() }
        return s.lowercased()
    }

    public func releaseObject(_ objectId: String) {
        byObject.removeValue(forKey: objectId)
        objectNames.removeValue(forKey: objectId)
        sphereParamsByObject.removeValue(forKey: objectId)
    }

    public func clearAll() {
        byObject.removeAll()
        objectNames.removeAll()
        sphereParamsByObject.removeAll()
    }

    public func isRestricted(_ behaviour: String,
                             option: String = "") -> Bool {
        if !enabled { return false }
        let b = behaviour.lowercased()
        let norm = MacRlvaEngine.normalizeOption(option)
        let exact = norm.isEmpty ? b : "\(b):\(norm)"
        return byObject.values.contains { $0.contains(b) || $0.contains(exact) }
    }

    /// Explicit per-option exception (`@behaviour:option=add`).
    public func hasException(_ behaviour: String,
                             option: String) -> Bool {
        if !enabled { return false }
        let norm = MacRlvaEngine.normalizeOption(option)
        if norm.isEmpty { return false }
        let exact = "\(behaviour.lowercased()):\(norm)"
        return byObject.values.contains { $0.contains(exact) }
    }

    // MARK: Gates (Android RlvaEngine verbatim semantics)

    public func canSit() -> Bool { !isRestricted("sit") }
    public func canUnsit() -> Bool { !isRestricted("unsit") }
    public func canTeleportLandmark() -> Bool { !isRestricted("tplm") }
    public func canTeleportLocation() -> Bool { !isRestricted("tploc") }
    public func canAcceptTeleportLure(senderId: String? = nil) -> Bool {
        !isRestricted("tplure")
            || (senderId != nil
                && hasException("tplure", option: senderId ?? ""))
    }
    public func canSendChat(channel: Int = 0) -> Bool {
        channel == 0 ? !isRestricted("sendchat") : true
    }
    public func canReceiveChat() -> Bool { !isRestricted("recvchat") }
    public func canSendIm(targetId: String? = nil) -> Bool {
        !isRestricted("sendim")
            || (targetId != nil
                && hasException("sendim", option: targetId ?? ""))
    }
    public func canReceiveIm(senderId: String? = nil) -> Bool {
        !isRestricted("recvim")
            || (senderId != nil
                && hasException("recvim", option: senderId ?? ""))
    }
    public func canFly() -> Bool { !isRestricted("fly") }
    public func canOpenInventory() -> Bool { !isRestricted("showinv") }
    public func canOpenWorldMap() -> Bool {
        !isRestricted("showworldmap")
    }
    public func canShowMinimap() -> Bool { !isRestricted("showminimap") }
    public func canShowNames() -> Bool {
        !isRestricted("shownames") && !isRestricted("shownametags")
    }
    public func canShowLocation() -> Bool { !isRestricted("showloc") }
    public func canSetEnvironment() -> Bool { !isRestricted("setenv") }
    public func canDetach(attachPointName: String = "") -> Bool {
        !isRestricted("detach")
            && (attachPointName.isEmpty
                || !isRestricted("detach", option: attachPointName))
    }
    public func canAddOutfit(layerName: String = "") -> Bool {
        !isRestricted("addoutfit")
            && (layerName.isEmpty
                || !isRestricted("addoutfit", option: layerName))
    }
    public func canRemoveOutfit(layerName: String = "") -> Bool {
        !isRestricted("remoutfit")
            && (layerName.isEmpty
                || !isRestricted("remoutfit", option: layerName))
    }
    public func canModifyOutfit() -> Bool {
        canAddOutfit() && canRemoveOutfit()
    }

    /// Attaching from `#RLV/<folderPath>`, respecting folder
    /// and ancestor locks (`attach`/`sharedwear`).
    public func canAttachSharedFolder(_ folderPath: String) -> Bool {
        if !enabled { return true }
        if isRestricted("sharedwear") { return false }
        for prefix in folderPathPrefixes(folderPath) {
            if isRestrictedExact("attach", prefix)
                || isRestrictedExact("sharedwear", prefix) {
                return false
            }
        }
        return true
    }

    /// Detaching from `#RLV/<folderPath>` (`detach`/
    /// `sharedunwear` folder and ancestor locks).
    public func canDetachSharedFolder(_ folderPath: String) -> Bool {
        if !enabled { return true }
        if isRestricted("sharedunwear") { return false }
        for prefix in folderPathPrefixes(folderPath) {
            if isRestrictedExact("detach", prefix)
                || isRestrictedExact("sharedunwear", prefix) {
                return false
            }
        }
        return true
    }

    public func isFolderLocked(_ folderPath: String) -> Bool {
        !canAttachSharedFolder(folderPath)
            || !canDetachSharedFolder(folderPath)
    }

    private func isRestrictedExact(_ behaviour: String,
                                   _ option: String) -> Bool {
        let norm = MacRlvaEngine.normalizeOption(option)
        if norm.isEmpty { return false }
        let exact = "\(behaviour.lowercased()):\(norm)"
        return byObject.values.contains { $0.contains(exact) }
    }

    private func folderPathPrefixes(_ folderPath: String) -> [String] {
        let segments = MacRlvaEngine.normalizeOption(folderPath)
            .components(separatedBy: "/").filter { !$0.isEmpty }
        var out: [String] = []
        var acc = ""
        for seg in segments {
            acc = acc.isEmpty ? seg : "\(acc)/\(seg)"
            out.append(acc)
        }
        return out
    }

    /// `@camdistmax`/`@camzoommax` floor of all limits.
    public func maxCameraDistanceMeters() -> Float? {
        cameraLimit(prefixes: ["camdistmax:", "camzoommax:"],
                    pick: { min($0, $1) })
    }

    /// `@camdistmin`/`@camzoommin` ceiling of all limits.
    public func minCameraDistanceMeters() -> Float? {
        cameraLimit(prefixes: ["camdistmin:", "camzoommin:"],
                    pick: { max($0, $1) })
    }

    private func cameraLimit(prefixes: [String],
                             pick: (Float, Float) -> Float) -> Float? {
        if !enabled { return nil }
        var limit: Float? = nil
        for set in byObject.values {
            for k in set where prefixes.contains(where: k.hasPrefix) {
                if let d = Float(String(k.dropFirst(
                        k.firstIndex(of: ":").map {
                            k.distance(from: k.startIndex, to: $0) + 1
                        } ?? 0))), d >= 0 {
                    limit = limit.map { pick($0, d) } ?? d
                }
            }
        }
        return limit
    }

    /// Aggregated `@setsphere` state. Android aggregates in
    /// ConcurrentHashMap order (tint/mode last-wins there);
    /// macOS sorts object ids so the result is deterministic.
    public func visionSphereState() -> MacRlvaVisionSphereState {
        if !enabled || !isRestricted("setsphere") {
            return .inactive
        }
        let configs = byObject.keys.sorted()
            .filter { byObject[$0]?.contains("setsphere") == true }
            .map { sphereParamsByObject[$0]
                ?? MacRlvaVisionSphereState(active: true) }
        guard let first = configs.first else {
            return MacRlvaVisionSphereState(active: true)
        }
        var s = first
        for cfg in configs.dropFirst() {
            s.distMinMeters = min(s.distMinMeters, cfg.distMinMeters)
            s.distMaxMeters = min(s.distMaxMeters, cfg.distMaxMeters)
            s.valueMin = max(s.valueMin, cfg.valueMin)
            s.valueMax = max(s.valueMax, cfg.valueMax)
            s.tintRed = cfg.tintRed
            s.tintGreen = cfg.tintGreen
            s.tintBlue = cfg.tintBlue
            s.mode = cfg.mode
        }
        s.active = true
        s.distMaxMeters = max(s.distMaxMeters, s.distMinMeters)
        return s
    }

    /// `@fartouch` (bare = 1.5 m) / `@fartouch:<dist>`.
    public func maxTouchDistanceMeters() -> Float? {
        if !enabled { return nil }
        var limit: Float? = nil
        for set in byObject.values {
            for k in set {
                if k == "fartouch" {
                    limit = min(limit ?? 1.5, 1.5)
                } else if k.hasPrefix("fartouch:"),
                          let d = Float(String(k.dropFirst(9))), d >= 0 {
                    limit = min(limit ?? d, d)
                }
            }
        }
        return limit
    }

    // MARK: #RLV shared folders over MacInventoryState

    public func findSharedRootFolder(
        _ inv: MacInventoryState) -> MacInventoryFolder? {
        guard let rootId = inv.rootId else { return nil }
        return inv.folders.values.first {
            $0.parentId == rootId
                && $0.name.lowercased()
                    == MacRlvaEngine.sharedRootName.lowercased()
        }
    }

    /// Resolve `#RLV/<subPath>`; dot-folder segments and
    /// dot-folders are invisible (Firestorm RLVa).
    public func resolveSharedFolder(
        _ inv: MacInventoryState,
        subPath: String) -> MacInventoryFolder? {
        guard let rlvRoot = findSharedRootFolder(inv) else { return nil }
        let segments = subPath.components(separatedBy: "/")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if segments.isEmpty { return rlvRoot }
        var current = rlvRoot
        for seg in segments {
            if seg.hasPrefix(".") { return nil }
            guard let next = inv.folders.values.first(where: {
                $0.parentId == current.id
                    && !$0.name.hasPrefix(".")
                    && $0.name.lowercased() == seg.lowercased()
            }) else { return nil }
            current = next
        }
        return current
    }

    public func visibleSharedSubfolders(
        _ inv: MacInventoryState,
        folderId: String) -> [MacInventoryFolder] {
        inv.children(folderId).filter {
            !$0.name.trimmingCharacters(in: .whitespaces).isEmpty
                && !$0.name.hasPrefix(".")
        }
    }

    /// `@getinv` / `@getinvworn` reply. Worn mask digits:
    /// direct items then descendant items, 0 none /
    /// 1 none worn / 2 some / 3 all.
    public func querySharedFolderReply(
        _ inv: MacInventoryState, subPath: String,
        includeWornState: Bool, wornItemIds: Set<String>) -> String {
        guard let target = resolveSharedFolder(inv, subPath: subPath)
        else { return "" }
        let children = visibleSharedSubfolders(inv, folderId: target.id)
        if !includeWornState {
            return children.map { $0.name }.joined(separator: ",")
        }
        var entries = ["|\(folderWornMask(inv, folderId: target.id, wornItemIds: wornItemIds))"]
        for child in children {
            entries.append("\(child.name)|\(folderWornMask(inv, folderId: child.id, wornItemIds: wornItemIds))")
        }
        return entries.joined(separator: ",")
    }

    public func folderWornMask(_ inv: MacInventoryState,
                               folderId: String,
                               wornItemIds: Set<String>) -> String {
        let direct = wornStateDigit(
            inv, wearableOrAttachableItems(inv, folderId), wornItemIds)
        let descendant = wornStateDigit(
            inv, collectDescendantWearableItems(inv, folderId),
            wornItemIds)
        return "\(direct)\(descendant)"
    }

    /// `@findfolder`: `&&`-separated keywords, BFS over
    /// visible folders, relative path or "".
    public func findSharedFolderPath(_ inv: MacInventoryState,
                                     criteria: String) -> String {
        guard let rlvRoot = findSharedRootFolder(inv) else { return "" }
        let keywords = criteria.components(separatedBy: "&&")
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }
        if keywords.isEmpty { return "" }
        var queue: [(MacInventoryFolder, String)] =
            visibleSharedSubfolders(inv, folderId: rlvRoot.id)
                .map { ($0, $0.name) }
        var visited = Set<String>()
        while !queue.isEmpty {
            let (folder, relPath) = queue.removeFirst()
            if !visited.insert(folder.id).inserted { continue }
            let lower = relPath.lowercased()
            if keywords.allSatisfy({ lower.contains($0) }) {
                return relPath
            }
            for child in visibleSharedSubfolders(inv, folderId: folder.id) {
                queue.append((child, "\(relPath)/\(child.name)"))
            }
        }
        return ""
    }

    /// Wearable/attachable items under `#RLV/<subPath>`
    /// (visible descendants when recursive), each paired
    /// with its relative folder path for lock checks.
    public func collectSharedFolderItems(
        _ inv: MacInventoryState, subPath: String,
        recursive: Bool) -> [(String, MacInventoryItem)] {
        guard let target = resolveSharedFolder(inv, subPath: subPath)
        else { return [] }
        let basePath = MacRlvaEngine.normalizeOption(subPath)
        var out: [(String, MacInventoryItem)] = []
        var visited = Set<String>()
        var queue: [(MacInventoryFolder, String)] = [(target, basePath)]
        while !queue.isEmpty {
            let (folder, relPath) = queue.removeFirst()
            if !visited.insert(folder.id).inserted { continue }
            for item in wearableOrAttachableItems(inv, folder.id) {
                out.append((relPath, item))
            }
            if recursive {
                for child in visibleSharedSubfolders(
                        inv, folderId: folder.id) {
                    let next = relPath.isEmpty
                        ? child.name.lowercased()
                        : "\(relPath)/\(child.name.lowercased())"
                    queue.append((child, next))
                }
            }
        }
        return out
    }

    private func wearableOrAttachableItems(
        _ inv: MacInventoryState,
        _ folderId: String) -> [MacInventoryItem] {
        (inv.items[folderId] ?? []).filter {
            [5, 13, 6, 49].contains(inv.effectiveAssetType($0))
        }
    }

    private func collectDescendantWearableItems(
        _ inv: MacInventoryState,
        _ folderId: String) -> [MacInventoryItem] {
        var out: [MacInventoryItem] = []
        var visited = Set<String>()
        var queue = visibleSharedSubfolders(inv, folderId: folderId)
        while !queue.isEmpty {
            let folder = queue.removeFirst()
            if !visited.insert(folder.id).inserted { continue }
            out += wearableOrAttachableItems(inv, folder.id)
            queue += visibleSharedSubfolders(inv, folderId: folder.id)
        }
        return out
    }

    private func wornStateDigit(_ inv: MacInventoryState,
                                _ items: [MacInventoryItem],
                                _ wornItemIds: Set<String>) -> Int {
        if items.isEmpty { return 0 }
        var worn = 0
        for item in items {
            if wornItemIds.contains(item.id)
                || wornItemIds.contains(inv.linkTargetId(item)) {
                worn += 1
            }
        }
        if worn == 0 { return 1 }
        return worn == items.count ? 3 : 2
    }

    public func formatSharedFolderReply(
        subFolderNames: [String],
        includeWornState: Bool) -> String {
        let clean = subFolderNames
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix(".") }
            .sorted()
        if !includeWornState { return clean.joined(separator: ",") }
        return (["|00"] + clean.map { "\($0)|00" })
            .joined(separator: ",")
    }

    public func activeRestrictions() -> [MacRlvaRestriction] {
        if !enabled { return [] }
        var out: [MacRlvaRestriction] = []
        for objectId in byObject.keys.sorted() {
            let name = objectNames[objectId]
                ?? String(objectId.prefix(8))
            for k in (byObject[objectId] ?? []).sorted() {
                let parts = k.split(separator: ":", maxSplits: 1)
                    .map(String.init)
                out.append(MacRlvaRestriction(
                    objectId: objectId, objectName: name,
                    behaviour: parts[0],
                    option: parts.count > 1 ? parts[1] : ""))
            }
        }
        return out
    }

    public var activeCount: Int {
        enabled ? byObject.values.reduce(0) { $0 + $1.count } : 0
    }

    /// Flat restriction keys, the bridge into the existing
    /// MacInventory outfit guards (PR #59 set form). Empty
    /// while disabled, matching those guards' unrestricted
    /// reading of an empty set.
    public var restrictionKeySet: Set<String> {
        enabled ? Set(byObject.values.flatMap { $0 }) : []
    }
}

/// CameraRig distance clamp (Android CameraRig PR #114):
/// MIN 1.2 m / MAX 64 m rig bounds, RLVa limits inside
/// them, mouselook entry/exit rules. The rig itself is
/// base-owned; this pins the decision for its macOS seam.
public struct MacRlvaCameraClamp: Equatable {
    public static let rigMinDistance: Float = 1.2
    public static let rigMaxDistance: Float = 64
    public static let rigDefaultDistance: Float = 7.5

    public var minDistanceLimit: Float?
    public var maxDistanceLimit: Float?
    public var distance: Float
    public var mouselook: Bool
    public var orbitMode: Bool

    public init(distance: Float = MacRlvaCameraClamp.rigDefaultDistance,
                mouselook: Bool = false, orbitMode: Bool = true) {
        self.distance = distance
        self.mouselook = mouselook
        self.orbitMode = orbitMode
    }

    public var effectiveMaxDistance: Float {
        maxDistanceLimit.map {
            min(max($0, 0), MacRlvaCameraClamp.rigMaxDistance)
        } ?? MacRlvaCameraClamp.rigMaxDistance
    }
    public var effectiveMinDistance: Float {
        let lo = minDistanceLimit.map {
            min(max($0, 0), MacRlvaCameraClamp.rigMaxDistance)
        } ?? MacRlvaCameraClamp.rigMinDistance
        return min(lo, effectiveMaxDistance)
    }

    public mutating func applyDistanceLimits(minMeters: Float?,
                                             maxMeters: Float?) {
        minDistanceLimit = minMeters
        maxDistanceLimit = maxMeters
        clampDistance()
    }

    public mutating func clampDistance() {
        distance = min(max(distance, effectiveMinDistance),
                       effectiveMaxDistance)
    }

    /// Zoom decision; returns true when the mode changed
    /// (mouselook exit to orbit at 2.5 m clamped, or orbit
    /// entry to mouselook at the rig floor when no RLVa
    /// minimum above it forbids first person).
    @discardableResult
    public mutating func zoom(deltaMeters: Float) -> Bool {
        let lo = effectiveMinDistance
        let hi = effectiveMaxDistance
        if mouselook {
            if deltaMeters > 0.2 && hi > 0.05 {
                mouselook = false
                orbitMode = true
                distance = min(max(2.5, lo), hi)
                return true
            }
            return false
        }
        distance = min(max(distance + deltaMeters, lo), hi)
        let allowMouselook = minDistanceLimit == nil
            || (minDistanceLimit ?? 0)
                <= MacRlvaCameraClamp.rigMinDistance
        if allowMouselook
            && distance <= MacRlvaCameraClamp.rigMinDistance + 0.05
            && deltaMeters < 0 && orbitMode {
            mouselook = true
            return true
        }
        return false
    }

    /// Focus/preset/bookmark/reset distances all re-clamp
    /// after their own rig-bound coercion (Android calls
    /// clampDistance() at each of those sites).
    public func clamped(_ candidate: Float) -> Float {
        min(max(candidate, effectiveMinDistance), effectiveMaxDistance)
    }
}

/// UI/session gate decisions (Android PR #114 screens +
/// ViewerSession). Emergency release (clear restrictions /
/// disable RLVa) is never gated.
public enum MacRlvaUiGates {
    public static let emergencyReleaseAlwaysReachable = true

    public static func inventoryBlocked(
        _ engine: MacRlvaEngine) -> Bool {
        engine.enabled && !engine.canOpenInventory()
    }
    public static func worldMapBlocked(
        _ engine: MacRlvaEngine) -> Bool {
        engine.enabled && !engine.canOpenWorldMap()
    }
    public static func hideNames(_ engine: MacRlvaEngine) -> Bool {
        engine.enabled && !engine.canShowNames()
    }
    public static func hideLocation(_ engine: MacRlvaEngine) -> Bool {
        engine.enabled && !engine.canShowLocation()
    }
    public static func environmentLocked(
        _ engine: MacRlvaEngine) -> Bool {
        engine.enabled && !engine.canSetEnvironment()
    }
    public static func lureBlocked(_ engine: MacRlvaEngine,
                                   senderId: String?) -> Bool {
        engine.enabled && !engine.canAcceptTeleportLure(senderId: senderId)
    }

    public static let inventoryLockedTitle = "Inventory Locked by RLVa"
    public static let inventoryLockedMessage =
        "An active attachment restriction (@showinv=n) is currently blocking Inventory access."
    public static let worldMapLockedTitle = "World Map Locked by RLVa"
    public static let worldMapLockedMessage =
        "An active attachment restriction (@showworldmap=n) is currently blocking World Map access."
    public static let locationHiddenTitle = "Location hidden (RLVa)"
    public static let locationHiddenSubtitle =
        "Region name & coordinates hidden by @showloc=n"
    public static let environmentLockedMessage =
        "Sky & environment edits locked by RLVa (@setenv=n)"
    public static let lureBlockedLabel = "Blocked by RLVa (@tplure=n)"
    public static let lureLockedLabel = "Locked by RLVa"

    public static func displayName(_ engine: MacRlvaEngine,
                                   name: String?) -> String {
        if hideNames(engine) { return "A resident" }
        let n = name?.trimmingCharacters(in: .whitespaces) ?? ""
        return n.isEmpty ? "—" : n
    }

    public static func coordinatesText(
        _ engine: MacRlvaEngine, x: Int, y: Int, z: Int) -> String {
        hideLocation(engine) ? "(—, —, —)" : "(\(x), \(y), \(z))"
    }

    /// Status chips PR #114 added to the RLVa audit sheet.
    public static func statusChips(_ engine: MacRlvaEngine) -> [String] {
        var chips: [String] = []
        if !engine.canOpenInventory() { chips.append("Inventory locked") }
        if !engine.canOpenWorldMap() { chips.append("World Map locked") }
        if !engine.canAcceptTeleportLure() { chips.append("TP lures blocked") }
        if !engine.canSetEnvironment() { chips.append("Env locked") }
        if let dist = engine.maxTouchDistanceMeters() {
            chips.append(String(format: "Touch ≤ %.1fm", dist))
        }
        if let floor = engine.minCameraDistanceMeters() {
            chips.append(String(format: "Cam ≥ %.1fm", floor))
        }
        if engine.visionSphereState().active {
            chips.append("Vision sphere")
        }
        return chips
    }

    /// HUD attachment points 31...38 (Models.isHud).
    public static func isHudAttachmentPoint(_ point: Int) -> Bool {
        (31...38).contains(point)
    }

    /// `@fartouch` touch decision: HUD/self-attached exempt;
    /// otherwise distance must be within limit + 1e-3.
    public static func touchAllowed(
        _ engine: MacRlvaEngine, distanceMeters: Float?,
        isHudOrSelfAttached: Bool) -> Bool {
        guard let limit = engine.maxTouchDistanceMeters() else {
            return true
        }
        if isHudOrSelfAttached { return true }
        guard let d = distanceMeters else { return true }
        return d <= limit + 0.001
    }

    public static func touchTooFarMessage(limit: Float) -> String {
        String(format: "Object is too far to touch (RLVa limit: %.1f m)",
               limit)
    }

    /// Teleport-home needs both tploc and tplm clear.
    public static func teleportHomeBlocked(
        _ engine: MacRlvaEngine) -> Bool {
        !engine.canTeleportLocation()
            || !engine.canTeleportLandmark()
    }
    public static let teleportHomeBlockedMessage =
        "Teleporting home is restricted by RLVa"
    public static let environmentBlockedMessage =
        "Environment changes are restricted by RLVa"
    public static let lureBlockedMessage =
        "Teleport lures are restricted by RLVa"

    /// Rez attachment point for shared-folder attach:
    /// replace = 0, attach-over = 0x80 (additive).
    public static func sharedAttachPoint(replaceExisting: Bool) -> Int {
        replaceExisting ? 0 : 0x80
    }

    /// Worn-id snapshot for `@getinvworn`: worn wearables +
    /// session attachments + COF items and their link targets.
    public static func wornItemIdsSnapshot(
        wornWearableItemIds: [String], attachedItemIds: Set<String>,
        inv: MacInventoryState,
        currentOutfitFolderId: String?) -> Set<String> {
        var out = Set(wornWearableItemIds)
        out.formUnion(attachedItemIds)
        if let cofId = currentOutfitFolderId {
            for item in inv.items[cofId] ?? [] {
                out.insert(item.id)
                out.insert(inv.linkTargetId(item))
            }
        }
        return out
    }
}
