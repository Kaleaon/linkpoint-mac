import Foundation

// Mirror cycle 518 (macOS): Android PR #393 presence
// surfaces. UNVERIFIED-ON-APPLE: no Xcode on this VM;
// vectors pinned, balance-checked, replica-checked.

enum MacPresenceSurfaces518TestVectors {
    static func pinnedVectors518() -> [String: Bool] {
        typealias P = MacPresenceSurfaces518
        typealias S = P.Snapshot
        var out: [String: Bool] = [:]

        out["constants"] = P.defaultMinIntervalMs == 750
            && P.periodicReloadIntervalSeconds == 0
            && P.unreadBadgeCap == 99
            && P.persistenceSuiteName == "linkpoint_session_presence"

        // Normalization + OFFLINE.
        out["offlineNormalizes"] = S(
            connected: false, regionName: "Ahern", onlineFriendsCount: 3,
            unreadImCount: 2, voiceActive: true, voiceMuted: true,
            presenceStatus: .away
        ).normalized() == S.offline
        out["trimAndClamp"] = S(
            connected: true, regionName: "  Morris  ",
            onlineFriendsCount: -1, unreadImCount: -2
        ).normalized() == S(connected: true, regionName: "Morris")
        out["blankRegionNil"] = S(connected: true, regionName: "   ")
            .normalized().regionName == nil
        out["mutedClearedWhenVoiceOff"] = S(
            connected: true, voiceActive: false, voiceMuted: true
        ).normalized().voiceMuted == false
        out["isAwayBusy"] = S(connected: true, presenceStatus: .busy).isAway
            && S(connected: true, presenceStatus: .away).isAway
            && !S(connected: true, presenceStatus: .online).isAway
            && !S(connected: false, presenceStatus: .away).isAway

        // Throttler: dedupe, trailing coalesce, flush gate.
        var throttler = P.Throttler(minIntervalMs: 1_000)
        let initial = S(connected: true, regionName: "Ahern", onlineFriendsCount: 2)
        out["firstEmits"] = throttler.submit(initial, nowMs: 10_000) == initial
        out["duplicateSuppressed"] = throttler.submit(initial, nowMs: 10_100) == nil
        out["churnDeferred"] = throttler.submit(
            initial.withFriends(4), nowMs: 10_200) == nil
            && throttler.submit(initial.withFriends(7), nowMs: 10_500) == nil
            && throttler.hasPending
        out["flushNotDue"] = throttler.flushIfDue(nowMs: 10_999) == nil
        out["flushTrailingLatest"] = throttler.flushIfDue(nowMs: 11_000)
            == initial.withFriends(7) && !throttler.hasPending

        // Immediate bypasses (750 ms default window).
        var bypass = P.Throttler(minIntervalMs: 5_000)
        let base = S(connected: true, regionName: "Ahern")
        _ = bypass.submit(base, nowMs: 1_000)
        let moved = S(connected: true, regionName: "Morris")
        out["regionBypass"] = bypass.submit(moved, nowMs: 1_050) == moved
        let withIm = S(connected: true, regionName: "Morris", unreadImCount: 2)
        out["unreadIncreaseBypass"] = bypass.submit(withIm, nowMs: 1_100) == withIm
        let readIm = S(connected: true, regionName: "Morris", unreadImCount: 1)
        out["unreadDecreaseThrottled"] = bypass.submit(readIm, nowMs: 1_150) == nil
        var voice = P.Throttler(minIntervalMs: 5_000)
        let live = S(connected: true, voiceActive: true)
        _ = voice.submit(live, nowMs: 0)
        let muted = S(connected: true, voiceActive: true, voiceMuted: true)
        out["muteBypass"] = voice.submit(muted, nowMs: 50) == muted
        let away = S(
            connected: true, voiceActive: true, voiceMuted: true,
            presenceStatus: .away)
        out["awayBypass"] = voice.submit(away, nowMs: 100) == away
        out["disconnectBypassOffline"] = voice.submit(
            S(connected: false), nowMs: 150) == S.offline
        out["forceImmediate"] = bypass.submit(
            readIm, nowMs: 1_200, forceImmediate: true) == readIm

        // Presentation strings.
        let offlineModel = P.presentation(.offline)
        out["presentationOffline"] = offlineModel.regionTitle == "Offline"
            && offlineModel.statusBadge == "Offline"
            && offlineModel.friendsSummary == "—"
            && offlineModel.unreadImBadge == nil
            && !offlineModel.isConnected
        out["presentationUnknownRegion"] = P.presentation(
            S(connected: true)).regionTitle == "—"
        out["presentationOneFriend"] = P.presentation(
            S(connected: true, onlineFriendsCount: 1)
        ).friendsSummary == "1 friend online"
        out["presentationManyFriends"] = P.presentation(
            S(connected: true, onlineFriendsCount: 5)
        ).friendsSummary == "5 friends online"
        out["badgeCap"] = P.presentation(
            S(connected: true, unreadImCount: 100)).unreadImBadge == "99+"
            && P.presentation(
                S(connected: true, unreadImCount: 99)).unreadImBadge == "99"
            && P.presentation(
                S(connected: true, unreadImCount: 0)).unreadImBadge == nil
        out["presentationBusyBadge"] = P.presentation(
            S(connected: true, presenceStatus: .busy)).statusBadge == "Busy"
        out["redactRegion"] = P.presentation(
            S(connected: true, regionName: "Morris"), redactRegion: true
        ).regionTitle == "—"
        // Stale persisted snapshot: app not running → offline.
        out["staleWhenAppDead"] = P.presentation(
            S(connected: true, regionName: "Morris", unreadImCount: 3),
            appRunning: false
        ) == offlineModel

        // Destinations: wire values, case/space tolerant.
        out["destinations"] = P.Destination.allCases.map { $0.wireValue }
            == ["world", "chat", "people"]
            && P.Destination.fromWireValue(" Chat ") == .chat
            && P.Destination.fromWireValue("PEOPLE") == .people
            && P.Destination.fromWireValue("settings") == nil
            && P.Destination.fromWireValue(nil) == nil
        out["windowOpenOrFocus"] = P.Destination.allCases.allSatisfy {
            P.windowAction(for: $0) == .openOrFocusExisting
        }

        // Voice control table.
        out["voiceOffline"] = P.voiceControl(.offline).state == .unavailable
            && P.voiceControl(.offline).subtitle == "Offline"
            && !P.voiceControl(.offline).isEnabled
        out["voiceOff"] = P.voiceControl(S(connected: true)).subtitle == "Voice off"
            && P.voiceControl(S(connected: true)).state == .unavailable
        out["voiceLive"] = P.voiceControl(
            S(connected: true, voiceActive: true)).state == .active
            && P.voiceControl(
                S(connected: true, voiceActive: true)).subtitle == "Mic live"
            && P.voiceControl(
                S(connected: true, voiceActive: true)).symbolName == "mic"
        out["voiceMuted"] = P.voiceControl(
            S(connected: true, voiceActive: true, voiceMuted: true)
        ).state == .inactive
            && P.voiceControl(
                S(connected: true, voiceActive: true, voiceMuted: true)
            ).subtitle == "Muted"

        // Away control table + toggle cycle.
        out["awayOffline"] = P.awayControl(.offline).state == .unavailable
            && P.awayControl(.offline).subtitle == "Offline"
        out["awayOnline"] = P.awayControl(S(connected: true)).state == .inactive
            && P.awayControl(S(connected: true)).subtitle == "Online"
        out["awayAway"] = P.awayControl(
            S(connected: true, presenceStatus: .away)).state == .active
            && P.awayControl(
                S(connected: true, presenceStatus: .away)).label == "Linkpoint Away"
        out["awayBusy"] = P.awayControl(
            S(connected: true, presenceStatus: .busy)).state == .active
            && P.awayControl(
                S(connected: true, presenceStatus: .busy)).label == "Linkpoint Busy"
        out["nextAwayCycle"] = P.nextAwayToggleStatus(.online) == .away
            && P.nextAwayToggleStatus(.away) == .online
            && P.nextAwayToggleStatus(.busy) == .online

        // Click targets: no-op when unavailable/offline.
        out["voiceToggleTargets"] = P.voiceToggleTargetMuted(.offline) == nil
            && P.voiceToggleTargetMuted(S(connected: true)) == nil
            && P.voiceToggleTargetMuted(
                S(connected: true, voiceActive: true)) == true
            && P.voiceToggleTargetMuted(
                S(connected: true, voiceActive: true, voiceMuted: true)) == false
        out["awayToggleTargets"] = P.awayToggleTarget(.offline) == nil
            && P.awayToggleTarget(S(connected: true)) == .away
            && P.awayToggleTarget(
                S(connected: true, presenceStatus: .busy)) == .online
            && P.awayToggleTarget(S(connected: true), appRunning: false) == nil

        // Menu bar model + push-only reload.
        let menu = P.menuBarModel(S(
            connected: true, regionName: "Morris", onlineFriendsCount: 2,
            unreadImCount: 3))
        out["menuBarConnected"] = menu.badgeText == "3"
            && menu.accessibilityLabel
                == "Linkpoint Online, Morris, 2 friends online, 3 unread IMs"
        out["menuBarOffline"] = P.menuBarModel(.offline).badgeText == nil
            && P.menuBarModel(.offline).accessibilityLabel == "Linkpoint Offline"
        out["pushOnlyReload"] = P.shouldReloadSystemSurfaces(published: initial)
            && !P.shouldReloadSystemSurfaces(published: nil)

        return out
    }
}

private extension MacPresenceSurfaces518.Snapshot {
    func withFriends(_ count: Int) -> MacPresenceSurfaces518.Snapshot {
        var copy = self
        copy.onlineFriendsCount = count
        return copy
    }
}
