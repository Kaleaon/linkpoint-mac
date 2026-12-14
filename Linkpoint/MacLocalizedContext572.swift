// Linkpoint for macOS — localized-context principle
// (mirror cycle 572, fallback target).
//
// Newest Android landing ae322363d1b71fad3138933037cc43464ea3dea4
// is PR #283, a Dependabot actions/cache bump in three workflow
// files — non-substantive, nothing to mirror. Per the cycle brief
// this leg falls back to the queued Android PR #572 localized
// context (merge d0c46e0410ce51bb6c9bcf0bf19e33079b3b552c, head
// 291380e8, 35 files): LocalizedContextProvider (per-app locale
// resolution ladder, tag normalization, setAppLocale persisting
// then refreshing), LocaleRefreshCoordinator (fault-isolated
// refresh of every surface outside the main window — notification
// channels, foreground notifications, presence widget, Quick
// Settings tiles), and shell/social strings in ten locales.
// #540 transactions/offline/routes remainder, #573 and #487 stay
// owed and are not folded in. AO docked alignment (Android head
// classifies AO docked; MacDockedViewport569 still modal) also
// remains owed — noted, not switched to.
//
// Existing macOS i18n credited, not replaced: LanguageSettings
// owns the preference/resolver/persistence, MacLocalizationPolicy
// the catalog/coverage/plurals contract, Localizable.xcstrings
// the strings. This file adds the #572 principle layer on top:
// one authoritative resolution ladder, canonical tags, and a
// refresh plan for surfaces outside the key window.
//
// macOS translation (never an Android/iOS copy): the surfaces
// outside the main window are the menu bar (main menu + Dock
// menu), every open window in the multi-window shell, the
// Settings scene (Cmd-,), UserNotifications categories, the
// Dock tile badge and any status-bar item. There are no
// notification channels, widgets or Quick Settings tiles.
// A system per-app language override (System Settings >
// General > Language & Region > Applications, stored as
// AppleLanguages) outranks the in-app stored selection, which
// outranks the bundle's preferred localizations, which outrank
// the system default; "und" is the last resort. In-app locale
// environment updates apply immediately; a changed system
// per-app override only fully applies at relaunch, and the plan
// says so instead of pretending otherwise. VoiceOver announces
// the change on the key window only. No touch, dp, IME or
// bottom-sheet parameters anywhere.
//
// Origin defects NOT copied:
//  1. normalizeLanguageTags only trimmed and dropped empties:
//     duplicates, case variants ("en-us" vs "en-US") and invalid
//     tags passed through, so an unchanged selection could read
//     as changed and trigger a full refresh, and invalid tags
//     reached LocaleList silently. Here tags are validated,
//     canonicalized (language lower, script Titlecase, region
//     upper) and de-duplicated case-insensitively; invalid tags
//     are dropped and counted, never propagated.
//  2. setAppLocale refreshed unconditionally, even when the
//     normalized selection equalled the current one. Here an
//     unchanged selection is a no-op plan (no refresh, no
//     announcement).
//  3. Refresh failures were swallowed with no record, so a
//     surface could stay in the old language invisibly. Here
//     every step is fault-isolated (one failure never blocks
//     the rest, as in the origin) but the outcome is reported
//     per surface so stale surfaces are visible and retryable.
//  4. A locale change arriving mid-refresh re-entered refresh
//     immediately. Here changes coalesce into at most one
//     trailing refresh.

import Foundation

public enum MacLocalizedContext572 {

    // MARK: - Tag normalization

    public struct Normalization: Equatable {
        public var tags: [String]
        public var droppedInvalid: Int
        public var joined: String { tags.joined(separator: ",") }
        public var isEmpty: Bool { tags.isEmpty }
    }

    /// Canonicalize one BCP-47-ish tag, or nil if invalid.
    /// Primary subtag: 2-8 letters. Later subtags: 1-8
    /// alphanumerics. Script (4 letters) Titlecase, region
    /// (2 letters or 3 digits) upper, everything else lower.
    public static func canonicalTag(_ raw: String) -> String? {
        let parts = raw.split(separator: "-",
                              omittingEmptySubsequences: false)
            .map(String.init)
        guard let primary = parts.first,
              (2...8).contains(primary.count),
              primary.allSatisfy({ $0.isLetter && $0.isASCII })
        else { return nil }
        var out = [primary.lowercased()]
        for part in parts.dropFirst() {
            guard (1...8).contains(part.count),
                  part.allSatisfy({ ($0.isLetter || $0.isNumber)
                      && $0.isASCII })
            else { return nil }
            if part.count == 4, part.allSatisfy({ $0.isLetter }) {
                out.append(part.prefix(1).uppercased()
                    + part.dropFirst().lowercased())
            } else if (part.count == 2
                        && part.allSatisfy({ $0.isLetter }))
                        || (part.count == 3
                            && part.allSatisfy({ $0.isNumber })) {
                out.append(part.uppercased())
            } else {
                out.append(part.lowercased())
            }
        }
        return out.joined(separator: "-")
    }

    /// Normalize a comma-joined tag list (origin storage form):
    /// trim, drop empties, canonicalize, drop invalid (counted),
    /// de-duplicate case-insensitively keeping first occurrence.
    public static func normalize(_ raw: String?) -> Normalization {
        var seen = Set<String>()
        var tags: [String] = []
        var dropped = 0
        for piece in (raw ?? "").split(separator: ",") {
            let trimmed = piece.trimmingCharacters(
                in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            guard let canon = canonicalTag(trimmed) else {
                dropped += 1
                continue
            }
            if seen.insert(canon.lowercased()).inserted {
                tags.append(canon)
            }
        }
        return Normalization(tags: tags, droppedInvalid: dropped)
    }

    // MARK: - Resolution ladder

    public enum Source: String, Equatable {
        case systemPerApp   // AppleLanguages override
        case storedInApp    // LanguageSettings selection
        case bundlePreferred
        case systemDefault
        case undetermined   // "und"
    }

    public struct Resolution: Equatable {
        public var tags: [String]
        public var source: Source
        public var primaryTag: String { tags.first ?? "und" }
    }

    /// system per-app > stored in-app > bundle preferred >
    /// system default > "und". Empty/invalid rungs fall through.
    public static func resolve(
        systemPerAppTags: String?,
        storedTags: String?,
        bundlePreferredTags: String?,
        systemDefaultTag: String?
    ) -> Resolution {
        let ladder: [(String?, Source)] = [
            (systemPerAppTags, .systemPerApp),
            (storedTags, .storedInApp),
            (bundlePreferredTags, .bundlePreferred),
            (systemDefaultTag, .systemDefault),
        ]
        for (raw, source) in ladder {
            let n = normalize(raw)
            if !n.isEmpty {
                return Resolution(tags: n.tags, source: source)
            }
        }
        return Resolution(tags: ["und"], source: .undetermined)
    }

    // MARK: - Selection change + refresh plan

    /// Surfaces outside the key window that must re-render in
    /// the new language (macOS parameters).
    public enum Surface: String, CaseIterable, Equatable {
        case menuBar        // main menu + Dock menu
        case allWindows     // every open window, not just key
        case settingsScene  // Settings window (Cmd-,)
        case notificationCategories
        case dockBadge
        case statusItem
    }

    public struct ChangePlan: Equatable {
        /// Normalized selection to persist; empty = follow system.
        public var persistTags: [String]
        public var clearsStoredSelection: Bool
        public var isNoOp: Bool
        public var refreshSurfaces: [Surface]
        /// True when a system per-app override change needs a
        /// relaunch to fully apply; in-app updates are immediate.
        public var relaunchRequiredForFullApply: Bool
        public var announceOnKeyWindow: Bool
        public var droppedInvalid: Int
    }

    /// Plan applying `requested` (nil/blank = follow system)
    /// over the `current` stored selection. Unchanged after
    /// normalization is a no-op (defect 2).
    public static func planChange(
        currentStoredTags: String?,
        requestedTags: String?,
        systemPerAppOverrideChanges: Bool
    ) -> ChangePlan {
        let requested = normalize(requestedTags)
        let current = normalize(currentStoredTags)
        let unchanged = requested.tags.map { $0.lowercased() }
            == current.tags.map { $0.lowercased() }
        if unchanged {
            return ChangePlan(
                persistTags: current.tags,
                clearsStoredSelection: current.isEmpty,
                isNoOp: true,
                refreshSurfaces: [],
                relaunchRequiredForFullApply: false,
                announceOnKeyWindow: false,
                droppedInvalid: requested.droppedInvalid)
        }
        return ChangePlan(
            persistTags: requested.tags,
            clearsStoredSelection: requested.isEmpty,
            isNoOp: false,
            refreshSurfaces: Surface.allCases,
            relaunchRequiredForFullApply:
                systemPerAppOverrideChanges,
            announceOnKeyWindow: true,
            droppedInvalid: requested.droppedInvalid)
    }

    // MARK: - Fault-isolated refresh execution model

    public struct RefreshOutcome: Equatable {
        public var refreshed: [Surface]
        public var failed: [Surface]
        /// Failed surfaces stay visibly stale and retryable
        /// (defect 3); they never block the remaining steps.
        public var retryable: [Surface] { failed }
    }

    /// Run each surface step in order, isolating failures.
    public static func runRefresh(
        surfaces: [Surface],
        step: (Surface) throws -> Void
    ) -> RefreshOutcome {
        var refreshed: [Surface] = []
        var failed: [Surface] = []
        for surface in surfaces {
            do {
                try step(surface)
                refreshed.append(surface)
            } catch {
                failed.append(surface)
            }
        }
        return RefreshOutcome(refreshed: refreshed, failed: failed)
    }

    /// Coalescing gate (defect 4): a change during an active
    /// refresh queues exactly one trailing refresh.
    public struct RefreshGate: Equatable {
        public private(set) var isRefreshing = false
        public private(set) var trailingQueued = false
        public init() {}
        /// Returns true if a refresh should start now.
        public mutating func request() -> Bool {
            if isRefreshing {
                trailingQueued = true
                return false
            }
            isRefreshing = true
            return true
        }
        /// Returns true if the queued trailing refresh runs next.
        public mutating func finish() -> Bool {
            if trailingQueued {
                trailingQueued = false
                return true // still refreshing
            }
            isRefreshing = false
            return false
        }
    }
}
