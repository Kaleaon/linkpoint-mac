// Linkpoint for macOS — live SimStats telemetry (mirror cycle 567).
//
// Origin: Android PR #540 (merge 7cbeceea) remainder. Cycle 565
// landed the shared state kit (MacStateKit565); this leg mirrors
// the SimStats chunk only: Msg.SimStats (Low 140) decode,
// SimStatId indices, ViewerSession.onSimStats 1 Hz throttle and
// merge, SimTelemetry snapshot formatting, and Circuit packet
// counters. Transactions/offline/routes/screen-parity remainder
// and LocalGrid stay catch-up; #573/#487 still owed.
//
// macOS translation: mouse + keyboard (Command-Option-S toggles
// the statistics panel, Command-C copies the snapshot when the
// panel is key), multi-window resizable UI (one panel per viewer
// window, each bound to that window's region — never a global
// sample shared across windows), menu bar (View > Statistics
// mirrors the toggle, disabled when no live sample), sandbox
// file access (snapshot export only through a user-chosen save
// panel; nothing is written silently). No iOS touch, single
// window, safe-area or Android shell parameters.
//
// Origin defects NOT copied:
//  1. packetLossRatio summed resent + lost over initial sends
//     only, double-counting a packet that was resent and then
//     lost and skewing above the true loss rate. Here loss is
//     lost / initial sends and resend rate is reported
//     separately; both clamped to [0, 1].
//  2. hasLiveSample stayed true forever once updatedAtMs > 0,
//     so a stale sample read as live. Here a sample is live
//     only within staleAfterMs of its update, and formatting
//     marks stale samples.
//  3. NaN/Infinity stat values could survive into the snapshot
//     (only decode filtered finite; direct merge did not).
//     Here non-finite values never replace a previous value.
//  4. onSimStats accepted stats from any region, so a neighbour
//     simulator's SimStats overwrote the current region's
//     telemetry. Here the caller pins the expected region
//     handle (regionX/regionY) and mismatches are rejected.

import Foundation

public enum MacSimStatId567 {
    public static let timeDilation = 0
    public static let simFps = 1
    public static let physicsFps = 2
    public static let agentUpdates = 3
    public static let frameMs = 4
    public static let agents = 13
    public static let activeScripts = 15
    public static let minTelemetryIntervalMs: Int64 = 1_000
    public static let staleAfterMs: Int64 = 5_000
    /// SimStats: Low 140, Trusted, Unencoded (message_template.msg).
    public static let messageLowNumber = 140
}

public struct MacSimStatsPacket567: Equatable {
    public var regionX: UInt32
    public var regionY: UInt32
    public var regionFlags: UInt32
    public var objectCapacity: UInt32
    public var stats: [Int: Float]

    public init(regionX: UInt32, regionY: UInt32, regionFlags: UInt32,
                objectCapacity: UInt32, stats: [Int: Float]) {
        self.regionX = regionX
        self.regionY = regionY
        self.regionFlags = regionFlags
        self.objectCapacity = objectCapacity
        self.stats = stats
    }
}

public struct MacSimTelemetry567: Equatable {
    public var simFps: Float?
    public var timeDilation: Float?
    public var physicsFps: Float?
    public var pingRttMs: Int64?
    public var packetLossRatio: Float
    public var resendRatio: Float
    public var activeAgents: Int?
    public var activeScripts: Int?
    public var regionX: UInt32?
    public var regionY: UInt32?
    public var updatedAtMs: Int64

    public init(simFps: Float? = nil, timeDilation: Float? = nil,
                physicsFps: Float? = nil, pingRttMs: Int64? = nil,
                packetLossRatio: Float = 0, resendRatio: Float = 0,
                activeAgents: Int? = nil, activeScripts: Int? = nil,
                regionX: UInt32? = nil, regionY: UInt32? = nil,
                updatedAtMs: Int64 = 0) {
        self.simFps = simFps
        self.timeDilation = timeDilation
        self.physicsFps = physicsFps
        self.pingRttMs = pingRttMs
        self.packetLossRatio = packetLossRatio
        self.resendRatio = resendRatio
        self.activeAgents = activeAgents
        self.activeScripts = activeScripts
        self.regionX = regionX
        self.regionY = regionY
        self.updatedAtMs = updatedAtMs
    }

    public func isLive(nowMs: Int64) -> Bool {
        updatedAtMs > 0 && nowMs >= updatedAtMs
            && nowMs - updatedAtMs <= MacSimStatId567.staleAfterMs
    }

    public func formatSnapshot(regionName: String?, nowMs: Int64) -> String {
        func fixed(_ value: Float?, _ places: Int) -> String {
            guard let value, value.isFinite else { return "—" }
            return String(format: "%.\(places)f", Double(value))
        }
        let ping = pingRttMs.flatMap { $0 >= 0 ? "\($0) ms" : nil } ?? "—"
        let loss = String(format: "%.1f%%",
                          Double(min(max(packetLossRatio.isFinite ? packetLossRatio : 0, 0), 1) * 100))
        let trimmed = regionName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let region = (trimmed?.isEmpty == false) ? trimmed! : "—"
        var text = "Region: \(region) | Sim FPS: \(fixed(simFps, 1))"
            + " | Time Dilation: \(fixed(timeDilation, 2))"
            + " | Ping RTT: \(ping) | Packet Loss: \(loss)"
        if updatedAtMs > 0 && !isLive(nowMs: nowMs) { text += " (stale)" }
        return text
    }
}

public struct MacCircuitCounters567: Equatable {
    public var sent: Int64 = 0
    public var resent: Int64 = 0
    public var lost: Int64 = 0
    public init(sent: Int64 = 0, resent: Int64 = 0, lost: Int64 = 0) {
        self.sent = sent
        self.resent = resent
        self.lost = lost
    }
    /// Final loss only — resends are not loss (defect 1).
    public var packetLossRatio: Float {
        guard sent > 0 else { return 0 }
        return min(max(Float(lost) / Float(sent), 0), 1)
    }
    public var resendRatio: Float {
        guard sent > 0 else { return 0 }
        return min(max(Float(resent) / Float(sent), 0), 1)
    }
}

public enum MacSimTelemetry567Policy {
    /// Decode a SimStats body: Region block (4 x u32 LE), then a
    /// u8 count of Stat blocks (u32 LE id, f32 LE value).
    /// Truncated trailing stats are dropped; non-finite values
    /// are dropped; a body shorter than the Region block is nil.
    public static func decode(body: [UInt8]) -> MacSimStatsPacket567? {
        guard body.count >= 16 else { return nil }
        func u32(_ offset: Int) -> UInt32 {
            UInt32(body[offset]) | UInt32(body[offset + 1]) << 8
                | UInt32(body[offset + 2]) << 16 | UInt32(body[offset + 3]) << 24
        }
        let count = body.count > 16 ? Int(body[16]) : 0
        var stats: [Int: Float] = [:]
        var offset = 17
        for _ in 0..<count {
            guard offset + 8 <= body.count else { break }
            let id = u32(offset)
            let value = Float(bitPattern: u32(offset + 4))
            if value.isFinite { stats[Int(id)] = value }
            offset += 8
        }
        return MacSimStatsPacket567(regionX: u32(0), regionY: u32(4),
                                    regionFlags: u32(8),
                                    objectCapacity: u32(12), stats: stats)
    }

    /// Encode for tests/simulator use; at most 255 stat blocks,
    /// non-finite values omitted rather than sent.
    public static func encode(_ packet: MacSimStatsPacket567) -> [UInt8] {
        var out: [UInt8] = []
        func put32(_ value: UInt32) {
            out.append(UInt8(value & 0xFF))
            out.append(UInt8((value >> 8) & 0xFF))
            out.append(UInt8((value >> 16) & 0xFF))
            out.append(UInt8((value >> 24) & 0xFF))
        }
        put32(packet.regionX); put32(packet.regionY)
        put32(packet.regionFlags); put32(packet.objectCapacity)
        let entries = packet.stats.filter { $0.value.isFinite }
            .sorted { $0.key < $1.key }.prefix(255)
        out.append(UInt8(entries.count))
        for (id, value) in entries {
            put32(UInt32(bitPattern: Int32(clamping: id)))
            put32(value.bitPattern)
        }
        return out
    }

    /// 1 Hz throttle + merge. Returns nil when throttled or when
    /// the packet's region does not match the pinned region
    /// (defect 4); missing/non-finite stats keep previous values.
    public static func merge(previous: MacSimTelemetry567,
                             packet: MacSimStatsPacket567,
                             expectedRegionX: UInt32?,
                             expectedRegionY: UInt32?,
                             pingRttMs: Int64?,
                             counters: MacCircuitCounters567,
                             nowMs: Int64) -> MacSimTelemetry567? {
        if let expectedRegionX, packet.regionX != expectedRegionX { return nil }
        if let expectedRegionY, packet.regionY != expectedRegionY { return nil }
        if previous.updatedAtMs > 0 {
            let delta = nowMs - previous.updatedAtMs
            if delta >= 0 && delta < MacSimStatId567.minTelemetryIntervalMs {
                return nil
            }
        }
        func stat(_ id: Int) -> Float? {
            guard let value = packet.stats[id], value.isFinite else { return nil }
            return value
        }
        func count(_ id: Int, _ fallback: Int?) -> Int? {
            guard let value = stat(id) else { return fallback }
            return max(0, Int(value.rounded()))
        }
        return MacSimTelemetry567(
            simFps: stat(MacSimStatId567.simFps) ?? previous.simFps,
            timeDilation: stat(MacSimStatId567.timeDilation)
                .map { min(max($0, 0), 1) } ?? previous.timeDilation,
            physicsFps: stat(MacSimStatId567.physicsFps) ?? previous.physicsFps,
            pingRttMs: (pingRttMs.flatMap { $0 >= 0 ? $0 : nil }) ?? previous.pingRttMs,
            packetLossRatio: counters.packetLossRatio,
            resendRatio: counters.resendRatio,
            activeAgents: count(MacSimStatId567.agents, previous.activeAgents),
            activeScripts: count(MacSimStatId567.activeScripts, previous.activeScripts),
            regionX: packet.regionX, regionY: packet.regionY,
            updatedAtMs: nowMs)
    }

    // macOS panel parameters (menu bar + keyboard + resizable
    // per-window panel; export only via user-chosen save panel).
    public static let toggleKeyEquivalent = "s"
    public static let toggleModifiers: [String] = ["command", "option"]
    public static let menuTitle = "Statistics"
    public static let panelMinWidth: Double = 320
    public static let panelMinHeight: Double = 180
    public static let exportRequiresSavePanel = true
    public static func menuEnabled(_ telemetry: MacSimTelemetry567,
                                   nowMs: Int64) -> Bool {
        telemetry.isLive(nowMs: nowMs)
    }
}
