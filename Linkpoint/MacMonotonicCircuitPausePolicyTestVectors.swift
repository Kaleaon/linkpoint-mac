import Foundation

// Mirror cycle 481 pinned vectors: monotonic circuit
// pings + AgentPause lifecycle (Android PR #233;
// MonotonicCircuitAndPauseTest semantics, translated to
// macOS multi-window/hide/occlusion/sleep parameters).
// Pure Foundation; on this VM verified by the python
// mirror in docs/MIRROR-CYCLE-481.md (no Xcode —
// UNVERIFIED-ON-APPLE).

enum MacMonotonicCircuitPausePolicyTestVectors {
    static func pinnedVectors481() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias P = MacMonotonicCircuitPausePolicy

        // Constants + wire ids.
        out["constants"] = P.pingIntervalMs == 5_000
            && P.pingSilenceMs == 10_000
            && P.pingTimeoutMs == 5_000
            && P.maxUnansweredPings == 3
            && P.silenceTimeoutMs == 60_000
            && P.backgroundPauseDelayMs == 10_000
            && P.agentUpdateActiveMs == 100
            && P.agentUpdateIdleMs == 1_000
            && P.agentUpdatePausedMs == 2_000
        out["wireIds"] = P.startPingCheckId == 1
            && P.completePingCheckId == 2
            && P.agentPauseId == 0xFFFF_004E
            && P.agentResumeId == 0xFFFF_004F
            && P.reliableFlag == 0x40

        // Pause/resume body: uuid + uuid + serial LE.
        let agent = UUID(
            uuidString: "00112233-4455-6677-8899-aabbccddeeff")!
        let session = UUID(
            uuidString: "ffeeddcc-bbaa-9988-7766-554433221100")!
        let body = P.pauseResumeBody(agentId: agent,
                                     sessionId: session,
                                     serial: 0x0102_0304)
        out["pauseBody"] = body.count == 36
            && Array(body[0..<4]) == [0x00, 0x11, 0x22, 0x33]
            && Array(body[16..<20]) == [0xFF, 0xEE, 0xDD, 0xCC]
            && Array(body[32..<36]) == [0x04, 0x03, 0x02, 0x01]
        out["pingBodies"] =
            P.startPingCheckBody(pingId: 7,
                                 oldestUnacked: 0x0A0B_0C0D)
                == [7, 0x0D, 0x0C, 0x0B, 0x0A]
            && P.startPingCheckBody(pingId: 0, oldestUnacked: 0)
                == [0, 0, 0, 0, 0]
            && P.completePingCheckBody(pingId: 9) == [9]

        // Probe cadence: silence anchor 1_000, probes at
        // +10s/+15s/+20s, timeout at +25s, once only.
        var ping = MacPingScheduler()
        ping.start(nowMs: 1_000)
        out["noProbeBeforeSilence"] =
            ping.tick(nowMs: 10_999, oldestUnacked: 42) == .none
        out["probe1"] =
            ping.tick(nowMs: 11_000, oldestUnacked: 42)
                == .sendStartPingCheck(id: 1, oldestUnacked: 42)
            && ping.unansweredPings == 1 && ping.awaitingPong
        out["noProbeBeforeTimeout"] =
            ping.tick(nowMs: 15_999, oldestUnacked: 42) == .none
        out["probe2"] =
            ping.tick(nowMs: 16_000, oldestUnacked: 43)
                == .sendStartPingCheck(id: 2, oldestUnacked: 43)
        // Matching pong earns RTT; receipt resets all.
        ping.completePingCheck(id: 2, nowMs: 16_250)
        out["pongRtt"] = ping.lastRttMs == 250
            && ping.lastPongMs == 16_250
        ping.packetReceived(nowMs: 16_250)
        out["receiptResets"] = ping.unansweredPings == 0
            && !ping.awaitingPong && !ping.isTimedOut
            && ping.silenceAnchorMs == 16_250
            && ping.tick(nowMs: 26_249, oldestUnacked: 0)
                == .none
        // Three unanswered, then timeout on the 4th tick.
        _ = ping.tick(nowMs: 26_250, oldestUnacked: 0)
        _ = ping.tick(nowMs: 31_250, oldestUnacked: 0)
        let third = ping.tick(nowMs: 36_250, oldestUnacked: 0)
        out["probe3"] =
            third == .sendStartPingCheck(id: 5, oldestUnacked: 0)
            && ping.unansweredPings == 3
        out["noTimeoutEarly"] =
            ping.tick(nowMs: 41_249, oldestUnacked: 0) == .none
            && !ping.isTimedOut
        out["timeoutAt25s"] =
            ping.tick(nowMs: 41_250, oldestUnacked: 0)
                == .timedOut(unanswered: 3)
            && ping.isTimedOut && !ping.awaitingPong
        out["timeoutOnce"] =
            ping.tick(nowMs: 99_000, oldestUnacked: 0) == .none
        // Receipt after timeout revives probing.
        ping.packetReceived(nowMs: 100_000)
        out["reviveAfterTimeout"] = !ping.isTimedOut
            && ping.tick(nowMs: 110_000, oldestUnacked: 0)
                == .sendStartPingCheck(id: 6, oldestUnacked: 0)

        // Stale pong: no RTT, but receipt still resets
        // (pinned Android sharp edge).
        var stale = MacPingScheduler()
        stale.start(nowMs: 0)
        _ = stale.tick(nowMs: 10_000, oldestUnacked: 0)
        stale.completePingCheck(id: 99, nowMs: 10_100)
        out["stalePongNoRtt"] = stale.lastRttMs == -1
            && stale.lastPongMs == 10_100
            && stale.unansweredPings == 1
        stale.packetReceived(nowMs: 10_100)
        out["stalePongReceiptResets"] =
            stale.unansweredPings == 0 && !stale.awaitingPong

        // Rebind resets counters/timeout, fresh anchor.
        var reb = MacPingScheduler()
        reb.start(nowMs: 0)
        _ = reb.tick(nowMs: 10_000, oldestUnacked: 0)
        _ = reb.tick(nowMs: 15_000, oldestUnacked: 0)
        reb.rebind(nowMs: 20_000)
        out["rebindResets"] = reb.unansweredPings == 0
            && reb.silenceAnchorMs == 20_000
            && reb.tick(nowMs: 29_999, oldestUnacked: 0) == .none
            && reb.tick(nowMs: 30_000, oldestUnacked: 0)
                == .sendStartPingCheck(id: 3, oldestUnacked: 0)

        // Disabled probing + custom silence/timeout.
        var off = MacPingScheduler(pingIntervalMs: 0)
        off.start(nowMs: 0)
        out["disabledProbing"] =
            off.tick(nowMs: 1_000_000, oldestUnacked: 0) == .none
        var custom = MacPingScheduler(pingIntervalMs: 2_000,
                                      pingSilenceMs: 3_000,
                                      pingTimeoutMs: 700,
                                      maxUnansweredPings: 1)
        custom.start(nowMs: 0)
        out["customCadence"] =
            custom.tick(nowMs: 2_999, oldestUnacked: 0) == .none
            && custom.tick(nowMs: 3_000, oldestUnacked: 0)
                == .sendStartPingCheck(id: 1, oldestUnacked: 0)
            && custom.tick(nowMs: 3_700, oldestUnacked: 0)
                == .timedOut(unanswered: 1)

        // Ping id wraps 255 -> 0 -> 1 (increment & 0xFF).
        var wrap = MacPingScheduler()
        wrap.start(nowMs: 0)
        var lastId: UInt8 = 0
        var t: Int64 = 10_000
        for _ in 0..<257 {
            if case .sendStartPingCheck(let id, _) =
                wrap.tick(nowMs: t, oldestUnacked: 0) {
                lastId = id
            }
            wrap.packetReceived(nowMs: t)
            t += 10_000
        }
        out["pingIdWraps"] = lastId == 1
            && wrap.lastPingId == 1

        // Wake: short re-anchors, long reports.
        var wakePing = MacPingScheduler()
        wakePing.start(nowMs: 0)
        _ = wakePing.tick(nowMs: 10_000, oldestUnacked: 0)
        out["wakeShort"] =
            wakePing.wake(nowMs: 40_000, sleptMs: 30_000)
                == .reanchored
            && wakePing.unansweredPings == 0
            && wakePing.tick(nowMs: 49_999, oldestUnacked: 0)
                == .none
        out["wakeLong"] =
            wakePing.wake(nowMs: 200_000, sleptMs: 60_000)
                == .longSleep(sleptMs: 60_000)

        // Watchdog: ping timeout beats silence; silence is
        // strictly over 60 s; disconnected never fires.
        out["watchdog"] =
            P.watchdogVerdict(connected: true,
                              pingTimedOut: true,
                              nowMs: 30_000,
                              lastReceivedMs: 0)
                == .disconnectPingTimeout
            && P.watchdogVerdict(connected: true,
                                 pingTimedOut: false,
                                 nowMs: 60_000,
                                 lastReceivedMs: 0) == .keep
            && P.watchdogVerdict(connected: true,
                                 pingTimedOut: false,
                                 nowMs: 60_001,
                                 lastReceivedMs: 0)
                == .disconnectSilence
            && P.watchdogVerdict(connected: false,
                                 pingTimedOut: true,
                                 nowMs: 999_000,
                                 lastReceivedMs: 0) == .keep

        // Visibility aggregation: inactive-but-visible is
        // foreground; hidden / all-occluded / menu-bar
        // only are not.
        out["visibility"] =
            MacWindowVisibility(appHidden: false,
                                visibleWindowCount: 1,
                                occludedOrMinimizedWindowCount: 2,
                                appActive: false)
                .isVisibleForeground
            && !MacWindowVisibility(appHidden: true,
                                    visibleWindowCount: 1,
                                    occludedOrMinimizedWindowCount: 0,
                                    appActive: false)
                .isVisibleForeground
            && !MacWindowVisibility(appHidden: false,
                                    visibleWindowCount: 0,
                                    occludedOrMinimizedWindowCount: 3,
                                    appActive: true)
                .isVisibleForeground
            && !MacWindowVisibility().isVisibleForeground
        out["signalClassification"] =
            !MacLifecycleSignal.appDidResignActive
                .recomputesVisibility
            && !MacLifecycleSignal.appDidBecomeActive
                .recomputesVisibility
            && MacLifecycleSignal.appDidHide.recomputesVisibility
            && MacLifecycleSignal.windowOcclusionChanged
                .recomputesVisibility
            && !MacLifecycleSignal.workspaceDidWake
                .recomputesVisibility

        // Pause debounce: hide arms 10 s, duplicate hide
        // does not restart, tick fires one pause serial 1.
        var life = MacAgentPauseLifecycle()
        _ = life.setConnected(true, nowMs: 0)
        out["hideArms"] =
            life.setVisibleForeground(false, nowMs: 1_000)
                == [.schedulePause(deadlineMs: 11_000)]
            && life.setVisibleForeground(false, nowMs: 5_000)
                == []
            && life.pauseDeadlineMs == 11_000
        out["noPauseEarly"] = life.tick(nowMs: 10_999) == []
            && !life.agentPaused
        out["pauseFires"] = life.tick(nowMs: 11_000)
                == [.sendAgentPause(serial: 1)]
            && life.agentPaused
            && life.tick(nowMs: 20_000) == []
        out["pausedCadence"] =
            life.agentUpdateIntervalMs(activeMovement: false)
                == 2_000
            && life.agentUpdateIntervalMs(activeMovement: true)
                == 100
        // Unhide resumes serial 2 + immediate update.
        out["resumeFires"] =
            life.setVisibleForeground(true, nowMs: 21_000)
                == [.sendAgentResume(serial: 2),
                    .sendAgentUpdateNow]
            && !life.agentPaused
            && life.agentUpdateIntervalMs(activeMovement: false)
                == 1_000

        // Return before deadline cancels, no pause/resume.
        var brief = MacAgentPauseLifecycle()
        _ = brief.setConnected(true, nowMs: 0)
        _ = brief.setVisibleForeground(false, nowMs: 0)
        out["briefHideCancels"] =
            brief.setVisibleForeground(true, nowMs: 9_999)
                == [.cancelPauseTimer]
            && brief.tick(nowMs: 10_000) == []
            && brief.serial == 0 && !brief.agentPaused

        // Hidden while disconnected: no timer; connecting
        // while hidden arms it (arrival reschedule).
        var disc = MacAgentPauseLifecycle()
        out["hiddenDisconnectedNoTimer"] =
            disc.setVisibleForeground(false, nowMs: 0) == []
            && disc.setConnected(true, nowMs: 2_000)
                == [.schedulePause(deadlineMs: 12_000)]
        // Disconnect during debounce drops the deadline.
        out["disconnectDropsTimer"] =
            disc.setConnected(false, nowMs: 3_000)
                == [.cancelPauseTimer]
            && disc.tick(nowMs: 12_000) == []
            && !disc.agentPaused

        // Pause then disconnect: state clears, unhide
        // sends no resume (no live circuit).
        var gone = MacAgentPauseLifecycle()
        _ = gone.setConnected(true, nowMs: 0)
        _ = gone.setVisibleForeground(false, nowMs: 0)
        _ = gone.tick(nowMs: 10_000)
        _ = gone.setConnected(false, nowMs: 11_000)
        out["disconnectClearsPause"] = !gone.agentPaused
            && gone.setVisibleForeground(true, nowMs: 12_000)
                == []

        // New circuit while hidden: pause resets, timer
        // re-arms, next pause takes the next serial.
        var tele = MacAgentPauseLifecycle()
        _ = tele.setConnected(true, nowMs: 0)
        _ = tele.setVisibleForeground(false, nowMs: 0)
        _ = tele.tick(nowMs: 10_000)
        out["newCircuitRearms"] =
            tele.resetForNewCircuit(nowMs: 15_000)
                == [.schedulePause(deadlineMs: 25_000)]
            && !tele.agentPaused
            && tele.tick(nowMs: 25_000)
                == [.sendAgentPause(serial: 2)]

        // Sleep/wake: short sleep + visible + paused
        // resumes; still hidden stays paused; long sleep
        // reports and clears without a fictional resume.
        var slept = MacAgentPauseLifecycle()
        _ = slept.setConnected(true, nowMs: 0)
        _ = slept.setVisibleForeground(false, nowMs: 0)
        _ = slept.tick(nowMs: 10_000)
        slept.willSleep(nowMs: 20_000)
        out["wakeStillHiddenStaysPaused"] =
            slept.didWake(nowMs: 40_000) == []
            && slept.agentPaused
        _ = slept.setVisibleForeground(true, nowMs: 41_000)
        _ = slept.setVisibleForeground(false, nowMs: 42_000)
        _ = slept.tick(nowMs: 52_000)
        slept.willSleep(nowMs: 53_000)
        out["wakeLongSleepReports"] =
            slept.didWake(nowMs: 200_000)
                == [.wakeAfterLongSleep(sleptMs: 147_000)]
            && !slept.agentPaused

        return out
    }
}
