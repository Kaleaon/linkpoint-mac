// Test vectors for MacSimTelemetry567 (mirror cycle 567).
// Pure Foundation; runAll() returns failure labels, empty = pass.
// UNVERIFIED-ON-APPLE: no Xcode in this sandbox; balance-checked
// and replica-verified on Linux instead.

import Foundation

public enum MacSimTelemetry567TestVectors {
    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ label: String, _ condition: Bool) {
            if !condition { failures.append(label) }
        }
        check("ids", MacSimStatId567.timeDilation == 0
              && MacSimStatId567.simFps == 1
              && MacSimStatId567.physicsFps == 2
              && MacSimStatId567.agents == 13
              && MacSimStatId567.activeScripts == 15
              && MacSimStatId567.messageLowNumber == 140
              && MacSimStatId567.minTelemetryIntervalMs == 1_000)

        // Encode/decode round-trip (origin test values).
        let packet = MacSimStatsPacket567(
            regionX: 1000, regionY: 1001, regionFlags: 0x10,
            objectCapacity: 15_000,
            stats: [0: 0.98, 1: 44.5, 2: 45.0, 13: 12, 15: 87])
        let decoded = MacSimTelemetry567Policy.decode(
            body: MacSimTelemetry567Policy.encode(packet))
        check("roundtrip-region", decoded?.regionX == 1000
              && decoded?.regionY == 1001
              && decoded?.objectCapacity == 15_000)
        check("roundtrip-stats", decoded?.stats[1] == 44.5
              && decoded?.stats[13] == 12 && decoded?.stats[15] == 87)
        check("decode-short", MacSimTelemetry567Policy.decode(body: [1, 2, 3]) == nil)
        check("decode-no-stats",
              MacSimTelemetry567Policy.decode(body: [UInt8](repeating: 0, count: 16))?.stats.isEmpty == true)
        // Truncated trailing stat dropped, earlier kept.
        var truncated = MacSimTelemetry567Policy.encode(packet)
        truncated.removeLast(3)
        check("decode-truncated",
              MacSimTelemetry567Policy.decode(body: truncated)?.stats.count == 4)
        // Non-finite values omitted on encode and decode.
        let nanPacket = MacSimStatsPacket567(
            regionX: 1, regionY: 2, regionFlags: 0, objectCapacity: 1,
            stats: [1: .nan, 2: .infinity, 13: 3])
        let nanDecoded = MacSimTelemetry567Policy.decode(
            body: MacSimTelemetry567Policy.encode(nanPacket))
        check("nonfinite-dropped", nanDecoded?.stats == [13: 3])

        // Throttle: first accepted, +500 ms rejected, +1000 accepted.
        let empty = MacSimTelemetry567()
        let first = MacSimTelemetry567Policy.merge(
            previous: empty, packet: packet, expectedRegionX: 1000,
            expectedRegionY: 1001, pingRttMs: 42,
            counters: MacCircuitCounters567(sent: 200, resent: 10, lost: 3),
            nowMs: 1_000)
        check("merge-first", first?.simFps == 44.5 && first?.pingRttMs == 42
              && first?.activeAgents == 12 && first?.activeScripts == 87)
        check("merge-throttled", first.flatMap {
            MacSimTelemetry567Policy.merge(
                previous: $0, packet: packet, expectedRegionX: 1000,
                expectedRegionY: 1001, pingRttMs: 42,
                counters: MacCircuitCounters567(), nowMs: 1_500)
        } == nil)
        check("merge-at-1000", first.flatMap {
            MacSimTelemetry567Policy.merge(
                previous: $0, packet: packet, expectedRegionX: 1000,
                expectedRegionY: 1001, pingRttMs: 42,
                counters: MacCircuitCounters567(), nowMs: 2_000)
        } != nil)
        // Wrong-region packet rejected (defect 4).
        check("merge-wrong-region", MacSimTelemetry567Policy.merge(
            previous: empty, packet: packet, expectedRegionX: 9999,
            expectedRegionY: 1001, pingRttMs: nil,
            counters: MacCircuitCounters567(), nowMs: 1_000) == nil)
        // NaN stat keeps previous; dilation clamped to [0, 1].
        let nanMerge = first.flatMap {
            MacSimTelemetry567Policy.merge(
                previous: $0,
                packet: MacSimStatsPacket567(regionX: 1000, regionY: 1001,
                                             regionFlags: 0, objectCapacity: 1,
                                             stats: [1: .nan, 0: 1.7]),
                expectedRegionX: 1000, expectedRegionY: 1001,
                pingRttMs: -5, counters: MacCircuitCounters567(),
                nowMs: 3_000)
        }
        check("merge-nan-keeps-prev", nanMerge?.simFps == 44.5)
        check("merge-dilation-clamp", nanMerge?.timeDilation == 1)
        check("merge-negative-ping-keeps-prev", nanMerge?.pingRttMs == 42)

        // Packet loss: lost/sent only, resends separate (defect 1).
        let counters = MacCircuitCounters567(sent: 200, resent: 10, lost: 3)
        check("loss-ratio", abs(counters.packetLossRatio - 0.015) < 0.0001)
        check("resend-ratio", abs(counters.resendRatio - 0.05) < 0.0001)
        check("loss-zero-sent", MacCircuitCounters567().packetLossRatio == 0)
        check("loss-clamped",
              MacCircuitCounters567(sent: 2, resent: 9, lost: 9).packetLossRatio == 1)

        // Liveness goes stale (defect 2).
        check("live-window", first?.isLive(nowMs: 6_000) == true
              && first?.isLive(nowMs: 6_001) == false
              && empty.isLive(nowMs: 1_000) == false)

        // Formatting matches origin snapshot shape.
        let live = MacSimTelemetry567(simFps: 44.8, timeDilation: 0.99,
                                      pingRttMs: 42, packetLossRatio: 0.015,
                                      updatedAtMs: 5_000)
        let text = live.formatSnapshot(regionName: "Sandbox", nowMs: 5_500)
        check("format-live", text.contains("Region: Sandbox")
              && text.contains("Sim FPS: 44.8")
              && text.contains("Time Dilation: 0.99")
              && text.contains("Ping RTT: 42 ms")
              && text.contains("Packet Loss: 1.5%")
              && !text.contains("(stale)"))
        check("format-stale",
              live.formatSnapshot(regionName: "Sandbox", nowMs: 99_000)
                  .contains("(stale)"))
        let blank = MacSimTelemetry567().formatSnapshot(regionName: nil, nowMs: 0)
        check("format-blank", blank.contains("Sim FPS: —")
              && blank.contains("Ping RTT: —") && blank.contains("Region: —"))

        // macOS panel parameters.
        check("mac-params", MacSimTelemetry567Policy.toggleKeyEquivalent == "s"
              && MacSimTelemetry567Policy.toggleModifiers == ["command", "option"]
              && MacSimTelemetry567Policy.exportRequiresSavePanel
              && MacSimTelemetry567Policy.menuEnabled(live, nowMs: 5_500)
              && !MacSimTelemetry567Policy.menuEnabled(live, nowMs: 99_000))
        return failures
    }
}
