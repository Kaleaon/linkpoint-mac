import Foundation

// Mirror cycle 513 (macOS): vectors for the Android
// PR #390 Picture-in-Picture policy, translated to a
// floating mini world window. UNVERIFIED-ON-APPLE:
// no Xcode on this VM; checked by swift_balance + a
// Python replica of the same rules.

enum MacPictureInPicture513TestVectors {
    static func pinnedVectors513() -> [String: Bool] {
        typealias P = MacPictureInPicture513
        var out: [String: Bool] = [:]

        func elig(
            _ connection: P.Connection = .connected,
            tab: P.Tab = .world,
            setting: Bool = true,
            window: Bool = true,
            floating: Bool = false) -> P.Eligibility {
            P.Eligibility(
                connection: connection, activeTab: tab,
                settingEnabled: setting,
                worldWindowOpen: window,
                alreadyFloating: floating)
        }

        // Opt-in, default off (Android Prefs default).
        out["defaultOff"] = !P.settingDefaultEnabled
            && P.settingKey
                == "picture_in_picture_enabled"
        // Eligibility: connected/reconnecting + World
        // tab + opt-in (Android isEligible).
        out["eligibleConnected"] = P.isEligible(elig())
        out["eligibleReconnecting"] = P.isEligible(
            elig(.reconnecting))
        out["notEligibleDisconnected"] = !P.isEligible(
            elig(.disconnected))
            && !P.isEligible(elig(.connecting))
        out["notEligibleOtherTab"] = !P.isEligible(
            elig(tab: .chat))
            && !P.isEligible(elig(tab: .map))
        out["notEligibleOptedOut"] = !P.isEligible(
            elig(setting: false))
        out["notEligibleNoWindow"] = !P.isEligible(
            elig(window: false))
        out["notEligibleAlreadyFloating"] = !P.isEligible(
            elig(floating: true))
        // Menu command: enter when eligible, restore
        // when already floating, disabled otherwise.
        out["menuEnabled"] = P.menuCommandEnabled(elig())
            && P.menuCommandEnabled(elig(floating: true))
            && !P.menuCommandEnabled(
                elig(.disconnected))

        // Window plan: floating, all Spaces, chrome-
        // free, aspect-locked, visible when inactive.
        let plan = P.windowPlan(
            proposedWidth: 640, proposedHeight: 999)
        out["windowPlan"] = plan.width == 640
            && plan.height == 360
            && plan.level == "floating"
            && plan.collectionBehavior == [
                "canJoinAllSpaces",
                "fullScreenAuxiliary"]
            && plan.chromeFree
            && plan.movableByBackground
            && plan.aspectLocked
            && !plan.hidesOnDeactivate
        // Fitted size clamps to [320x180, 960x540] and
        // sanitises non-finite proposals (defect 4).
        out["fitClamps"] =
            P.fittedSize(proposedWidth: 100,
                         proposedHeight: 100).width == 320
            && P.fittedSize(proposedWidth: 4000,
                            proposedHeight: 4000).width
                == 960
            && P.fittedSize(proposedWidth: .nan,
                            proposedHeight: 270).width
                == 480
            && P.fittedSize(proposedWidth: .infinity,
                            proposedHeight: -1).width
                == 320
        out["fitAspect"] = abs(
            P.fittedSize(proposedWidth: 800,
                         proposedHeight: 800).height
                - 450) < 0.0001

        // Actions: mute only with live voice
        // (defect 3), restore always, Android order.
        out["actionsWithVoice"] = P.actions(
            voiceConnected: true, voiceMuted: false)
            == [.toggleVoiceMute(muted: false),
                .restoreMainWindow]
        out["actionsNoVoice"] = P.actions(
            voiceConnected: false, voiceMuted: true)
            == [.restoreMainWindow]
        out["actionLabels"] = P.actionLabel(
            .toggleVoiceMute(muted: true))
            == "Unmute Voice"
            && P.actionLabel(.restoreMainWindow)
                == "Return to Main Window"

        // Foreground tracker: mini window alone keeps
        // the session foreground (AgentPause skipped);
        // transitions fire once.
        var tracker = P.ForegroundTracker()
        out["trackerStartsBackground"] =
            !tracker.appInForeground
        out["trackerMiniForeground"] =
            tracker.setMiniVisible(true) == true
            && tracker.appInForeground
            && tracker.setMiniVisible(true) == nil
        out["trackerMainKeepsForeground"] =
            tracker.mainWindowShown() == nil
            && tracker.setMiniVisible(false) == nil
            && tracker.appInForeground
        out["trackerBackgroundWhenAllHidden"] =
            tracker.mainWindowHidden() == false
            && !tracker.appInForeground
            && tracker.mainWindowHidden() == nil
        // Teardown emits no transition (defect 6).
        var torn = P.ForegroundTracker()
        _ = torn.setMiniVisible(true)
        torn.teardown()
        out["trackerTeardownSilent"] =
            !torn.appInForeground
            && torn.visibleMainWindows == 0
            && !torn.miniVisible

        // Viewport renders while mini is up even with
        // no main window visible; stops when neither.
        out["renderWhileFloating"] =
            P.shouldRenderViewport(
                surfaceActive: true,
                mainWindowVisible: false,
                miniVisible: true)
            && !P.shouldRenderViewport(
                surfaceActive: true,
                mainWindowVisible: false,
                miniVisible: false)
            && !P.shouldRenderViewport(
                surfaceActive: false,
                mainWindowVisible: true,
                miniVisible: true)

        // Render caps: 30 FPS, 0.50-0.65 scale, HUD
        // paused, post-FX capped (Android constants).
        let pip = P.renderPlan(miniVisible: true)
        out["renderCaps"] = pip.targetFps == 30
            && pip.minScale == 0.50
            && pip.maxScale == 0.65
            && pip.capOptionalPostFx
            && pip.hudPaused
            && pip.badge == "PiP 30Hz"
        // Defect (1): stricter thermal/battery caps
        // win over the PiP caps, never the reverse.
        let thermal = P.renderPlan(
            miniVisible: true, otherFpsCap: 20,
            otherMaxScale: 0.50)
        out["stricterCapWins"] = thermal.targetFps == 20
            && thermal.maxScale == 0.50
            && thermal.minScale == 0.50
        let looser = P.renderPlan(
            miniVisible: true, otherFpsCap: 60,
            otherMaxScale: 0.72)
        out["pipCapWinsWhenStricter"] =
            looser.targetFps == 30
            && looser.maxScale == 0.65
        // Not floating: no PiP caps, HUD live.
        let main = P.renderPlan(miniVisible: false)
        out["renderMainUncapped"] = main.maxScale == 1.0
            && !main.hudPaused
            && main.badge == ""
        out["renderSanitises"] = P.renderPlan(
            miniVisible: true, otherFpsCap: 0,
            otherMaxScale: .nan).targetFps == 1

        // State machine: enter only when eligible;
        // restore/close/eligibility-loss all return
        // to the main window (defect 2); idempotent.
        out["enterEligible"] = P.transition(
            phase: .mainWindow, event: .enterRequested,
            eligible: true) == .floating
        out["enterIneligible"] = P.transition(
            phase: .mainWindow, event: .enterRequested,
            eligible: false) == .mainWindow
        out["exitPaths"] = [
            P.Event.restoreRequested,
            .miniWindowClosed, .eligibilityLost,
        ].allSatisfy {
            P.transition(phase: .floating, event: $0,
                         eligible: false) == .mainWindow
        }
        out["idempotent"] = P.transition(
            phase: .floating, event: .enterRequested,
            eligible: true) == .floating
            && P.transition(
                phase: .mainWindow,
                event: .restoreRequested,
                eligible: true) == .mainWindow
            && P.transition(
                phase: .floating, event: .teardown,
                eligible: false) == .floating

        return out
    }
}
