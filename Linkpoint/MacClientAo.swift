import Foundation

// MARK: - Client-side Animation Overrider (D261) — macOS shell side
//
// The Android half (Linkpoint-Android remote main `d7557524`,
// feature commit `a60b1d1c`, shipped v2.0.0.106 "Linkpoint
// 2.0.4"): `core/tools/PresenceAndAo.kt` (blob
// `983ef37b…`, 455 lines) — `AoSlot` / `AoAnimEntry` /
// `AoSet` / `AoProfile` / `AoLocomotionState` /
// `AoRuntimeState` / `ClientAoController` / `AoCodec` — plus
// `ui/WorldAoDrawer.kt` (blob `23e1cdb2…`, 507 lines) for
// the drawer UI. This file mirrors the MODEL half in Swift
// and owns only the macOS half: the 13 slots, the named
// multi-sets, the pure evaluate() state machine, and the
// AoCodec line-record format. The store lives in
// `MacClientAoStore.swift`; the session adapter in
// `MacClientAoSessionAdapter.swift`; the Settings pane in
// `MacClientAoSettings.swift`.
//
// THIS IS NOT THE U-52 ANIMATION OVERRIDE. macOS already
// has a built-in multi-track AO (`AnimationOverride.swift`,
// the core's `AoEngine` / `AoSet` with 26 Firestorm states,
// LLSD-XML sets under `AnimationOverride/<account>/`). The
// D261 client-side AO is a SEPARATE, simpler overrider the
// Android trunk landed in a60b1d1c: 13 locomotion slots,
// named sets with a default "Default AO", per-account
// AoCodec line records — no engine, no LLSD, no ZHAO
// import, no 26-state table. The two AOs share nothing:
// different folders (`ClientAo/` vs `AnimationOverride/`),
// different formats (line records vs LLSD-XML), different
// type names (`MacClientAo*` vs `MacAo*`). Do not merge
// them; a resident may run either, and the trunk runs this
// one alongside its own built-ins.
//
// Deltas vs the s509 D261 port spec (see
// `docs/MIRROR-CYCLE-339.md`, D-D261-*), all verified from
// the landed trunk code, not from the spec:
// - Shape: a drawer (`WorldAoDrawer`, `ActiveWorldTool.AO`,
//   toolbar chip "AO · <slot>"), NOT a layout-registry
//   floating panel. macOS: a Settings-window pane (no
//   floatPanel / drag / minimise — the macOS window
//   manager owns geometry).
// - Slots: 13, NOT the design's 9. FALL and TYPING are
//   deliberately ABSENT from the trunk (7 of the design's
//   9 covered); FLY_UP / FLY_DOWN / JUMP / CROUCH /
//   TURN_LEFT / TURN_RIGHT are extras. This file keeps the
//   trunk's 13 verbatim — it does not add FALL / TYPING.
// - Sets: named multi-sets, default "Default AO" with
//   EMPTY slots (the user assigns animations from their
//   own inventory); NO ZHAO defaults. Stand-cycle (5–180 s
//   in the UI; 5–600 s in the codec) + shuffle + override-
//   sits are landed extras with no design counterpart.
// - Enabled default OFF (`AoProfile.enabled = false`),
//   not on.
// - Notify: NOT done — no `ViewerNotice.Info` on the
//   trunk; play feedback is inline ("Playing now" in the
//   row, live subtitle). macOS does the same inline
//   feedback in its pane; no notice is invented.
// - Live apply: DONE on the trunk — `evaluate()` returns
//   minimal `(assetId, start)` diffs and `ViewerHost`
//   calls `session.sendAnimations(updates)`. See the
//   adapter for the macOS send path (D-D261-6).
// - Attachment link: NOT done — no ZHAO AO HUD tint.
// - State ownership: ViewerHost-held + PERSISTED per
//   account (`prefs.loadAoProfile` / `saveAoProfile`,
//   AoCodec line records), not session-scoped.
//
// macOS parameters: mouse + keyboard input, multi-window
// resizable desktop UI, menu bar, macOS entitlements /
// sandbox and file-access conventions. No iOS code is
// copied here: iOS has no menu bar, no Settings window,
// and no Application Support container in this shape.
// Nothing in this file touches the framework, so it
// compiles without it; the adapter is the only file that
// needs the built framework. No Xcode compile on this VM
// — Apple proof pending.

// MARK: - Slots (trunk verbatim — 13, no FALL, no TYPING)

/// Avatar locomotion slots supported by the trunk's
/// built-in client-side Animation Overrider (AO).
/// `AoSlot` in `PresenceAndAo.kt`, labels verbatim.
/// FALL and TYPING are deliberately absent — the trunk
/// never landed them (s743 §4.2); this file does not add
/// them. A profile file naming FALL / TYPING decodes with
/// those lines skipped (the codec's `fromKey` returns nil
/// for unknown slots, same as the trunk).
enum MacClientAoSlot: String, CaseIterable, Hashable {
    case stand = "STAND"
    case walk = "WALK"
    case run = "RUN"
    case fly = "FLY"
    case hover = "HOVER"
    case flyUp = "FLY_UP"
    case flyDown = "FLY_DOWN"
    case sit = "SIT"
    case groundSit = "GROUND_SIT"
    case jump = "JUMP"
    case crouch = "CROUCH"
    case turnLeft = "TURN_LEFT"
    case turnRight = "TURN_RIGHT"

    /// The long label (`AoSlot.label`).
    var label: String {
        switch self {
        case .stand: return "Standing"
        case .walk: return "Walking"
        case .run: return "Running"
        case .fly: return "Flying"
        case .hover: return "Hovering"
        case .flyUp: return "Flying Up"
        case .flyDown: return "Flying Down"
        case .sit: return "Sitting"
        case .groundSit: return "Ground Sit"
        case .jump: return "Jumping"
        case .crouch: return "Crouching"
        case .turnLeft: return "Turning Left"
        case .turnRight: return "Turning Right"
        }
    }

    /// The short label (`AoSlot.shortLabel`).
    var shortLabel: String {
        switch self {
        case .stand: return "Stand"
        case .walk: return "Walk"
        case .run: return "Run"
        case .fly: return "Fly"
        case .hover: return "Hover"
        case .flyUp: return "Fly Up"
        case .flyDown: return "Fly Down"
        case .sit: return "Sit"
        case .groundSit: return "Ground Sit"
        case .jump: return "Jump"
        case .crouch: return "Crouch"
        case .turnLeft: return "Turn L"
        case .turnRight: return "Turn R"
        }
    }

    /// Case-insensitive key lookup (`AoSlot.fromKey`):
    /// trims, matches the enum name, unknown → nil.
    static func fromKey(_ raw: String?) -> MacClientAoSlot? {
        guard let raw = raw?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        return allCases.first { $0.rawValue.caseInsensitiveCompare(raw) == .orderedSame }
    }
}

// MARK: - Sets + profile

/// Single animation assigned to a slot (`AoAnimEntry`).
/// `itemId` is the inventory item; `assetId` is the
/// animation asset that actually plays. When an entry is
/// added by UUID (the pane's text-field path, no
/// inventory item in hand) `itemId == assetId` — the
/// controller only ever plays `assetId`.
struct MacClientAoAnimEntry: Equatable {
    var itemId: UUID
    var assetId: UUID
    var name: String
}

/// Named collection of locomotion overrides (`AoSet`).
/// `id` is a UUID string (lowercase, the trunk's
/// `UUID.randomUUID().toString()` shape); `name` is the
/// display name. `standCycleSeconds` is the stand-cycle
/// interval (UI 5–180 s; codec 5–600 s — see
/// `MacClientAoCodec`).
struct MacClientAoSet: Equatable {
    var id: String
    var name: String
    var slots: [MacClientAoSlot: [MacClientAoAnimEntry]]
    var standCycleSeconds: Int
    var randomizeStands: Bool
    var overrideSits: Bool

    init(
        id: String = UUID().uuidString.lowercased(),
        name: String = "Default AO",
        slots: [MacClientAoSlot: [MacClientAoAnimEntry]] = [:],
        standCycleSeconds: Int = 30,
        randomizeStands: Bool = false,
        overrideSits: Bool = false
    ) {
        self.id = id
        self.name = name
        self.slots = slots
        self.standCycleSeconds = standCycleSeconds
        self.randomizeStands = randomizeStands
        self.overrideSits = overrideSits
    }

    func animationsFor(_ slot: MacClientAoSlot) -> [MacClientAoAnimEntry] {
        slots[slot] ?? []
    }

    func totalAnimationCount() -> Int {
        slots.values.reduce(0) { $0 + $1.count }
    }

    /// Add, deduplicating by asset id (the trunk returns
    /// `this` unchanged on a duplicate asset).
    func withAnimationAdded(slot: MacClientAoSlot, entry: MacClientAoAnimEntry) -> MacClientAoSet {
        let current = slots[slot] ?? []
        if current.contains(where: { $0.assetId == entry.assetId }) { return self }
        var next = self
        next.slots[slot] = current + [entry]
        return next
    }

    func withAnimationRemoved(slot: MacClientAoSlot, assetId: UUID) -> MacClientAoSet {
        let updated = (slots[slot] ?? []).filter { $0.assetId != assetId }
        var next = self
        if updated.isEmpty {
            next.slots.removeValue(forKey: slot)
        } else {
            next.slots[slot] = updated
        }
        return next
    }
}

/// Persisted client-side AO profile (`AoProfile`):
/// multiple named sets per account, one active. Enabled
/// defaults OFF (the trunk's default, D-D261-4).
struct MacClientAoProfile: Equatable {
    var enabled: Bool
    var activeSetId: String
    var sets: [MacClientAoSet]

    static let defaultSetId = "default_ao"

    static let viewerDefaults = MacClientAoProfile(
        enabled: false,
        activeSetId: defaultSetId,
        sets: [MacClientAoSet(id: defaultSetId, name: "Default AO")]
    )

    init(
        enabled: Bool = false,
        activeSetId: String = defaultSetId,
        sets: [MacClientAoSet] = [MacClientAoSet(id: defaultSetId, name: "Default AO")]
    ) {
        self.enabled = enabled
        self.activeSetId = activeSetId
        self.sets = sets
    }

    func activeSet() -> MacClientAoSet {
        sets.first { $0.id == activeSetId } ?? sets.first ?? MacClientAoSet(id: Self.defaultSetId, name: "Default AO")
    }
}

// MARK: - Locomotion + runtime

/// Live avatar locomotion snapshot fed into the
/// controller (`AoLocomotionState`). `forward` / `strafe`
/// / `up` / `turn` are -1 / 0 / +1 (turn: +1 = left).
struct MacClientAoLocomotionState: Equatable {
    var forward: Int = 0
    var strafe: Int = 0
    var up: Int = 0
    var turn: Int = 0
    var isFlying: Bool = false
    var isRunning: Bool = false
    var isSeated: Bool = false
    var isGroundSitting: Bool = false

    /// Slot detection (`detectSlot`), precedence verbatim:
    /// seated → ground-sit → flying (up / move / hover) →
    /// jump / crouch → run / walk → turn → stand.
    func detectSlot() -> MacClientAoSlot {
        if isSeated { return .sit }
        if isGroundSitting { return .groundSit }
        if isFlying {
            if up > 0 { return .flyUp }
            if up < 0 { return .flyDown }
            if forward != 0 || strafe != 0 { return .fly }
            return .hover
        }
        if up > 0 { return .jump }
        if up < 0 { return .crouch }
        if forward != 0 || strafe != 0 { return isRunning ? .run : .walk }
        if turn > 0 { return .turnLeft }
        if turn < 0 { return .turnRight }
        return .stand
    }
}

/// Live UI telemetry for the pane (`AoRuntimeState`).
struct MacClientAoRuntimeState: Equatable {
    var enabled: Bool = false
    var activeSetId: String = MacClientAoProfile.defaultSetId
    var activeSetName: String = "Default AO"
    var detectedSlot: MacClientAoSlot = .stand
    var playingAssetId: UUID? = nil
    var playingName: String? = nil
}

// MARK: - Controller (trunk verbatim)

/// Pure state machine for the client-side Animation
/// Overrider (`ClientAoController`). Translates
/// locomotion state changes and stand-cycle intervals
/// into minimal `(assetId, start)` diffs so the adapter
/// never spams redundant packets or leaks stuck
/// animations. No framework, no I/O — the adapter owns
/// the send.
///
/// `randomIndex` picks the next stand when shuffling:
/// the trunk's `Random.nextInt(count)` with the
/// no-immediate-repeat rule (a pick equal to the current
/// index advances one). Inject a deterministic closure
/// for tests; the default is the system RNG.
final class MacClientAoController {
    private var playingAssetId: UUID? = nil
    private var playingName: String? = nil
    /// Written on every evaluate, never read — kept for
    /// fidelity with the trunk, which does the same.
    private var lastSlot: MacClientAoSlot = .stand
    private var standIndex: Int = 0
    private var lastStandSwitchMs: Int64 = 0

    private let randomIndex: (Int) -> Int

    init(randomIndex: @escaping (Int) -> Int = { Int.random(in: 0..<$0) }) {
        self.randomIndex = randomIndex
    }

    func currentPlayingAssetId() -> UUID? { playingAssetId }

    /// Evaluate `profile` against `locomotion` at `nowMs`
    /// (milliseconds) and return the `(assetId, start)`
    /// diffs plus the updated runtime state. At most two
    /// diffs: stop the previous asset, start the new one.
    func evaluate(
        profile: MacClientAoProfile,
        locomotion: MacClientAoLocomotionState,
        nowMs: Int64,
        forceNextStand: Bool = false
    ) -> (updates: [(UUID, Bool)], runtime: MacClientAoRuntimeState) {
        let activeSet = profile.activeSet()
        let slot = locomotion.detectSlot()
        lastSlot = slot

        if !profile.enabled {
            let stopList = stopCurrent()
            return (stopList, MacClientAoRuntimeState(
                enabled: false,
                activeSetId: activeSet.id,
                activeSetName: activeSet.name,
                detectedSlot: slot,
                playingAssetId: nil,
                playingName: nil))
        }

        // Smart Sit Override: sitting on furniture with
        // overrideSits off yields to the furniture pose.
        if slot == .sit && !activeSet.overrideSits {
            let stopList = stopCurrent()
            return (stopList, MacClientAoRuntimeState(
                enabled: true,
                activeSetId: activeSet.id,
                activeSetName: activeSet.name,
                detectedSlot: slot,
                playingAssetId: nil,
                playingName: nil))
        }

        let desired = selectAnimationForSlot(activeSet, slot: slot, nowMs: nowMs, forceNextStand: forceNextStand)
        var updates: [(UUID, Bool)] = []
        if let desired {
            if desired.assetId != playingAssetId {
                if let prev = playingAssetId { updates.append((prev, false)) }
                updates.append((desired.assetId, true))
                playingAssetId = desired.assetId
                playingName = desired.name
                if slot == .stand {
                    lastStandSwitchMs = nowMs
                }
            }
        } else {
            updates += stopCurrent()
        }

        return (updates, MacClientAoRuntimeState(
            enabled: true,
            activeSetId: activeSet.id,
            activeSetName: activeSet.name,
            detectedSlot: slot,
            playingAssetId: playingAssetId,
            playingName: playingName))
    }

    /// Stop any active override cleanly (e.g. on
    /// disconnect or logout). The adapter sends the diff
    /// while a session is still attached; on detach the
    /// core clears its own animations anyway.
    func reset() -> [(UUID, Bool)] { stopCurrent() }

    private func stopCurrent() -> [(UUID, Bool)] {
        guard let prev = playingAssetId else { return [] }
        playingAssetId = nil
        playingName = nil
        return [(prev, false)]
    }

    private func selectAnimationForSlot(
        _ set: MacClientAoSet,
        slot: MacClientAoSlot,
        nowMs: Int64,
        forceNextStand: Bool
    ) -> MacClientAoAnimEntry? {
        let candidates = resolveFallbackCandidates(set, slot: slot)
        if candidates.isEmpty { return nil }
        if slot != .stand || candidates.count == 1 {
            return candidates[0]
        }

        let cycleMs = Int64(max(5, min(600, set.standCycleSeconds))) * 1_000
        let curIdx = candidates.firstIndex { $0.assetId == playingAssetId } ?? -1
        if curIdx >= 0 && !forceNextStand && (nowMs - lastStandSwitchMs) < cycleMs {
            return candidates[curIdx]
        }

        let nextIdx: Int
        if set.randomizeStands && candidates.count > 1 {
            var pick = randomIndex(candidates.count)
            if pick == curIdx { pick = (pick + 1) % candidates.count }
            nextIdx = pick
        } else {
            if curIdx >= 0 {
                standIndex = (curIdx + 1) % candidates.count
            } else {
                standIndex = standIndex % candidates.count
            }
            nextIdx = standIndex
        }
        lastStandSwitchMs = nowMs
        return candidates[nextIdx]
    }

    /// Fallback chain (`resolveFallbackCandidates`):
    /// RUN → WALK; FLY_UP / FLY_DOWN → FLY else HOVER;
    /// HOVER → FLY; TURN_LEFT / TURN_RIGHT → STAND.
    private func resolveFallbackCandidates(_ set: MacClientAoSet, slot: MacClientAoSlot) -> [MacClientAoAnimEntry] {
        let direct = set.animationsFor(slot)
        if !direct.isEmpty { return direct }
        switch slot {
        case .run:
            return set.animationsFor(.walk)
        case .flyUp, .flyDown:
            let fly = set.animationsFor(.fly)
            return fly.isEmpty ? set.animationsFor(.hover) : fly
        case .hover:
            return set.animationsFor(.fly)
        case .turnLeft, .turnRight:
            return set.animationsFor(.stand)
        default:
            return []
        }
    }
}

// MARK: - Codec (AoCodec, byte-compatible)

/// Compact, dependency-free wire codec for persisting
/// `MacClientAoProfile` (`AoCodec` in
/// `PresenceAndAo.kt`). Structured line records:
///
///     v=1
///     enabled=<true|false>
///     active=<set id>
///     set|<id>|<name>|<standCycleSeconds>|<randomizeStands>|<overrideSits>
///     anim|<set id>|<SLOT>|<itemId>|<assetId>|<name>
///
/// Escaping is verbatim: `\` → `\\`, `|` → `\p`,
/// newline → `\n`, carriage return dropped on encode.
/// The format is IDENTICAL to the trunk's — a profile
/// file copied from Android decodes as-is (set ids stay
/// lowercase there; they are opaque strings here), and
/// a file written here decodes on Android. The macOS
/// home for the file is
/// `~/Library/Application Support/Linkpoint/ClientAo/<account>/ao_profile.txt`
/// (see `MacClientAoFile`); the trunk keeps the same
/// string in SharedPreferences under
/// `ao_profile_<sanitized-account>`.
enum MacClientAoCodec {
    private static func esc(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        for ch in s {
            switch ch {
            case "\\": out += "\\\\"
            case "|": out += "\\p"
            case "\n": out += "\\n"
            case "\r": break
            default: out.append(ch)
            }
        }
        return out
    }

    private static func unesc(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        var idx = s.startIndex
        while idx < s.endIndex {
            let ch = s[idx]
            if ch == "\\" {
                let next = s.index(after: idx)
                if next < s.endIndex {
                    switch s[next] {
                    case "\\": out.append("\\")
                    case "p": out.append("|")
                    case "n": out.append("\n")
                    default: out.append(s[next])
                    }
                    idx = s.index(after: next)
                } else {
                    idx = next
                }
            } else {
                out.append(ch)
                idx = s.index(after: idx)
            }
        }
        return out
    }

    static func encode(_ profile: MacClientAoProfile) -> String {
        var lines: [String] = []
        lines.append("v=1")
        lines.append("enabled=\(profile.enabled)")
        lines.append("active=\(esc(profile.activeSetId))")
        for set in profile.sets {
            lines.append("set|\(esc(set.id))|\(esc(set.name))|\(set.standCycleSeconds)|\(set.randomizeStands)|\(set.overrideSits)")
            for slot in MacClientAoSlot.allCases {
                for entry in set.animationsFor(slot) {
                    lines.append("anim|\(esc(set.id))|\(slot.rawValue)|\(entry.itemId.uuidString.lowercased())|\(entry.assetId.uuidString.lowercased())|\(esc(entry.name))")
                }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Decode; malformed lines are skipped, never fatal
    /// (the trunk's rule). Empty / blank input → the
    /// viewer defaults. Unknown slots are skipped; a set
    /// id that never appears in a `set|` line drops its
    /// `anim|` lines.
    static func decode(_ raw: String?) -> MacClientAoProfile {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .viewerDefaults
        }
        var enabled = false
        var activeId = MacClientAoProfile.defaultSetId
        var setOrder: [String] = []
        var setsById: [String: MacClientAoSet] = [:]

        for line in raw.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(line)
            if line.hasPrefix("enabled=") {
                let value = String(line.dropFirst("enabled=".count)).trimmingCharacters(in: .whitespaces)
                enabled = (value == "true")
            } else if line.hasPrefix("active=") {
                activeId = unesc(String(line.dropFirst("active=".count)))
            } else if line.hasPrefix("set|") {
                let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
                guard parts.count >= 6 else { continue }
                let rawId = unesc(parts[1])
                let id = rawId.trimmingCharacters(in: .whitespaces).isEmpty ? UUID().uuidString.lowercased() : rawId
                let rawName = unesc(parts[2])
                let name = rawName.trimmingCharacters(in: .whitespaces).isEmpty ? "AO Set" : rawName
                let cycle = Int(parts[3]).map { max(5, min(600, $0)) } ?? 30
                let rand = (parts[4] == "true")
                let sits = (parts[5] == "true")
                setsById[id] = MacClientAoSet(id: id, name: name, standCycleSeconds: cycle, randomizeStands: rand, overrideSits: sits)
                setOrder.append(id)
            } else if line.hasPrefix("anim|") {
                let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
                guard parts.count >= 6 else { continue }
                let setId = unesc(parts[1])
                guard let slot = MacClientAoSlot.fromKey(parts[2]) else { continue }
                guard let itemId = UUID(uuidString: parts[3]) else { continue }
                guard let assetId = UUID(uuidString: parts[4]) else { continue }
                let rawName = unesc(parts[5])
                let name = rawName.trimmingCharacters(in: .whitespaces).isEmpty ? "Animation" : rawName
                guard var existing = setsById[setId] else { continue }
                existing = existing.withAnimationAdded(slot: slot, entry: MacClientAoAnimEntry(itemId: itemId, assetId: assetId, name: name))
                setsById[setId] = existing
            }
        }

        var sets = setOrder.compactMap { setsById[$0] }
        if sets.isEmpty {
            sets = [MacClientAoSet(id: MacClientAoProfile.defaultSetId, name: "Default AO")]
        }
        let resolvedActive = sets.contains { $0.id == activeId } ? activeId : sets[0].id
        return MacClientAoProfile(enabled: enabled, activeSetId: resolvedActive, sets: sets)
    }
}
