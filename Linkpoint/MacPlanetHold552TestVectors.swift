import Foundation

// Mirror cycle 552 (macOS) test vectors for MacPlanetHold552
// (Android PR #574). Pure goldens; run from a debug harness
// or XCTest once Xcode proof lands (G-552-mac-2).
// UNVERIFIED-ON-APPLE.

public enum MacPlanetHold552TestVectors {
    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        // Pad catalog: 8 pads, Android tags/values, unique tags.
        let pads = MacPlanetHoldPad552.all
        check("padCount", pads.count == 8)
        check("padTagsUnique", Set(pads.map(\.tag)).count == 8)
        check("yawLeft", pads[0].heldValue == 0.03 && pads[0].axis == .yawDelta)
        check("yawRight", pads[1].heldValue == -0.03)
        check("pitchUp", pads[2].heldValue == 0.02 && pads[2].axis == .pitchDelta)
        check("pitchDown", pads[3].heldValue == -0.02)
        check("strafe", pads[4].heldValue == -1.0 && pads[5].heldValue == 1.0)
        check("forward", pads[6].heldValue == 1.0 && pads[7].heldValue == -1.0)
        check("forwardTag", pads[6].tag == "planet_forward" && pads[7].tag == "planet_back")
        check("pulseMs", MacHoldPad552.pulseMilliseconds == 180)

        // Physical hold: transition once, key-repeat ignored.
        var p = MacHoldPad552()
        check("releasedKey", p.stateDescriptionKey == "planet.released")
        check("holdStart", p.holdStart() && p.isHeld)
        check("holdRepeatIgnored", !p.holdStart() && p.isHeld)
        check("heldKey", p.stateDescriptionKey == "planet.held")
        check("holdEnd", p.holdEnd() && !p.isHeld)
        check("holdEndAgainNoop", !p.holdEnd())

        // Assistive pulse: held, then expiry releases.
        var q = MacHoldPad552()
        let gen = q.accessibleActivate()
        check("pulseStarts", gen != nil && q.isHeld)
        check("pulseExpiry", q.pulseExpired(generation: gen!) && !q.isHeld)
        check("pulseExpiryAgainNoop", !q.pulseExpired(generation: gen!))

        // Defect not copied: physical hold superseding a
        // pulse is NOT clobbered by the stale pulse expiry.
        var r = MacHoldPad552()
        let stale = r.accessibleActivate()!
        check("pulseThenHold", r.isHeld && !r.holdStart() && r.isHeld)
        check("stalePulseNoClobber", !r.pulseExpired(generation: stale) && r.isHeld)
        check("holdStillEnds", r.holdEnd() && !r.isHeld)

        // Pulse during physical hold is refused.
        var s = MacHoldPad552()
        _ = s.holdStart()
        check("pulseRefusedWhileHeld", s.accessibleActivate() == nil && s.isHeld)

        // Newer pulse supersedes older generation.
        var t = MacHoldPad552()
        let g1 = t.accessibleActivate()!
        let g2 = t.accessibleActivate()!
        check("pulseGenAdvances", g2 == g1 + 1)
        check("oldPulseStale", !t.pulseExpired(generation: g1) && t.isHeld)
        check("newPulseExpires", t.pulseExpired(generation: g2) && !t.isHeld)

        // Teardown releases exactly once, mid-hold or pulse.
        var u = MacHoldPad552()
        _ = u.holdStart()
        check("teardownReleases", u.teardown() && !u.isHeld)
        check("teardownAgainNoop", !u.teardown())
        var v = MacHoldPad552()
        let vg = v.accessibleActivate()!
        check("teardownPulse", v.teardown() && !v.pulseExpired(generation: vg))

        // Multi-window isolation + close releases own pads.
        var bank = MacPlanetHoldBank552()
        bank.update(window: "w1", tag: "planet_forward") { _ = $0.holdStart() }
        bank.update(window: "w2", tag: "planet_forward") { _ = $0.holdStart() }
        check("windowIsolation",
              bank.pad(window: "w1", tag: "planet_forward").isHeld
              && bank.pad(window: "w2", tag: "planet_forward").isHeld)
        check("closeReleasesOwn", bank.closeWindow("w1") == ["planet_forward"])
        check("otherWindowUntouched",
              bank.pad(window: "w2", tag: "planet_forward").isHeld)

        // Themed routing goldens.
        let controls = MacThemedControl552.planetAndLogin
        check("leaveOutlined", controls[0].variant == .outlined
              && controls[0].tag == "planet_leave")
        check("jumpPrimary", controls[1].variant == .primary
              && controls[1].tag == "planet_jump")
        check("flyOutlined", controls[2].variant == .outlined
              && controls[2].tag == "planet_fly")
        check("groupDialogCount", MacThemedControl552.groupAdminDialogs.count == 8)
        check("createDismissBlocked",
              MacThemedControl552.dismissBlocked(dialog: "group.create", submitting: true))
        check("createDismissFree",
              !MacThemedControl552.dismissBlocked(dialog: "group.create", submitting: false))
        check("otherDismissFree",
              !MacThemedControl552.dismissBlocked(dialog: "group.banAdd", submitting: true))

        return failures
    }
}
