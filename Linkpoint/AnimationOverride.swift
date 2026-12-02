import Foundation

// MARK: - Built-in multi-track Animation Override (U-52, design §14) — macOS shell side
//
// The shared core owns the engine and the serial form (linkpoint-base
// `src/commonMain/kotlin/app/linkpoint/core/scene/AnimationOverride.kt`,
// read at base remote main f251ca87 — `AoSet` / `AoEngine` /
// `AoSetSerial`, suite 955: 44 AnimationOverrideTest + 6
// AnimationOverrideSessionTest; live legs A+C green vs the local
// OpenSim). This file mirrors that model in Swift and owns only the
// macOS half: the 26-state table, the built-in UUID table, the
// folder-name encodings, the pure cycle-index rules, and the
// per-account file layout. The engine itself (enable/disable,
// signal diff, effective playlist, Always reassert, cycle, sit
// cover-up + smart-sit back-off, TYPE overlay, transient
// pass-through) is the core's — the adapter in
// `AnimationOverrideSessionAdapter.swift` calls it through the
// framework and never re-implements it.
//
// Survey corrections carried over (Apple session 292 / Firestorm
// aoengine.cpp @ 4c731f55): 26 states, NOT 27; Always steps cycle
// ONE step at a time via `cycleAlwaysStep` (NOT all together);
// the built-in is stopped ONLY on enable (never on the normal
// override start path); cycle off-by-one reproduced (first play
// is step 1); random uniform with repeats (Slipstream no-repeat
// NOT copied); hook at motion start/stop for the SELF avatar
// only. The CLEANUP_STATES eager-init trap (built eagerly, read
// nulls from the circular AoState↔BuiltInAnimations init — fixed
// lazy in the core, pinned by the echo-interleaved state-change
// test) does not exist in Swift — the set below is a plain
// static, built after the enum, with no circular init.
//
// NO Swift LLSD writer here (the one-format-owner rule,
// D-U65-M1 in Omnifilter.swift): the LLSD-XML serial form is the
// core's (`AoSet.toLlsdXml()` / `AoSet.fromLlsdXml()`), and the
// adapter persists by calling those two through the framework.
// A second Swift LLSD serializer would be a second format owner
// that could drift from the core's `Llsd.toXml` — forbidden.
//
// macOS parameters: mouse + keyboard input, multi-window
// resizable desktop UI, menu bar, macOS entitlements/sandbox and
// file-access conventions. Per-account files live under
// `~/Library/Application Support/Linkpoint/AnimationOverride/<account>/`
// (the Macro/TextMode/Camera precedent — created by the app
// itself, so no new sandbox entitlement and no security-scoped
// bookmark is needed). No iOS code is copied here: iOS has no
// menu bar, no Settings window, and no Application Support
// container in this shape — the set picker lives in the macOS
// Settings window instead (see `AnimationOverrideSettings.swift`).
//
// Nothing in this file touches the framework, so it compiles
// without it; the adapter is the only file that needs the built
// framework. No Xcode compile on this VM — Apple proof pending.

// MARK: - The zero UUID

/// The nil UUID, as a string. A zero asset id means the shell has
/// not resolved the inventory item to an asset yet, and the engine
/// skips it (core `AoAnimation`).
let macAoZeroUuid = "00000000-0000-0000-0000-000000000000"

// MARK: - Built-in animation UUID table

/// The built-in animation UUID table, value-for-value the core's
/// `BuiltInAnimations` (AnimationOverride.kt), itself verified
/// against the official viewer's llanimationstates.cpp @ cf586871.
/// UUIDs are plain strings here — the core's `Uuid` type crosses
/// the framework boundary, and the shell never invents an id.
enum MacBuiltInAnimations {
    static let stand = "2408fe9e-df1d-1d7d-f4ff-1384fa7b350f"
    static let stand1 = "15468e00-3400-bb66-cecc-646d7c14458e"
    static let stand2 = "370f3a20-6ca6-9971-848c-9a01bc42ae3c"
    static let stand3 = "42b46214-4b44-79ae-deb8-0df61424ff4b"
    static let stand4 = "f22fed8b-a5ed-2c93-64d5-bdd8b93c889f"
    static let walk = "6ed24bd8-91aa-4b12-ccc7-c97c857ab4e0"
    static let walkNew = "33339176-7ddc-9397-94a4-bf3403cbc8f5"
    static let femaleWalk = "f5fc7433-043d-e819-8298-f519a119b688"
    static let femaleWalkNew = "d60c41d2-7c24-7074-d3fa-6101cea22a51"
    static let run = "05ddbff8-aaa9-92a1-2b74-8fe77a29b445"
    static let runNew = "1ab1b236-cd08-21e6-0cbc-0d923fc6eca2"
    static let femaleRunNew = "85995026-eade-5d78-d364-94a64512cb66"
    static let sit = "1a5fe8ac-a804-8a5d-7cbd-56bd83184568"
    static let sitFemale = "b1709c8d-ecd3-54a1-4f28-d55ac0840782"
    static let sitGeneric = "245f3c54-f1c0-bf2e-811f-46d8eeb386e7"
    static let sitGround = "1c7600d6-661f-b87b-efe2-d7421eb93c86"
    static let sitGroundConstrained = "1a2bd58e-87ff-0df8-0b4c-53e047b0bb6e"
    static let sitToStand = "a8dee56f-2eae-9e7a-05a2-6fb92b97e21e"
    static let crouch = "201f3fdf-cb1f-dbec-201f-7333e328ae7c"
    static let crouchWalk = "47f5f6fb-22e5-ae44-f871-73aaaf4a6022"
    static let land = "7a17b059-12b2-41b1-570a-186368b6aa6f"
    static let mediumLand = "f4f00d6e-b9fe-9292-f4cb-0ae06ea58d57"
    static let standUp = "3da1d753-028a-5446-24f3-9c9b856d9422"
    static let fallDown = "666307d9-a860-572d-6fd4-c3ab8865c094"
    static let fly = "aec4610c-757f-bc4e-c092-c6e9caf18daf"
    static let flySlow = "2b5a38b2-5e00-3a97-a495-4c826bc443e6"
    static let hover = "4ae8016b-31b9-03bb-c401-b1ea941db41d"
    static let hoverDown = "20f063ea-8306-2562-0b07-5c853b37b31e"
    static let hoverUp = "62c5de58-cb33-5743-3d07-9e4cd4352864"
    static let jump = "2305bd75-1ca9-b03b-1faa-b176b8a8c49e"
    static let preJump = "7a4e87fe-de39-6fcb-6223-024b00893244"
    static let turnLeft = "56e0ba0d-4a9f-7f27-6117-32f2ebbf6135"
    static let turnRight = "2d6daa51-3192-6794-8e2e-a15f8338ec30"
    static let type = "c541c47f-e0c0-058b-ad1a-d6ae3a4584d9"
    static let away = "fd037134-85d4-f241-72c6-4f42164fedee"
    static let doNotDisturb = "efcf670c-2d18-8128-973a-034ebc806b67"
    static let snapshot = "eae8905b-271a-99e2-4c0e-31106afd100c"

    /// The stand variants the viewer's sex-based remap /
    /// stand-variant cycling starts.
    static let standVariants = [stand1, stand2, stand3, stand4]

    /// The walk variants the viewer's sex-based remap starts.
    static let walkVariants = [walkNew, femaleWalk, femaleWalkNew]

    /// The run variants the viewer's sex-based remap starts.
    static let runVariants = [runNew, femaleRunNew]

    /// The sit variants, in the order `stopAllSitVariants` stops them.
    static let sitVariants = [sitFemale, sitGeneric, sitGround, sitGroundConstrained]

    /// `AGENT_STAND_ANIMS[]` (llanimationstates.cpp:176-188): STAND + the stand variants.
    static let agentStandAnims = [stand, stand1, stand2, stand3, stand4]

    /// `AGENT_WALK_ANIMS[]` (llanimationstates.cpp:176-188).
    static let agentWalkAnims = [walk, run, crouchWalk, turnLeft, turnRight]

    /// Transient motions (aoengine.cpp): the viewer needs the
    /// Linden animation to know the agent's state, so the
    /// replacement starts AND the built-in also starts locally;
    /// on stop the replacements stop and the built-in passes
    /// through. The ground-sit built-in is never stopped
    /// (removing it stands the avatar up); `ANIM_AGENT_WALK` is
    /// never stopped (walking-backwards facing depends on it).
    static let transient: Set<String> = [
        sitGround, sitGroundConstrained, preJump, standUp, land, mediumLand,
    ]
}

// MARK: - The 26 AO states

/// The 26 AO states, in Firestorm's enum order (`AOSet` in
/// fs-aoset.h:33-60). `remapId` is the built-in animation the
/// state overrides (`stateUUIDs` in aoset.cpp:52-96); the Always
/// state's remap id is nil and it is never picked up by motion
/// mapping. `displayName` is the first ZHAO-II name;
/// `alternates` are all the folder/notecard name keys for the
/// state, display name first.
///
/// Shared remap ids (the "// needs special treatment" rows in
/// the source): FLOATING shares HOVER with HOVERING,
/// SWIMMING_FORWARD shares FLY with FLYING, SWIMMING_UP shares
/// HOVER_UP with FLYING_UP, SWIMMING_DOWN shares HOVER_DOWN
/// with FLYING_DOWN. `byRemapId` returns the FIRST state with
/// that remap id in enum order, exactly like Firestorm's
/// `getStateByRemapID` loop; the swim states are reached
/// through the engine's underwater mapping, not through the
/// remap lookup.
enum MacAoState: Int, CaseIterable {
    case standing = 0
    case walking
    case running
    case sitting
    case sittingOnGround
    case crouching
    case crouchWalking
    case landing
    case softLanding
    case standingUp
    case falling
    case flyingDown
    case flyingUp
    case flying
    case flyingSlow
    case hovering
    case jumping
    case preJumping
    case turningRight
    case turningLeft
    case typing
    case floating
    case swimmingForward
    case swimmingUp
    case swimmingDown
    case always

    /// The built-in animation this state overrides, or nil for Always.
    var remapId: String? {
        switch self {
        case .standing: return MacBuiltInAnimations.stand
        case .walking: return MacBuiltInAnimations.walk
        case .running: return MacBuiltInAnimations.run
        case .sitting: return MacBuiltInAnimations.sit
        case .sittingOnGround: return MacBuiltInAnimations.sitGroundConstrained
        case .crouching: return MacBuiltInAnimations.crouch
        case .crouchWalking: return MacBuiltInAnimations.crouchWalk
        case .landing: return MacBuiltInAnimations.land
        case .softLanding: return MacBuiltInAnimations.mediumLand
        case .standingUp: return MacBuiltInAnimations.standUp
        case .falling: return MacBuiltInAnimations.fallDown
        case .flyingDown: return MacBuiltInAnimations.hoverDown
        case .flyingUp: return MacBuiltInAnimations.hoverUp
        case .flying: return MacBuiltInAnimations.fly
        case .flyingSlow: return MacBuiltInAnimations.flySlow
        case .hovering: return MacBuiltInAnimations.hover
        case .jumping: return MacBuiltInAnimations.jump
        case .preJumping: return MacBuiltInAnimations.preJump
        case .turningRight: return MacBuiltInAnimations.turnRight
        case .turningLeft: return MacBuiltInAnimations.turnLeft
        case .typing: return MacBuiltInAnimations.type
        case .floating: return MacBuiltInAnimations.hover
        case .swimmingForward: return MacBuiltInAnimations.fly
        case .swimmingUp: return MacBuiltInAnimations.hoverUp
        case .swimmingDown: return MacBuiltInAnimations.hoverDown
        case .always: return nil
        }
    }

    /// The first ZHAO-II name — also the LLSD serial-form key.
    var displayName: String {
        switch self {
        case .standing: return "Standing"
        case .walking: return "Walking"
        case .running: return "Running"
        case .sitting: return "Sitting"
        case .sittingOnGround: return "Sitting On Ground"
        case .crouching: return "Crouching"
        case .crouchWalking: return "Crouch Walking"
        case .landing: return "Landing"
        case .softLanding: return "Soft Landing"
        case .standingUp: return "Standing Up"
        case .falling: return "Falling"
        case .flyingDown: return "Flying Down"
        case .flyingUp: return "Flying Up"
        case .flying: return "Flying"
        case .flyingSlow: return "Flying Slow"
        case .hovering: return "Hovering"
        case .jumping: return "Jumping"
        case .preJumping: return "Pre Jumping"
        case .turningRight: return "Turning Right"
        case .turningLeft: return "Turning Left"
        case .typing: return "Typing"
        case .floating: return "Floating"
        case .swimmingForward: return "Swimming Forward"
        case .swimmingUp: return "Swimming Up"
        case .swimmingDown: return "Swimming Down"
        case .always: return "Always"
        }
    }

    /// All the folder/notecard name keys for the state, display name first.
    var alternates: [String] {
        switch self {
        case .standing: return ["Standing", "Stand.1", "Stand.2", "Stand.3"]
        case .walking: return ["Walking", "Walk.N"]
        case .running: return ["Running"]
        case .sitting: return ["Sitting", "Sit.N"]
        case .sittingOnGround: return ["Sitting On Ground", "Sit.G"]
        case .crouching: return ["Crouching", "Crouch"]
        case .crouchWalking: return ["Crouch Walking", "Walk.C"]
        case .landing: return ["Landing", "Land.N"]
        case .softLanding: return ["Soft Landing"]
        case .standingUp: return ["Standing Up", "Stand.U"]
        case .falling: return ["Falling"]
        case .flyingDown: return ["Flying Down", "Hover.D"]
        case .flyingUp: return ["Flying Up", "Hover.U"]
        case .flying: return ["Flying", "Fly.N"]
        case .flyingSlow: return ["Flying Slow"]
        case .hovering: return ["Hovering", "Hover.N"]
        case .jumping: return ["Jumping", "Jump.N"]
        case .preJumping: return ["Pre Jumping", "Jump.P"]
        case .turningRight: return ["Turning Right", "Turn.R"]
        case .turningLeft: return ["Turning Left", "Turn.L"]
        case .typing: return ["Typing"]
        case .floating: return ["Floating", "Swim.H"]
        case .swimmingForward: return ["Swimming Forward", "Swim.N"]
        case .swimmingUp: return ["Swimming Up", "Swim.U"]
        case .swimmingDown: return ["Swimming Down", "Swim.D"]
        case .always: return ["Always"]
        }
    }

    /// Firestorm's `getStateByRemapID` (aoset.cpp:155-177): a
    /// zero id never maps; `SIT_GROUND` is normalised to
    /// `SIT_GROUND_CONSTRAINED` first; then the first state in
    /// enum order with that remap id wins.
    static func byRemapId(_ id: String) -> MacAoState? {
        if id == macAoZeroUuid { return nil }
        let remap = id == MacBuiltInAnimations.sitGround
            ? MacBuiltInAnimations.sitGroundConstrained : id
        return allCases.first { $0.remapId == remap }
    }

    /// A state by its display name or any ZHAO-II alternate name (case-insensitive).
    static func byName(_ name: String) -> MacAoState? {
        allCases.first { state in
            state.alternates.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
        }
    }

    /// The states the cleanup loop covers (Firestorm's
    /// `stopCurrentAnimations` sweep, aoengine.cpp:989-1040):
    /// the posture states whose steps the engine stops when
    /// another state starts. Transient states and TYPE are
    /// excluded. Both states of a shared remap id are listed
    /// (FLOATING and HOVERING share HOVER, etc.), so this is a
    /// state set, not a remap-id set. A plain static — no
    /// circular init, so the core's lazy-init trap cannot occur
    /// here (see the file header).
    static let cleanupStates: Set<MacAoState> = [
        .standing, .walking, .running, .sitting, .sittingOnGround,
        .crouching, .crouchWalking, .falling, .flyingDown, .flyingUp,
        .flying, .flyingSlow, .hovering, .jumping, .turningRight,
        .turningLeft, .floating, .swimmingForward, .swimmingUp,
        .swimmingDown,
    ]
}

// MARK: - The set model (pure data — the runtime cursors live in the core engine)

/// One animation in an AO set (Firestorm's `AOAnimation`): the
/// asset to play, the inventory item it came from (for "find
/// original in inventory"), and the sort order the set folder
/// carries. The asset id is the one the engine plays; a zero
/// asset id means the shell has not resolved the inventory item
/// to an asset yet, and the engine skips it.
struct MacAoAnimation: Equatable {
    var name: String
    var assetId: String
    var inventoryId: String = macAoZeroUuid
    var sortOrder: Int = -1
}

/// One step of a state (Firestorm's `AOAnimationStep`): one
/// animation, or a group playing several simultaneously.
struct MacAoStep: Equatable {
    var name: String
    var inventoryId: String = macAoZeroUuid
    var sortOrder: Int = -1
    var members: [MacAoAnimation] = []
}

/// One named parallel track of a state (Firestorm's `AOTrack`):
/// its own list, cycle, random and cycle time.
struct MacAoTrack: Equatable {
    var name: String
    var inventoryId: String = macAoZeroUuid
    var cycle: Bool = false
    var random: Bool = false
    var cycleTime: Float = 0
    var animations: [MacAoAnimation] = []
}

/// The configuration of one state in a set: its steps, its
/// tracks, and its cycle behaviour.
struct MacAoStateConfig: Equatable {
    var state: MacAoState
    var cycle: Bool = false
    var random: Bool = false
    var cycleTime: Float = 0
    var steps: [MacAoStep] = []
    var tracks: [MacAoTrack] = []
}

/// An AO set (Firestorm's `AOSet`): a named set of state
/// configurations plus the set-level options. The runtime
/// cursors (current step / track indices, which animations are
/// playing) live in the core engine, not here — this is pure,
/// persisted data, so a set can be copied, serialised and
/// reloaded without losing its place.
///
/// Set-level options (from the set folder name encoding, see
/// `MacAoInventoryLayout`): `sitOverride` (`:SO`) — override
/// sits; `smart` (`:SM`) — smart sit (back off when
/// seat-scripted animations play); `mouselookStandDisable`
/// (`:DM`) — do not override stands in mouselook.
struct MacAoSet: Equatable {
    var name: String
    var inventoryId: String = macAoZeroUuid
    var sitOverride: Bool = false
    var smart: Bool = false
    var mouselookStandDisable: Bool = false
    /// Keyed by state; states absent from the map have no override.
    var states: [MacAoState: MacAoStateConfig] = [:]

    /// A copy under a new name, with no inventory folder yet (Firestorm's set cloning).
    func clone(newName: String) -> MacAoSet {
        var copy = self
        copy.name = newName
        copy.inventoryId = macAoZeroUuid
        return copy
    }
}

// MARK: - Inventory-folder layout (constants, not a reader)

/// The Firestorm inventory-folder layout for AO sets
/// (aoengine.cpp), as constants for a shell that reads or
/// writes sets in place. The layout is `#Firestorm` (at the
/// inventory root) → `#AO` → `<set>` → `<state>` folders, with
/// steps as animation links inside the state folder, groups as
/// `<name>:OR<sortOrder>` subfolders and tracks as
/// `<name>:TR[:CT<time>][:CY][:RN]` subfolders.
///
/// Reading sets in place from inventory is a follow-up chunk
/// (it needs inventory traversal + link resolution); these
/// constants pin the layout it must read.
enum MacAoInventoryLayout {
    static let rootFolderName = "#Firestorm"
    static let aoFolderName = "#AO"
    static let setSitOverrideSuffix = ":SO"
    static let setSmartSuffix = ":SM"
    static let setMouselookStandDisableSuffix = ":DM"
    static let setDefaultSuffix = ":**"
    static let trackSuffix = ":TR"
    static let groupSuffix = ":OR"

    /// The folder name a set serialises to (without the default-set suffix).
    static func setFolderName(_ set: MacAoSet) -> String {
        var name = set.name
        if set.sitOverride { name += setSitOverrideSuffix }
        if set.smart { name += setSmartSuffix }
        if set.mouselookStandDisable { name += setMouselookStandDisableSuffix }
        return name
    }

    /// The folder name a state configuration serialises to.
    static func stateFolderName(_ config: MacAoStateConfig) -> String {
        var name = config.state.displayName
        if config.cycleTime > 0 { name += ":CT" + formatTwoDecimals(config.cycleTime) }
        if config.cycle { name += ":CY" }
        if config.random { name += ":RN" }
        return name
    }

    /// The folder name a track serialises to.
    static func trackFolderName(_ track: MacAoTrack) -> String {
        var name = track.name + trackSuffix
        if track.cycleTime > 0 { name += ":CT" + formatTwoDecimals(track.cycleTime) }
        if track.cycle { name += ":CY" }
        if track.random { name += ":RN" }
        return name
    }

    /// Two-decimal formatting (`llformat(":CT%.2f")` in the source).
    static func formatTwoDecimals(_ value: Float) -> String {
        let scaled = Int((value * 100).rounded())
        let whole = scaled / 100
        let frac = scaled % 100
        return "\(whole).\(frac < 10 ? "0\(frac)" : "\(frac)")"
    }

    /// The folder name a group step serialises to.
    static func groupFolderName(_ step: MacAoStep) -> String {
        "\(step.name)\(groupSuffix)\(step.sortOrder)"
    }
}

// MARK: - Pure cycle-index rules (the off-by-one, in Swift, for the vectors)

/// The timed-cycle step advance — Firestorm's
/// `AOSet::getAnimationsForState` index rule, as a pure
/// function: when the state cycles, the index advances BEFORE
/// the step is read, so a cycling track's first play is index
/// 1, not 0 (the index starts 0); with cycle off the index
/// does not move. Random is a uniform pick, repeats allowed
/// (Slipstream deliberately avoids repeats; this engine does
/// not). `count` is the step count; the result is always in
/// range. With one step the advance wraps to 0 — the same
/// step — so the engine's "no-op when the animation did not
/// change" guard covers it.
func macAoCycleStepIndex(current: Int, count: Int, cycle: Bool, random: Bool, using generator: inout some RandomNumberGenerator) -> Int {
    guard count > 0 else { return 0 }
    guard cycle else { return current < count ? current : 0 }
    if random {
        return Int.random(in: 0..<count, using: &generator)
    }
    return (current + 1) % count
}

/// Manual cycling (the shell's next/previous-stand): adjusts
/// the index directly and works even with cycling switched
/// off (Firestorm's `cycle()`, NEXT / PREVIOUS). The index
/// clamps to 0 when the step list shrank through editing.
func macAoManualNextIndex(current: Int, count: Int) -> Int {
    guard count > 0 else { return 0 }
    let clamped = current < count ? current : 0
    return (clamped + 1) % count
}

/// Manual cycling backward: index 0 wraps to the last step.
func macAoManualPreviousIndex(current: Int, count: Int) -> Int {
    guard count > 0 else { return 0 }
    let clamped = current < count ? current : 0
    return clamped == 0 ? count - 1 : clamped - 1
}

// MARK: - Per-account file layout (the shell owns the file, the core owns the format)

/// The per-account AO set files: one LLSD-XML file per set, in
/// the core's serial form, under the app's Application Support
/// container. The directory is created by the app itself on
/// first use; no new sandbox entitlement is needed (the
/// Macro/TextMode/Camera precedent).
///
///     ~/Library/Application Support/Linkpoint/AnimationOverride/<account>/<set>.llsd
///
/// The set file name is the set name with path separators and
/// control characters replaced — the file name is a storage
/// detail, never shown to the user; the set's own `name` field
/// inside the file is authoritative. Two sets whose names
/// sanitise identically collide on disk by design (the same
/// rule as the macro file names); the picker lists the sets
/// by their in-file names.
enum MacAoSetFile {
    static let folderName = "AnimationOverride"
    static let fileExtension = "llsd"

    /// The account's AO directory. Nil when the account is nil
    /// (signed out) — the shell writes nothing then.
    static func directory(for account: String?) -> URL? {
        guard let account, !account.isEmpty else { return nil }
        guard let base = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first else { return nil }
        return base
            .appendingPathComponent("Linkpoint", isDirectory: true)
            .appendingPathComponent(folderName, isDirectory: true)
            .appendingPathComponent(sanitizedAccount(account), isDirectory: true)
    }

    /// Avatar names cannot contain a slash, but a directory name
    /// must never be built from unchecked input: strip path
    /// separators and control characters so the account can never
    /// escape its own AnimationOverride directory. Same sanitiser
    /// as the text-mode / macro stores — the stores must agree, so
    /// an account maps to the same directory name in each.
    static func sanitizedAccount(_ account: String) -> String {
        var name = ""
        name.reserveCapacity(account.count)
        for scalar in account.unicodeScalars {
            if scalar == "/" || scalar == "\\" || scalar.value < 0x20 {
                name.append("-")
            } else {
                name.unicodeScalars.append(scalar)
            }
        }
        return name.isEmpty ? "Unknown" : name
    }

    /// The file a set lives in. The name is sanitised for the
    /// filesystem; the set's in-file `name` is authoritative.
    static func fileURL(for setName: String, account: String?) -> URL? {
        guard let dir = directory(for: account) else { return nil }
        return dir.appendingPathComponent(sanitizedFileName(setName) + "." + fileExtension)
    }

    /// The set names on disk for an account, by file name
    /// (without the extension), sorted. Empty when the account
    /// has no sets yet — an empty set list, never an error.
    static func setNames(for account: String?) -> [String] {
        guard let dir = directory(for: account) else { return [] }
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else {
            return []
        }
        return names
            .filter { $0.hasSuffix("." + fileExtension) }
            .map { String($0.dropLast(fileExtension.count + 1)) }
            .sorted()
    }

    /// Replace path separators, control characters and the
    /// characters macOS filenames forbid, with `_`. An empty
    /// result becomes `"Untitled"`.
    static func sanitizedFileName(_ name: String) -> String {
        let cleaned = name.unicodeScalars.map { scalar -> Character in
            let forbidden = scalar == "/" || scalar == ":" || scalar == "\0"
                || CharacterSet.controlCharacters.contains(scalar)
            return forbidden ? "_" : Character(scalar)
        }
        let out = String(cleaned)
        return out.isEmpty ? "Untitled" : out
    }
}
