import Foundation

// Mirror cycle 556 (macOS) — design D627 Appendix C.8
// head-tracked spatial-audio STATUS contract (design->app;
// Android PR #568 origin, merge 44ab1157; mac cycle 553
// fb13b96d landed the gate/panning/routing contract).
//
// Verified c553 coverage, credited and untouched:
// MacSpatialStatus553 already carries the six gates
// (OS, preference default-on, route available, system
// enabled, head tracker, multichannel) with a derived
// isActive AND, 5.1 panning, 8-voice routing with stereo
// fallback, and menu-bar/Settings descriptors with a
// keyboard shortcut. This file fills ONLY the D627 delta
// c553 lacks: the derived status surface in the app's
// summary precedence, the route chip, the object-only
// scope copy on every summary, the polite atomic live
// region equivalent, and crossfade-not-restart hot-swap.
//
// macOS translation, never an iOS/Android copy: mouse +
// keyboard, multi-window (ONE app-global status; every
// window and the menu bar read the same derived value,
// announcements post once, not per window), menu-bar
// checkmark + Settings window row, head-tracking
// headphones / desktop output device wording instead of
// earbuds/Android system settings. Voice is a separate
// path (VoiceGate / MacVoiceEngine credited): this
// contract reroutes object sounds only, never voice.
// Pure contract only; live AVAudioEngine/CoreAudio wiring
// and UI remain catch-up. UNVERIFIED-ON-APPLE.

/// Route chip beside the Settings switch / menu item.
public enum MacSpatialRouteChip556: String, Equatable {
    case spatializer51 = "5.1 SPATIALIZER"
    case stereoFallback = "STEREO FALLBACK"
}

/// Derived status, in D627/app precedence order:
/// unsupported -> offHeadphonesReady -> off -> active ->
/// systemOff -> waiting. Never stored; computed from the
/// six gates on every read.
public enum MacSpatialStatusKind556: Equatable {
    case unsupported
    case offHeadphonesReady
    case off
    case active
    case systemOff
    case waiting

    public var summaryKey: String {
        switch self {
        case .unsupported:
            return "sound.headTrackedSpatial.summary.unsupported"
        case .offHeadphonesReady:
            return "sound.headTrackedSpatial.summary.offReady"
        case .off:
            return "sound.headTrackedSpatial.summary.off"
        case .active:
            return "sound.headTrackedSpatial.summary.active"
        case .systemOff:
            return "sound.headTrackedSpatial.summary.systemOff"
        case .waiting:
            return "sound.headTrackedSpatial.summary.waiting"
        }
    }

    /// English fallback copy (localizations must preserve
    /// the trailing scope sentence verbatim in meaning).
    public var englishSummaryBody: String {
        switch self {
        case .unsupported:
            return "Requires macOS spatial audio support "
                + "(stereo fallback active)."
        case .offHeadphonesReady:
            return "Off · Head-tracking headphones detected; "
                + "enable for 3D HRTF."
        case .off:
            return "Off · Using constant-power stereo panning."
        case .active:
            return "Active · Head-tracking headphones "
                + "connected (5.1 spatializer)."
        case .systemOff:
            return "Spatial Audio is off in macOS system "
                + "settings (stereo fallback active)."
        case .waiting:
            return "Waiting for head-tracking headphones "
                + "(stereo fallback active)."
        }
    }
}

public struct MacSpatialDerivedStatus556: Equatable {
    public var kind: MacSpatialStatusKind556
    public var chip: MacSpatialRouteChip556
    /// Six-gate AND, derived, never stored.
    public var isActive: Bool

    /// Every summary ends with the object-only scope.
    public static let scopeSuffix =
        "Object sounds only — voice is not rerouted."
    public static let scopeKey =
        "sound.headTrackedSpatial.summary.objectOnlyScope"

    public var englishSummary: String {
        kind.englishSummaryBody + " " + Self.scopeSuffix
    }

    /// Voice keeps its own path; this switch never
    /// reroutes it.
    public var voiceRerouted: Bool { false }
}

public enum MacSpatialStatusContract556 {
    /// Six-gate derived active: OS support, user
    /// preference, spatializer available, system enabled,
    /// head tracker present, multichannel spatializable.
    /// (c553 isActive adds route != .stereo as a routing
    /// guard; the D627 status derivation is these six.)
    public static func isActive(
        _ gates: MacSpatialStatus553
    ) -> Bool {
        gates.osSupportsSpatial
            && gates.userPreferenceEnabled
            && gates.routeAvailable
            && gates.systemEnabled
            && gates.headTrackerAvailable
            && gates.canSpatializeMultichannel
    }

    public static func derive(
        _ gates: MacSpatialStatus553
    ) -> MacSpatialDerivedStatus556 {
        let active = isActive(gates)
        let kind: MacSpatialStatusKind556
        if !gates.osSupportsSpatial {
            kind = .unsupported
        } else if !gates.userPreferenceEnabled
            && gates.headTrackerAvailable {
            kind = .offHeadphonesReady
        } else if !gates.userPreferenceEnabled {
            kind = .off
        } else if active {
            kind = .active
        } else if gates.routeAvailable
            && !gates.systemEnabled {
            kind = .systemOff
        } else {
            kind = .waiting
        }
        return MacSpatialDerivedStatus556(
            kind: kind,
            chip: kind == .active
                ? .spatializer51 : .stereoFallback,
            isActive: active)
    }
}

/// Polite atomic live-region equivalent for macOS:
/// VoiceOver announcement of the WHOLE summary (atomic),
/// polite priority (never assertive for routine route
/// state), posted once app-globally on change only —
/// multi-window shells must not announce per window.
/// The region exists before it changes (Settings row /
/// menu item always present); empty until first change.
public struct MacSpatialAnnouncement556: Equatable {
    public enum Priority: Equatable {
        case polite
    }
    public var priority: Priority = .polite
    public var isAtomic: Bool = true
    public var isAssertive: Bool = false
    public var postsOnceAppGlobally: Bool = true
    public private(set) var lastAnnouncedKind:
        MacSpatialStatusKind556?
    public private(set) var lastAnnouncedChip:
        MacSpatialRouteChip556?

    public init() {}

    /// Returns the summary to announce, or nil when the
    /// derived status did not change (no re-announce on
    /// window focus, menu open, or gate re-reads).
    public mutating func announcement(
        for status: MacSpatialDerivedStatus556
    ) -> String? {
        guard status.kind != lastAnnouncedKind
            || status.chip != lastAnnouncedChip else {
            return nil
        }
        lastAnnouncedKind = status.kind
        lastAnnouncedChip = status.chip
        return status.englishSummary
    }
}

/// Hot-swap policy: crossfade, never restart. When the
/// output route appears/disappears (headphones connect,
/// 5.1 device unplugged, system toggle flips), playing
/// object-sound channels keep their set and playback
/// position and equal-power crossfade between the old
/// and new rendering; no channel restarts, drops, or
/// doubles. Voice channels are not in this plan at all.
public enum MacSpatialHotSwap556 {
    public static let crossfadeMilliseconds = 250
    public static let restartsChannels = false
    public static let preservesPlaybackPosition = true
    public static let includesVoiceChannels = false

    public struct Plan: Equatable {
        public var channels: [Int]
        public var fromChip: MacSpatialRouteChip556
        public var toChip: MacSpatialRouteChip556
        public var durationMilliseconds: Int
    }

    /// Nil when nothing audible changes (same chip) or
    /// no object channels are playing.
    public static func plan(
        from old: MacSpatialDerivedStatus556,
        to new: MacSpatialDerivedStatus556,
        playingObjectChannels: [Int]
    ) -> Plan? {
        let channels = Array(Set(playingObjectChannels))
            .sorted()
        guard old.chip != new.chip, !channels.isEmpty
        else { return nil }
        return Plan(
            channels: channels,
            fromChip: old.chip,
            toChip: new.chip,
            durationMilliseconds: crossfadeMilliseconds)
    }

    /// Equal-power gains at progress t in 0...1:
    /// (old, new) = (cos, sin) of t * pi/2, so total
    /// energy stays constant mid-fade. Non-finite t is
    /// rejected, never propagated as NaN gains.
    public static func gains(
        progress t: Double
    ) -> (old: Double, new: Double)? {
        guard t.isFinite else { return nil }
        let clamped = min(1, max(0, t))
        let angle = clamped * Double.pi / 2
        return (cos(angle), sin(angle))
    }
}

/// macOS surface placement for the derived status:
/// Settings window row (switch + chip + summary) and
/// menu-bar item (checkmark mirrors preference, chip in
/// the item subtitle), keyboard shortcut from c553.
/// One app-global value read by every window.
public enum MacSpatialSurface556 {
    public static let settingsRowKey =
        "sound.headTrackedSpatial.row"
    public static let menuCheckmarkMirrorsPreference = true
    public static let appGlobalAcrossWindows = true
    public static let shortcutKeyEquivalent =
        MacSpatialSettings553.shortcutKeyEquivalent
    public static let shortcutModifiers =
        MacSpatialSettings553.shortcutModifiers
}
