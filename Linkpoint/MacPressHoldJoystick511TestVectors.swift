import Foundation

// Mirror cycle 511 (macOS): Android PR #372 press-hold
// + keyboard joystick. Vectors pin the source-set hold
// machine (incl. the Android cross-source release
// defect fixed here), activation keys, accessible
// activate per kind, key-window/focus gating, and the
// keyboard joystick resolver (opposing cancel, Shift
// run detent, diagonal knob clamp).
// UNVERIFIED-ON-APPLE: no Xcode on this VM.

enum MacPressHoldJoystick511TestVectors {
    static func pinnedVectors511() -> [String: Bool] {
        typealias P = MacPressHoldJoystick511
        var out: [String: Bool] = [:]

        out["constants"] = P.minTargetPt == 48.0
            && P.fireDiameterPt == 64.0
            && P.walkKnobMagnitude == 0.65
            && P.runKnobMagnitude == 1.0
            && P.stepPulseMs == 350
            && P.focusRingMinRatio == 3.0

        // Activation keys: Space/Return/keypad Enter;
        // no D-pad Center on a Mac keyboard.
        out["activationKeys"] = P.isActivationKey(.space)
            && P.isActivationKey(.return)
            && P.isActivationKey(.keypadEnter)
            && !P.isActivationKey(.other)

        // Keyboard hold: down starts, repeat consumed
        // without change, up ends; other keys pass.
        let idle = P.HoldState()
        let down = P.reduceHold(idle, kind: .fire,
                                event: .keyDown(.space))
        let repeatDown = P.reduceHold(down.state, kind: .fire,
                                      event: .keyDown(.space))
        let up = P.reduceHold(repeatDown.state, kind: .fire,
                              event: .keyUp(.space))
        let other = P.reduceHold(idle, kind: .fire,
                                 event: .keyDown(.other))
        out["keyboardHold"] = down.state.active && down.consumed
            && repeatDown.state == down.state && repeatDown.consumed
            && !up.state.active && up.consumed
            && !other.consumed && !other.state.active

        // Defect fixed: mouse + keyboard both held,
        // releasing the key must NOT end the mouse hold.
        var both = P.reduceHold(idle, kind: .pushToTalk,
                                event: .mouseDown).state
        both = P.reduceHold(both, kind: .pushToTalk,
                            event: .keyDown(.return)).state
        let keyReleased = P.reduceHold(both, kind: .pushToTalk,
                                       event: .keyUp(.return))
        let mouseReleased = P.reduceHold(keyReleased.state,
                                         kind: .pushToTalk,
                                         event: .mouseUp)
        out["sourceSetRelease"] = keyReleased.state.active
            && !mouseReleased.state.active

        // Focus loss / resign-key / disappear release
        // held sources; a latched PTT toggle survives.
        let held = P.reduceHold(idle, kind: .pushToTalk,
                                event: .mouseDown).state
        let toggled = P.reduceHold(idle, kind: .pushToTalk,
                                   event: .accessibleActivate).state
        out["focusLossReleases"] =
            !P.reduceHold(held, kind: .pushToTalk,
                          event: .focusLost).state.active
            && !P.reduceHold(held, kind: .pushToTalk,
                             event: .windowResignedKey).state.active
            && !P.reduceHold(held, kind: .pushToTalk,
                             event: .disappeared).state.active
            && P.reduceHold(toggled, kind: .pushToTalk,
                            event: .focusLost).state.active

        // Accessible activate: fire pulses once without
        // latching, PTT toggles, generic does nothing.
        let firePulse = P.reduceHold(idle, kind: .fire,
                                     event: .accessibleActivate)
        let generic = P.reduceHold(idle, kind: .generic,
                                   event: .accessibleActivate)
        out["accessibleActivate"] = firePulse.pulse
            && !firePulse.state.active && firePulse.consumed
            && toggled.active
            && !generic.consumed && !generic.pulse

        out["stateDescriptions"] =
            P.HoldKind.fire.stateDescription(active: true) == "Firing"
            && P.HoldKind.fire.stateDescription(active: false) == "Ready"
            && P.HoldKind.pushToTalk.stateDescription(active: true)
                == "Transmitting"
            && P.HoldKind.pushToTalk.stateDescription(active: false)
                == "Idle"

        // Focus ring verifies at >=3:1 via cycle 510.
        let surface = MacRGB(red: 0.10, green: 0.10, blue: 0.12)
        let ring = P.focusRing(
            preferred: MacRGB(red: 0.2, green: 0.5, blue: 1.0),
            surface: surface)
        out["focusRingVerifies"] = MacFocusRing510.verifies(
            ring, surfaces: [surface])

        // Key mapping: arrows + WASD, others nil.
        out["directionKeys"] = P.direction(forKeyName: "w") == .forward
            && P.direction(forKeyName: "Up") == .forward
            && P.direction(forKeyName: "s") == .backward
            && P.direction(forKeyName: "a") == .left
            && P.direction(forKeyName: "Right") == .right
            && P.direction(forKeyName: "q") == nil

        // Gating: only focused joystick, key window,
        // no text field.
        out["keyGate"] = P.shouldHandleJoystickKeys(
                joystickFocused: true, textFieldFocused: false,
                isKeyWindow: true)
            && !P.shouldHandleJoystickKeys(
                joystickFocused: false, textFieldFocused: false,
                isKeyWindow: true)
            && !P.shouldHandleJoystickKeys(
                joystickFocused: true, textFieldFocused: true,
                isKeyWindow: true)
            && !P.shouldHandleJoystickKeys(
                joystickFocused: true, textFieldFocused: false,
                isKeyWindow: false)

        // Walk forward: 0.65 knob, no run.
        let walk = P.resolveKeys(pressed: [.forward],
                                 horizontalMode: .turn,
                                 shiftHeld: false)
        out["walkForward"] = walk.state.forwardDir == 1
            && walk.state.active && !walk.state.runDetent
            && walk.knobX == 0 && walk.knobY == 0.65

        // Shift+forward: run detent, knob 1.0.
        let run = P.resolveKeys(pressed: [.forward],
                                horizontalMode: .turn,
                                shiftHeld: true)
        out["shiftRun"] = run.state.runDetent && run.knobY == 1.0
            && P.joystickStateDescription(run.state) == "Running"
            && P.joystickStateDescription(walk.state) == "Moving"
            && P.joystickStateDescription(.neutral) == "Neutral"

        // Turn-only + Shift never runs; turnRate sign:
        // left positive (CCW), knob X negative (left).
        let turn = P.resolveKeys(pressed: [.left],
                                 horizontalMode: .turn,
                                 shiftHeld: true)
        out["turnOnlyNoRun"] = turn.state.turnRate == 1
            && turn.state.strafeDir == 0
            && !turn.state.runDetent && turn.knobX == -0.65

        // Strafe mode: left = strafeDir +1, Shift runs.
        let strafe = P.resolveKeys(pressed: [.left],
                                   horizontalMode: .strafe,
                                   shiftHeld: true)
        out["strafeRun"] = strafe.state.strafeDir == 1
            && strafe.state.turnRate == 0
            && strafe.state.runDetent && strafe.knobX == -1.0

        // Opposing keys cancel to neutral.
        let cancelled = P.resolveKeys(
            pressed: [.forward, .backward, .left, .right],
            horizontalMode: .turn, shiftHeld: true)
        out["opposingCancel"] = cancelled.state == .neutral
            && cancelled.knobX == 0 && cancelled.knobY == 0

        // Diagonal knob clamped to walk magnitude
        // (Android leaves it at 0.92 — defect recorded).
        let diag = P.resolveKeys(pressed: [.forward, .right],
                                 horizontalMode: .strafe,
                                 shiftHeld: false)
        let diagMag = (diag.knobX * diag.knobX
            + diag.knobY * diag.knobY).squareRoot()
        out["diagonalClamp"] = abs(diagMag - 0.65) < 0.0001
            && diag.state.forwardDir == 1
            && diag.state.strafeDir == -1
            && diag.knobX > 0 && diag.knobY > 0

        // VoiceOver actions follow mode; D-Pad switch
        // only when a handler exists; step = walk.
        out["customActions"] = P.customActionLabels(
                horizontalMode: .turn, canSwitchToDpad: true)
            == ["Move forward", "Move backward", "Turn left",
                "Turn right", "Switch to D-Pad"]
            && P.customActionLabels(
                horizontalMode: .strafe, canSwitchToDpad: false)
            == ["Move forward", "Move backward", "Strafe left",
                "Strafe right"]
            && P.stepState(.forward, horizontalMode: .turn).knobY
                == 0.65

        out["labels"] = P.joystickLabel(horizontalMode: .turn)
            .hasSuffix("walk, run, and turn")
            && P.joystickLabel(horizontalMode: .strafe)
                .hasSuffix("walk, run, and strafe")

        return out
    }
}
