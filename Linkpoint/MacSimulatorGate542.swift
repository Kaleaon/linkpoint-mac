import Foundation

// Mirror cycle 542 (macOS) — Android PR #374 "Gate
// simulator controls on connection state with safe UI
// action boundary" (merge 44013776, head 9a249e64,
// base 8f6955cd, 9 files +980/-201), read exactly via
// PAT gh.py (pulls/374 + pulls/374/files,
// GH_LIMIT=1000000) at Android head aaf71c41.
//
// Android slice: a shared UI-layer boundary so panels
// that stay interactive during RECONNECTING cannot
// crash the UI thread with IllegalStateException from
// ViewerSession simulator calls.
//  - ConnectedSessionActions: isConnected() is exactly
//    state == CONNECTED; runConnectedSessionAction
//    skips (false + optional status) when not
//    connected, catches IllegalStateException from a
//    disconnect race between check and call (false +
//    optional status), rethrows CancellationException
//    and every other failure, true only on success —
//    callers apply optimistic local state only on
//    true. SimulatorReconnectingBanner: polite live
//    region, localized notice, per-surface test tag.
//  - Balance: pill still opens the dialog with the
//    cached balance while reconnecting; the open-time
//    refresh and the Refresh button gate on connected.
//  - Build Studio: banner; every simulator-mutating
//    control disabled while not connected (multi-
//    select/link, create, object flags, permissions
//    ANDed with the permission bits, shape, legacy +
//    PBR texture commit ANDed with canCommitPbrEdit,
//    contents incl. Retry/copy, delete/add-item
//    dialogs); task-inventory fetch guarded and
//    re-run when connection returns; local inputs,
//    inspection and dismissal stay enabled. WorldScreen
//    linkObjects dispatch guarded the same way.
//  - LSL editor: banner; queryScriptRunning guarded
//    on open; Running toggle, Reset and Save & Compile
//    (ANDed with canSave) disabled; code editing,
//    Mono/LSL2 toggle and Close stay enabled; local
//    `running` flips only after a successful dispatch.
//  - Estate/region tools: banner; covenant request
//    guarded and re-run on reconnect; all mutating
//    controls and the confirmation dialog's Confirm
//    (ANDed with buy-pass validation) disabled while
//    not connected; broadcast text input and dialog
//    Cancel stay enabled; sends route through the
//    boundary with a status callback.
//
// Credited prior macOS work, not duplicated:
// MacDisconnectOrdering507 (kick/disconnect ordering,
// auto-reconnect), MacParcelAdminGate491 (authorization
// gating, present-but-disabled menu items, recompute-
// never-cache), MacBuildStudioPickerPolicy475,
// MacPaymentModel (balance/payment model). Code search
// on linkpoint-mac main 3a8319af: runConnectedSession-
// Action / SimulatorReconnecting = 0 hits — the
// connection-state gate is the gap. Base untouched
// (U-67; the gate predicate is a shared-core
// candidate, noted only).
//
// macOS translation, never an Android/iOS copy:
// one session-scoped gate shared by every window
// (all windows disable together; per-window drafts,
// selections and scroll stay local and are never
// cleared by a reconnect), menu-bar items present-
// but-disabled with a status line (macOS convention,
// cf. cycle 491), keyboard shortcuts route through
// the same boundary as clicks, the banner shows in
// the key window's inspector/sidebar while non-key
// windows show disabled controls + tooltip reason,
// and exactly one VoiceOver announcement per
// disconnect episode however many windows are open.
// Local file work follows macOS conventions: saving
// an LSL draft to disk stays enabled while
// disconnected; only Save & Compile (simulator)
// gates. Escape always cancels dialogs.
//
// Origin defects recorded, not copied:
//  - The banner renders for every non-CONNECTED state
//    yet always says "Reconnecting" — wrong while
//    plainly disconnected or first connecting. Here
//    the notice text is state-specific.
//  - Status reporting is opt-in per call site
//    (message + callback both optional); most Build
//    Studio / LSL / balance sites pass neither, so a
//    skipped or race-caught action fails silently.
//    Here every gated dispatch yields a status.
//  - Auto-refresh effects keyed on isConnected refire
//    on every flap with no dedupe. Here refreshes are
//    claimed once per connection epoch, session-wide,
//    so multi-window + flapping cannot multiply them.
//  - The LSL editor queries running state only on
//    open; after a reconnect it shows stale state
//    until reopened. Here an open editor re-queries
//    once on the new epoch.
//  - Half the regression tests are source-string
//    contains() checks. Here behaviour is pinned by
//    vectors over the policy itself.

/// Host-mapped session connection state. Only
/// `.connected` may dispatch simulator actions;
/// every other state gates identically (Android:
/// `state == ConnectionState.CONNECTED`).
enum MacConnectionState542: Equatable {
    case disconnected
    case connecting
    case connected
    case reconnecting

    var isConnected: Bool { self == .connected }
}

/// The four Android surfaces plus the WorldScreen
/// link dispatch, as macOS windows/inspectors.
enum MacGateSurface542: Equatable, CaseIterable {
    case balance
    case buildStudio
    case lslEditor
    case estateTools
    case worldLink

    /// Accessibility identifier for the banner, the
    /// macOS analogue of Android's per-surface tag.
    var bannerIdentifier: String {
        switch self {
        case .balance: return "mac.balance.reconnectingBanner"
        case .buildStudio: return "mac.build.reconnectingBanner"
        case .lslEditor: return "mac.lsl.reconnectingBanner"
        case .estateTools: return "mac.estate.reconnectingBanner"
        case .worldLink: return "mac.world.reconnectingBanner"
        }
    }
}

/// What a control does when activated.
enum MacGateActionKind542: Equatable {
    /// Mutates simulator state (build edits, estate
    /// sends, script running/reset/compile, link).
    case simulatorMutating
    /// Reads from the simulator (balance refresh,
    /// task inventory, script-running query, covenant
    /// request). Gated exactly like mutation: the
    /// session throws for these too while reconnecting.
    case simulatorQuery
    /// Purely local: text/code editing, inspection,
    /// tab/selection changes, opening a dialog over
    /// cached data, dismissal/cancel, saving a draft
    /// to a local file. Never gated by connection.
    case localOnly
}

enum MacSimulatorGate542 {
    /// Control enablement: local work needs only its
    /// own prerequisite; simulator work additionally
    /// needs a live connection. Prerequisites AND in,
    /// never replace the gate (Android: permission
    /// bits, canCommitPbrEdit, canSave, buy-pass
    /// validation, non-blank broadcast text).
    static func isEnabled(
        state: MacConnectionState542,
        kind: MacGateActionKind542,
        prerequisite: Bool = true
    ) -> Bool {
        guard prerequisite else { return false }
        switch kind {
        case .localOnly: return true
        case .simulatorMutating, .simulatorQuery:
            return state.isConnected
        }
    }

    /// Confirmation-dialog rule (estate tools): the
    /// dialog survives a disconnect, Confirm disables,
    /// Cancel/Escape always works.
    static func confirmEnabled(
        state: MacConnectionState542,
        validationPassed: Bool
    ) -> Bool {
        state.isConnected && validationPassed
    }
    static let cancelAlwaysEnabled = true

    /// Banner: shown on an open surface while not
    /// connected, in the key window only; non-key
    /// windows rely on disabled controls + tooltip so
    /// a multi-window desktop does not repeat it.
    static func bannerVisible(
        state: MacConnectionState542,
        surfaceOpen: Bool,
        windowIsKey: Bool
    ) -> Bool {
        surfaceOpen && windowIsKey && !state.isConnected
    }

    /// State-specific notice (fixes Android's
    /// always-"Reconnecting" text). Nil when connected.
    static func bannerText(
        state: MacConnectionState542
    ) -> String? {
        switch state {
        case .connected: return nil
        case .reconnecting:
            return "Reconnecting to simulator. "
                + "Simulator actions pause until connected."
        case .connecting:
            return "Connecting to simulator. "
                + "Simulator actions pause until connected."
        case .disconnected:
            return "Not connected to a simulator. "
                + "Simulator actions are unavailable."
        }
    }

    /// Tooltip / menu status reason for a disabled
    /// simulator control; nil when it would be enabled.
    static func disabledReason(
        state: MacConnectionState542,
        kind: MacGateActionKind542,
        prerequisite: Bool = true
    ) -> String? {
        if isEnabled(state: state, kind: kind,
                     prerequisite: prerequisite) {
            return nil
        }
        if kind != .localOnly && !state.isConnected {
            return bannerText(state: state)
        }
        return nil // prerequisite-only: control explains itself
    }

    /// One VoiceOver announcement per disconnect
    /// episode, session-wide: announce on entering a
    /// non-connected state from connected, never per
    /// window and never again while still down.
    static func shouldAnnounce(
        previous: MacConnectionState542,
        current: MacConnectionState542
    ) -> Bool {
        previous.isConnected && !current.isConnected
    }
}

/// Errors the host maps onto the gate boundary. The
/// disconnect-race case is Android's caught
/// IllegalStateException; cancellation and all other
/// failures propagate untouched.
enum MacGateError542: Error, Equatable {
    case disconnectRace
    case cancelled
}

enum MacGateOutcome542: Equatable {
    case dispatched
    case skippedNotConnected
    case caughtDisconnectRace

    var succeeded: Bool { self == .dispatched }
}

enum MacConnectedDispatch542 {
    /// Safe-dispatch boundary. Re-reads live state at
    /// dispatch time (a menu shortcut or a click in a
    /// non-key window can race the banner), skips
    /// without invoking `action` when not connected,
    /// converts a disconnect race into a status, and
    /// rethrows cancellation / unknown failures.
    /// Every non-dispatched outcome reports a status —
    /// never the silent Android opt-in.
    @discardableResult
    static func run(
        state: () -> MacConnectionState542,
        onStatus: (String) -> Void,
        action: () throws -> Void
    ) throws -> MacGateOutcome542 {
        let now = state()
        guard now.isConnected else {
            onStatus(MacSimulatorGate542.bannerText(state: now)
                ?? "Simulator actions are unavailable.")
            return .skippedNotConnected
        }
        do {
            try action()
            return .dispatched
        } catch MacGateError542.disconnectRace {
            onStatus("Reconnecting to simulator. "
                + "Please wait until connected.")
            return .caughtDisconnectRace
        }
        // .cancelled and every other error propagate.
    }

    /// Optimistic local state may change only after a
    /// successful dispatch (Android LSL `running`,
    /// Build Studio flag toggles).
    static func mayApplyLocalMutation(
        outcome: MacGateOutcome542
    ) -> Bool {
        outcome.succeeded
    }
}

/// Connection-epoch claim set for auto-refresh:
/// balance, build contents, estate covenant and the
/// open LSL editor's running query each refresh once
/// per epoch, claimed session-wide so several windows
/// (or a flapping link re-entering CONNECTED within
/// the same epoch claim) cannot multiply requests.
/// A new epoch begins on each entry into CONNECTED
/// from a non-connected state.
struct MacGateRefresh542: Equatable {
    private(set) var epoch: Int = 0
    private var claimed: Set<String> = []
    private var wasConnected = false

    /// Feed every state transition; returns true when
    /// this transition opened a new epoch.
    @discardableResult
    mutating func observe(
        _ state: MacConnectionState542
    ) -> Bool {
        defer { wasConnected = state.isConnected }
        guard state.isConnected && !wasConnected else {
            return false
        }
        epoch += 1
        claimed.removeAll()
        return true
    }

    /// Surfaces that auto-refresh on (re)connect.
    /// World-link has no refresh; it is dispatch-only.
    static func autoRefreshes(
        _ surface: MacGateSurface542
    ) -> Bool {
        surface != .worldLink
    }

    /// Claim this surface's refresh for the current
    /// epoch. False when disconnected, when the
    /// surface never auto-refreshes, or when another
    /// window already claimed it this epoch.
    mutating func claimRefresh(
        surface: MacGateSurface542,
        state: MacConnectionState542,
        surfaceOpen: Bool
    ) -> Bool {
        guard state.isConnected, surfaceOpen,
              Self.autoRefreshes(surface) else {
            return false
        }
        let key = "\(epoch):\(surface)"
        guard !claimed.contains(key) else { return false }
        claimed.insert(key)
        return true
    }
}

/// Pinned control catalog: which controls gate and
/// which stay local, per surface (Android PR #374
/// surface sweep). Menu-bar items mirror the gated
/// set present-but-disabled; shortcuts dispatch
/// through MacConnectedDispatch542.
enum MacGateCatalog542 {
    static let gated: [MacGateSurface542: [String]] = [
        .balance: ["refreshBalance"],
        .buildStudio: [
            "link", "unlink", "create", "duplicate",
            "delete", "objectFlags", "permissions",
            "shapeEdit", "textureLegacyCommit",
            "texturePbrCommit", "contentsRetry",
            "contentsCopy", "addItem", "taskInventory",
        ],
        .lslEditor: [
            "runningToggle", "reset", "saveAndCompile",
            "queryRunning",
        ],
        .estateTools: [
            "covenantRequest", "buyLand", "deedToGroup",
            "broadcast", "topScripts", "confirmAction",
        ],
        .worldLink: ["linkObjects"],
    ]

    static let local: [MacGateSurface542: [String]] = [
        .balance: ["openDialogCached", "closeDialog"],
        .buildStudio: [
            "inspect", "selectTab", "editLocalFields",
            "dismissDialog",
        ],
        .lslEditor: [
            "editCode", "monoToggle", "saveDraftToFile",
            "closeEditor",
        ],
        .estateTools: ["editBroadcastText", "cancelDialog"],
        .worldLink: ["inspectSelection"],
    ]

    static func kind(
        surface: MacGateSurface542, control: String
    ) -> MacGateActionKind542? {
        if gated[surface]?.contains(control) == true {
            // Read-only simulator queries gate too.
            switch control {
            case "refreshBalance", "taskInventory",
                 "queryRunning", "covenantRequest":
                return .simulatorQuery
            default:
                return .simulatorMutating
            }
        }
        if local[surface]?.contains(control) == true {
            return .localOnly
        }
        return nil
    }
}
