import Foundation

// Mirror cycle 555 (macOS): design -> app follow-up D625
// (linkpoint-design 95bfa0a3, DESIGN_LANGUAGE Appendix C.7;
// ledger DESIGN-CHECK-STATE.md D625 entry). The design loop
// brought Android PR #574's planet hold pads into
// linkpoint-design and improved them there; this leg lands
// those improvements back in the macOS shell, extending
// cycle 552's MacPlanetHold552 (db43149e) -- the pad
// catalogue, axis values (yaw +/-0.03, pitch +/-0.02,
// strafe/forward +/-1), 180 ms assistive pulse and
// Leave/Fly-outlined + Jump-filled routing are credited
// from 552 and not duplicated here.
//
// D625 contract landed here:
//  1. TOTAL release: pointer up/leave/cancel, key up (key
//     repeat ignored), window blur / focus loss, minimise,
//     panel close, and the LEAVE/FLY/JUMP actions all
//     release -- no pad can stick held.
//  2. Polite atomic live-region status announcing
//     "Held: <pad>" / "Released: <pad>", never assertive;
//     the region exists before it first changes.
//  3. Every pad is named and shows a visible HELD sublabel
//     while held.
//  4. All labels live in ONE table (MacPlanetLabelTable555)
//     -- the shell localizes from that table alone.
//
// Defects in Android PR #574 NOT copied (per D625): the
// pulse finally-cancel race (552's generation token is
// reused; a stale expiry announces nothing), no dispose
// release (panelClose/dispose are release-all triggers),
// scattered hardcoded English (one label table, keys +
// fallbacks together), blank pad names and focus-loss
// sticking (table validation rejects blank names; blur and
// focus loss release everything).
//
// macOS translation (own parameters, never an iOS copy):
// mouse pointer events and keyboard focus/Space in a
// resizable multi-window desktop scene; blur = window
// resign-key, minimise = window miniaturize, panel close =
// the planet panel/window closing; VoiceOver reads the
// polite status region; LEAVE/FLY/JUMP are also menu-bar
// commands and release holds identically. Per-window
// controller instances keep windows isolated. Live wiring
// (planet panel consuming this) is catch-up G-555-mac-1;
// Xcode proof G-555-mac-2. UNVERIFIED-ON-APPLE.

/// The ONE label table for the planet hold pads. Every
/// user-facing string the pads, status region and actions
/// need is a row here: stable localization key plus the
/// English fallback the design contract specifies. No
/// other file may hardcode these labels.
public struct MacPlanetLabel555: Equatable, Sendable {
    public let tag: String
    public let nameKey: String
    public let englishName: String

    public init(tag: String, nameKey: String, englishName: String) {
        self.tag = tag
        self.nameKey = nameKey
        self.englishName = englishName
    }
}

public enum MacPlanetLabelTable555 {
    /// Pad rows, in the 552 catalogue's layout order. Names
    /// are the D625 design names (Yaw left, Move forward).
    public static let pads: [MacPlanetLabel555] = [
        .init(tag: "planet_turn_left", nameKey: "planet.yawLeft",
              englishName: "Yaw left"),
        .init(tag: "planet_turn_right", nameKey: "planet.yawRight",
              englishName: "Yaw right"),
        .init(tag: "planet_look_up", nameKey: "planet.lookUp",
              englishName: "Look up"),
        .init(tag: "planet_look_down", nameKey: "planet.lookDown",
              englishName: "Look down"),
        .init(tag: "planet_strafe_left", nameKey: "planet.strafeLeft",
              englishName: "Strafe left"),
        .init(tag: "planet_strafe_right", nameKey: "planet.strafeRight",
              englishName: "Strafe right"),
        .init(tag: "planet_forward", nameKey: "planet.moveForward",
              englishName: "Move forward"),
        .init(tag: "planet_back", nameKey: "planet.moveBackward",
              englishName: "Move backward"),
    ]

    /// Action rows (Leave/Fly outlined, Jump filled -- the
    /// variant routing itself is 552's MacThemedControl552).
    public static let actions: [MacPlanetLabel555] = [
        .init(tag: "planet_leave", nameKey: "planet.leave",
              englishName: "Leave"),
        .init(tag: "planet_fly", nameKey: "planet.fly",
              englishName: "Fly"),
        .init(tag: "planet_jump", nameKey: "planet.jump",
              englishName: "Jump"),
    ]

    // Status-region templates and the HELD sublabel, also
    // only here: key + fallback format, "%@" = pad name.
    public static let heldStatusKey = "planet.status.held"
    public static let heldStatusFormat = "Held: %@"
    public static let releasedStatusKey = "planet.status.released"
    public static let releasedStatusFormat = "Released: %@"
    public static let heldSublabelKey = "planet.heldSublabel"
    public static let heldSublabel = "HELD"

    public static func label(forTag tag: String) -> MacPlanetLabel555? {
        pads.first { $0.tag == tag } ?? actions.first { $0.tag == tag }
    }

    /// Table integrity: exactly one non-blank row per 552
    /// catalogue pad (the blank-name defect cannot recur),
    /// unique tags and keys across pads and actions.
    public static var isValid: Bool {
        let catalogTags = MacPlanetHoldPad552.all.map(\.tag)
        guard pads.map(\.tag) == catalogTags else { return false }
        let rows = pads + actions
        guard Set(rows.map(\.tag)).count == rows.count else { return false }
        guard Set(rows.map(\.nameKey)).count == rows.count else { return false }
        return rows.allSatisfy {
            !$0.englishName.trimmingCharacters(in: .whitespaces).isEmpty
                && !$0.nameKey.isEmpty
        }
    }

    public static func heldStatus(padTag: String) -> String? {
        label(forTag: padTag).map {
            String(format: heldStatusFormat, $0.englishName)
        }
    }

    public static func releasedStatus(padTag: String) -> String? {
        label(forTag: padTag).map {
            String(format: releasedStatusFormat, $0.englishName)
        }
    }
}

/// Every way a hold can end. Single-pad triggers release
/// only their pad; the rest release ALL pads in the window
/// (total release -- nothing sticks).
public enum MacPlanetReleaseTrigger555: String, Equatable, Sendable {
    case pointerUp
    case pointerLeave
    case pointerCancel
    case keyUp
    case windowBlur        // window resigns key
    case focusLoss         // keyboard/VoiceOver focus leaves the panel
    case minimise          // window miniaturizes
    case panelClose        // planet panel/window closes (dispose)
    case leaveAction
    case flyAction
    case jumpAction

    public var releasesAllPads: Bool {
        switch self {
        case .pointerUp, .pointerLeave, .pointerCancel, .keyUp:
            return false
        case .windowBlur, .focusLoss, .minimise, .panelClose,
             .leaveAction, .flyAction, .jumpAction:
            return true
        }
    }

    /// The action whose label becomes the final status, if
    /// this trigger is one of LEAVE/FLY/JUMP.
    public var actionTag: String? {
        switch self {
        case .leaveAction: return "planet_leave"
        case .flyAction: return "planet_fly"
        case .jumpAction: return "planet_jump"
        default: return nil
        }
    }
}

/// The status live region's fixed character: it exists
/// before its first change, is polite (never assertive for
/// routine hold state) and atomic (read whole).
public struct MacPlanetStatusRegion555: Equatable, Sendable {
    public let existsBeforeFirstChange = true
    public let isPolite = true
    public let isAssertive = false
    public let isAtomic = true
    public private(set) var currentStatus: String? = nil

    public init() {}

    mutating func announce(_ status: String) {
        currentStatus = status
    }
}

/// Per-window planet hold controller: 552 pad state
/// machines plus the D625 total-release triggers, status
/// announcements and HELD sublabel. Every method returns
/// the announcements it produced, in order; a call that
/// transitions nothing announces nothing (key repeat,
/// stale pulse expiry, double release).
public struct MacPlanetHoldController555: Equatable, Sendable {
    public private(set) var statusRegion = MacPlanetStatusRegion555()
    private var pads: [String: MacHoldPad552] = [:]

    public init() {}

    public func isHeld(tag: String) -> Bool {
        pads[tag]?.isHeld ?? false
    }

    public var anyHeld: Bool {
        MacPlanetHoldPad552.all.contains { isHeld(tag: $0.tag) }
    }

    /// Visible HELD sublabel while held, nil otherwise.
    public func visibleSublabel(tag: String) -> String? {
        isHeld(tag: tag) ? MacPlanetLabelTable555.heldSublabel : nil
    }

    /// Accessibility name (never blank for a catalogue pad)
    /// and pressed state for VoiceOver.
    public func accessibilityName(tag: String) -> String? {
        MacPlanetLabelTable555.label(forTag: tag)?.englishName
    }

    // MARK: Hold starts

    /// Mouse down on a pad.
    @discardableResult
    public mutating func pointerDown(tag: String) -> [String] {
        startHold(tag: tag)
    }

    /// Space/key down on the focused pad. Key repeat is
    /// ignored outright -- it neither re-holds nor
    /// re-announces.
    @discardableResult
    public mutating func keyDown(tag: String, isRepeat: Bool) -> [String] {
        if isRepeat { return [] }
        return startHold(tag: tag)
    }

    /// VoiceOver/assistive activation: 552's 180 ms pulse.
    /// Returns the generation token for `pulseExpired`
    /// plus any announcement.
    public mutating func accessibleActivate(
        tag: String
    ) -> (generation: Int?, announcements: [String]) {
        var pad = pads[tag] ?? MacHoldPad552()
        let wasHeld = pad.isHeld
        let generation = pad.accessibleActivate()
        pads[tag] = pad
        guard generation != nil, !wasHeld, pad.isHeld,
              let status = MacPlanetLabelTable555.heldStatus(padTag: tag)
        else { return (generation, []) }
        statusRegion.announce(status)
        return (generation, [status])
    }

    /// Pulse timer fired. A stale generation (superseded by
    /// a physical hold or newer pulse) is a silent no-op --
    /// the PR #574 finally-cancel race, not copied.
    @discardableResult
    public mutating func pulseExpired(tag: String, generation: Int) -> [String] {
        var pad = pads[tag] ?? MacHoldPad552()
        let released = pad.pulseExpired(generation: generation)
        pads[tag] = pad
        return released ? announceReleased(tag: tag) : []
    }

    // MARK: Total release

    /// One release trigger. Single-pad triggers need their
    /// pad tag; release-all triggers ignore it. LEAVE/FLY/
    /// JUMP release everything first, then the action label
    /// becomes the final status (design probe: JUMP ->
    /// status "Jump", nothing held).
    @discardableResult
    public mutating func release(
        trigger: MacPlanetReleaseTrigger555, tag: String? = nil
    ) -> [String] {
        var announcements: [String] = []
        if trigger.releasesAllPads {
            announcements += releaseAll()
        } else if let tag {
            announcements += endHold(tag: tag)
        }
        if let actionTag = trigger.actionTag,
           let label = MacPlanetLabelTable555.label(forTag: actionTag) {
            statusRegion.announce(label.englishName)
            announcements.append(label.englishName)
        }
        return announcements
    }

    /// Release every held pad, in catalogue order so the
    /// announcement sequence is deterministic.
    @discardableResult
    public mutating func releaseAll() -> [String] {
        var announcements: [String] = []
        for descriptor in MacPlanetHoldPad552.all {
            announcements += endHold(tag: descriptor.tag)
        }
        return announcements
    }

    // MARK: Internals

    private mutating func startHold(tag: String) -> [String] {
        var pad = pads[tag] ?? MacHoldPad552()
        let transitioned = pad.holdStart()
        pads[tag] = pad
        guard transitioned,
              let status = MacPlanetLabelTable555.heldStatus(padTag: tag)
        else { return [] }
        statusRegion.announce(status)
        return [status]
    }

    private mutating func endHold(tag: String) -> [String] {
        var pad = pads[tag] ?? MacHoldPad552()
        // teardown, not holdEnd: also kills a live pulse so
        // no expiry can fire after a total-release trigger.
        let released = pad.teardown()
        pads[tag] = pad
        return released ? announceReleased(tag: tag) : []
    }

    private mutating func announceReleased(tag: String) -> [String] {
        guard let status = MacPlanetLabelTable555.releasedStatus(padTag: tag)
        else { return [] }
        statusRegion.announce(status)
        return [status]
    }
}
