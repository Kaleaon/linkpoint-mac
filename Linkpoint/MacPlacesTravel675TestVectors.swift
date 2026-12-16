import Foundation

// MARK: - Places unified-travel vectors (mirror cycle 675)
//
// Pins the Android PR #1047 contract as translated into
// MacPlacesTravel675: 128/128/25 quick-teleport defaults,
// empty-region rejection, RLVA-aware back/forward gating,
// persisted-tab restore, reduced-motion Destinations
// expansion. UNVERIFIED-ON-APPLE.

enum MacPlacesTravel675TestVectors {

    static func runAll() -> Bool {
        typealias T = MacPlacesTravel675

        // Bare region: all defaults (z=25, not the SLURL 30).
        if T.parseQuickTeleport("Da Boom")
            != .init(region: "Da Boom", x: 128, y: 128, z: 25) {
            return false
        }
        // Full Region/x/y/z.
        if T.parseQuickTeleport("Da Boom/10/20/30")
            != .init(region: "Da Boom", x: 10, y: 20, z: 30) {
            return false
        }
        // Missing + unparsable axes default per axis.
        if T.parseQuickTeleport("Da Boom/10")
            != .init(region: "Da Boom", x: 10, y: 128, z: 25) {
            return false
        }
        if T.parseQuickTeleport("Da Boom/x/y/z")
            != .init(region: "Da Boom", x: 128, y: 128, z: 25) {
            return false
        }
        // Out-of-range clamps like the SLURL parser.
        if T.parseQuickTeleport("Da Boom/999/-5/99999")
            != .init(region: "Da Boom", x: 255, y: 0, z: 4095) {
            return false
        }
        // Empty region rejected in every spelling.
        if T.parseQuickTeleport("") != nil { return false }
        if T.parseQuickTeleport("   ") != nil { return false }
        if T.parseQuickTeleport("/10/20/30") != nil { return false }
        if T.parseQuickTeleport("secondlife:///Da_Boom/1/2")
            != .init(region: "Da Boom", x: 1, y: 2, z: 25) {
            return false
        }
        // SLURL spellings; underscores decode to spaces.
        if T.parseQuickTeleport("secondlife://Da_Boom/1/2/3")
            != .init(region: "Da Boom", x: 1, y: 2, z: 3) {
            return false
        }
        if T.parseQuickTeleport(
            "secondlife:///app/teleport/Da%20Boom/4/5")
            != .init(region: "Da Boom", x: 4, y: 5, z: 25) {
            return false
        }
        if T.parseQuickTeleport(
            "https://maps.secondlife.com/secondlife/Da%20Boom/7/8/9")
            != .init(region: "Da Boom", x: 7, y: 8, z: 9) {
            return false
        }
        if T.parseQuickTeleport("hop://grid.example.com/Da Boom/7")
            != .init(region: "Da Boom", x: 7, y: 128, z: 25) {
            return false
        }
        if T.parseQuickTeleport("uri:Da Boom&11&22&33")
            != .init(region: "Da Boom", x: 11, y: 22, z: 33) {
            return false
        }
        // Foreign schemes are not region names.
        if T.parseQuickTeleport("https://example.com/Da Boom") != nil {
            return false
        }
        if T.parseQuickTeleport("javascript:alert") != nil {
            return false
        }

        // Submit gate taxonomy.
        if T.quickTeleportGate(
            input: "", isConnected: true,
            rlvaEnabled: false, canTeleportLocation: true)
            != .unparseable { return false }
        if T.quickTeleportGate(
            input: "Da Boom", isConnected: false,
            rlvaEnabled: false, canTeleportLocation: true)
            != .notConnected { return false }
        if T.quickTeleportGate(
            input: "Da Boom", isConnected: true,
            rlvaEnabled: true, canTeleportLocation: false)
            != .rlvaRestricted { return false }
        if T.quickTeleportGate(
            input: "Da Boom/1/2/3", isConnected: true,
            rlvaEnabled: true, canTeleportLocation: true)
            != .ready(.init(region: "Da Boom", x: 1, y: 2, z: 3)) {
            return false
        }

        // Back/forward: stack + RLVA gate, peek does not mutate.
        let back = MacTeleportHistoryEntry(
            regionName: "Back", regionHandle: 1,
            x: 1, y: 2, z: 3, timestampMs: 100)
        let fwd = MacTeleportHistoryEntry(
            regionName: "Fwd", regionHandle: 2,
            x: 4, y: 5, z: 6, timestampMs: 200)
        var history = MacTeleportHistoryState()
        history.backStack = [back]
        history.forwardStack = [fwd]
        history.recentLocations = [back, fwd]
        if !T.canGoBack(history, isConnected: true,
                        rlvaEnabled: false,
                        canTeleportLocation: false) { return false }
        if T.canGoBack(history, isConnected: true,
                       rlvaEnabled: true,
                       canTeleportLocation: false) { return false }
        if T.canGoForward(history, isConnected: false,
                          rlvaEnabled: false,
                          canTeleportLocation: true) { return false }
        if T.backTarget(history) != back { return false }
        if T.forwardTarget(history) != fwd { return false }
        if history.backStack.count != 1 { return false }
        let empty = MacTeleportHistoryState()
        if T.canGoBack(empty, isConnected: true,
                       rlvaEnabled: false,
                       canTeleportLocation: true) { return false }
        if T.backTarget(empty) != nil { return false }

        // History rows: newest first.
        if T.historyRows(history).map(\.regionName)
            != ["Fwd", "Back"] { return false }

        // Persisted tab restore.
        if T.encodePersistedTab(.history) != "history" {
            return false
        }
        if T.decodePersistedTab("landmarks", destinationsUrl: "")
            != .landmarks { return false }
        if T.decodePersistedTab("destinations", destinationsUrl: "")
            != .favorites { return false }
        if T.decodePersistedTab(
            "destinations",
            destinationsUrl: "https://example.invalid")
            != .destinations { return false }
        if T.decodePersistedTab("bogus", destinationsUrl: "")
            != .favorites { return false }
        if T.decodePersistedTab(nil, destinationsUrl: "")
            != .favorites { return false }

        // Destinations expansion honours Reduce Motion.
        if T.destinationsLayout(tab: .destinations, reduceMotion: false)
            != .expandedFullWidth(animated: true, slimTopBar: true) {
            return false
        }
        if T.destinationsLayout(tab: .destinations, reduceMotion: true)
            != .expandedFullWidth(animated: false, slimTopBar: true) {
            return false
        }
        if T.destinationsLayout(tab: .favorites, reduceMotion: false)
            != .standard { return false }

        return true
    }
}
