import Foundation

// Mirror cycle 520 (macOS): Android PR #387 audio
// focus coordination + voice recovery, translated to
// CoreAudio device/route interruptions. Vectors pin
// voice-over-media ducking, per-source media wanted,
// permanent-loss latch + explicit recovery, mic
// suspension/recovery intent, and the six Android
// defects fixed here. UNVERIFIED-ON-APPLE (no Xcode).

enum MacAudioFocus520TestVectors {
    static func pinnedVectors520() -> [String: Bool] {
        typealias P = MacAudioFocus520
        var out: [String: Bool] = [:]

        out["duckConstant"] = P.duckVolumeMultiplier == 0.2

        // Media alone plays full; voice ducks it; voice
        // end restores it.
        var s = P.setMediaWanted(P.State(), source: .music,
                                 wanted: true).state
        out["mediaAloneGained"] = s.mediaState == .gained
            && s.mediaVolumeScale == 1.0
        let v = P.requestVoice(s, owner: 1, granted: true)
        out["voiceDucksMedia"] = v.state.mediaState == .ducked
            && v.state.mediaVolumeScale == 0.2
            && v.effects == [.duckMedia]
        let end = P.abandonVoice(v.state, owner: 1)
        out["voiceEndRestores"] = end.state.mediaState == .gained
            && end.effects == [.restoreMedia]
            && end.state.voiceOwner == nil

        // Media starting under live voice starts ducked.
        let voiceFirst = P.requestVoice(P.State(), owner: 1,
                                        granted: true).state
        let late = P.setMediaWanted(voiceFirst, source: .media,
                                    wanted: true)
        out["mediaUnderVoiceDucked"] =
            late.state.mediaState == .ducked

        // Defect 6: stopping music never abandons media.
        var both = P.setMediaWanted(P.State(), source: .music,
                                    wanted: true).state
        both = P.setMediaWanted(both, source: .media,
                                wanted: true).state
        let stopMusic = P.setMediaWanted(both, source: .music,
                                         wanted: false)
        out["sourcesIndependent"] = stopMusic.state.anyMediaWanted
            && stopMusic.state.mediaState == .gained
        let stopAll = P.setMediaWanted(stopMusic.state,
                                       source: .media, wanted: false)
        out["stopAllClearsLatch"] = !stopAll.state.anyMediaWanted
            && !stopAll.state.mediaLatchedPaused

        // Defect 1: failed voice request restores media
        // instead of leaving it ducked ownerless.
        let failed = P.requestVoice(v.state, owner: 2,
                                    granted: false)
        out["failedVoiceRestoresMedia"] =
            failed.state.mediaState == .gained
            && failed.state.voiceOwner == nil
            && failed.effects.contains(.restoreMedia)

        // Defect 2: non-owner abandon is a no-op.
        let stale = P.abandonVoice(v.state, owner: 99)
        out["nonOwnerAbandonIgnored"] = stale.state == v.state
            && stale.effects.isEmpty

        // Defect 3: replacing the voice owner abandons
        // the previous session explicitly.
        let replaced = P.requestVoice(v.state, owner: 2,
                                      granted: true)
        out["ownerReplacementAbandonsPrevious"] =
            replaced.effects.contains(.abandonPreviousVoice(owner: 1))
            && replaced.state.voiceOwner == 2
            && replaced.state.mediaState == .ducked

        // Permanent external loss: media latches paused;
        // re-wanting does not steal back; explicit
        // recovery does.
        let lost = P.abandonVoice(v.state, owner: 1,
                                  externalLoss: true)
        out["permanentLossLatches"] =
            lost.state.mediaState == .paused
            && lost.state.mediaLatchedPaused
            && lost.state.mediaVolumeScale == 0.0
        let rewant = P.setMediaWanted(lost.state, source: .media,
                                      wanted: true)
        out["rewantDoesNotStealBack"] =
            rewant.state.mediaState == .paused
        let recovered = P.requestMediaRecovery(rewant.state)
        out["explicitRecoveryRestores"] =
            recovered.state.mediaState == .gained
            && !recovered.state.mediaLatchedPaused
            && recovered.effects.contains(.resumeMedia)

        // Recovery under live voice returns to ducked,
        // never full volume.
        let disc = P.interruption(v.state,
                                  .outputDeviceDisconnected,
                                  generation: v.state.voiceGeneration)
        out["disconnectPausesAndLatches"] =
            disc.state.mediaState == .paused
            && disc.state.mediaLatchedPaused
        let recUnderVoice = P.requestMediaRecovery(disc.state)
        out["recoveryUnderVoiceDucks"] =
            recUnderVoice.state.mediaState == .ducked

        // Input loss suspends mic + clears PTT; recovery
        // reconciles from intent recorded DURING the
        // suspension (defect 5).
        var ptt = v.state
        ptt.pttEnabled = true
        ptt = P.setPtt(ptt, active: true).state
        out["pttLiveUnmutes"] = !ptt.microphoneMuted
        let susp = P.interruption(ptt, .inputUnavailable,
                                  generation: ptt.voiceGeneration)
        out["inputLossSuspendsMic"] = susp.state.voiceSuspended
            && susp.state.microphoneMuted
            && !susp.state.pttActive
            && susp.effects.contains(.muteMicrophone)
        let pttRefused = P.setPtt(susp.state, active: true)
        out["pttRefusedWhileSuspended"] =
            !pttRefused.state.pttActive
            && pttRefused.state.microphoneMuted
        var intent = susp.state
        intent.pttEnabled = false
        intent = P.setUserMuted(intent, muted: false).state
        let back = P.interruptionEnded(
            intent, generation: intent.voiceGeneration)
        out["recoveryAppliesRecordedIntent"] =
            !back.state.voiceSuspended
            && !back.state.microphoneMuted
            && back.effects.contains(.restoreMicrophone(muted: false))
            && back.state.mediaState == .ducked
        var muteIntent = P.setUserMuted(susp.state,
                                        muted: true).state
        muteIntent.pttEnabled = false
        let backMuted = P.interruptionEnded(
            muteIntent, generation: muteIntent.voiceGeneration)
        out["recoveryKeepsRecordedMute"] =
            backMuted.state.microphoneMuted
            && backMuted.effects.contains(
                .restoreMicrophone(muted: true))

        // Listen-only / moderator mute survive recovery.
        var mod = susp.state
        mod.moderatorMuted = true
        mod.pttEnabled = false
        let modBack = P.interruptionEnded(
            mod, generation: mod.voiceGeneration)
        out["moderatorMuteSurvivesRecovery"] =
            modBack.state.microphoneMuted

        // Defect 4: stale-generation events are ignored.
        let staleEvent = P.interruption(
            v.state, .inputUnavailable,
            generation: v.state.voiceGeneration - 1)
        out["staleGenerationIgnored"] =
            staleEvent.state == v.state && staleEvent.effects.isEmpty

        // Default-device change re-routes only.
        let reroute = P.interruption(
            v.state, .defaultDeviceChanged,
            generation: v.state.voiceGeneration)
        out["deviceChangeReroutesOnly"] =
            reroute.state == v.state
            && reroute.effects == [.rerouteAudio]

        // Sleep pauses media (unlatched) and suspends
        // mic; wake restores ducked under live voice.
        let slept = P.interruption(v.state, .systemSleep,
                                   generation: v.state.voiceGeneration)
        out["sleepPausesAndSuspends"] =
            slept.state.mediaState == .paused
            && !slept.state.mediaLatchedPaused
            && slept.state.voiceSuspended
        let woke = P.interruptionEnded(
            slept.state, generation: slept.state.voiceGeneration)
        out["wakeRestoresDucked"] =
            woke.state.mediaState == .ducked
            && !woke.state.voiceSuspended

        // Multi-window: resign-key / deactivation is a
        // no-op (background listening).
        out["resignKeyNoOp"] =
            P.windowResignedKey(v.state).state == v.state

        // Release resets and bumps generation so queued
        // events from the old session go stale.
        let released = P.release(v.state)
        out["releaseResets"] = released.state.voiceOwner == nil
            && !released.state.anyMediaWanted
            && released.state.voiceGeneration
                == v.state.voiceGeneration + 1

        return out
    }
}
