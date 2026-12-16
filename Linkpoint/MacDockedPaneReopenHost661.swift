import Foundation

// Mirror cycle 661 (macOS) — live host wiring for
// the c660 collapsed docked-pane reopen consumer
// (MacDockedPaneReopen660, policy + vectors only).
// This file is the pure host seam: which registry
// panel each split-cockpit pane raises, and which
// closes count as a collapse worth retaining. The
// store (DockedSessionWindow) owns the retained
// State660, the header chip and the Window-menu
// item present it, activation raises the exact
// panel and requests keyboard focus into it.
//
// macOS parameters, translation not copy: the chip
// rides the docked root's header row beside the
// Panels menu, mirrored by a Window-menu item with
// the same label/enabled state (menu bar is the
// primary keyboard surface); focus moves into the
// reopened panel container in tab order. No iOS
// shell copied. UNVERIFIED-ON-APPLE (no Xcode).

enum MacDockedPaneReopenHost661 {
    /// Registry panel a pane raises on activation.
    /// `people` is the Friends panel (the People hub
    /// route, c548); `sound` raises the Sound
    /// registry panel landed in c662
    /// (MacSoundPanel662) — its own panel, never a
    /// substitute (no Chat default, s1371 defect).
    static func panelId(
        for pane: MacSplitCockpitPane548
    ) -> String? {
        switch pane {
        case .chat: return "chat"
        case .people: return "friends"
        case .inventory: return "inventory"
        case .map: return "map"
        case .search: return "search"
        case .outfits: return "outfits"
        case .voice: return "voice"
        case .objects: return "objects"
        case .parcel: return "parcel"
        case .sound: return "sound"
        }
    }

    /// Pane a registry panel collapse retains, if
    /// any. Unmapped panels (radar, groups, legacy
    /// strip ids, ...) retain nothing.
    static func pane(
        forPanelId id: String
    ) -> MacSplitCockpitPane548? {
        MacSplitCockpitPane548.allCases.first {
            panelId(for: $0) == id
        }
    }

    /// M661-1 collapse eligibility: only an OPEN
    /// panel closing out of a dock slot (left /
    /// right / bottom) is a collapsed docked pane.
    /// Floating closes keep their window handle
    /// (O2), hidden/base/top closes were never a
    /// docked pane, and an already-closed panel
    /// retains nothing.
    static func retainedPane(
        panelId id: String,
        open: Bool,
        slot: MacDockSlot
    ) -> MacSplitCockpitPane548? {
        guard open else { return nil }
        switch slot {
        case .left, .right, .bottom:
            return pane(forPanelId: id)
        case .top, .floating, .hidden, .base:
            return nil
        }
    }

    /// M661-2 stale-retention clear: if the retained
    /// pane's panel is open again by any other route
    /// (Panels launcher, pack switch, raise), the
    /// chip must not offer to reopen what is already
    /// showing. Returns true when retention clears.
    static func retentionIsStale(
        _ state: MacDockedPaneReopen660.State660,
        panelOpen: (String) -> Bool
    ) -> Bool {
        guard let pane = state.facts.collapsedPane,
              let id = panelId(for: pane)
        else { return state.facts.collapsedPane != nil }
        return panelOpen(id)
    }

    /// Focus request the root observes: panel id +
    /// sequence, so re-reopening the same pane
    /// still moves focus (onChange fires per seq).
    struct FocusRequest661: Equatable {
        var panelId = ""
        var sequence = 0
    }

    static func nextFocusRequest(
        after old: FocusRequest661,
        panelId: String
    ) -> FocusRequest661 {
        FocusRequest661(
            panelId: panelId,
            sequence: old.sequence + 1)
    }
}
