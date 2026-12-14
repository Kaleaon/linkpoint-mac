import Foundation

// Mirror cycle 552 (macOS): Android PR #574 "fix planet/login
// UI guardrail tests" (merge 1f95026f, first parent 8636112c;
// PlanetScreen.kt +85/-38, LoginScreen.kt +2/-3,
// GroupAdminPanels.kt +9/-9, two guardrail tests +1/-1).
// Newest landing after eb0323c8 (PR #555) up to head
// 1f95026f; not previously mirrored on macOS (no planet
// hold-pad contract in the tree at ecb7555a).
//
// Android semantics mirrored:
//  1. Planet hold pads move from a raw tap-gesture Surface
//     (no semantics) to a themed hold-action button carrying
//     a spoken content description per pad ("Turn left",
//     "Look up", "Strafe right", "Move forward", ...) and a
//     Held/Released state description. Physical press holds
//     until release; assistive (accessibility) activation
//     pulses held=true for exactly 180 ms, then releases.
//     Axis values are unchanged: yaw +/-0.03, pitch +/-0.02,
//     strafe +/-1, forward +/-1, zero on release. Tags are
//     unchanged (planet_turn_left, planet_forward, ...).
//  2. Leave and Fly become outlined themed buttons, Jump a
//     primary themed button (76x56, planet_jump/planet_fly/
//     planet_leave tags kept); the manifold-world login
//     display-name field and Enter button become themed
//     field/button; all eight group-admin dialogs (role
//     create/delete, ban confirm/add, assign roles, edit
//     info, create group, create-fee confirm) become themed
//     alert dialogs with the look's panel shape. Raw
//     Material Button/OutlinedButton/AlertDialog/
//     OutlinedTextField no longer appear on those surfaces.
//
// Defects in the Android slice NOT copied:
//  - Its pulse job's finally { held=false; onHeld(false) }
//    also runs when a physical hold-start cancels the job,
//    clobbering the just-started hold back to released.
//    Here every pulse carries a generation token; a stale
//    pulse expiry is a no-op (see MacHoldPad552).
//  - No dispose path: leaving the screen mid-hold or
//    mid-pulse strands the axis / fires after teardown.
//    Here window close / focus loss / teardown release
//    exactly once.
//  - Duplicate onHeld(false) on hold-end after a pulse.
//    Here callbacks fire only on actual transitions.
//  - Hard-coded English descriptions: descriptors below
//    carry stable keys; the shell localizes them.
//
// macOS translation (own parameters, never an iOS/Android
// copy): mouse press-and-hold + keyboard focus/Space hold +
// VoiceOver activation, per-window state (multi-window
// scenes never share a held axis), menu-bar commands mirror
// Leave/Jump/Fly, themed controls resolve through the mac
// look (panel shape, outlined vs primary), group-admin
// dialogs are window-modal sheets. No touch, safe-area,
// single-window or phone-lifecycle assumptions. Live wiring
// (Planet scene + login + group sheets consuming this) is
// catch-up G-552-mac-1; Xcode proof G-552-mac-2.
// UNVERIFIED-ON-APPLE.

/// One planet movement axis a hold pad drives.
public enum MacPlanetAxis552: String, Equatable, Sendable {
    case yawDelta
    case pitchDelta
    case strafe
    case forward
}

/// Immutable descriptor for one hold pad (Android parity:
/// glyph label, spoken description key, test tag, axis,
/// held value; released value is always zero).
public struct MacPlanetHoldPad552: Equatable, Sendable {
    public let glyph: String
    public let descriptionKey: String
    public let tag: String
    public let axis: MacPlanetAxis552
    public let heldValue: Double

    public init(glyph: String, descriptionKey: String, tag: String,
                axis: MacPlanetAxis552, heldValue: Double) {
        self.glyph = glyph
        self.descriptionKey = descriptionKey
        self.tag = tag
        self.axis = axis
        self.heldValue = heldValue
    }

    /// The eight pads, in Android layout order.
    public static let all: [MacPlanetHoldPad552] = [
        .init(glyph: "\u{27F2}", descriptionKey: "planet.turnLeft",
              tag: "planet_turn_left", axis: .yawDelta, heldValue: 0.03),
        .init(glyph: "\u{27F3}", descriptionKey: "planet.turnRight",
              tag: "planet_turn_right", axis: .yawDelta, heldValue: -0.03),
        .init(glyph: "Look \u{2191}", descriptionKey: "planet.lookUp",
              tag: "planet_look_up", axis: .pitchDelta, heldValue: 0.02),
        .init(glyph: "Look \u{2193}", descriptionKey: "planet.lookDown",
              tag: "planet_look_down", axis: .pitchDelta, heldValue: -0.02),
        .init(glyph: "\u{25C0}", descriptionKey: "planet.strafeLeft",
              tag: "planet_strafe_left", axis: .strafe, heldValue: -1.0),
        .init(glyph: "\u{25B6}", descriptionKey: "planet.strafeRight",
              tag: "planet_strafe_right", axis: .strafe, heldValue: 1.0),
        .init(glyph: "\u{25B2}", descriptionKey: "planet.moveForward",
              tag: "planet_forward", axis: .forward, heldValue: 1.0),
        .init(glyph: "\u{25BC}", descriptionKey: "planet.moveBackward",
              tag: "planet_back", axis: .forward, heldValue: -1.0),
    ]
}

/// Hold state machine for one pad in one window.
///
/// Sources: physical hold (mouse button / focused Space key)
/// and assistive activation (VoiceOver / keyboard shortcut
/// pulse of `pulseMilliseconds`). A physical hold supersedes
/// a running pulse; the superseded pulse's expiry must not
/// release the physical hold (generation token). Callbacks
/// fire only on real held<->released transitions.
public struct MacHoldPad552: Equatable, Sendable {
    public static let pulseMilliseconds = 180

    public private(set) var isHeld = false
    public private(set) var physicalHold = false
    private var pulseGeneration = 0
    private var livePulse: Int? = nil

    public init() {}

    /// VoiceOver state value, mirroring Android Held/Released.
    public var stateDescriptionKey: String {
        isHeld ? "planet.held" : "planet.released"
    }

    /// Mouse-down / Space-down (key repeat is ignored: a
    /// second start while already physically held is a no-op).
    /// Returns true iff this call transitioned to held.
    @discardableResult
    public mutating func holdStart() -> Bool {
        livePulse = nil // supersede any pulse; its expiry is stale
        if physicalHold { return false }
        physicalHold = true
        return transition(to: true)
    }

    /// Mouse-up / Space-up / drag-outside release.
    @discardableResult
    public mutating func holdEnd() -> Bool {
        livePulse = nil
        physicalHold = false
        return transition(to: false)
    }

    /// Assistive activation: pulse held for 180 ms. Returns
    /// the generation token the shell's timer must present
    /// to `pulseExpired`, or nil if a physical hold already
    /// owns the pad (pulse must not fight it).
    public mutating func accessibleActivate() -> Int? {
        if physicalHold { return nil }
        pulseGeneration += 1
        livePulse = pulseGeneration
        _ = transition(to: true)
        return pulseGeneration
    }

    /// Timer fired for `generation`. Stale generations (a
    /// physical hold or a newer pulse superseded this one)
    /// are no-ops — the Android finally-clobber defect.
    @discardableResult
    public mutating func pulseExpired(generation: Int) -> Bool {
        guard livePulse == generation else { return false }
        livePulse = nil
        if physicalHold { return false }
        return transition(to: false)
    }

    /// Window close, focus loss, scene teardown: release
    /// exactly once, kill any pulse.
    @discardableResult
    public mutating func teardown() -> Bool {
        livePulse = nil
        physicalHold = false
        return transition(to: false)
    }

    private mutating func transition(to held: Bool) -> Bool {
        if isHeld == held { return false }
        isHeld = held
        return true
    }
}

/// Per-window pad states: multi-window scenes are isolated,
/// closing one window releases only its own pads.
public struct MacPlanetHoldBank552: Equatable, Sendable {
    private var pads: [String: MacHoldPad552] = [:]

    public init() {}

    public mutating func pad(window: String, tag: String) -> MacHoldPad552 {
        pads["\(window)|\(tag)"] ?? MacHoldPad552()
    }

    public mutating func update(window: String, tag: String,
                                _ body: (inout MacHoldPad552) -> Void) {
        var p = pad(window: window, tag: tag)
        body(&p)
        pads["\(window)|\(tag)"] = p
    }

    /// Release every pad owned by a closing window; returns
    /// the tags that actually transitioned to released.
    @discardableResult
    public mutating func closeWindow(_ window: String) -> [String] {
        var released: [String] = []
        for key in Array(pads.keys) where key.hasPrefix("\(window)|") {
            var p = pads[key]!
            if p.teardown() {
                released.append(String(key.dropFirst(window.count + 1)))
            }
            pads[key] = p
        }
        return released.sorted()
    }
}

/// Themed-control routing (the guardrail half of PR #574):
/// which surfaces must resolve through the themed mac
/// controls instead of raw AppKit/SwiftUI defaults.
public enum MacThemedVariant552: String, Equatable, Sendable {
    case primary
    case outlined
}

public struct MacThemedControl552: Equatable, Sendable {
    public let surface: String
    public let variant: MacThemedVariant552?
    public let tag: String?

    public init(surface: String, variant: MacThemedVariant552?, tag: String?) {
        self.surface = surface
        self.variant = variant
        self.tag = tag
    }

    /// Planet + manifold-login controls.
    public static let planetAndLogin: [MacThemedControl552] = [
        .init(surface: "planet.leave", variant: .outlined, tag: "planet_leave"),
        .init(surface: "planet.jump", variant: .primary, tag: "planet_jump"),
        .init(surface: "planet.fly", variant: .outlined, tag: "planet_fly"),
        .init(surface: "login.manifoldNameField", variant: nil, tag: nil),
        .init(surface: "login.manifoldEnter", variant: .primary, tag: nil),
    ]

    /// The eight group-admin dialogs, all themed sheets with
    /// the look's panel shape; create-group dismiss is
    /// blocked while submitting (Android parity).
    public static let groupAdminDialogs: [String] = [
        "group.roleCreate", "group.roleDeleteConfirm",
        "group.banConfirm", "group.banAdd",
        "group.assignRoles", "group.editInfo",
        "group.create", "group.createFeeConfirm",
    ]

    public static func dismissBlocked(dialog: String, submitting: Bool) -> Bool {
        dialog == "group.create" && submitting
    }
}
