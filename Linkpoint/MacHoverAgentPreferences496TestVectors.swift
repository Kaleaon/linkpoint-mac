import Foundation

// Mirror cycle 496 pinned vectors: PR #232 AgentPreferences
// hover + transmitted-param table (defects not copied).
// Pure Foundation; UNVERIFIED-ON-APPLE (no Xcode).

enum MacHoverAgentPreferences496TestVectors {
    static func pinnedVectors496() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias P = MacHoverAgentPreferences496
        typealias T = MacTransmittedParams496
        typealias A = MacAppearanceAdoption496

        // Hover posts via cap, clamped; generation supersedes.
        var p = P()
        out["postViaCap"] = p.setHover(0.25, hasSelf: true,
            syncToGrid: true, connected: true, capAvailable: true)
            == .postAgentPreferences(hover: 0.25, generation: 1)
        out["clampHigh"] = p.setHover(9, hasSelf: true,
            syncToGrid: true, connected: true, capAvailable: true)
            == .postAgentPreferences(hover: 0.5, generation: 2)
        out["clampLow"] = p.setHover(-9, hasSelf: true,
            syncToGrid: false, connected: true, capAvailable: true)
            == .localOnly(hover: -0.5, pendingSync: nil)
        // Defect 1/2: non-finite rejected, no self = no override.
        var q = P()
        out["nanRejected"] = q.setHover(.nan, hasSelf: true,
            syncToGrid: true, connected: true, capAvailable: true)
            == .rejectedNonFinite && q.override == nil
        out["infRejected"] = q.setHover(.infinity, hasSelf: true,
            syncToGrid: true, connected: true, capAvailable: true)
            == .rejectedNonFinite
        out["noSelfNoOverride"] = q.setHover(0.3, hasSelf: false,
            syncToGrid: true, connected: true, capAvailable: true)
            == .noSelf && q.override == nil
        // Defect 3: cap absent retains pending; flush on arrival.
        out["capAbsentPending"] = q.setHover(0.3, hasSelf: true,
            syncToGrid: true, connected: true, capAvailable: false)
            == .localOnly(hover: 0.3, pendingSync: 0.3)
        out["flushPending"] = q.flushPending(connected: true,
            capAvailable: true)
            == .postAgentPreferences(hover: 0.3, generation: 1)
        out["flushEmptyNil"] = q.flushPending(connected: true,
            capAvailable: true) == nil
        // POST failure retains; stale generation ignored.
        q.postFinished(generation: 1, success: false, hover: 0.3)
        out["failureRetains"] = q.pendingSync == 0.3
        _ = q.flushPending(connected: true, capAvailable: true)
        q.postFinished(generation: 1, success: false, hover: 0.3)
        out["staleGenerationIgnored"] = q.pendingSync == nil
        // Teardown clears override + pending.
        _ = q.setHover(0.2, hasSelf: true, syncToGrid: true,
                       connected: false, capAvailable: false)
        q.teardown()
        out["teardownClears"] = q.override == nil && q.pendingSync == nil
        // Snap / reset / rig single-source.
        out["snap"] = P.snapped(0.014) == 0 && P.snapped(-0.014) == 0
            && P.snapped(0.015) == 0.015
        out["resetEnabled"] = !P.resetEnabled(0.004)
            && P.resetEnabled(0.005) && !P.resetEnabled(.nan)
        out["rigHover"] = P.rigHoverZ(hoverZ: 0.37) == 0.37
            && P.rigHoverZ(hoverZ: 9) == 2
            && P.rigHoverZ(hoverZ: .nan) == 0
        out["capConstants"] = P.capName == "AgentPreferences"
            && P.payloadKey == "hover_height"
            && P.contentType == "application/llsd+xml"

        // Bounding size: actual > computed > default, validated.
        let actual = MacVec3_496(x: 0.52, y: 0.68, z: 1.94)
        let computed = MacVec3_496(x: 0.45, y: 0.6, z: 1.8)
        out["boundingActual"] = P.resolveBoundingSize(
            actual: actual, computed: computed) == actual
        out["boundingComputed"] = P.resolveBoundingSize(
            actual: MacVec3_496(x: 0, y: 0.6, z: 1.8),
            computed: computed) == computed
        out["boundingHugeRejected"] = P.resolveBoundingSize(
            actual: MacVec3_496(x: 999, y: 0.6, z: 1.8),
            computed: nil) == .defaultBounding
        out["boundingNanRejected"] = P.resolveBoundingSize(
            actual: MacVec3_496(x: .nan, y: 0.6, z: 1.8),
            computed: nil) == .defaultBounding

        // Transmitted table: exact 249-permutation only.
        var entries: [(id: Int, wireIndex: Int)] =
            (0..<249).map { (id: 1000 + $0, wireIndex: $0) }
        entries[25] = (id: 33, wireIndex: 25)
        entries[50] = (id: 134, wireIndex: 50)
        entries[200] = (id: 842, wireIndex: 200)
        entries[248] = (id: 11001, wireIndex: 248)
        let table = T(entries: entries.reversed())
        out["tableValidShuffled"] = table != nil
            && table!.idsInWireOrder.count == 249
            && table!.idsInWireOrder[25] == 33
        out["tableLookup"] = table!.wireIndex(forParamId: 33) == 25
            && table!.wireIndex(forParamId: 134) == T.idxHairSides
            && table!.wireIndex(forParamId: 842) == T.idxWaistHeight
            && table!.wireIndex(forParamId: 11001) == T.idxHover
            && table!.wireIndex(forParamId: 424242) == -1
        out["waistIsHip"] = T.idxWaistHeight == T.idxHipLength
            && T.standardParamCount == 249
        var dup = entries; dup[1] = (id: 33, wireIndex: 1)
        out["tableDupIdRejected"] = T(entries: dup) == nil
        var dupIdx = entries; dupIdx[1] = (id: 7777, wireIndex: 0)
        out["tableDupIndexRejected"] = T(entries: dupIdx) == nil
        out["tableShortRejected"] =
            T(entries: Array(entries.dropLast())) == nil

        // Adoption: authoritative/sticky, dirty guard, normalize.
        out["serverParamsSticky"] =
            A.serverParamsReceived(previous: false, authoritative: true,
                                   visualParamsEmpty: false)
            && !A.serverParamsReceived(previous: false,
                                       authoritative: false,
                                       visualParamsEmpty: false)
            && A.serverParamsReceived(previous: true,
                                      authoritative: false,
                                      visualParamsEmpty: true)
        let defaults = [UInt8](repeating: 128, count: 249)
        var incoming = [UInt8](repeating: 90, count: 300)
        incoming[50] = 211
        let adopted = A.adopt(incoming: incoming, current: defaults,
                              defaults: defaults, hasLocalEdits: false)
        out["adoptNormalizes249"] = adopted?.count == 249
            && adopted?[50] == 211
        out["adoptBlockedByEdits"] = A.adopt(
            incoming: incoming, current: defaults,
            defaults: defaults, hasLocalEdits: true) == nil
        let short = A.adopt(incoming: [7, 8], current: defaults,
                            defaults: defaults, hasLocalEdits: false)
        out["adoptPadsFromDefaults"] = short?.count == 249
            && short?[0] == 7 && short?[2] == 128
        out["adoptEmptyOrSameNil"] = A.adopt(
            incoming: [], current: defaults, defaults: defaults,
            hasLocalEdits: false) == nil
            && A.adopt(incoming: defaults, current: defaults,
                       defaults: defaults, hasLocalEdits: false) == nil
        return out
    }
}
