import Foundation

// Mirror cycle 496 (macOS) — Android PR #232 "Use static
// avatar_lad table and AgentPreferences hover height"
// (merge cc6ee392, head 0ea57787, 15 files). Pure value
// policy; live cap POST / circuit send stay session-layer
// (base U-67). Credited prior macOS work, not duplicated:
// cycle 487 shape editor (249-byte payload, slider contract),
// 488 appearance wire (bounding-size estimate, hover item
// bytes), 489 IDX_HEIGHT=25/id 33 + baked slots, QuickPrefs
// hover persistence/clamp/snap. Residual mirrored here:
// hover routed via AgentPreferences (never visual-param
// bytes, never AgentSetAppearance), single hover source for
// the rig, transmitted-param table validation + lookup,
// serverVisualParamsReceived/authoritative adoption guard,
// actual bounding-size preference with validation, teardown
// clearing override + pending sync.
//
// PR body vs patch: body claims count 218->254, 17 curated
// sliders, IDX_HOVER removed (byte 50). The patch does none
// of that: STANDARD_PARAM_COUNT stays 249, IDX_HOVER stays
// 248 (id 11001) as a constant, byte 50 is Hair Sides
// (id 134), TRANSMITTED_PARAM_IDS is built from the existing
// wire-params table. Mirrored the patch, not the body.
//
// Android defects NOT copied: (1) NaN survives coerceIn and
// is stored/posted — non-finite rejected here; (2) override
// set before selfId check, stale across sessions — no self,
// no override; (3) cap-absent / POST failure silently drops
// sync — pending value retained for retry, local offset kept;
// (4) transmitted table built by enumeration while lookup
// uses declared wireIndex, unvalidated — table must be a
// 249-permutation or it is rejected whole; (5) bounding size
// has no upper bound — implausible sizes fall back;
// (6) reactive adoption keyed only on dirtySlots — any local
// edit (params or slots) blocks adoption; (7) incoming
// params longer than 249 kept long — normalized to exactly
// 249 (pad from defaults, truncate excess).
//
// macOS translation: one policy owned by the session actor,
// shared by resizable Appearance windows/inspectors and the
// menu-bar Avatar menu; slider+stepper and keyboard arrows
// submit intents, Cmd-0 resets hover; windows never mutate
// pending-sync state. No iOS/Android shell code copied.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

struct MacVec3_496: Equatable {
    var x: Float; var y: Float; var z: Float
    static let defaultBounding = MacVec3_496(x: 0.45, y: 0.6, z: 1.75)
    /// Android rule (>0.01, finite) plus an upper sanity bound.
    var isPlausibleBounding: Bool {
        [x, y, z].allSatisfy { $0.isFinite && $0 > 0.01 && $0 <= 10 }
    }
}

enum MacHoverDecision496: Equatable {
    case rejectedNonFinite
    case noSelf
    /// Apply locally only; `pendingSync` = value awaiting a
    /// cap/connection retry (nil when sync not requested).
    case localOnly(hover: Float, pendingSync: Float?)
    /// POST {"hover_height": hover} as LLSD XML to the
    /// AgentPreferences cap. Never mutate visual params,
    /// never send AgentSetAppearance. `generation` supersedes
    /// any earlier in-flight POST.
    case postAgentPreferences(hover: Float, generation: Int)
}

struct MacHoverAgentPreferences496: Equatable {
    static let capName = "AgentPreferences"
    static let payloadKey = "hover_height"
    static let contentType = "application/llsd+xml"
    static let hoverRange: ClosedRange<Float> = -0.5...0.5
    /// Shape-tab slider snap (Android PR #232 UI); QuickPrefs
    /// keeps its own <0.004 snap — both pinned, not conflated.
    static let sliderSnap: Float = 0.015
    static let resetEnabledThreshold: Float = 0.004

    private(set) var override: Float?
    private(set) var pendingSync: Float?
    private(set) var generation: Int = 0

    static func snapped(_ v: Float) -> Float {
        abs(v) < sliderSnap ? 0 : v
    }
    static func resetEnabled(_ v: Float) -> Bool {
        v.isFinite && abs(v) > resetEnabledThreshold
    }
    /// Rig hover: AppearanceHover only, clamped ±2 m;
    /// visual-param bytes (incl. byte 50 / byte 248) never
    /// contribute. Non-finite -> 0.
    static func rigHoverZ(hoverZ: Float) -> Float {
        hoverZ.isFinite ? min(2, max(-2, hoverZ)) : 0
    }

    mutating func setHover(_ meters: Float, hasSelf: Bool,
                           syncToGrid: Bool, connected: Bool,
                           capAvailable: Bool) -> MacHoverDecision496 {
        guard meters.isFinite else { return .rejectedNonFinite }
        guard hasSelf else { return .noSelf }
        let clamped = min(Self.hoverRange.upperBound,
                          max(Self.hoverRange.lowerBound, meters))
        override = clamped
        guard syncToGrid else {
            pendingSync = nil
            return .localOnly(hover: clamped, pendingSync: nil)
        }
        guard connected && capAvailable else {
            pendingSync = clamped
            return .localOnly(hover: clamped, pendingSync: clamped)
        }
        generation += 1
        pendingSync = nil
        return .postAgentPreferences(hover: clamped,
                                     generation: generation)
    }

    /// Cap/connection arrived: flush a retained pending value.
    mutating func flushPending(connected: Bool,
                               capAvailable: Bool) -> MacHoverDecision496? {
        guard let pending = pendingSync, connected, capAvailable
        else { return nil }
        pendingSync = nil
        generation += 1
        return .postAgentPreferences(hover: pending,
                                     generation: generation)
    }

    /// POST outcome: failure retains the value for retry
    /// (local offset stays); a stale generation is ignored.
    mutating func postFinished(generation gen: Int, success: Bool,
                               hover: Float) {
        guard gen == generation, !success else { return }
        pendingSync = hover
    }

    /// Teardown: clear override + pending, invalidate any
    /// in-flight POST generation. Next session inherits none.
    mutating func teardown() {
        override = nil
        pendingSync = nil
        generation += 1
    }

    /// Actual scene bounding size wins, then the computed
    /// estimate, then the default — each validated.
    static func resolveBoundingSize(actual: MacVec3_496?,
                                    computed: MacVec3_496?) -> MacVec3_496 {
        if let actual, actual.isPlausibleBounding { return actual }
        if let computed, computed.isPlausibleBounding { return computed }
        return .defaultBounding
    }
}

/// Transmitted visual-param table (avatar_lad group-0 wire
/// order). Entries are (paramId, declaredWireIndex); valid
/// only as an exact 249-permutation with unique ids.
struct MacTransmittedParams496: Equatable {
    static let standardParamCount = 249
    static let idxHeight = 25        // id 33
    static let idxHairSides = 50     // id 134 — never hover
    static let idxHipLength = 200    // id 842
    static let idxWaistHeight = idxHipLength
    static let idxHover = 248        // id 11001, constant only

    let idsInWireOrder: [Int]
    private let indexById: [Int: Int]

    init?(entries: [(id: Int, wireIndex: Int)]) {
        guard entries.count == Self.standardParamCount else { return nil }
        var byIndex: [Int: Int] = [:]
        var byId: [Int: Int] = [:]
        for e in entries {
            guard (0..<Self.standardParamCount).contains(e.wireIndex),
                  byIndex[e.wireIndex] == nil, byId[e.id] == nil
            else { return nil }
            byIndex[e.wireIndex] = e.id
            byId[e.id] = e.wireIndex
        }
        idsInWireOrder = (0..<Self.standardParamCount).map { byIndex[$0]! }
        indexById = byId
    }

    func wireIndex(forParamId id: Int) -> Int { indexById[id] ?? -1 }
}

/// serverVisualParamsReceived + reactive adoption guard.
enum MacAppearanceAdoption496 {
    /// Sticky once authoritative non-empty params arrive;
    /// a local (non-authoritative) apply never sets it.
    static func serverParamsReceived(previous: Bool,
                                     authoritative: Bool,
                                     visualParamsEmpty: Bool) -> Bool {
        previous || (authoritative && !visualParamsEmpty)
    }

    /// Adopt incoming params into the editor only when the
    /// user has no local edits of any kind and they differ.
    /// Normalized to exactly 249: pad from `defaults`,
    /// truncate excess. Nil = keep local editor state.
    static func adopt(incoming: [UInt8], current: [UInt8],
                      defaults: [UInt8], hasLocalEdits: Bool) -> [UInt8]? {
        guard !incoming.isEmpty, !hasLocalEdits,
              incoming != current else { return nil }
        var out = Array(defaults.prefix(MacTransmittedParams496.standardParamCount))
        while out.count < MacTransmittedParams496.standardParamCount {
            out.append(128)
        }
        for (i, b) in incoming.prefix(out.count).enumerated() { out[i] = b }
        return out
    }
}
