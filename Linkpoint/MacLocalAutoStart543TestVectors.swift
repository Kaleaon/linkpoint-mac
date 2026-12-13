// Mirror cycle 543 pinned vectors —
// MacLocalAutoStart543. Android PR #363
// passwordless local-simulator auto-start pinned
// on macOS parameters (app-scoped single-flight
// claim across windows/menu/Return, save-password
// control disabled for local, one announcement
// per episode, loopback/private-LAN secret
// boundary). UNVERIFIED-ON-APPLE until first
// Xcode run.

import Foundation

enum MacLocalAutoStart543Vectors {
    static func pinnedVectors543() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacLocalAutoStart543
        let local = P.localGridKey
        let preset = "http://127.0.0.1:19000/login"
        let live = "http://127.0.0.1:41234/login"

        // Optional only for the on-device local
        // grid — never local-opensim/custom/external.
        check("optionalLocal", P.isPasswordOptional(gridKey: local))
        for key in ["agni", "aditi", "osgrid", "kitely",
                    "local-opensim", "custom", "mock", ""] {
            check("required-\(key)",
                  !P.isPasswordOptional(gridKey: key))
        }
        check("labelOptional",
              P.passwordFieldLabel(gridKey: local)
                  == "Password (optional)")
        check("labelRequired",
              P.passwordFieldLabel(gridKey: "agni") == "Password")
        check("tosLocalExempt",
              !P.requiresTermsAcceptance(gridKey: local))
        check("tosExternalRequired",
              P.requiresTermsAcceptance(gridKey: "agni"))

        // Blank password + no ToS submits for local
        // in every hosting state (state is not an
        // input to the gate at all — PR #363).
        check("localBlankSubmits", P.canSubmit(
            working: false, gridKey: local,
            name: "Alex Resident", password: "",
            tosAccepted: false, customStartMode: false,
            hasSelectedDestination: false,
            needsMfa: false, mfaInput: ""))
        check("externalBlankBlocked", P.submitBlocker(
            working: false, gridKey: "agni",
            name: "Alex Resident", password: "",
            tosAccepted: true, customStartMode: false,
            hasSelectedDestination: false,
            needsMfa: false, mfaInput: "")
            == .passwordRequired)
        check("externalTosBlocked", P.submitBlocker(
            working: false, gridKey: "agni",
            name: "Alex Resident", password: "secret",
            tosAccepted: false, customStartMode: false,
            hasSelectedDestination: false,
            needsMfa: false, mfaInput: "")
            == .termsNotAccepted)
        check("workingBlocksLocal", P.submitBlocker(
            working: true, gridKey: local,
            name: "Alex Resident", password: "",
            tosAccepted: false, customStartMode: false,
            hasSelectedDestination: false,
            needsMfa: false, mfaInput: "") == .working)
        check("blankNameBlocksLocal", P.submitBlocker(
            working: false, gridKey: local,
            name: "  ", password: "",
            tosAccepted: false, customStartMode: false,
            hasSelectedDestination: false,
            needsMfa: false, mfaInput: "") == .blankName)
        check("customStartBlocksLocal", P.submitBlocker(
            working: false, gridKey: local,
            name: "Alex Resident", password: "",
            tosAccepted: false, customStartMode: true,
            hasSelectedDestination: false,
            needsMfa: false, mfaInput: "")
            == .customStartNeedsDestination)
        check("mfaBlocksLocal", P.submitBlocker(
            working: false, gridKey: local,
            name: "Alex Resident", password: "",
            tosAccepted: false, customStartMode: false,
            hasSelectedDestination: false,
            needsMfa: true, mfaInput: " ")
            == .mfaCodeRequired)

        // Reconnect honours the same rules.
        check("reconnectLocalBlank", P.canReconnect(
            working: false, gridKey: local,
            name: "Alex Resident", password: "",
            tosAccepted: false))
        check("reconnectExternalBlank", !P.canReconnect(
            working: false, gridKey: "agni",
            name: "Alex Resident", password: "",
            tosAccepted: true))
        check("reconnectWorking", !P.canReconnect(
            working: true, gridKey: local,
            name: "Alex Resident", password: "",
            tosAccepted: false))

        // Auto-start plan per state; timeout pin.
        check("planHosting", P.startPlan(
            state: .hosting(loginURL: live, shareable: false))
            == .proceedNow)
        check("planStopped", P.startPlan(state: .stopped)
            == .startThenWait)
        check("planFailedRetries", P.startPlan(
            state: .failed(message: "boom")) == .startThenWait)
        check("planStartingWaits", P.startPlan(state: .starting)
            == .waitOnly)
        check("planWaitingOnBase", P.startPlan(
            state: .waitingOnBase)
            == .unavailableWaitingOnBase)
        check("timeoutPin", P.startTimeoutMilliseconds == 10_000)
        check("timeoutText", P.timeoutFailureMessage
            == "Local region simulator did not start "
            + "within 10 seconds.")

        // Post-start resolution: live URL + generated
        // secret; null/blank secret falls back to
        // the entered invite code.
        let hosting = MacLocalHostingSnapshot543(
            state: .hosting(loginURL: live, shareable: false),
            activeSecret: "generated-local-secret", epoch: 7)
        check("resolveSecret", P.resolve(
            gridKey: local, presetLoginURL: preset,
            enteredPassword: "", snapshot: hosting)
            == .local(loginURL: live,
                      password: "generated-local-secret",
                      source: .generatedSecret, epoch: 7))
        let noSecret = MacLocalHostingSnapshot543(
            state: .hosting(loginURL: live, shareable: false),
            activeSecret: nil, epoch: 7)
        check("resolveFallback", P.resolve(
            gridKey: local, presetLoginURL: preset,
            enteredPassword: "lan-invite-code",
            snapshot: noSecret)
            == .local(loginURL: live,
                      password: "lan-invite-code",
                      source: .entered, epoch: 7))
        let blankSecret = MacLocalHostingSnapshot543(
            state: .hosting(loginURL: live, shareable: false),
            activeSecret: "  ", epoch: 7)
        check("resolveBlankSecretFallback", P.resolve(
            gridKey: local, presetLoginURL: preset,
            enteredPassword: "lan-invite-code",
            snapshot: blankSecret)
            == .local(loginURL: live,
                      password: "lan-invite-code",
                      source: .entered, epoch: 7))

        // External grids never rewritten, even with
        // a hosting snapshot supplied.
        check("resolveExternalUntouched", P.resolve(
            gridKey: "agni", presetLoginURL: preset,
            enteredPassword: "user-pass", snapshot: hosting)
            == .external(loginURL: preset,
                         password: "user-pass"))

        // Non-hosting local resolve is explicit
        // .notReady, never dispatchable (defect fix).
        for (name, state) in [
            ("stopped", MacLocalHostingState543.stopped),
            ("starting", .starting),
            ("waitingOnBase", .waitingOnBase),
            ("failed", .failed(message: "boom")),
        ] {
            let target = P.resolve(
                gridKey: local, presetLoginURL: preset,
                enteredPassword: "",
                snapshot: MacLocalHostingSnapshot543(
                    state: state, activeSecret: "s", epoch: 1))
            check("notReady-\(name)", !target.isDispatchable)
        }
        check("notReadyFailedMessage", P.resolve(
            gridKey: local, presetLoginURL: preset,
            enteredPassword: "",
            snapshot: MacLocalHostingSnapshot543(
                state: .failed(message: "boom"),
                activeSecret: nil, epoch: 1))
            == .notReady(.failed(message: "boom")))

        // Hosting URL boundary: loopback always,
        // private LAN only when shareable, public /
        // blank / non-http never.
        check("urlLoopback", P.isHostingURLAcceptable(
            live, shareable: false))
        check("urlLocalhost", P.isHostingURLAcceptable(
            "http://localhost:19000/login", shareable: false))
        check("urlLanShareable", P.isHostingURLAcceptable(
            "http://192.168.1.20:19000/login", shareable: true))
        check("urlLanUnshared", !P.isHostingURLAcceptable(
            "http://192.168.1.20:19000/login", shareable: false))
        check("urlPublicRefused", !P.isHostingURLAcceptable(
            "http://203.0.113.9:19000/login", shareable: true))
        check("urlBlankRefused", !P.isHostingURLAcceptable(
            "", shareable: true))
        check("urlSchemeRefused", !P.isHostingURLAcceptable(
            "file:///tmp/login", shareable: true))
        check("urlBadOctetRefused", !P.isHostingURLAcceptable(
            "http://192.168.1.999:19000/login", shareable: true))
        check("resolveInvalidURL", P.resolve(
            gridKey: local, presetLoginURL: preset,
            enteredPassword: "",
            snapshot: MacLocalHostingSnapshot543(
                state: .hosting(
                    loginURL: "http://203.0.113.9/login",
                    shareable: true),
                activeSecret: "s", epoch: 1))
            == .notReady(.invalidHostingURL))

        // Epoch currency: restart invalidates.
        let resolved = P.resolve(
            gridKey: local, presetLoginURL: preset,
            enteredPassword: "", snapshot: hosting)
        check("epochCurrent",
              P.isCurrent(target: resolved, currentEpoch: 7))
        check("epochStale",
              !P.isCurrent(target: resolved, currentEpoch: 8))

        // Retention + persistence: local retains and
        // saves nothing, stale entry purged;
        // external save/clear unchanged.
        check("retainedLocalEmpty", P.retainedSecret(
            gridKey: local, enteredPassword: "invite") == "")
        check("retainedExternal", P.retainedSecret(
            gridKey: "agni", enteredPassword: "user-pass")
            == "user-pass")
        check("persistLocalPurge", P.persistencePlan(
            gridKey: local, savePassword: true,
            remember: true) == .purgeStaleLocalEntry)
        check("persistExternalSave", P.persistencePlan(
            gridKey: "agni", savePassword: true,
            remember: true) == .saveEntered)
        check("persistExternalClear", P.persistencePlan(
            gridKey: "agni", savePassword: false,
            remember: true) == .clearSaved)
        check("saveControlLocalDisabled",
              !P.savePasswordControlEnabled(gridKey: local))
        check("saveControlExternalEnabled",
              P.savePasswordControlEnabled(gridKey: "agni"))

        // Single-flight claim across windows.
        check("claimFirst", P.claim(
            existingClaimID: nil, proposedClaimID: 3)
            == .startNew(claimID: 3))
        check("claimJoins", P.claim(
            existingClaimID: 3, proposedClaimID: 4)
            == .joinExisting(claimID: 3))

        // Announcements: state-specific, stopped nil.
        check("announceStoppedNil",
              P.announcement(state: .stopped) == nil)
        check("announceStarting", P.announcement(
            state: .starting)?.contains("Starting") == true)
        check("announceFailed", P.announcement(
            state: .failed(message: "boom"))?
            .contains("boom") == true)

        return failures
    }
}
