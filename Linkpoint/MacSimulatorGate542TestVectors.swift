// Mirror cycle 542 pinned vectors —
// MacSimulatorGate542. Android PR #374 connection-
// state gating pinned on macOS parameters (shared
// session gate across windows, menu present-but-
// disabled, key-window banner, one announcement per
// episode, local draft/file work ungated).
// UNVERIFIED-ON-APPLE until first Xcode run.

import Foundation

enum MacSimulatorGate542Vectors {
    static func pinnedVectors542() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias S = MacConnectionState542
        typealias G = MacSimulatorGate542
        let down: [S] = [.disconnected, .connecting,
                         .reconnecting]

        // Only CONNECTED dispatches, for both
        // mutating and query simulator actions.
        for state in down {
            check("mutatingGated-\(state)", !G.isEnabled(
                state: state, kind: .simulatorMutating))
            check("queryGated-\(state)", !G.isEnabled(
                state: state, kind: .simulatorQuery))
            check("localUngated-\(state)", G.isEnabled(
                state: state, kind: .localOnly))
        }
        check("connectedMutating", G.isEnabled(
            state: .connected, kind: .simulatorMutating))
        check("connectedQuery", G.isEnabled(
            state: .connected, kind: .simulatorQuery))
        // Prerequisites AND with the gate, never
        // replace it (permissions / canSave / PBR).
        check("prereqBlocksConnected", !G.isEnabled(
            state: .connected, kind: .simulatorMutating,
            prerequisite: false))
        check("prereqBlocksLocal", !G.isEnabled(
            state: .reconnecting, kind: .localOnly,
            prerequisite: false))

        // Confirm dialog survives disconnect; Cancel
        // (Escape) always works.
        check("confirmConnectedValid", G.confirmEnabled(
            state: .connected, validationPassed: true))
        check("confirmReconnecting", !G.confirmEnabled(
            state: .reconnecting, validationPassed: true))
        check("confirmInvalid", !G.confirmEnabled(
            state: .connected, validationPassed: false))
        check("cancelAlways", G.cancelAlwaysEnabled)

        // Banner: key window + open surface + down.
        check("bannerKeyDown", G.bannerVisible(
            state: .reconnecting, surfaceOpen: true,
            windowIsKey: true))
        check("bannerNonKeyHidden", !G.bannerVisible(
            state: .reconnecting, surfaceOpen: true,
            windowIsKey: false))
        check("bannerClosedHidden", !G.bannerVisible(
            state: .reconnecting, surfaceOpen: false,
            windowIsKey: true))
        check("bannerConnectedHidden", !G.bannerVisible(
            state: .connected, surfaceOpen: true,
            windowIsKey: true))
        // State-specific text (Android defect fixed).
        check("bannerTextReconnecting",
            G.bannerText(state: .reconnecting)?
                .hasPrefix("Reconnecting") == true)
        check("bannerTextDisconnected",
            G.bannerText(state: .disconnected)?
                .hasPrefix("Not connected") == true)
        check("bannerTextConnecting",
            G.bannerText(state: .connecting)?
                .hasPrefix("Connecting") == true)
        check("bannerTextConnectedNil",
            G.bannerText(state: .connected) == nil)
        // Per-surface identifiers distinct.
        let ids = MacGateSurface542.allCases.map(
            \.bannerIdentifier)
        check("bannerIdsUnique",
            Set(ids).count == ids.count && ids.count == 5)

        // Disabled reason only for connection gating.
        check("reasonDown", G.disabledReason(
            state: .reconnecting,
            kind: .simulatorMutating) != nil)
        check("reasonConnectedNil", G.disabledReason(
            state: .connected,
            kind: .simulatorMutating) == nil)
        check("reasonLocalNil", G.disabledReason(
            state: .reconnecting, kind: .localOnly) == nil)
        check("reasonPrereqNil", G.disabledReason(
            state: .connected, kind: .simulatorMutating,
            prerequisite: false) == nil)

        // One announcement per episode.
        check("announceDrop", G.shouldAnnounce(
            previous: .connected, current: .reconnecting))
        check("announceStillDown", !G.shouldAnnounce(
            previous: .reconnecting, current: .disconnected))
        check("announceRecover", !G.shouldAnnounce(
            previous: .reconnecting, current: .connected))
        check("announceSteady", !G.shouldAnnounce(
            previous: .connected, current: .connected))

        // Dispatch boundary.
        var status: [String] = []
        var ran = false
        let skipped = try? MacConnectedDispatch542.run(
            state: { .reconnecting },
            onStatus: { status.append($0) }) { ran = true }
        check("dispatchSkipped",
            skipped == .skippedNotConnected && !ran
                && status.count == 1)
        status.removeAll()
        let ok = try? MacConnectedDispatch542.run(
            state: { .connected },
            onStatus: { status.append($0) }) { ran = true }
        check("dispatchRan",
            ok == .dispatched && ran && status.isEmpty)
        // Race: connected at check, throws race error.
        var localRunning = false
        let race = try? MacConnectedDispatch542.run(
            state: { .connected },
            onStatus: { status.append($0) }) {
            throw MacGateError542.disconnectRace
        }
        if let race,
           MacConnectedDispatch542
               .mayApplyLocalMutation(outcome: race) {
            localRunning = true
        }
        check("dispatchRaceCaught",
            race == .caughtDisconnectRace && !localRunning
                && status.count == 1)
        check("mutationOnlyOnSuccess",
            MacConnectedDispatch542.mayApplyLocalMutation(
                outcome: .dispatched)
                && !MacConnectedDispatch542
                    .mayApplyLocalMutation(
                        outcome: .skippedNotConnected))
        // Cancellation and unknown errors propagate.
        var cancelledThrew = false
        do {
            _ = try MacConnectedDispatch542.run(
                state: { .connected }, onStatus: { _ in }) {
                throw MacGateError542.cancelled
            }
        } catch MacGateError542.cancelled {
            cancelledThrew = true
        } catch {}
        check("dispatchCancellationPropagates",
            cancelledThrew)
        struct Boom: Error {}
        var boomThrew = false
        do {
            _ = try MacConnectedDispatch542.run(
                state: { .connected }, onStatus: { _ in }) {
                throw Boom()
            }
        } catch is Boom {
            boomThrew = true
        } catch {}
        check("dispatchUnknownPropagates", boomThrew)
        // Live state is re-read, not a stale snapshot.
        var live: S = .connected
        live = .disconnected
        let stale = try? MacConnectedDispatch542.run(
            state: { live }, onStatus: { _ in }) {
            ran = false
        }
        check("dispatchReadsLiveState",
            stale == .skippedNotConnected && ran)

        // Refresh epochs: once per surface per epoch,
        // session-wide; new epoch on reconnect.
        var refresh = MacGateRefresh542()
        check("epochOpens", refresh.observe(.connected)
            && refresh.epoch == 1)
        check("epochSteady", !refresh.observe(.connected)
            && refresh.epoch == 1)
        check("claimBalance", refresh.claimRefresh(
            surface: .balance, state: .connected,
            surfaceOpen: true))
        check("claimBalanceDeduped", !refresh.claimRefresh(
            surface: .balance, state: .connected,
            surfaceOpen: true))
        check("claimClosedSurface", !refresh.claimRefresh(
            surface: .buildStudio, state: .connected,
            surfaceOpen: false))
        check("claimWorldLinkNever", !refresh.claimRefresh(
            surface: .worldLink, state: .connected,
            surfaceOpen: true))
        check("claimDownRefused", !refresh.claimRefresh(
            surface: .estateTools, state: .reconnecting,
            surfaceOpen: true))
        _ = refresh.observe(.reconnecting)
        check("epochReopens", refresh.observe(.connected)
            && refresh.epoch == 2)
        check("claimAgainNewEpoch", refresh.claimRefresh(
            surface: .balance, state: .connected,
            surfaceOpen: true))
        check("claimLslRequery", refresh.claimRefresh(
            surface: .lslEditor, state: .connected,
            surfaceOpen: true))

        // Catalog: gated vs local pinned per surface,
        // no control in both, queries classified.
        for surface in MacGateSurface542.allCases {
            let g = Set(MacGateCatalog542.gated[surface]
                ?? [])
            let l = Set(MacGateCatalog542.local[surface]
                ?? [])
            check("catalogDisjoint-\(surface)",
                g.isDisjoint(with: l) && !g.isEmpty
                    && !l.isEmpty)
        }
        check("catalogQueryKind",
            MacGateCatalog542.kind(
                surface: .balance,
                control: "refreshBalance")
                == .simulatorQuery)
        check("catalogMutatingKind",
            MacGateCatalog542.kind(
                surface: .lslEditor,
                control: "saveAndCompile")
                == .simulatorMutating)
        check("catalogLocalKind",
            MacGateCatalog542.kind(
                surface: .lslEditor,
                control: "saveDraftToFile") == .localOnly)
        check("catalogUnknownNil",
            MacGateCatalog542.kind(
                surface: .balance, control: "nope") == nil)
        // Every gated control disables while down and
        // every local control stays up (catalog sweep).
        var sweep = true
        for surface in MacGateSurface542.allCases {
            for control in MacGateCatalog542.gated[surface]
                ?? [] {
                guard let kind = MacGateCatalog542.kind(
                    surface: surface, control: control),
                    !G.isEnabled(state: .reconnecting,
                                 kind: kind) else {
                    sweep = false
                    continue
                }
            }
            for control in MacGateCatalog542.local[surface]
                ?? [] {
                guard let kind = MacGateCatalog542.kind(
                    surface: surface, control: control),
                    G.isEnabled(state: .reconnecting,
                                kind: kind) else {
                    sweep = false
                    continue
                }
            }
        }
        check("catalogSweepReconnecting", sweep)

        return failures
    }
}
