import Foundation

// Mirror cycle 555 (macOS) test vectors for
// MacPlanetHold555 (design follow-up D625 over cycle 552).
// Pure goldens; run from a debug harness or XCTest once
// Xcode proof lands (G-555-mac-2). UNVERIFIED-ON-APPLE.

public enum MacPlanetHold555TestVectors {
    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        // One label table: valid, one row per catalogue pad,
        // no blank names, design names present.
        check("tableValid", MacPlanetLabelTable555.isValid)
        check("tablePadCount", MacPlanetLabelTable555.pads.count == 8)
        check("yawName",
              MacPlanetLabelTable555.label(forTag: "planet_turn_left")?
                  .englishName == "Yaw left")
        check("forwardName",
              MacPlanetLabelTable555.label(forTag: "planet_forward")?
                  .englishName == "Move forward")
        check("heldFormat",
              MacPlanetLabelTable555.heldStatus(padTag: "planet_turn_left")
                  == "Held: Yaw left")
        check("releasedFormat",
              MacPlanetLabelTable555.releasedStatus(padTag: "planet_forward")
                  == "Released: Move forward")
        check("unknownTagNoStatus",
              MacPlanetLabelTable555.heldStatus(padTag: "planet_nope") == nil)

        // Values and variants credited from 552, unchanged.
        let pads = MacPlanetHoldPad552.all
        check("yawValues", pads[0].heldValue == 0.03 && pads[1].heldValue == -0.03)
        check("pitchValues", pads[2].heldValue == 0.02 && pads[3].heldValue == -0.02)
        check("strafeForwardValues",
              pads[4].heldValue == -1.0 && pads[5].heldValue == 1.0
                  && pads[6].heldValue == 1.0 && pads[7].heldValue == -1.0)
        check("pulse180", MacHoldPad552.pulseMilliseconds == 180)
        let controls = MacThemedControl552.planetAndLogin
        check("leaveFlyOutlinedJumpFilled",
              controls[0].variant == .outlined
                  && controls[2].variant == .outlined
                  && controls[1].variant == .primary)

        // Status region character: pre-exists, polite,
        // atomic, never assertive, empty until first change.
        var c = MacPlanetHoldController555()
        check("regionPreExists", c.statusRegion.existsBeforeFirstChange)
        check("regionPoliteAtomic",
              c.statusRegion.isPolite && c.statusRegion.isAtomic
                  && !c.statusRegion.isAssertive)
        check("regionStartsEmpty", c.statusRegion.currentStatus == nil)

        // Pointer hold: announcement, HELD sublabel, name.
        check("pointerDownAnnounces",
              c.pointerDown(tag: "planet_turn_left") == ["Held: Yaw left"])
        check("statusAfterHold", c.statusRegion.currentStatus == "Held: Yaw left")
        check("heldSublabel",
              c.visibleSublabel(tag: "planet_turn_left") == "HELD")
        check("accessibilityName",
              c.accessibilityName(tag: "planet_turn_left") == "Yaw left")
        check("pointerDownAgainSilent",
              c.pointerDown(tag: "planet_turn_left") == [])
        // Pointer up releases only its pad, once.
        _ = c.pointerDown(tag: "planet_forward")
        check("pointerUpAnnounces",
              c.release(trigger: .pointerUp, tag: "planet_turn_left")
                  == ["Released: Yaw left"])
        check("pointerUpScoped", c.isHeld(tag: "planet_forward"))
        check("sublabelClears",
              c.visibleSublabel(tag: "planet_turn_left") == nil)
        check("pointerUpAgainSilent",
              c.release(trigger: .pointerUp, tag: "planet_turn_left") == [])

        // Pointer leave and cancel each release their pad.
        check("pointerLeaveReleases",
              c.release(trigger: .pointerLeave, tag: "planet_forward")
                  == ["Released: Move forward"] && !c.anyHeld)
        _ = c.pointerDown(tag: "planet_strafe_right")
        check("pointerCancelReleases",
              c.release(trigger: .pointerCancel, tag: "planet_strafe_right")
                  == ["Released: Strafe right"] && !c.anyHeld)

        // Keyboard: repeat ignored, key up releases.
        check("keyDownAnnounces",
              c.keyDown(tag: "planet_forward", isRepeat: false)
                  == ["Held: Move forward"])
        check("keyRepeatIgnored",
              c.keyDown(tag: "planet_forward", isRepeat: true) == []
                  && c.isHeld(tag: "planet_forward"))
        check("keyUpReleases",
              c.release(trigger: .keyUp, tag: "planet_forward")
                  == ["Released: Move forward"] && !c.anyHeld)

        // Release-all triggers: blur, focus loss, minimise,
        // panel close -- catalogue-order announcements,
        // nothing sticks, repeat trigger is silent.
        for trigger in [MacPlanetReleaseTrigger555.windowBlur,
                        .focusLoss, .minimise, .panelClose] {
            var d = MacPlanetHoldController555()
            _ = d.pointerDown(tag: "planet_forward")
            _ = d.pointerDown(tag: "planet_turn_left")
            check("releaseAll-\(trigger.rawValue)",
                  d.release(trigger: trigger)
                      == ["Released: Yaw left", "Released: Move forward"]
                      && !d.anyHeld)
            check("releaseAllAgainSilent-\(trigger.rawValue)",
                  d.release(trigger: trigger) == [])
        }

        // LEAVE/FLY/JUMP release everything, then the action
        // label is the final status.
        for (trigger, label) in [(MacPlanetReleaseTrigger555.leaveAction, "Leave"),
                                 (.flyAction, "Fly"),
                                 (.jumpAction, "Jump")] {
            var d = MacPlanetHoldController555()
            _ = d.pointerDown(tag: "planet_look_up")
            check("action-\(label)",
                  d.release(trigger: trigger)
                      == ["Released: Look up", label]
                      && !d.anyHeld
                      && d.statusRegion.currentStatus == label)
        }
        // Action with nothing held: just its own status.
        var e = MacPlanetHoldController555()
        check("jumpIdle", e.release(trigger: .jumpAction) == ["Jump"])

        // Assistive pulse: Held, expiry Released; a physical
        // hold superseding the pulse is not clobbered by the
        // stale expiry and announces nothing extra.
        var f = MacPlanetHoldController555()
        let pulse = f.accessibleActivate(tag: "planet_forward")
        check("pulseAnnounces",
              pulse.generation != nil
                  && pulse.announcements == ["Held: Move forward"])
        check("pulseExpiryAnnounces",
              f.pulseExpired(tag: "planet_forward",
                             generation: pulse.generation!)
                  == ["Released: Move forward"] && !f.anyHeld)
        let stale = f.accessibleActivate(tag: "planet_forward")
        _ = f.pointerDown(tag: "planet_forward")
        check("stalePulseSilent",
              f.pulseExpired(tag: "planet_forward",
                             generation: stale.generation!) == []
                  && f.isHeld(tag: "planet_forward"))
        // Total release also kills a live pulse: its expiry
        // afterwards is silent.
        var g = MacPlanetHoldController555()
        let live = g.accessibleActivate(tag: "planet_back")
        check("blurKillsPulse",
              g.release(trigger: .windowBlur) == ["Released: Move backward"]
                  && g.pulseExpired(tag: "planet_back",
                                    generation: live.generation!) == [])

        // Per-window isolation: separate controllers.
        var w1 = MacPlanetHoldController555()
        let w2 = MacPlanetHoldController555()
        _ = w1.pointerDown(tag: "planet_forward")
        check("windowIsolation",
              w1.isHeld(tag: "planet_forward")
                  && !w2.isHeld(tag: "planet_forward"))

        return failures
    }
}
