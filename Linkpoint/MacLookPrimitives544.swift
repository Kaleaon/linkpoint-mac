import Foundation

// Mirror cycle 544 (macOS) — Android PR #345 "Wire
// semantic look primitives and sync canonical layout
// tokens" (merge c13261d7, head 03a2ce76, base
// 391adaa4, 15 files +702/-414), read exactly via PAT
// gh.py (pulls/345 + pulls/345/files) at Android head
// aaf71c41.
//
// Android slice:
//  - ThemedCard (static + clickable) consumes the
//    resolved look: cardShape/Surface/ContentColor/
//    Border/Elevation, accent bar (CAP 10 / FLAT 4,
//    else 0), top rule (RULE 1), bottom rule (QUIET 1);
//    clickable guarantees >=48dp + Role.Button.
//    Overrides win over look values field by field.
//  - ThemedContentColumn centres content at
//    look.measure when non-null and spaces rows by
//    look.listSpacing (resolver-derived, see below).
//  - ThemedSegmentedSubViewBar dispatches on
//    look.seg, not navChrome: FILL (filled segments,
//    container = inactive, border, 8/4 outer pad,
//    4 inner pad, 4 spacing), PIVOT (transparent,
//    lowercase headlineSmall, 12/2 pad, 16 spacing,
//    forced scroll, 3dp selected underline, light/
//    normal weight, -0.25 tracking, bottom-start),
//    TEXT (transparent, 8/0 pad, 8 spacing, 2dp
//    selected underline, 1dp divider at 45% alpha).
//    FILL/TEXT labels uppercase iff uppercaseLabels
//    (0.8 tracking then, else 0). Selected colours
//    are segActive*, unselected segInactive*.
//    hideOnLcars still keys on LCARS navChrome;
//    empty entries render nothing; >=48dp targets,
//    selectableGroup + Role.Tab preserved.
//  - Chat chip strips (IM + group thread switchers)
//    render only when look.chips && threads exist.
//  - Hub screens adopt ThemedCard/ContentColumn.
//  - Canonical token sync: retro_os becomes a
//    canonical pack (androidKey win95, alias
//    retro_os -> win95, RETRO_OS == WIN95 object,
//    14 canonical + 7 extension = 21, no duplicate
//    in ALL); SWISS head RULE->STACK gap 0->16;
//    BRUTALIST seg FILL->TEXT chips true->false
//    gap 8->4; CYBERPUNK gap 10->4; METRO
//    useVoidBackground false->true. WIN95 look:
//    head SWEEP card BOX seg FILL chips false gap 8,
//    corners 0, border 1.5, spacingUnit 8.
//
// Credited prior macOS work, not duplicated:
// MacLayoutPacks (pack geometry/navChrome incl.
// win95 + metro, no semantic look fields),
// MacPalettes/MacTheme (colour), MacAccessible-
// Controls, cycle-510 focus-ring tokens, cycle-539
// overlay/alert a11y. Code search on linkpoint-mac
// main 52d78026: SegStyle / ThemedCard = 0 hits;
// retro_os only in old cycle docs. Base untouched
// (U-67; LayoutLook + alias table are shared-core
// candidates, noted only).
//
// macOS translation, never an Android/iOS copy:
// pointer + keyboard, not touch — the 48dp floor
// becomes a 28pt pointer target with full keyboard
// focus ring and arrow-key segment navigation
// (roving selection, Home/End), menu-bar View >
// Layout entries mirror the segmented choice, and
// each window resolves the same app-scoped look
// (no per-window drift). VoiceOver trait is
// .isButton/.isSelected, never Role.Tab. Chips-off
// hides only the strip: thread switching stays
// reachable via sidebar + Window menu + keyboard,
// so a look can never remove a capability.
//
// Origin defects not copied:
//  - RTL accent bar is drawn trailing but content
//    still pads leading by accentWidth (content sits
//    under the bar); here the inset follows the bar
//    edge, and a transparent accent insets nothing.
//  - Clickable card has no disabled state; here
//    disabled removes activation + button trait.
//  - PIVOT lowercases labels (acronyms/proper nouns
//    mangled, a11y label follows display); here
//    display may lowercase but the accessibility
//    label keeps the original string.
//  - Chips-off removes the only quick switcher with
//    no replacement affordance; here menu/keyboard
//    paths are look-independent (above).
//  - resolveKey does not trim/case-fold, and byKey
//    silently defaults unknown keys to POLISHED
//    (a typo persists as a different layout); here
//    keys trim + lowercase, unknown resolves nil,
//    and any display fallback is flagged, never
//    written back as the stored choice.
//  - listSpacing ignores the synced gap for most
//    cards (SWISS gap 16 still spaces 12); the
//    resolver table is pinned as-is for parity but
//    named, so the gap/listSpacing split is explicit
//    rather than a silent surprise.

enum MacLookHead544: String, CaseIterable {
    case stack = "STACK"
    case sweep = "SWEEP"
    case pivot = "PIVOT"
    case rule = "RULE"
    case editorial = "EDITORIAL"
}

enum MacLookCard544: String, CaseIterable {
    case box = "BOX"
    case flat = "FLAT"
    case soft = "SOFT"
    case rule = "RULE"
    case quiet = "QUIET"
    case cap = "CAP"
    case tonal = "TONAL"
    case chamfer = "CHAMFER"
}

enum MacLookSeg544: String, CaseIterable {
    case fill = "FILL"
    case pivot = "PIVOT"
    case text = "TEXT"
}

struct MacLayoutLook544: Equatable {
    let head: MacLookHead544
    let card: MacLookCard544
    let seg: MacLookSeg544
    let chips: Bool
    let gap: Double
    let measure: Double?

    init(
        head: MacLookHead544, card: MacLookCard544,
        seg: MacLookSeg544, chips: Bool, gap: Double,
        measure: Double? = nil
    ) {
        self.head = head
        self.card = card
        self.seg = seg
        self.chips = chips
        self.gap = gap
        self.measure = measure
    }
}

enum MacLookPrimitives544 {
    // MARK: Canonical token sync (PR #345 deltas)

    /// Packs whose canonical tokens PR #345 changed,
    /// plus the newly-canonical retro_os/win95.
    /// `useVoidBackground` is nil where PR #345 did
    /// not touch it (not invented here).
    struct CanonicalDelta: Equatable {
        let key: String
        let look: MacLayoutLook544
        let useVoidBackground: Bool?
    }

    static let swiss = CanonicalDelta(
        key: "swiss",
        look: MacLayoutLook544(
            head: .stack, card: .rule, seg: .text,
            chips: false, gap: 16),
        useVoidBackground: nil)
    static let brutalist = CanonicalDelta(
        key: "brutalist",
        look: MacLayoutLook544(
            head: .stack, card: .box, seg: .text,
            chips: false, gap: 4),
        useVoidBackground: nil)
    static let cyberpunk = CanonicalDelta(
        key: "cyberpunk",
        look: MacLayoutLook544(
            head: .stack, card: .chamfer, seg: .fill,
            chips: true, gap: 4),
        useVoidBackground: nil)
    static let metroVoidBackground = true
    static let retroOS = CanonicalDelta(
        key: "win95",
        look: MacLayoutLook544(
            head: .sweep, card: .box, seg: .fill,
            chips: false, gap: 8),
        useVoidBackground: false)

    static let canonicalPackCount = 14
    static let extensionPackCount = 7
    static var totalPackCount: Int {
        canonicalPackCount + extensionPackCount
    }

    /// Canonical-id -> registered-key aliases pinned
    /// by the generated table (PR #345 adds retro_os).
    static let aliases: [String: String] = [
        "art_deco": "rule_rail",
        "modern_glass": "liquid_glass",
        "material3": "m3_expressive",
        "retro_os": "win95",
        "sweep": "lcars",
        "tiles": "metro",
        "glass": "frutiger_aero",
    ]

    /// Registered keys the alias targets + delta packs
    /// must land in; full registry stays MacLayoutPacks.
    static let knownKeys: Set<String> = [
        "rule_rail", "liquid_glass", "m3_expressive",
        "win95", "lcars", "metro", "frutiger_aero",
        "swiss", "brutalist", "cyberpunk",
    ]

    /// Trim + case-fold, alias, then require a known
    /// key. Unknown -> nil (never a silent default).
    static func resolveKey(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let key = raw.trimmingCharacters(
            in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        let mapped = aliases[key] ?? key
        return knownKeys.contains(mapped) ? mapped : nil
    }

    struct KeyResolution: Equatable {
        let resolved: String?
        /// True when the UI shows the fallback pack;
        /// the stored choice must not be overwritten.
        let showsFallback: Bool
    }

    static func resolveForDisplay(
        _ raw: String?, fallback: String
    ) -> KeyResolution {
        if let resolved = resolveKey(raw) {
            return KeyResolution(
                resolved: resolved, showsFallback: false)
        }
        return KeyResolution(
            resolved: fallback, showsFallback: true)
    }

    // MARK: Card primitive

    static func accentBarWidth(card: MacLookCard544) -> Double {
        switch card {
        case .cap: return 10
        case .flat: return 4
        default: return 0
        }
    }

    static func topRuleWidth(card: MacLookCard544) -> Double {
        card == .rule ? 1 : 0
    }

    static func bottomRuleWidth(card: MacLookCard544) -> Double {
        card == .quiet ? 1 : 0
    }

    static func cardElevation(card: MacLookCard544) -> Double {
        (card == .soft || card == .tonal) ? 4 : 0
    }

    static func cardHasBorder(
        card: MacLookCard544, borderWidth: Double
    ) -> Bool {
        switch card {
        case .flat, .cap, .tonal: return false
        case .box, .chamfer, .rule, .quiet, .soft:
            return max(borderWidth,
                       (card == .box || card == .chamfer)
                           ? 1 : 0) > 0
        }
    }

    enum LayoutDirection544 { case leftToRight, rightToLeft }
    enum CardEdge544 { case leading, trailing }

    struct CardChrome: Equatable {
        let accentWidth: Double
        let accentEdge: CardEdge544
        /// Inset on the accent edge only; 0 when the
        /// accent is absent or fully transparent.
        let contentInsetOnAccentEdge: Double
        let topRuleWidth: Double
        let bottomRuleWidth: Double
        let elevation: Double
        let hasBorder: Bool
        let isActivatable: Bool
        let hasButtonTrait: Bool
        /// macOS pointer target floor (not 48dp touch).
        let minHeight: Double
    }

    static func cardChrome(
        look: MacLayoutLook544,
        borderWidth: Double,
        accentIsTransparent: Bool,
        direction: LayoutDirection544,
        clickable: Bool,
        enabled: Bool
    ) -> CardChrome {
        let width = accentBarWidth(card: look.card)
        let visible = width > 0 && !accentIsTransparent
        return CardChrome(
            accentWidth: visible ? width : 0,
            accentEdge: direction == .rightToLeft
                ? .trailing : .leading,
            contentInsetOnAccentEdge: visible ? width : 0,
            topRuleWidth: topRuleWidth(card: look.card),
            bottomRuleWidth: bottomRuleWidth(card: look.card),
            elevation: cardElevation(card: look.card),
            hasBorder: cardHasBorder(
                card: look.card, borderWidth: borderWidth),
            isActivatable: clickable && enabled,
            hasButtonTrait: clickable && enabled,
            minHeight: clickable ? 28 : 0)
    }

    // MARK: Content column

    /// Resolver listSpacing table, pinned as-is: the
    /// synced gap feeds only BOX/SOFT (see header).
    static func listSpacing(look: MacLayoutLook544) -> Double {
        switch look.card {
        case .box: return min(max(look.gap + 2, 10), 12)
        case .chamfer, .cap, .rule: return 12
        case .quiet, .flat, .tonal: return 14
        case .soft: return look.gap >= 11 ? 14 : 12
        }
    }

    struct ColumnLayout: Equatable {
        let maxWidth: Double?
        let spacing: Double
        let centred: Bool
    }

    static func columnLayout(
        look: MacLayoutLook544, spacingOverride: Double?
    ) -> ColumnLayout {
        ColumnLayout(
            maxWidth: look.measure,
            spacing: spacingOverride ?? listSpacing(look: look),
            centred: look.measure != nil)
    }

    // MARK: Segmented sub-view bar

    struct SegmentedChrome: Equatable {
        let visible: Bool
        let outerHorizontalPad: Double
        let outerVerticalPad: Double
        let innerPad: Double
        let itemSpacing: Double
        let scrollable: Bool
        let containerIsTransparent: Bool
        let containerHasBorder: Bool
        let selectedUnderlineWidth: Double
        let dividerAlpha: Double
        let minItemHeight: Double
        let minScrollableItemWidth: Double
    }

    static func segmentedChrome(
        look: MacLayoutLook544,
        isLcarsChrome: Bool,
        hideOnLcars: Bool,
        entryCount: Int,
        requestedScrollable: Bool
    ) -> SegmentedChrome {
        let visible = entryCount > 0
            && !(hideOnLcars && isLcarsChrome)
        switch look.seg {
        case .fill:
            return SegmentedChrome(
                visible: visible, outerHorizontalPad: 8,
                outerVerticalPad: 4, innerPad: 4,
                itemSpacing: 4,
                scrollable: requestedScrollable,
                containerIsTransparent: false,
                containerHasBorder: true,
                selectedUnderlineWidth: 0, dividerAlpha: 0,
                minItemHeight: 28, minScrollableItemWidth: 64)
        case .pivot:
            return SegmentedChrome(
                visible: visible, outerHorizontalPad: 12,
                outerVerticalPad: 2, innerPad: 0,
                itemSpacing: 16, scrollable: true,
                containerIsTransparent: true,
                containerHasBorder: false,
                selectedUnderlineWidth: 3, dividerAlpha: 0,
                minItemHeight: 28, minScrollableItemWidth: 64)
        case .text:
            return SegmentedChrome(
                visible: visible, outerHorizontalPad: 8,
                outerVerticalPad: 0, innerPad: 0,
                itemSpacing: 8,
                scrollable: requestedScrollable,
                containerIsTransparent: true,
                containerHasBorder: false,
                selectedUnderlineWidth: 2, dividerAlpha: 0.45,
                minItemHeight: 28, minScrollableItemWidth: 64)
        }
    }

    struct SegmentLabel: Equatable {
        let display: String
        /// Always the original string (defect fix).
        let accessibility: String
        let tracking: Double
        let isHeadlineSize: Bool
        let selectedWeightIsLightNormalPair: Bool
    }

    static func segmentLabel(
        _ raw: String, seg: MacLookSeg544,
        uppercaseLabels: Bool
    ) -> SegmentLabel {
        switch seg {
        case .pivot:
            return SegmentLabel(
                display: raw.lowercased(),
                accessibility: raw, tracking: -0.25,
                isHeadlineSize: true,
                selectedWeightIsLightNormalPair: true)
        case .fill, .text:
            return SegmentLabel(
                display: uppercaseLabels
                    ? raw.uppercased() : raw,
                accessibility: raw,
                tracking: uppercaseLabels ? 0.8 : 0,
                isHeadlineSize: false,
                selectedWeightIsLightNormalPair: false)
        }
    }

    /// Arrow-key roving selection (macOS keyboard
    /// parity for the segmented bar): wraps, and
    /// Home/End jump. Returns nil for empty entries.
    static func rovingIndex(
        current: Int, count: Int, delta: Int
    ) -> Int? {
        guard count > 0 else { return nil }
        let base = min(max(current, 0), count - 1)
        return ((base + delta) % count + count) % count
    }

    // MARK: Chip strip gating

    struct ChipStrip: Equatable {
        let stripVisible: Bool
        /// Sidebar/menu/keyboard switching is never
        /// gated by the look (defect fix).
        let switchingReachable: Bool
    }

    static func chipStrip(
        look: MacLayoutLook544, threadCount: Int
    ) -> ChipStrip {
        ChipStrip(
            stripVisible: look.chips && threadCount > 0,
            switchingReachable: true)
    }
}
