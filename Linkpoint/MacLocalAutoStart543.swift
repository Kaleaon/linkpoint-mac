import Foundation

// Mirror cycle 543 (macOS) — Android PR #363 "Enable
// passwordless local simulator auto-start" (merge
// bbf7a101, head 0abf714d, base bfc2a50d, 1 commit,
// 4 files +148/-10), read exactly via PAT gh.py
// (pulls/363 + compare base...head) at Android head
// aaf71c41.
//
// Android slice:
//  - LoginMfaUiLogic.isPasswordOptional(gridKey) is
//    exactly gridKey == Grid.LOCAL.key. It replaced
//    the old "local AND currently Hosting" gate, so
//    the password is optional while the on-device
//    simulator is Stopped, Starting, Hosting or
//    Failed alike; the field label becomes
//    "Password (optional)" and both the primary
//    submit blocker and the disconnect-reconnect
//    action honour it. One tap on Log in starts the
//    simulator and enters it.
//  - ViewerHost.login resolves the live endpoint
//    AFTER ensureLocalGridReady (Hosting returns at
//    once; Stopped/Failed start then wait; Starting
//    waits; 10 s timeout yields Failed with a
//    message; Failed aborts the login):
//    resolveLocalLoginTarget copies the Hosting
//    loginUrl over the preset and substitutes
//    LocalGridRuntime.activeSecret() for the entered
//    password, falling back to the entered password
//    when the secret is null (LAN invite codes).
//    Non-local grids are never rewritten.
//  - Local logins retain no secret
//    (retainedSecret = "") and skip both
//    prefs.savePassword and prefs.clearSavedPassword;
//    external-grid password/ToS/persistence is
//    unchanged. ToS is never required for LOCAL.
//
// Credited prior macOS work, not duplicated:
// LocalRegion.swift (cycle 180: grid key "local",
// preset http://127.0.0.1:19000/login, hosting
// status incl. waitingOnBase, invite code in
// Keychain, private-LAN rule), LoginViewModel
// (canLogIn via MacMfaHardening.canSubmit, known
// grid keys incl. "local" vs the DIFFERENT
// "local-opensim"), MacTosAcceptance (per-grid ToS
// store), MacSimulatorGate542 (connection gating).
// Code search on linkpoint-mac main ac9bd5ee:
// passwordOptional / isPasswordOptional /
// resolveLocalLoginTarget = 0 hits — the
// passwordless auto-start contract is the gap.
// Base untouched (U-67; the optional-password
// predicate is a shared-core candidate, noted only).
//
// macOS translation, never an Android/iOS copy:
// one app-scoped simulator and one login attempt
// shared by every window (a second window's Log in
// button or the menu-bar Login item joins the
// in-flight attempt instead of starting a second
// simulator); Return in the (blank) password field
// submits for the local grid exactly as the button
// does; the Save-password checkbox is disabled for
// the local grid (nothing to save — the secret is
// generated per run and lives only in memory /
// Keychain invite storage, never UserDefaults);
// sandbox entitlements already carry network
// server+client (cycle 180), so no new entitlement;
// exactly one VoiceOver announcement per start
// episode however many windows are open.
//
// Origin defects recorded, not copied:
//  - resolveLocalLoginTarget silently returns the
//    preset URL + entered password for any
//    non-Hosting status; only the caller's Failed
//    check saves it, and a Starting/Stopped reuse
//    would dispatch against a dead preset. Here a
//    non-Hosting local resolve is an explicit
//    .notReady and never dispatchable.
//  - The secret fallback is null-only: an empty
//    activeSecret overrides a typed LAN invite
//    code. Here a blank secret falls back too.
//  - The Hosting loginUrl is copied unvalidated:
//    a blank or public-host URL would receive the
//    generated secret. Here the URL must parse,
//    be http/https, and be loopback (or private
//    LAN when shareable) or the login does not
//    dispatch.
//  - Status and secret are read in two separate
//    calls, so a restart between them can pair a
//    stale URL with a fresh secret (or the
//    reverse). Here they arrive as one snapshot
//    carrying an epoch, and a resolved target is
//    only current for that epoch.
//  - Local logins skip clearSavedPassword, so a
//    password saved for the local grid before this
//    change lingers in the store forever. Here
//    the plan purges that stale local entry and
//    never saves a new one.

/// The on-device simulator's hosting state, host-
/// mapped from LocalRegionStatus (cycle 180).
/// `.waitingOnBase` is macOS-honest: until the base
/// server surface lands (F180-B1) auto-start cannot
/// proceed and must say so, never fake hosting.
enum MacLocalHostingState543: Equatable {
    case stopped
    case waitingOnBase
    case starting
    case hosting(loginURL: String, shareable: Bool)
    case failed(message: String)
}

/// One atomic read of hosting state + generated
/// secret. `epoch` increments on every simulator
/// (re)start; a target resolved from an older epoch
/// is stale and must be re-resolved.
struct MacLocalHostingSnapshot543: Equatable {
    var state: MacLocalHostingState543
    var activeSecret: String?
    var epoch: Int
}

enum MacLocalPasswordSource543: Equatable {
    case entered
    case generatedSecret
}

enum MacLocalNotReady543: Equatable {
    case stopped
    case starting
    case waitingOnBase
    case failed(message: String)
    case invalidHostingURL
}

/// The dispatchable login target, or why there is
/// none. Only `.external` and `.local` may dispatch.
enum MacLocalResolvedTarget543: Equatable {
    case external(loginURL: String, password: String)
    case local(loginURL: String, password: String,
               source: MacLocalPasswordSource543,
               epoch: Int)
    case notReady(MacLocalNotReady543)

    var isDispatchable: Bool {
        switch self {
        case .external, .local: return true
        case .notReady: return false
        }
    }
}

/// What pressing Log in does about the simulator
/// (Android ensureLocalGridReady, made explicit).
enum MacLocalStartPlan543: Equatable {
    /// Already hosting: resolve and dispatch.
    case proceedNow
    /// Stopped or Failed: start, then wait.
    case startThenWait
    /// Starting: wait only — never double-start.
    case waitOnly
    /// Base server surface absent (F180-B1).
    case unavailableWaitingOnBase
}

enum MacLocalSubmitBlocker543: Equatable {
    case working
    case blankName
    case passwordRequired
    case termsNotAccepted
    case customStartNeedsDestination
    case mfaCodeRequired
}

/// What happens to the stored password after an
/// attempt (Android: local skips save AND clear;
/// here the stale local entry is purged instead).
enum MacLocalPasswordPersistence543: Equatable {
    case saveEntered
    case clearSaved
    case purgeStaleLocalEntry
}

/// Single-flight claim across windows/menu/Return.
enum MacLocalClaim543: Equatable {
    case startNew(claimID: Int)
    case joinExisting(claimID: Int)
}

enum MacLocalAutoStart543 {
    /// The on-device local region's grid key
    /// (Android Grid.LOCAL.key; macOS cycle 180).
    /// "local-opensim" is a DIFFERENT grid (an
    /// external OpenSim at :9000) and is NOT
    /// password-optional.
    static let localGridKey = "local"

    /// Android LOCAL_GRID_START_TIMEOUT_MS.
    static let startTimeoutMilliseconds = 10_000

    static func isLocalGrid(gridKey: String) -> Bool {
        gridKey == localGridKey
    }

    /// Password optional for the local grid in
    /// EVERY hosting state — that is the whole
    /// point of PR #363 (Log in auto-starts).
    static func isPasswordOptional(gridKey: String) -> Bool {
        isLocalGrid(gridKey: gridKey)
    }

    /// The local region has no external ToS
    /// (Android requiresTermsAcceptance); every
    /// other grid keeps its per-grid acceptance
    /// (MacTosAcceptance owns the store).
    static func requiresTermsAcceptance(gridKey: String) -> Bool {
        !isLocalGrid(gridKey: gridKey)
    }

    static func passwordFieldLabel(gridKey: String) -> String {
        isPasswordOptional(gridKey: gridKey)
            ? "Password (optional)" : "Password"
    }

    /// First blocker wins, in form order. A blank
    /// password blocks only when it is not
    /// optional; unaccepted ToS blocks only when
    /// ToS is required. MFA code presence is the
    /// sanitized-input check MacMfaHardening owns;
    /// here only emptiness gates.
    static func submitBlocker(
        working: Bool,
        gridKey: String,
        name: String,
        password: String,
        tosAccepted: Bool,
        customStartMode: Bool,
        hasSelectedDestination: Bool,
        needsMfa: Bool,
        mfaInput: String
    ) -> MacLocalSubmitBlocker543? {
        if working { return .working }
        if name.trimmingCharacters(in: .whitespaces).isEmpty {
            return .blankName
        }
        if password.isEmpty
            && !isPasswordOptional(gridKey: gridKey) {
            return .passwordRequired
        }
        if requiresTermsAcceptance(gridKey: gridKey)
            && !tosAccepted {
            return .termsNotAccepted
        }
        if customStartMode && !hasSelectedDestination {
            return .customStartNeedsDestination
        }
        if needsMfa
            && mfaInput.trimmingCharacters(
                in: .whitespaces).isEmpty {
            return .mfaCodeRequired
        }
        return nil
    }

    static func canSubmit(
        working: Bool,
        gridKey: String,
        name: String,
        password: String,
        tosAccepted: Bool,
        customStartMode: Bool,
        hasSelectedDestination: Bool,
        needsMfa: Bool,
        mfaInput: String
    ) -> Bool {
        submitBlocker(
            working: working, gridKey: gridKey,
            name: name, password: password,
            tosAccepted: tosAccepted,
            customStartMode: customStartMode,
            hasSelectedDestination: hasSelectedDestination,
            needsMfa: needsMfa, mfaInput: mfaInput) == nil
    }

    /// Disconnect-notice Reconnect (Android
    /// canReconnect): same optional-password and
    /// ToS rules as the primary submit.
    static func canReconnect(
        working: Bool,
        gridKey: String,
        name: String,
        password: String,
        tosAccepted: Bool
    ) -> Bool {
        !working
            && !name.trimmingCharacters(
                in: .whitespaces).isEmpty
            && (!password.isEmpty
                || isPasswordOptional(gridKey: gridKey))
            && (!requiresTermsAcceptance(gridKey: gridKey)
                || tosAccepted)
    }

    static func startPlan(
        state: MacLocalHostingState543
    ) -> MacLocalStartPlan543 {
        switch state {
        case .hosting: return .proceedNow
        case .stopped, .failed: return .startThenWait
        case .starting: return .waitOnly
        case .waitingOnBase: return .unavailableWaitingOnBase
        }
    }

    /// Android's timeout failure text, seconds
    /// derived from the pinned timeout.
    static var timeoutFailureMessage: String {
        "Local region simulator did not start within "
            + "\(startTimeoutMilliseconds / 1000) seconds."
    }

    /// Resolve AFTER the start plan completes
    /// (hosting), from one snapshot. External grids
    /// pass through untouched even if a hosting
    /// snapshot is supplied. A local non-hosting
    /// snapshot is .notReady, never a dispatch
    /// against the preset URL.
    static func resolve(
        gridKey: String,
        presetLoginURL: String,
        enteredPassword: String,
        snapshot: MacLocalHostingSnapshot543
    ) -> MacLocalResolvedTarget543 {
        guard isLocalGrid(gridKey: gridKey) else {
            return .external(loginURL: presetLoginURL,
                             password: enteredPassword)
        }
        switch snapshot.state {
        case .stopped:
            return .notReady(.stopped)
        case .starting:
            return .notReady(.starting)
        case .waitingOnBase:
            return .notReady(.waitingOnBase)
        case .failed(let message):
            return .notReady(.failed(message: message))
        case .hosting(let loginURL, let shareable):
            guard isHostingURLAcceptable(
                loginURL, shareable: shareable) else {
                return .notReady(.invalidHostingURL)
            }
            if let secret = snapshot.activeSecret,
               !secret.trimmingCharacters(
                   in: .whitespaces).isEmpty {
                return .local(
                    loginURL: loginURL, password: secret,
                    source: .generatedSecret,
                    epoch: snapshot.epoch)
            }
            // No generated secret (or a blank one):
            // the entered password / LAN invite code
            // is the credential, as on Android.
            return .local(
                loginURL: loginURL,
                password: enteredPassword,
                source: .entered, epoch: snapshot.epoch)
        }
    }

    /// A resolved local target is current only for
    /// the epoch it was resolved from; a simulator
    /// restart (new epoch, new secret/URL) forces
    /// re-resolution before dispatch.
    static func isCurrent(
        target: MacLocalResolvedTarget543,
        currentEpoch: Int
    ) -> Bool {
        switch target {
        case .external: return true
        case .local(_, _, _, let epoch):
            return epoch == currentEpoch
        case .notReady: return false
        }
    }

    /// The generated secret may only ever be sent
    /// to this Mac (loopback) or, when the user
    /// enabled LAN sharing, a private-LAN address
    /// (LocalRegion.isPrivateLANAddress ranges,
    /// with strict octet validation). Public hosts,
    /// non-http(s) schemes and unparseable URLs
    /// are refused.
    static func isHostingURLAcceptable(
        _ urlString: String, shareable: Bool
    ) -> Bool {
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host?.lowercased(),
              !host.isEmpty else {
            return false
        }
        if isLoopbackHost(host) { return true }
        return shareable && isPrivateLANHost(host)
    }

    static func isLoopbackHost(_ host: String) -> Bool {
        host == "127.0.0.1" || host == "localhost"
            || host == "::1"
    }

    static func isPrivateLANHost(_ host: String) -> Bool {
        let parts = host.split(separator: ".")
        guard parts.count == 4 else { return false }
        var octets: [Int] = []
        for part in parts {
            guard let value = Int(part),
                  (0...255).contains(value),
                  String(value) == String(part) else {
                return false
            }
            octets.append(value)
        }
        return octets[0] == 10
            || (octets[0] == 172
                && (16...31).contains(octets[1]))
            || (octets[0] == 192 && octets[1] == 168)
    }

    /// Nothing is retained for reconnect on the
    /// local grid: the next attempt re-resolves
    /// the then-current secret after auto-start.
    static func retainedSecret(
        gridKey: String, enteredPassword: String
    ) -> String {
        isLocalGrid(gridKey: gridKey) ? "" : enteredPassword
    }

    static func persistencePlan(
        gridKey: String,
        savePassword: Bool,
        remember: Bool
    ) -> MacLocalPasswordPersistence543 {
        if isLocalGrid(gridKey: gridKey) {
            return .purgeStaleLocalEntry
        }
        return (savePassword && remember)
            ? .saveEntered : .clearSaved
    }

    /// The Save-password checkbox has nothing to
    /// save for the local grid: disabled there,
    /// enabled elsewhere. Remember-name stays
    /// available on every grid.
    static func savePasswordControlEnabled(
        gridKey: String
    ) -> Bool {
        !isLocalGrid(gridKey: gridKey)
    }

    /// One in-flight auto-start/login attempt for
    /// the whole app: the first window/menu/Return
    /// claim starts it, later claims join it.
    static func claim(
        existingClaimID: Int?, proposedClaimID: Int
    ) -> MacLocalClaim543 {
        if let existing = existingClaimID {
            return .joinExisting(claimID: existing)
        }
        return .startNew(claimID: proposedClaimID)
    }

    /// One announcement per start episode, shared
    /// by all windows (not one per window).
    static func announcement(
        state: MacLocalHostingState543
    ) -> String? {
        switch state {
        case .stopped: return nil
        case .waitingOnBase:
            return "Local region hosting is waiting on "
                + "linkpoint-base."
        case .starting:
            return "Starting the local region simulator."
        case .hosting:
            return "Local region simulator is running."
        case .failed(let message):
            return "Local region simulator could not "
                + "start. \(message)"
        }
    }
}
