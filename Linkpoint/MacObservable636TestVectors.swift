import Foundation

// Mirror cycle 636 test vectors: @Observable batch 18
// (4 stores). No network, no session attach: every store
// is exercised detached — resets, repeated clears and
// no-session verbs only.

@MainActor
enum MacObservable636TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy636.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy636.migratedAfterBatch == 71)
        check("remaining-approx",
            MacObservablePolicy636.remainingApprox == 25)
        check("suppress-equal",
            MacObservablePolicy636.maySuppressAssignment(
                newEqualsCurrent: true))
        check("no-suppress-unequal",
            !MacObservablePolicy636.maySuppressAssignment(
                newEqualsCurrent: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy636.mayIgnore(
                isReadByView: true))

        // Voice: detached gate honest-unknown, repeated
        // resets and equal setter notes hold state.
        let voice = VoiceSessionAdapter()
        check("voice-detached",
            voice.availability == .unknown
                && voice.parcelVoice == nil
                && voice.voiceState == .idle
                && voice.voiceFailure == nil
                && !voice.voiceIsSpatialChannel
                && voice.voiceParticipants.isEmpty
                && !voice.microphoneMuted
                && voice.parcelJoinDecision == nil)
        voice.setMicrophoneMuted(true)
        voice.setMicrophoneMuted(true)
        voice.noteSelfModeratorMuted(false)
        check("voice-mute", voice.microphoneMuted)
        voice.setVoiceFailure("boom")
        voice.setVoiceFailure("boom")
        check("voice-failure", voice.voiceFailure == "boom")
        voice.resetOnRegionEntered()
        voice.resetOnDisconnected()
        voice.resetOnDisconnected()
        check("voice-repeat-reset",
            voice.availability == .unknown
                && voice.parcelVoice == nil)

        // Poser: detached readout empty, repeated detach
        // and account clears are safe no-ops.
        let poser = MacPoserSessionAdapter()
        check("poser-detached",
            !poser.isConnected && !poser.isPosing
                && poser.legacyPoseAnimationId == nil
                && poser.presetNames.isEmpty
                && poser.motionStateCount == 0
                && poser.lastError == nil
                && poser.account == nil)
        poser.setAccount(nil)
        poser.refreshReadout()
        poser.detach()
        poser.detach()
        check("poser-repeat-clears",
            !poser.isConnected && poser.lastError == nil)

        // Object media: no session, no invented counts;
        // repeated detach/reset hold the empty table.
        let media = MacObjectMediaSessionAdapter()
        check("media-detached",
            !media.isConnected
                && media.mediaObjectCount == 0
                && media.fetchedCount == 0
                && media.pendingCount == 0
                && media.lastError == nil)
        media.resetOnRegionChange()
        media.detach()
        media.resetOnDisconnected()
        check("media-repeat-detach",
            !media.isConnected
                && media.mediaObjectCount == 0
                && media.statusLine.contains("no session"))

        // HUD slot: per-window overlay + measured height;
        // Escape consumes, Zen resets, repeats settle.
        let hud = MacHudSlotCoordinatorStore472()
        check("hud-empty",
            hud.overlay == MacHudOverlayState472()
                && hud.measuredTopHudHeight == 0
                && !hud.handleEscape())
        hud.reportMeasuredTopHudHeight(42)
        hud.reportMeasuredTopHudHeight(42)
        check("hud-height", hud.measuredTopHudHeight == 42)
        hud.openTool(.poser)
        hud.openTool(.poser)
        check("hud-tool", hud.overlay.activeTool == .poser)
        check("hud-escape", hud.handleEscape())
        check("hud-escaped",
            hud.overlay.activeTool == .none)
        hud.openPick()
        hud.resetForZenMode()
        hud.resetForZenMode()
        check("hud-zen",
            hud.overlay == MacHudOverlayState472())
        return failures
    }
}
