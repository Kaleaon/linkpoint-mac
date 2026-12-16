import Foundation

// MARK: - O1 layout-model core (mirror cycle 122)
//
// Swift mirror of the Windows bridge `LpLayoutModel`
// (`app/src/main/kotlin/app/linkpoint/pc/layout/PcLayoutModel.kt` at
// linkpoint-pc remote main `6347fa00`, committed 21:29:44 CST Dec 3;
// blob `6d3daf15c21227dce2fd0af92bfdc0592aeead64`), with its SelfTest
// vectors `runO1LayoutModelChecks` (V-O1-1..V-O1-13 + V-O1-14 count
// check) in `SelfTest.kt` at the same commit (blob
// `a299461da75d48c4e6f4abe5f14043644b02982f`). Pure Swift: dock /
// panel-registry / per-pack geometry model — immutable state + pure
// functions, no SwiftUI, no AppKit, no session. Views read the state
// and render it; the model never touches a window.
//
// CORRECTION (Windows session 360, carried verbatim — do NOT "fix"):
// the spec §9 V-O1-1 threshold (default-state unobstructed fraction
// >= 0.85 on 1920x1080) is NOT attainable with the spec's own §4.2
// default-open set + §5.2 geometry — toolbar (1920x56) + chat bar
// (1920x120) alone cover 16.3% of the viewport, and Friends + Radar
// at 320 dp each bring the default to 44.2% covered (fraction 0.558).
// The model computes the fraction exactly per §2 (union area, chrome
// counted); V-O1-1 asserts the true measured value 0.558 and records
// the 0.85 shortfall as an open decision (G-O1-2: the 85% number is
// mobile-stated; Joe/design own the desktop number). Nothing here
// fudges the geometry to hit the threshold.
//
// macOS TRANSLATION (DIFFERENT PARAMETERS RULE — this is a translation
// to macOS parameters, never a copy of the Windows bridge model and
// never a copy of the iOS shell):
// - D122-O1-1 pack domain: the O1 geometry table covers exactly the
//   six bridge packs (polished, terminal, lcars, metro, rule_rail,
//   press). macOS `MacLayoutPacks` also carries `orbital` and
//   `compact` as appearance packs, but the Windows `PcLayoutPacks`
//   knows only the six — so, exactly as the Kotlin model's `byKey`
//   does, a pack key outside the six resolves to polished for layout
//   purposes (D-O1-10). Orbital/compact keep their appearance identity
//   in the theme picker; distinct orbital/compact *layout* geometry is
//   owed as a design call, not invented here (O-O1-1).
// - D122-O1-2 units: the model is unit-agnostic; the Kotlin dp are
//   macOS points at 1:1. The shell supplies the window's content size
//   in points. The 1920x1080 reference viewport in the vectors is in
//   points.
// - D122-O1-3 windows: the model holds no mutable state, so each
//   macOS window can hold its own `MacLayoutState` — multi-window
//   resizable desktop UI, one layout state per window. A window
//   resize re-runs the pure functions (narrow rule, clamp) over the
//   same state; nothing in the model assumes a single window.
// - D122-O1-4 menu bar: the macOS system menu bar sits above the
//   window and is NOT modelled — the model's toolbar strip
//   (`toolbarHeightDp`) is in-window chrome, as on Windows. Zen
//   hides the in-window chrome; the system menu bar stays, which is
//   platform behaviour, not a model difference. The Zen fraction 1.0
//   is measured over the window content area.
// - D122-O1-5 persistence: the key schema is byte-identical to the
//   Windows schema (`layout.pack.<key>.panel.<id>.*`, slot raw values
//   `TOP`/`BOTTOM`/`LEFT`/`RIGHT`/`FLOATING`/`HIDDEN`/`BASE`), so a
//   layout saved on one desktop shell loads on the other. The model
//   only produces/consumes the `[String: String]` map — the shell
//   owns the store (per-account file under Application Support, the
//   established macOS persistence convention).
// - D122-O1-6 input: dock/panel operations are input-agnostic pure
//   functions; on macOS they are driven by mouse + keyboard
//   (drag to float, arrow-key focus movement, keyboard shortcuts),
//   not touch. No input handling lives in this file.
// - The default palette is `ink`, as on Windows; unknown palette
//   keys leave the current palette unchanged (V-O1-2) — palette is
//   orthogonal to layout, the loader never clobbers it.
//
// Apple proof pending: no Xcode compile on this VM. Verified by the
// Part AL vectors (Python mirrors of the V-O1 goldens + Swift surface
// pins + balance + pbxproj pins) and the local OpenSim leg.
//
// O2 (mirror cycle 125): the float-rect open gate in
// `fromProperties` — a closed panel loads no float rect (V-O2-9),
// mirroring the Windows `PcLayoutModel` change at linkpoint-pc
// `ee11e998` (`if (open && slotOk == FLOATING)`). Everything else
// in this file is the O1 core, unchanged.
//
// O5 (mirror cycle 131): `fromPropertiesForPack` — the named-pack
// loader (the trunk's C-O5-7 fix: the pre-O5 loader read
// `layout.packKey` from the file and the pre-O5 save overwrote the
// file with one pack, so per-pack memory did not exist) — plus the
// `fromProperties`/`fromPropertiesForPack` split over a shared
// `fromPropertiesOrDefaults`, mirroring the trunk's
// `PcLayoutModel` at linkpoint-pc `67d11c48`. `fromProperties`
// itself is unchanged in behaviour (V-O1-6/7 depend on it) except
// the version>1 fallback, which now yields the map pack's
// defaults per the trunk (D131-O5-2).

/// Dock slots (spec §3.1). BASE is the 3D world only; HIDDEN is a real slot.
public enum MacDockSlot: String, CaseIterable, Equatable {
    case top = "TOP"
    case bottom = "BOTTOM"
    case left = "LEFT"
    case right = "RIGHT"
    case floating = "FLOATING"
    case hidden = "HIDDEN"
    case base = "BASE"
}

/// The session window's content area, in points. The shell supplies
/// the point-converted size (the model is density-agnostic);
/// width/height < 1 clamp to 1.
public struct MacViewport: Equatable {
    public var widthPx: Int
    public var heightPx: Int

    public init(widthPx: Int, heightPx: Int) {
        self.widthPx = widthPx
        self.heightPx = heightPx
    }

    public var width: Int { max(widthPx, 1) }
    public var height: Int { max(heightPx, 1) }
}

/// A viewport-relative rectangle in points.
public struct MacRect: Equatable {
    public var xDp: Int
    public var yDp: Int
    public var widthDp: Int
    public var heightDp: Int

    public init(xDp: Int, yDp: Int, widthDp: Int, heightDp: Int) {
        self.xDp = xDp
        self.yDp = yDp
        self.widthDp = widthDp
        self.heightDp = heightDp
    }
}

/// Viewport class (spec §3.2): WIDE >= 720 points, NARROW below.
public enum MacViewportClass: Equatable {
    case wide
    case narrow
}

/// One registry entry (spec §4.1).
public struct MacPanelDef: Equatable {
    public var id: String
    public var code: String?
    public var title: String
    public var defaultSlot: MacDockSlot
    public var allowedSlots: Set<MacDockSlot>
    public var defaultOpen: Bool
    public var minWidthDp: Int
    public var minHeightDp: Int
    public var canFloat: Bool
    public var canClose: Bool
    public var canMinimise: Bool
    public var bridgeExtra: Bool

    public init(
        id: String, code: String?, title: String,
        defaultSlot: MacDockSlot, allowedSlots: Set<MacDockSlot>,
        defaultOpen: Bool, minWidthDp: Int, minHeightDp: Int,
        canFloat: Bool, canClose: Bool, canMinimise: Bool,
        bridgeExtra: Bool
    ) {
        self.id = id
        self.code = code
        self.title = title
        self.defaultSlot = defaultSlot
        self.allowedSlots = allowedSlots
        self.defaultOpen = defaultOpen
        self.minWidthDp = minWidthDp
        self.minHeightDp = minHeightDp
        self.canFloat = canFloat
        self.canClose = canClose
        self.canMinimise = canMinimise
        self.bridgeExtra = bridgeExtra
    }

    func withSlot(_ slot: MacDockSlot) -> MacPanelDef {
        var copy = self
        copy.defaultSlot = slot
        return copy
    }
}

/// Per-panel state. prevSlot/prevFloatRectDp remember where a closed
/// panel lived so reopening restores it (V-O1-3); they are nil while
/// the panel is open. minimised collapses the panel to its slot's
/// 48-point header strip (spec §8 note).
public struct MacPanelState: Equatable {
    public var open: Bool
    public var slot: MacDockSlot
    public var widthDp: Int
    public var heightDp: Int
    public var floatRectDp: MacRect?
    public var stackIndex: Int
    public var minimised: Bool
    public var prevSlot: MacDockSlot?
    public var prevFloatRectDp: MacRect?

    public init(
        open: Bool, slot: MacDockSlot, widthDp: Int, heightDp: Int,
        floatRectDp: MacRect?, stackIndex: Int, minimised: Bool = false,
        prevSlot: MacDockSlot? = nil, prevFloatRectDp: MacRect? = nil
    ) {
        self.open = open
        self.slot = slot
        self.widthDp = widthDp
        self.heightDp = heightDp
        self.floatRectDp = floatRectDp
        self.stackIndex = stackIndex
        self.minimised = minimised
        self.prevSlot = prevSlot
        self.prevFloatRectDp = prevFloatRectDp
    }
}

/// Whole-layout state. Zen never mutates panels: when zen is true the
/// dock state is intact but hidden, so toggling Zen twice round-trips
/// to the identical state by construction (V-O1-9).
public struct MacLayoutState: Equatable {
    public var packKey: String
    public var paletteKey: String
    public var zen: Bool
    public var panels: [String: MacPanelState]
    public var viewport: MacViewport

    public init(
        packKey: String, paletteKey: String, zen: Bool,
        panels: [String: MacPanelState], viewport: MacViewport
    ) {
        self.packKey = packKey
        self.paletteKey = paletteKey
        self.zen = zen
        self.panels = panels
        self.viewport = viewport
    }
}

/// Per-pack geometry record (spec §5.1). minMetadataDp is the terminal
/// pack's 12-unit metadata floor; 0 for the other packs.
public struct MacPackGeometry: Equatable {
    public var packKey: String
    public var dockRailWidthDp: Int
    public var dockBarHeightDp: Int
    public var chatBarHeightDp: Int
    public var toolbarHeightDp: Int
    public var minimapSizeDp: Int
    public var panelGapDp: Int
    public var floatingDefaultWidthDp: Int
    public var floatingDefaultHeightDp: Int
    public var sideDockMinWidthDp: Int
    public var sideDockMaxWidthDp: Int
    public var zenHidesChrome: Bool
    public var minMetadataDp: Int

    public init(
        packKey: String, dockRailWidthDp: Int, dockBarHeightDp: Int,
        chatBarHeightDp: Int, toolbarHeightDp: Int, minimapSizeDp: Int,
        panelGapDp: Int, floatingDefaultWidthDp: Int,
        floatingDefaultHeightDp: Int, sideDockMinWidthDp: Int,
        sideDockMaxWidthDp: Int, zenHidesChrome: Bool, minMetadataDp: Int = 0
    ) {
        self.packKey = packKey
        self.dockRailWidthDp = dockRailWidthDp
        self.dockBarHeightDp = dockBarHeightDp
        self.chatBarHeightDp = chatBarHeightDp
        self.toolbarHeightDp = toolbarHeightDp
        self.minimapSizeDp = minimapSizeDp
        self.panelGapDp = panelGapDp
        self.floatingDefaultWidthDp = floatingDefaultWidthDp
        self.floatingDefaultHeightDp = floatingDefaultHeightDp
        self.sideDockMinWidthDp = sideDockMinWidthDp
        self.sideDockMaxWidthDp = sideDockMaxWidthDp
        self.zenHidesChrome = zenHidesChrome
        self.minMetadataDp = minMetadataDp
    }
}

/// O1 layout model. Holds the registry + per-pack geometry and exposes
/// the pure functions of spec §8. Every function returns a new state;
/// the model holds no mutable layout state of its own.
public enum MacLayoutModel {

    /// The >=85% unobstructed budget (spec D-O1-1). It constrains the
    /// DEFAULT layout, never the user (D-O1-2); see the file header for
    /// why the current default does not meet it (G-O1-2).
    public static let minUnobstructedFraction: Float = 0.85

    /// Minimum interaction target (spec §2): 48 points of clickable chrome.
    public static let headerStripDp = 48

    /// Narrow-viewport breakpoint (spec §3.2): below 720 points is NARROW.
    public static let narrowBreakpointDp = 720

    /// Minimum world width the narrow rule protects (implementation
    /// decision, Windows session 360): when the two side-dock minima
    /// plus this exceed the viewport width, the RIGHT dock's panels
    /// move to FLOATING rather than clipping content (spec §3.2).
    public static let minWorldWidthDp = 240

    /// Cascade step for floating rects created by the narrow rule, so
    /// overflowed panels do not land exactly on top of each other.
    public static let floatCascadeDp = 24

    // ---- Registry (spec §4.2 — the 22 design screens) ----

    private static func sideDef(
        id: String, code: String, title: String, defaultSlot: MacDockSlot,
        defaultOpen: Bool,
        allowed: Set<MacDockSlot> = [.left, .right, .floating, .hidden]
    ) -> MacPanelDef {
        MacPanelDef(
            id: id, code: code, title: title, defaultSlot: defaultSlot,
            allowedSlots: allowed, defaultOpen: defaultOpen,
            minWidthDp: 0, minHeightDp: 0, canFloat: true, canClose: true,
            canMinimise: true, bridgeExtra: false
        )
    }

    private static func extraDef(id: String, title: String) -> MacPanelDef {
        MacPanelDef(
            id: id, code: nil, title: title, defaultSlot: .floating,
            allowedSlots: [.left, .right, .floating, .hidden],
            defaultOpen: false, minWidthDp: 0, minHeightDp: 0, canFloat: true,
            canClose: true, canMinimise: true, bridgeExtra: true
        )
    }

    /// The single source of which panels exist (spec §4). WORLD_3D is
    /// the only BASE entry (D-O1-3); LOGIN is not registered (D-O1-4);
    /// NEARBY is an alias view of RADAR, not a panel (spec §4.3).
    public static let registry: [MacPanelDef] = [
        MacPanelDef(
            id: "world_3d", code: "1010", title: "3D VIEW",
            defaultSlot: .base, allowedSlots: [.base],
            defaultOpen: true, minWidthDp: 0, minHeightDp: 0,
            canFloat: false, canClose: false, canMinimise: false,
            bridgeExtra: false
        ),
        sideDef(id: "radar", code: "1020", title: "RADAR", defaultSlot: .right, defaultOpen: true),
        sideDef(id: "map", code: "1030", title: "MAP", defaultSlot: .right, defaultOpen: false),
        sideDef(id: "teleport", code: "1040", title: "TELEPORT", defaultSlot: .floating, defaultOpen: false),
        sideDef(id: "parcel", code: "1050", title: "PARCEL", defaultSlot: .floating, defaultOpen: false),
        sideDef(id: "objects", code: "1060", title: "OBJECTS", defaultSlot: .right, defaultOpen: false),
        MacPanelDef(
            id: "chat", code: "2010", title: "CHAT",
            defaultSlot: .bottom,
            allowedSlots: [.bottom, .left, .right, .floating, .hidden],
            defaultOpen: true, minWidthDp: 0, minHeightDp: 0,
            canFloat: true, canClose: false, canMinimise: true,
            bridgeExtra: false
        ),
        sideDef(id: "friends", code: "2020", title: "FRIENDS", defaultSlot: .left, defaultOpen: true),
        sideDef(id: "groups", code: "2030", title: "GROUPS", defaultSlot: .left, defaultOpen: false),
        sideDef(id: "notices", code: "2040", title: "NOTICES", defaultSlot: .left, defaultOpen: false),
        // Pass 2 (O4, mirror cycle 145): default FLOATING, not
        // HIDDEN — HIDDEN as a default slot made openPanel a
        // no-op (it restores prevSlot ?: defaultSlot), so the
        // panel could never be raised from the launcher.
        // FLOATING is in its allowed set (the pc's
        // PcLayoutModel.kt:184 change, verbatim).
        sideDef(id: "mute_list", code: "2050", title: "MUTE LIST", defaultSlot: .floating, defaultOpen: false),
        sideDef(id: "inventory", code: "3010", title: "INVENTORY", defaultSlot: .right, defaultOpen: false),
        sideDef(id: "outfits", code: "3020", title: "OUTFITS", defaultSlot: .right, defaultOpen: false),
        sideDef(id: "profile", code: "3030", title: "PROFILE", defaultSlot: .floating, defaultOpen: false),
        sideDef(id: "transactions", code: "3040", title: "TRANSACTIONS", defaultSlot: .floating, defaultOpen: false),
        sideDef(id: "search", code: "4020", title: "SEARCH", defaultSlot: .floating, defaultOpen: false),
        sideDef(id: "settings", code: "4030", title: "SETTINGS", defaultSlot: .floating, defaultOpen: false),
        sideDef(id: "cache", code: "5010", title: "CACHE", defaultSlot: .hidden, defaultOpen: false),
        sideDef(id: "diagnostics", code: "5020", title: "DIAGNOSTICS", defaultSlot: .hidden, defaultOpen: false),
        sideDef(id: "offline_grid", code: "5030", title: "OFFLINE GRID", defaultSlot: .hidden, defaultOpen: false),
        sideDef(id: "grid_console", code: "5040", title: "GRID CONSOLE", defaultSlot: .hidden, defaultOpen: false),
        // Bridge extras (spec §4.3): no design screen, code stays nil.
        extraDef(id: "area_search", title: "AREA SEARCH"),
        extraDef(id: "blacklist", title: "BLACKLIST"),
        extraDef(id: "animation_override", title: "ANIMATION OVERRIDE"),
        extraDef(id: "poser", title: "POSER"),
        extraDef(id: "photo_tools", title: "PHOTO TOOLS"),
        extraDef(id: "material_editor", title: "MATERIAL EDITOR"),
        extraDef(id: "automation", title: "AUTOMATION"),
        extraDef(id: "text_mode", title: "TEXT MODE"),
        extraDef(id: "camera", title: "CAMERA"),
        extraDef(id: "voice", title: "VOICE"),
        extraDef(id: "offers", title: "OFFERS"),
        // Mirror cycle 662: the Sound panel the
        // split-cockpit sound pane raises (c661
        // queued remainder; MacSoundPanel662).
        extraDef(id: "sound", title: "SOUND"),
    ]

    /// Registry lookup by id.
    public static func def(_ id: String) -> MacPanelDef? {
        registry.first { $0.id == id }
    }

    // ---- Per-pack geometry (spec §5.2) ----
    // [S] lcars rail 76 / gap 4 (standards contract); [R] the rest are
    // reasoned defaults awaiting Joe's eye on his PC (O2 visual proof).

    public static let geometry: [String: MacPackGeometry] = [
        "polished": MacPackGeometry(
            packKey: "polished", dockRailWidthDp: 320, dockBarHeightDp: 56,
            chatBarHeightDp: 120, toolbarHeightDp: 56, minimapSizeDp: 192,
            panelGapDp: 8, floatingDefaultWidthDp: 480, floatingDefaultHeightDp: 360,
            sideDockMinWidthDp: 240, sideDockMaxWidthDp: 480, zenHidesChrome: true
        ),
        "terminal": MacPackGeometry(
            packKey: "terminal", dockRailWidthDp: 300, dockBarHeightDp: 48,
            chatBarHeightDp: 140, toolbarHeightDp: 48, minimapSizeDp: 192,
            panelGapDp: 8, floatingDefaultWidthDp: 480, floatingDefaultHeightDp: 360,
            sideDockMinWidthDp: 240, sideDockMaxWidthDp: 480, zenHidesChrome: true,
            minMetadataDp: 12
        ),
        "lcars": MacPackGeometry(
            packKey: "lcars", dockRailWidthDp: 76, dockBarHeightDp: 48,
            chatBarHeightDp: 120, toolbarHeightDp: 48, minimapSizeDp: 192,
            panelGapDp: 4, floatingDefaultWidthDp: 480, floatingDefaultHeightDp: 360,
            sideDockMinWidthDp: 240, sideDockMaxWidthDp: 480, zenHidesChrome: true
        ),
        "metro": MacPackGeometry(
            packKey: "metro", dockRailWidthDp: 320, dockBarHeightDp: 64,
            chatBarHeightDp: 120, toolbarHeightDp: 64, minimapSizeDp: 192,
            panelGapDp: 8, floatingDefaultWidthDp: 480, floatingDefaultHeightDp: 360,
            sideDockMinWidthDp: 240, sideDockMaxWidthDp: 480, zenHidesChrome: true
        ),
        "rule_rail": MacPackGeometry(
            packKey: "rule_rail", dockRailWidthDp: 280, dockBarHeightDp: 56,
            chatBarHeightDp: 110, toolbarHeightDp: 56, minimapSizeDp: 192,
            panelGapDp: 6, floatingDefaultWidthDp: 480, floatingDefaultHeightDp: 360,
            sideDockMinWidthDp: 240, sideDockMaxWidthDp: 480, zenHidesChrome: true
        ),
        "press": MacPackGeometry(
            packKey: "press", dockRailWidthDp: 300, dockBarHeightDp: 56,
            chatBarHeightDp: 110, toolbarHeightDp: 56, minimapSizeDp: 192,
            panelGapDp: 8, floatingDefaultWidthDp: 480, floatingDefaultHeightDp: 360,
            sideDockMinWidthDp: 240, sideDockMaxWidthDp: 480, zenHidesChrome: true
        ),
    ]

    /// The O1 pack keys — the six bridge packs the geometry table
    /// covers. `orbital`/`compact` are appearance packs, not layout
    /// packs (D122-O1-1).
    public static let packKeys: [String] = [
        "polished", "terminal", "lcars", "metro", "rule_rail", "press",
    ]

    /// Geometry for a pack key; unknown keys resolve to the polished
    /// default (D-O1-10/D-O1-11 — the model never throws on a pack).
    public static func geometryFor(_ packKey: String) -> MacPackGeometry {
        geometry[packKey] ?? geometry[MacLayoutPacks.default.key]!
    }

    /// Resolved pack key for a possibly-unknown key (D-O1-10): a key
    /// outside the O1 six resolves to polished — exactly as the
    /// Kotlin model's `PcLayoutPacks.byKey` does (D122-O1-1).
    public static func resolvedPackKey(_ packKey: String) -> String {
        packKeys.contains(packKey) ? packKey : MacLayoutPacks.default.key
    }

    /// Resolved palette key (V-O1-2): a known key is adopted; an
    /// unknown key leaves the current palette unchanged — palette is
    /// orthogonal to layout, the loader never clobbers it.
    public static func resolvedPaletteKey(
        _ paletteKey: String?, currentPaletteKey: String
    ) -> String {
        guard let key = paletteKey, !key.isEmpty else { return currentPaletteKey }
        return MacPalettes.all.contains { $0.key == key } ? key : currentPaletteKey
    }

    // ---- Viewport ----

    public static func viewportClass(_ viewport: MacViewport) -> MacViewportClass {
        viewport.width >= narrowBreakpointDp ? .wide : .narrow
    }

    // ---- State construction ----

    /// Fresh default state for a pack (D-O1-8/D-O1-10: unknown pack key
    /// falls back to polished). Applies the narrow rule when the
    /// viewport is NARROW.
    public static func defaultState(
        packKey: String, viewport: MacViewport
    ) -> MacLayoutState {
        let key = resolvedPackKey(packKey)
        let geo = geometryFor(key)
        var panels: [String: MacPanelState] = [:]
        for panelDef in registry {
            panels[panelDef.id] = defaultPanelState(panelDef, geometry: geo, viewport: viewport)
        }
        let state = MacLayoutState(
            packKey: key, paletteKey: "ink", zen: false,
            panels: panels, viewport: viewport
        )
        return applyNarrowRule(state)
    }

    private static func defaultPanelState(
        _ panelDef: MacPanelDef, geometry: MacPackGeometry, viewport: MacViewport
    ) -> MacPanelState {
        if panelDef.id == "world_3d" {
            return MacPanelState(
                open: true, slot: .base, widthDp: 0, heightDp: 0,
                floatRectDp: nil, stackIndex: 0
            )
        }
        let size = defaultSizeFor(panelDef, geometry: geometry)
        // Canonical closed representation (V-O1-6): a closed panel's
        // slot is HIDDEN and it carries no float rect — the same shape
        // closePanel produces — so the persistence round-trip is exact.
        // Its default slot lives in the def for reopening.
        let rect: MacRect? = (panelDef.defaultOpen && panelDef.defaultSlot == .floating)
            ? centredFloatRect(widthDp: size.0, heightDp: size.1, viewport: viewport)
            : nil
        return MacPanelState(
            open: panelDef.defaultOpen,
            slot: panelDef.defaultOpen ? panelDef.defaultSlot : .hidden,
            widthDp: size.0, heightDp: size.1,
            floatRectDp: rect, stackIndex: 0
        )
    }

    /// Dock width for a side slot under a pack, clamped to the pack's
    /// min/max (the lcars 76-point frame rail clamps up to the 240-point
    /// minimum — stored widths always equal rendered widths).
    public static func sideDockWidth(_ geometry: MacPackGeometry) -> Int {
        min(max(geometry.dockRailWidthDp, geometry.sideDockMinWidthDp),
            geometry.sideDockMaxWidthDp)
    }

    /// Default (width, height) for a panel in a slot under a pack:
    /// side docks take the pack rail width, the chat bar its height,
    /// floating panels the pack's floating default size.
    public static func defaultSizeFor(
        _ panelDef: MacPanelDef, geometry: MacPackGeometry
    ) -> (Int, Int) {
        switch panelDef.defaultSlot {
        case .left, .right:
            return (sideDockWidth(geometry), 0)
        case .bottom:
            return (0, geometry.chatBarHeightDp)
        case .top:
            return (0, geometry.dockBarHeightDp)
        case .floating:
            return (geometry.floatingDefaultWidthDp, geometry.floatingDefaultHeightDp)
        default:
            return (0, 0)
        }
    }

    private static func centredFloatRect(
        widthDp: Int, heightDp: Int, viewport: MacViewport
    ) -> MacRect {
        let w = min(widthDp, viewport.width)
        let h = min(heightDp, viewport.height)
        return MacRect(
            xDp: max((viewport.width - w) / 2, 0),
            yDp: max((viewport.height - h) / 2, 0),
            widthDp: w, heightDp: h
        )
    }

    /// Clamp a floating rect fully inside the viewport; a rect larger
    /// than the viewport shrinks to it (V-O1-13).
    public static func clampFloatRect(
        _ rect: MacRect, viewport: MacViewport
    ) -> MacRect {
        let w = min(max(rect.widthDp, 1), viewport.width)
        let h = min(max(rect.heightDp, 1), viewport.height)
        return MacRect(
            xDp: min(max(rect.xDp, 0), max(viewport.width - w, 0)),
            yDp: min(max(rect.yDp, 0), max(viewport.height - h, 0)),
            widthDp: w, heightDp: h
        )
    }

    // ---- Panel operations (all return a new state) ----

    /// Open a panel: a HIDDEN panel restores its previous slot and
    /// floating rect (V-O1-3); an already-open panel is unchanged.
    public static func openPanel(_ state: MacLayoutState, id: String) -> MacLayoutState {
        guard let panelDef = def(id), let current = state.panels[id] else { return state }
        if current.open { return state }
        let slot = current.prevSlot ?? panelDef.defaultSlot
        let rect: MacRect? = {
            if slot == .floating {
                return current.prevFloatRectDp ?? centredFloatRect(
                    widthDp: geometry(of: state).floatingDefaultWidthDp,
                    heightDp: geometry(of: state).floatingDefaultHeightDp,
                    viewport: state.viewport
                )
            }
            return nil
        }()
        let size: (Int, Int) = {
            if slot == .floating, let rect = rect {
                return (rect.widthDp, rect.heightDp)
            }
            return defaultSizeFor(panelDef.withSlot(slot), geometry: geometry(of: state))
        }()
        var next = state
        var panel = current
        panel.open = true
        panel.slot = slot
        panel.widthDp = size.0
        panel.heightDp = size.1
        panel.floatRectDp = rect
        panel.prevSlot = nil
        panel.prevFloatRectDp = nil
        next.panels[id] = panel
        return next
    }

    /// Close a panel: moves it to HIDDEN, keeps its placement for
    /// reopen (V-O1-3). Permanent chrome (canClose == false) and
    /// WORLD_3D never close.
    public static func closePanel(_ state: MacLayoutState, id: String) -> MacLayoutState {
        guard let panelDef = def(id), let current = state.panels[id] else { return state }
        if !panelDef.canClose || !current.open { return state }
        var next = state
        var panel = current
        panel.open = false
        panel.slot = .hidden
        panel.floatRectDp = nil
        panel.prevSlot = current.slot
        panel.prevFloatRectDp = current.floatRectDp
        next.panels[id] = panel
        return next
    }

    /// Minimise: collapses to the slot's 48-point header strip; the panel
    /// stays open and un-minimise restores the full size (V-O1-5).
    public static func minimisePanel(_ state: MacLayoutState, id: String) -> MacLayoutState {
        guard let panelDef = def(id), let current = state.panels[id] else { return state }
        if !panelDef.canMinimise || !current.open || current.minimised { return state }
        var next = state
        var panel = current
        panel.minimised = true
        next.panels[id] = panel
        return next
    }

    /// Un-minimise: restores the full size.
    public static func unminimisePanel(_ state: MacLayoutState, id: String) -> MacLayoutState {
        guard let current = state.panels[id] else { return state }
        if !current.minimised { return state }
        var next = state
        var panel = current
        panel.minimised = false
        next.panels[id] = panel
        return next
    }

    /// Move a panel to a slot. A slot outside the panel's allowed set
    /// (including reserved TOP/BOTTOM for non-chat panels and BASE for
    /// anything but WORLD_3D) falls back to the panel's default slot —
    /// the model records the correction by using the default, never
    /// silently accepting the request (spec §3.1). WORLD_3D never moves.
    public static func movePanel(
        _ state: MacLayoutState, id: String, slot: MacDockSlot, stackIndex: Int
    ) -> MacLayoutState {
        guard let panelDef = def(id), let current = state.panels[id] else { return state }
        if panelDef.id == "world_3d" { return state }
        let target = panelDef.allowedSlots.contains(slot) ? slot : panelDef.defaultSlot
        let size = defaultSizeFor(panelDef.withSlot(target), geometry: geometry(of: state))
        let rect: MacRect? = {
            if target == .floating {
                if let existing = current.floatRectDp {
                    return clampFloatRect(existing, viewport: state.viewport)
                }
                return centredFloatRect(
                    widthDp: size.0, heightDp: size.1, viewport: state.viewport)
            }
            return nil
        }()
        var next = state
        var panel = current
        panel.open = true
        panel.slot = target
        panel.widthDp = size.0
        panel.heightDp = size.1
        panel.floatRectDp = rect
        panel.stackIndex = max(stackIndex, 0)
        panel.prevSlot = nil
        panel.prevFloatRectDp = nil
        next.panels[id] = panel
        return next
    }

    /// Float a panel at a rect (clamped to the viewport, V-O1-13).
    public static func floatPanel(
        _ state: MacLayoutState, id: String, rect: MacRect
    ) -> MacLayoutState {
        guard let panelDef = def(id), let current = state.panels[id] else { return state }
        if !panelDef.canFloat || panelDef.id == "world_3d" { return state }
        let clamped = clampFloatRect(rect, viewport: state.viewport)
        var next = state
        var panel = current
        panel.open = true
        panel.slot = .floating
        panel.widthDp = clamped.widthDp
        panel.heightDp = clamped.heightDp
        panel.floatRectDp = clamped
        panel.prevSlot = nil
        panel.prevFloatRectDp = nil
        next.panels[id] = panel
        return next
    }

    /// Dock a panel: its floating rect is discarded on docking, never
    /// reused stale (V-O1-4).
    public static func dockPanel(
        _ state: MacLayoutState, id: String, slot: MacDockSlot
    ) -> MacLayoutState {
        guard let panelDef = def(id), let current = state.panels[id] else { return state }
        if panelDef.id == "world_3d" { return state }
        let target: MacDockSlot = {
            if panelDef.allowedSlots.contains(slot) && slot != .floating {
                return slot
            }
            return panelDef.defaultSlot
        }()
        let size = defaultSizeFor(panelDef.withSlot(target), geometry: geometry(of: state))
        var next = state
        var panel = current
        panel.open = true
        panel.slot = target
        panel.widthDp = size.0
        panel.heightDp = size.1
        panel.floatRectDp = nil
        panel.prevSlot = nil
        panel.prevFloatRectDp = nil
        next.panels[id] = panel
        return next
    }

    /// Pack switch (D-O1-8): open panels stay open, floating rects are
    /// re-clamped, dock sizes re-derive from the new pack. Pack switch
    /// never closes a panel and never resets dock state.
    public static func applyPack(
        _ state: MacLayoutState, packKey: String
    ) -> MacLayoutState {
        let key = resolvedPackKey(packKey)
        if key == state.packKey { return state }
        let geo = geometryFor(key)
        var panels: [String: MacPanelState] = [:]
        for (id, panelState) in state.panels {
            guard def(id) != nil else {
                panels[id] = panelState
                continue
            }
            if panelState.slot == .floating, let floatRect = panelState.floatRectDp {
                let rect = clampFloatRect(floatRect, viewport: state.viewport)
                var panel = panelState
                panel.widthDp = rect.widthDp
                panel.heightDp = rect.heightDp
                panel.floatRectDp = rect
                panels[id] = panel
            } else if panelState.slot == .left || panelState.slot == .right {
                var panel = panelState
                panel.widthDp = sideDockWidth(geo)
                panels[id] = panel
            } else if panelState.slot == .bottom {
                var panel = panelState
                panel.heightDp = geo.chatBarHeightDp
                panels[id] = panel
            } else {
                panels[id] = panelState
            }
        }
        var next = state
        next.packKey = key
        next.panels = applyNarrowRulePanels(
            panels, viewport: state.viewport, geometry: geo)
        return next
    }

    /// Zen toggle (spec §6): flips the flag only — the dock state is
    /// never mutated, so Zen off restores the exact pre-Zen state.
    public static func setZen(_ state: MacLayoutState, on: Bool) -> MacLayoutState {
        if state.zen == on { return state }
        var next = state
        next.zen = on
        return next
    }

    /// Panels actually visible right now: none in Zen, else every open
    /// panel except WORLD_3D (the base layer).
    public static func visiblePanels(_ state: MacLayoutState) -> [MacPanelDef] {
        if state.zen { return [] }
        return registry.filter { panelDef in
            panelDef.id != "world_3d" && (state.panels[panelDef.id]?.open == true)
        }
    }

    // ---- Geometry: rects + unobstructed fraction (spec §2) ----

    private static func geometry(of state: MacLayoutState) -> MacPackGeometry {
        geometryFor(state.packKey)
    }

    /// Dock width for a side slot under the current pack, clamped to
    /// the pack's min/max.
    public static func dockWidth(_ state: MacLayoutState) -> Int {
        let geo = geometry(of: state)
        return min(max(geo.dockRailWidthDp, geo.sideDockMinWidthDp),
                   geo.sideDockMaxWidthDp)
    }

    /// The on-screen rectangle of one visible panel, or nil when it
    /// occupies no area (hidden, base layer, or Zen). Stacked side-dock
    /// panels split the available height equally after minimised
    /// panels take their 48-point strips.
    public static func panelRect(
        _ state: MacLayoutState, _ panelDef: MacPanelDef
    ) -> MacRect? {
        if state.zen { return nil }
        guard let panelState = state.panels[panelDef.id], panelState.open else { return nil }
        let geo = geometry(of: state)
        let vp = state.viewport
        let topH = geo.toolbarHeightDp
        let bottomH = geo.chatBarHeightDp
        switch panelState.slot {
        case .base, .hidden:
            return nil
        case .top:
            return MacRect(xDp: 0, yDp: 0, widthDp: vp.width, heightDp: geo.dockBarHeightDp)
        case .bottom:
            return MacRect(
                xDp: 0, yDp: vp.height - bottomH, widthDp: vp.width,
                heightDp: panelState.minimised ? headerStripDp : bottomH
            )
        case .left, .right:
            let width = dockWidth(state)
            let x = panelState.slot == .left ? 0 : vp.width - width
            let siblings = sideStack(state, slot: panelState.slot)
            let availH = max(vp.height - topH - bottomH, 0)
            let minimisedCount = siblings.filter { state.panels[$0.id]?.minimised == true }.count
            let fullCount = max(siblings.count - minimisedCount, 1)
            let fullH = max((availH - minimisedCount * headerStripDp) / fullCount,
                            headerStripDp)
            let y: Int
            if panelState.minimised {
                let index = siblings.filter { state.panels[$0.id]?.minimised == true }
                    .firstIndex(of: panelDef) ?? 0
                y = topH + index * headerStripDp
            } else {
                let fullBefore = siblings.filter { state.panels[$0.id]?.minimised == false }
                    .firstIndex(of: panelDef) ?? 0
                y = topH + minimisedCount * headerStripDp + fullBefore * fullH
            }
            let h = panelState.minimised ? headerStripDp : fullH
            return MacRect(xDp: x, yDp: y, widthDp: width, heightDp: h)
        case .floating:
            let rect = panelState.floatRectDp
                ?? centredFloatRect(
                    widthDp: panelState.widthDp, heightDp: panelState.heightDp, viewport: vp)
            if panelState.minimised {
                return MacRect(
                    xDp: rect.xDp, yDp: rect.yDp,
                    widthDp: rect.widthDp, heightDp: headerStripDp)
            }
            return rect
        }
    }

    /// Open panels in a side dock, in stack order.
    private static func sideStack(
        _ state: MacLayoutState, slot: MacDockSlot
    ) -> [MacPanelDef] {
        registry.filter { panelDef in
            guard let panelState = state.panels[panelDef.id] else { return false }
            return panelState.open && panelState.slot == slot
        }.sorted {
            (state.panels[$0.id]?.stackIndex ?? 0) < (state.panels[$1.id]?.stackIndex ?? 0)
        }
    }

    /// Reserved chrome rects (spec §2): the toolbar strip and the
    /// minimap corner always count as covered area.
    public static func chromeRects(_ state: MacLayoutState) -> [MacRect] {
        if state.zen { return [] }
        let geo = geometry(of: state)
        let vp = state.viewport
        let minimap = geo.minimapSizeDp
        return [
            MacRect(xDp: 0, yDp: 0, widthDp: vp.width, heightDp: geo.toolbarHeightDp),
            MacRect(
                xDp: max(vp.width - minimap, 0),
                yDp: max(vp.height - geo.chatBarHeightDp - minimap, 0),
                widthDp: minimap, heightDp: minimap
            ),
        ]
    }

    /// Exact union area of axis-aligned rects (x-slab sweep).
    public static func unionArea(_ rects: [MacRect]) -> Int64 {
        if rects.isEmpty { return 0 }
        let xs = Array(Set(rects.flatMap { [$0.xDp, $0.xDp + $0.widthDp] })).sorted()
        var area: Int64 = 0
        for i in 0..<(xs.count - 1) {
            let x0 = xs[i]
            let x1 = xs[i + 1]
            if x1 <= x0 { continue }
            let slabWidth = Int64(x1 - x0)
            let spans = rects.filter { $0.xDp <= x0 && $0.xDp + $0.widthDp >= x1 }
                .map { ($0.yDp, $0.yDp + $0.heightDp) }
                .sorted { $0.0 < $1.0 }
            var coveredY: Int64 = 0
            var curStart = Int.min
            var curEnd = Int.min
            for (y0, y1) in spans {
                if y0 > curEnd {
                    if curEnd > Int.min { coveredY += Int64(curEnd - curStart) }
                    curStart = y0
                    curEnd = y1
                } else if y1 > curEnd {
                    curEnd = y1
                }
            }
            if curEnd > Int.min { coveredY += Int64(curEnd - curStart) }
            area += slabWidth * coveredY
        }
        return area
    }

    /// Unobstructed fraction (spec §2): 1 minus the union area of all
    /// visible docked + floating panels and reserved chrome, clipped
    /// to the viewport, over the viewport area. 1.0 in Zen (the toggle
    /// itself is excluded as chrome below the measurement threshold,
    /// spec §6) and for a zero-size viewport.
    public static func unobstructedFraction(_ state: MacLayoutState) -> Float {
        if state.zen { return 1.0 }
        let vp = state.viewport
        let total = Int64(vp.width) * Int64(vp.height)
        if total <= 0 { return 1.0 }
        let rects = chromeRects(state) + registry.compactMap { panelRect(state, $0) }
        let covered = min(unionArea(rects), total)
        return 1.0 - Float(covered) / Float(total)
    }

    // ---- Narrow rule (spec §3.2) ----

    /// Narrow-viewport pass: side docks collapse to their minimum and
    /// panels that no longer fit move to FLOATING rather than clipping
    /// (spec §3.2). The trigger is the world floor: when both dock
    /// minima plus MIN_WORLD_WIDTH_DP exceed the viewport width, the
    /// RIGHT dock's panels float (LEFT keeps the people panels).
    public static func applyNarrowRule(_ state: MacLayoutState) -> MacLayoutState {
        if viewportClass(state.viewport) == .wide { return state }
        let geo = geometry(of: state)
        let panels = applyNarrowRulePanels(state.panels, viewport: state.viewport, geometry: geo)
        var next = state
        next.panels = panels
        return next
    }

    private static func applyNarrowRulePanels(
        _ panels: [String: MacPanelState], viewport: MacViewport, geometry: MacPackGeometry
    ) -> [String: MacPanelState] {
        if viewport.width >= narrowBreakpointDp { return panels }
        let dockW = geometry.sideDockMinWidthDp
        var out: [String: MacPanelState] = [:]
        for (id, panelState) in panels {
            if (panelState.slot == .left || panelState.slot == .right)
                && panelState.open && id != "world_3d" {
                var panel = panelState
                panel.widthDp = dockW
                out[id] = panel
            } else {
                out[id] = panelState
            }
        }
        if dockW + dockW + minWorldWidthDp > viewport.width {
            var cascade = 0
            // Registry order (not dictionary order) decides the cascade,
            // so the floated order is deterministic.
            for panelDef in registry {
                guard let panelState = out[panelDef.id] else { continue }
                if panelState.slot == .right && panelState.open && panelDef.id != "world_3d" {
                    var rect = centredFloatRect(
                        widthDp: geometry.floatingDefaultWidthDp,
                        heightDp: geometry.floatingDefaultHeightDp,
                        viewport: viewport
                    )
                    rect.xDp = min(
                        rect.xDp + cascade * floatCascadeDp,
                        max(viewport.width - rect.widthDp, 0))
                    rect.yDp = min(
                        rect.yDp + cascade * floatCascadeDp,
                        max(viewport.height - rect.heightDp, 0))
                    cascade += 1
                    var panel = panelState
                    panel.slot = .floating
                    panel.floatRectDp = rect
                    panel.widthDp = rect.widthDp
                    panel.heightDp = rect.heightDp
                    out[panelDef.id] = panel
                }
            }
        }
        return out
    }

    // ---- Validation (spec §8) ----

    /// Definition errors; empty = valid. Catches duplicate ids, a
    /// default slot outside the panel's allowed set, a panel claiming
    /// BASE other than WORLD_3D, a panel claiming TOP/BOTTOM other than
    /// CHAT (BOTTOM), and a missing geometry record for a pack key.
    public static func validate(_ state: MacLayoutState) -> [String] {
        var errors: [String] = []
        var seen: Set<String> = []
        for panelDef in registry {
            if !seen.insert(panelDef.id).inserted {
                errors.append("duplicate panel id \(panelDef.id)")
            }
            if !panelDef.allowedSlots.contains(panelDef.defaultSlot) {
                errors.append("panel \(panelDef.id) default slot \(panelDef.defaultSlot.rawValue) not in allowed slots")
            }
            if panelDef.defaultSlot == .base && panelDef.id != "world_3d" {
                errors.append("panel \(panelDef.id) claims BASE (only WORLD_3D may)")
            }
            if (panelDef.defaultSlot == .top || panelDef.defaultSlot == .bottom)
                && panelDef.id != "chat" {
                errors.append("panel \(panelDef.id) claims reserved slot \(panelDef.defaultSlot.rawValue) (only CHAT may claim BOTTOM)")
            }
        }
        for panelDef in registry {
            if panelDef.id == "world_3d" { continue }
            if panelDef.allowedSlots.contains(.base) {
                errors.append("panel \(panelDef.id) allows BASE")
            }
        }
        if geometryFor(state.packKey).packKey != resolvedPackKey(state.packKey) {
            errors.append("no geometry for pack \(state.packKey)")
        }
        return errors
    }

    // ---- Persistence (spec §7) ----
    // Keys are namespaced per pack: layout.pack.<key>.panel.<id>.*.
    // O1-implementation extensions of the §7 schema (needed for a true
    // round-trip, V-O1-6): layout.panel.<id>.minimised,
    // layout.panel.<id>.prevSlot, layout.panel.<id>.prevFloatXdp /
    // .prevFloatYdp / .prevFloatWidthDp / .prevFloatHeightDp.

    public static func toProperties(_ state: MacLayoutState) -> [String: String] {
        var out: [String: String] = [:]
        out["layout.schemaVersion"] = "1"
        out["layout.packKey"] = state.packKey
        out["layout.paletteKey"] = state.paletteKey
        out["layout.zen"] = state.zen ? "true" : "false"
        // O7-a slice 1 (mirror cycle 138, D-O7-8): the viewport the
        // state was saved at, so a load never crushes a wide-monitor
        // layout with a small live viewport (the trunk's
        // `layout.viewportWidthDp` / `layout.viewportHeightDp`,
        // PcLayoutModel.kt, pc `c257520`). Additive keys, schema
        // stays v1 — files written before O7 carry neither and load
        // exactly as today (fail-open).
        out["layout.viewportWidthDp"] = String(state.viewport.width)
        out["layout.viewportHeightDp"] = String(state.viewport.height)
        for (id, panelState) in state.panels {
            let prefix = "layout.pack.\(state.packKey).panel.\(id)"
            out["\(prefix).open"] = panelState.open ? "true" : "false"
            out["\(prefix).slot"] = panelState.slot.rawValue
            out["\(prefix).widthDp"] = String(panelState.widthDp)
            out["\(prefix).heightDp"] = String(panelState.heightDp)
            out["\(prefix).stackIndex"] = String(panelState.stackIndex)
            out["\(prefix).minimised"] = panelState.minimised ? "true" : "false"
            if let rect = panelState.floatRectDp {
                out["\(prefix).floatXdp"] = String(rect.xDp)
                out["\(prefix).floatYdp"] = String(rect.yDp)
                out["\(prefix).floatWidthDp"] = String(rect.widthDp)
                out["\(prefix).floatHeightDp"] = String(rect.heightDp)
            }
            if let prevSlot = panelState.prevSlot {
                out["\(prefix).prevSlot"] = prevSlot.rawValue
            }
            if let rect = panelState.prevFloatRectDp {
                out["\(prefix).prevFloatXdp"] = String(rect.xDp)
                out["\(prefix).prevFloatYdp"] = String(rect.yDp)
                out["\(prefix).prevFloatWidthDp"] = String(rect.widthDp)
                out["\(prefix).prevFloatHeightDp"] = String(rect.heightDp)
            }
        }
        return out
    }

    /// Fail-open load (D-O1-9): a missing key takes the panel/pack
    /// default; an unknown panel id is dropped; an unknown slot falls
    /// back to the panel's default slot; an out-of-range size clamps
    /// to the pack's min/max; a corrupt file — or a schemaVersion newer
    /// than the code understands — loads whole-layout defaults.
    /// Loading never traps to the caller: Swift has no exceptions
    /// here, so the parser is total by construction — every lookup
    /// falls back to its default instead of throwing.
    public static func fromProperties(
        _ map: [String: String], viewport: MacViewport,
        currentPaletteKey: String = "ink"
    ) -> MacLayoutState {
        fromPropertiesOrDefaults(
            map, viewport: viewport, currentPaletteKey: currentPaletteKey)
    }

    /// O5: load the NAMED pack's namespaced keys from a map that may
    /// hold several packs (the layout file after the O5 merge-save).
    /// Unlike [fromProperties] this never reads `layout.packKey` from
    /// the map — the caller names the pack, so a switch into lcars
    /// loads lcars' stored panels, not whatever pack was saved last
    /// (the pre-O5 loader read the file's top-level packKey and the
    /// pre-O5 save overwrote the file with one pack, so per-pack
    /// memory did not exist — D-O5-3 was unimplementable until this
    /// function + the merged save landed; the trunk's C-O5-7).
    /// Unknown key -> polished; schemaVersion > 1 -> the named
    /// pack's defaults; never throws.
    public static func fromPropertiesForPack(
        _ map: [String: String], packKey: String, viewport: MacViewport,
        currentPaletteKey: String = "ink"
    ) -> MacLayoutState {
        fromPropertiesOrDefaults(
            map, viewport: viewport, currentPaletteKey: currentPaletteKey,
            packKeyOverride: packKey)
    }

    private static func fromPropertiesOrDefaults(
        _ map: [String: String], viewport: MacViewport,
        currentPaletteKey: String, packKeyOverride: String? = nil
    ) -> MacLayoutState {
        let version = map["layout.schemaVersion"].flatMap { Int($0) } ?? 1
        // O5: the forced pack resolves first, so the > 1 fallback is
        // that pack's defaults (not polished's) when a pack is named —
        // the trunk's fromPropertiesOrDefaults shape (D131-O5-2). The
        // unforced path follows the trunk too: a version-99 map now
        // yields the map pack's defaults, where the pre-O5 code
        // hardcoded polished — no prior vector pins the old shape,
        // and the trunk's V-O5-12 pins the named-pack form.
        let packKey = packKeyOverride.map { resolvedPackKey($0) }
            ?? resolvedPackKey(map["layout.packKey"] ?? MacLayoutPacks.default.key)
        // O7-a slice 1 (mirror cycle 138, D-O7-8): the file records
        // the viewport it was saved at — load against it, so a
        // wide-monitor layout is never crushed by a small live
        // viewport. The live resize feed (the store's
        // `updateViewport`) corrects to the real window size once
        // the window is built. Files written before O7 carry no
        // saved viewport and load exactly as today (fail-open:
        // absent or non-positive keys fall back to the live
        // viewport) — the trunk's `PcDockedSessionWindow.
        // loadLayoutState` (PcDockedWindow.kt, pc `c257520`).
        let loadViewport: MacViewport = {
            if let w = map["layout.viewportWidthDp"].flatMap({ Int($0) }),
               let h = map["layout.viewportHeightDp"].flatMap({ Int($0) }),
               w > 0, h > 0 {
                return MacViewport(widthPx: w, heightPx: h)
            }
            return viewport
        }()
        if version > 1 { return defaultState(packKey: packKey, viewport: loadViewport) }
        let paletteKey = resolvedPaletteKey(map["layout.paletteKey"], currentPaletteKey: currentPaletteKey)
        let zen = strictBool(map["layout.zen"]) ?? false
        let geo = geometryFor(packKey)
        var panels: [String: MacPanelState] = [:]
        for panelDef in registry {
            let prefix = "layout.pack.\(packKey).panel.\(panelDef.id)"
            let `default` = defaultPanelState(panelDef, geometry: geo, viewport: loadViewport)
            if panelDef.id == "world_3d" {
                panels[panelDef.id] = `default`
                continue
            }
            let open = strictBool(map["\(prefix).open"]) ?? `default`.open
            let slotRaw = map["\(prefix).slot"]
            let slot = slotRaw.flatMap { MacDockSlot(rawValue: $0) } ?? panelDef.defaultSlot
            let slotOk = panelDef.allowedSlots.contains(slot) ? slot : panelDef.defaultSlot
            let width = min(max(map["\(prefix).widthDp"].flatMap { Int($0) } ?? `default`.widthDp,
                              0),
                          max(loadViewport.width, 1))
            let height = min(max(map["\(prefix).heightDp"].flatMap { Int($0) } ?? `default`.heightDp,
                               0),
                           max(loadViewport.height, 1))
            let stackIndex = max(map["\(prefix).stackIndex"].flatMap { Int($0) } ?? 0, 0)
            let minimised = strictBool(map["\(prefix).minimised"]) ?? false
            let floatRect: MacRect? = {
                // A closed panel carries no float rect (O1 V-O1-6
                // canonical closed representation, O2 V-O2-9): without
                // the open gate, a closed panel whose def floats
                // would load a centred rect the default state does
                // not have, breaking the persistence round-trip.
                if open && slotOk == .floating {
                    if let fx = map["\(prefix).floatXdp"].flatMap({ Int($0) }),
                       let fy = map["\(prefix).floatYdp"].flatMap({ Int($0) }),
                       let fw = map["\(prefix).floatWidthDp"].flatMap({ Int($0) }),
                       let fh = map["\(prefix).floatHeightDp"].flatMap({ Int($0) }) {
                        return clampFloatRect(
                            MacRect(xDp: fx, yDp: fy, widthDp: fw, heightDp: fh),
                            viewport: loadViewport)
                    }
                    return centredFloatRect(
                        widthDp: geo.floatingDefaultWidthDp,
                        heightDp: geo.floatingDefaultHeightDp,
                        viewport: loadViewport)
                }
                return nil
            }()
            let prevSlot = map["\(prefix).prevSlot"].flatMap { MacDockSlot(rawValue: $0) }
            let prevFloat: MacRect? = {
                if let fx = map["\(prefix).prevFloatXdp"].flatMap({ Int($0) }),
                   let fy = map["\(prefix).prevFloatYdp"].flatMap({ Int($0) }),
                   let fw = map["\(prefix).prevFloatWidthDp"].flatMap({ Int($0) }),
                   let fh = map["\(prefix).prevFloatHeightDp"].flatMap({ Int($0) }) {
                    return MacRect(xDp: fx, yDp: fy, widthDp: fw, heightDp: fh)
                }
                return nil
            }()
            panels[panelDef.id] = MacPanelState(
                open: open, slot: open ? slotOk : .hidden,
                widthDp: width, heightDp: height, floatRectDp: floatRect,
                stackIndex: stackIndex, minimised: minimised,
                prevSlot: open ? nil : prevSlot,
                prevFloatRectDp: open ? nil : prevFloat
            )
        }
        let state = MacLayoutState(
            packKey: packKey, paletteKey: paletteKey, zen: zen,
            panels: panels, viewport: loadViewport
        )
        return applyNarrowRule(state)
    }

    /// Strict boolean: only "true" / "false" parse (the Kotlin
    /// `toBooleanStrictOrNull` equivalent — "maybe" is not a bool).
    private static func strictBool(_ raw: String?) -> Bool? {
        guard let raw = raw else { return nil }
        if raw == "true" { return true }
        if raw == "false" { return false }
        return nil
    }
}
