// Golden checks for mirror cycle 619 (Android PR #619
// login draft + language-button accessibility). Pure
// data + self-check; mirrored by the python replica run
// at landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacLoginDraft619TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias Store = MacLoginDraftStore619
        typealias Policy = MacLoginDraftPolicy619

        let alice = MacLoginAccountKey619(
            gridKey: "agni",
            gridLoginUrl: "https://login.agni.lindenlab.com/cgi-bin/login.cgi",
            name: "Alice Resident")
        let bob = MacLoginAccountKey619(
            gridKey: "agni",
            gridLoginUrl: "https://login.agni.lindenlab.com/cgi-bin/login.cgi",
            name: "Bob Resident")
        let aliceOs = MacLoginAccountKey619(
            gridKey: "osgrid",
            gridLoginUrl: "http://login.osgrid.org/",
            name: "Alice Resident")
        check(alice != nil && bob != nil && aliceOs != nil,
              "keys-build")
        check(alice != bob, "keys-differ-by-name")
        check(alice != aliceOs, "keys-differ-by-grid")

        // Normalization: case/whitespace fold, host folds.
        let aliceMessy = MacLoginAccountKey619(
            gridKey: " AGNI ",
            gridLoginUrl: "HTTPS://LOGIN.AGNI.LINDENLAB.COM:443/x",
            name: "  alice   resident ")
        check(aliceMessy == alice, "key-normalized")

        // No separator collision (Android "$grid|$name").
        let k1 = MacLoginAccountKey619(
            gridKey: "a|b", gridLoginUrl: "https://h/",
            name: "c")
        let k2 = MacLoginAccountKey619(
            gridKey: "a", gridLoginUrl: "https://h/",
            name: "b|c")
        check(k1 != nil && k2 != nil && k1 != k2,
              "key-no-collision")
        check(k1?.encoded != k2?.encoded,
              "key-encoded-no-collision")
        // Same key, different custom-grid host: distinct.
        let customA = MacLoginAccountKey619(
            gridKey: "custom", gridLoginUrl: "https://a.example/",
            name: "Alice Resident")
        let customB = MacLoginAccountKey619(
            gridKey: "custom", gridLoginUrl: "https://b.example/",
            name: "Alice Resident")
        check(customA != customB, "key-custom-grid-host")
        check(MacLoginAccountKey619(
            gridKey: "agni", gridLoginUrl: "https://h/",
            name: "  ") == nil, "key-blank-name-nil")
        check(MacLoginAccountKey619(
            gridKey: " ", gridLoginUrl: "https://h/",
            name: "Alice Resident") == nil,
            "key-blank-grid-nil")

        // Sync + restore round trip; visibility forced
        // hidden, unlock restored with its password.
        var store = Store()
        let gen = store.generation
        check(store.sync(
            accountKey: alice, password: "secret",
            passwordVisible: true,
            passwordEditedManually: true,
            unlockedAccountKey: alice, source: .typed,
            generation: gen, now: 1000), "sync-stores")
        let restored = store.restore(
            accountKey: alice, now: 1100)
        check(restored?.password == "secret",
              "restore-password")
        check(restored?.passwordVisible == false,
              "restore-never-visible")
        check(restored?.passwordEditedManually == true,
              "restore-edited")
        check(restored?.unlockedAccountKey == alice,
              "restore-unlocked-with-password")
        check(restored?.triggersAutoLogin == false,
              "restore-no-auto-login")
        check(store.restore(accountKey: bob, now: 1100)
              == nil, "restore-wrong-account-nil")
        check(store.restore(accountKey: aliceOs, now: 1100)
              == nil, "restore-wrong-grid-nil")
        check(store.restore(accountKey: nil, now: 1100)
              == nil, "restore-nil-key-nil")

        // TTL: inside restores, at/after expiry drops.
        check(store.restore(accountKey: alice, now: 1299)
              != nil, "restore-inside-ttl")
        check(store.restore(accountKey: alice, now: 1300)
              == nil, "restore-at-ttl-nil")
        check(store.draft == nil, "expired-draft-dropped")

        // Empty state / visibility alone stores nothing.
        var empty = Store()
        check(!empty.sync(
            accountKey: alice, password: "",
            passwordVisible: true,
            passwordEditedManually: false,
            unlockedAccountKey: nil, source: .typed,
            generation: empty.generation, now: 0),
              "visible-alone-not-stored")
        check(empty.draft == nil, "visible-alone-no-draft")
        // Unlock without a password is not restorable.
        check(!empty.sync(
            accountKey: alice, password: "",
            passwordVisible: false,
            passwordEditedManually: false,
            unlockedAccountKey: alice, source: .typed,
            generation: empty.generation, now: 0),
              "unlock-alone-not-stored")
        // Edited flag alone (password cleared by hand)
        // still restores the edited state.
        check(empty.sync(
            accountKey: alice, password: "",
            passwordVisible: false,
            passwordEditedManually: true,
            unlockedAccountKey: nil, source: .typed,
            generation: empty.generation, now: 0),
              "edited-alone-stored")
        let editedOnly = empty.restore(
            accountKey: alice, now: 10)
        check(editedOnly?.password == ""
              && editedOnly?.passwordEditedManually == true
              && editedOnly?.unlockedAccountKey == nil,
              "edited-alone-restores")

        // Account change: clears + stale generation sync
        // (old password re-attributed to new account) is
        // rejected; fresh generation sync works.
        var changed = Store()
        let oldGen = changed.generation
        _ = changed.sync(
            accountKey: alice, password: "secret",
            passwordVisible: false,
            passwordEditedManually: true,
            unlockedAccountKey: nil, source: .typed,
            generation: oldGen, now: 0)
        changed.clear(.accountChanged)
        check(changed.draft == nil, "account-change-clears")
        check(!changed.sync(
            accountKey: bob, password: "secret",
            passwordVisible: false,
            passwordEditedManually: true,
            unlockedAccountKey: nil, source: .typed,
            generation: oldGen, now: 1),
              "stale-generation-rejected")
        check(changed.draft == nil,
              "stale-generation-no-draft")
        check(changed.sync(
            accountKey: bob, password: "hunter2",
            passwordVisible: false,
            passwordEditedManually: true,
            unlockedAccountKey: nil, source: .typed,
            generation: changed.generation, now: 2),
              "fresh-generation-stores")

        // Clear reasons all drop the draft.
        for reason in [
            MacLoginDraftClearReason619.loginSucceeded,
            .savedPasswordsCleared, .savedAccountRemoved,
            .loggedOut, .expired, .emptied,
        ] {
            var s = Store()
            _ = s.sync(
                accountKey: alice, password: "secret",
                passwordVisible: false,
                passwordEditedManually: true,
                unlockedAccountKey: nil, source: .typed,
                generation: s.generation, now: 0)
            s.clear(reason)
            check(s.draft == nil, "clear-\(reason)")
        }

        // Terminal failure clears; MFA failure keeps a
        // 60 s grace, then expires.
        var failedStore = Store()
        _ = failedStore.sync(
            accountKey: alice, password: "secret",
            passwordVisible: false,
            passwordEditedManually: true,
            unlockedAccountKey: nil, source: .typed,
            generation: failedStore.generation, now: 0)
        failedStore.loginFailed(needsMfa: false, now: 10)
        check(failedStore.draft == nil,
              "terminal-failure-clears")
        var mfa = Store()
        _ = mfa.sync(
            accountKey: alice, password: "secret",
            passwordVisible: false,
            passwordEditedManually: true,
            unlockedAccountKey: nil, source: .typed,
            generation: mfa.generation, now: 0)
        mfa.loginFailed(needsMfa: true, now: 10)
        check(mfa.restore(accountKey: alice, now: 69)
              != nil, "mfa-grace-restores")
        check(mfa.restore(accountKey: alice, now: 70)
              == nil, "mfa-grace-expires")

        // Keychain hash: detected, never edited, never
        // visible, source recorded.
        let hash = "$1$0123456789abcdef0123456789abcdef"
        check(Store.looksLikeLoginHash(hash), "hash-detected")
        check(!Store.looksLikeLoginHash("secret"),
              "typed-not-hash")
        check(!Store.looksLikeLoginHash("$1$xyz"),
              "short-not-hash")
        var hashStore = Store()
        _ = hashStore.sync(
            accountKey: alice, password: hash,
            passwordVisible: true,
            passwordEditedManually: true,
            unlockedAccountKey: nil, source: .typed,
            generation: hashStore.generation, now: 0)
        let hashRestored = hashStore.restore(
            accountKey: alice, now: 10)
        check(hashRestored?.source == .keychainHash,
              "hash-source-recorded")
        check(hashRestored?.passwordEditedManually == false,
              "hash-never-edited")
        check(hashRestored?.passwordVisible == false,
              "hash-never-visible")

        // Destination restoration (Android vectors).
        let custom = Policy.resolveRestoredDestination(
            customStartMode: true,
            customStartInput: "Ahern/128/128/30",
            start: "last")
        if case .destination(let dest) = custom {
            check(dest.region == "Ahern" && dest.x == 128
                  && dest.y == 128 && dest.z == 30,
                  "dest-custom-parsed")
        } else {
            check(false, "dest-custom-parsed")
        }
        let uri = Policy.resolveRestoredDestination(
            customStartMode: false, customStartInput: "",
            start: "uri:Morris&64&96&25")
        if case .destination(let dest) = uri {
            check(dest.region == "Morris" && dest.x == 64
                  && dest.y == 96 && dest.z == 25,
                  "dest-uri-parsed")
        } else {
            check(false, "dest-uri-parsed")
        }
        let uriUpper = Policy.resolveRestoredDestination(
            customStartMode: false, customStartInput: "",
            start: "URI:Morris&64&96&25")
        if case .destination = uriUpper {
            check(true, "dest-uri-case-insensitive")
        } else {
            check(false, "dest-uri-case-insensitive")
        }
        check(Policy.resolveRestoredDestination(
            customStartMode: false, customStartInput: "",
            start: "last") == .none, "dest-last-none")
        check(Policy.resolveRestoredDestination(
            customStartMode: true, customStartInput: "",
            start: "uri:Ahern&128&128&30")
              == .emptyCustomInput, "dest-empty-custom-quiet")
        check(Policy.resolveRestoredDestination(
            customStartMode: true,
            customStartInput: "!!!",
            start: "last") == .invalidCustomInput,
              "dest-invalid-custom")

        // Language button label + system-default reactivity.
        check(Policy.languageButtonLabel(
            template: "Language: %@",
            selectedTag: "", systemTag: "de")
              == "Language: Deutsch", "label-system-de")
        check(Policy.languageButtonLabel(
            template: "Language: %1$s",
            selectedTag: "fr", systemTag: "de")
              == "Language: Français", "label-explicit-fr")
        check(Policy.languageButtonLabel(
            template: "Language",
            selectedTag: "", systemTag: "en")
              == "Language: English", "label-fallback")
        check(Policy.systemDefaultLabelsRecompute(
            selectedTag: "", oldSystemTag: "en",
            newSystemTag: "de"), "recompute-on-locale-change")
        check(!Policy.systemDefaultLabelsRecompute(
            selectedTag: "", oldSystemTag: "en",
            newSystemTag: "en-US"), "no-recompute-same-lang")
        check(!Policy.systemDefaultLabelsRecompute(
            selectedTag: "fr", oldSystemTag: "en",
            newSystemTag: "de"),
              "no-recompute-explicit-selection")
        check(Policy.languageButtonIdentifier
              == "login_language_button", "label-identifier")
        check(!Policy.localeChangeClearsDraft,
              "locale-change-keeps-draft")
        check(Store.storageIsInMemoryOnly,
              "storage-in-memory-only")
        check(Store.ttlSeconds == 300, "ttl-300")
        check(!Policy.addsEntitlements,
              "no-new-entitlements")

        return failed
    }
}
