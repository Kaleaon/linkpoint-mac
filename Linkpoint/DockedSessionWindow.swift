import AppKit
import Foundation
import Observation
import SwiftUI

// MARK: - O2 docked session window (mirror cycle 125)
//
// SwiftUI adapter over the cycle-122 O1 piece (`MacLayoutModel` in
// `Linkpoint/LayoutModel.swift`), translating the Windows bridge
// `PcDockedSessionWindow`
// (`app/src/main/kotlin/app/linkpoint/pc/layout/swing/PcDockedWindow.kt`
// at linkpoint-pc remote main `ee11e998`, local `eb41fed`; blob
// `ffe637a5593286d0fe23cb833443954f3f8ff530`, verified against the
// API) + its SelfTest vectors `runO2DockedWindowChecks` (V-O2-1..
// V-O2-12) in `SelfTest.kt` at the same commit (blob
// `cf102ba2abb7481ad9d2ad9507537da49344fdc9`). The O2 model change —
// the float-rect open gate in `PcLayoutModel.fromProperties` (blob
// `bd5a5260632a29d5bdab96aefa2c4a0edf2f597e`) — lands in
// `LayoutModel.swift` this cycle (V-O2-9). The flag
// (`AppConfig.dockedLayoutEnabled`, key `layout.docked.enabled`,
// blob `324331ed2a158e1fa99e68ae35937537bf4ffec5`) lands in
// `MacAppearanceSettings.dockedLayoutEnabled` (see `MacTheme.swift`).
// Refs snapshotted in the Apple goal
// `hidden_files/c125-macos/`. Parity spec:
// `docs/O2-DOCKED-SESSION-WINDOW-MACOS.md` (decisions D125-O2-1..
// D125-O2-16, vectors V-O2-1..V-O2-12 mapped, findings, open
// items).
//
// The adapter never constructs panels: the session host (see
// `SessionView.dockedPanelContent`) hands it a provider
// (`id -> AnyView?`) plus the panel ids it serves, and the adapter
// only decides CONTAINERS — which panel lives in which dock, which
// floats in its own window, which sits in the MORE · LEGACY strip —
// and re-renders from the model state as it changes (D-O2-11).
//
// macOS TRANSLATION (DIFFERENT PARAMETERS RULE — this is a
// translation to macOS parameters, never a copy of the Swing
// adapter and never a copy of the iOS piece):
// - Floating panels are separate resizable desktop windows
//   (`WindowGroup(id: "docked-floating", for: String.self)` in
//   `LinkpointApp`), one window per panel id — never dialogs
//   inside the session window, never a JDialog analogue. Each
//   window's frame comes from the model's float rect through the
//   AppKit applier (`MacFloatingWindowFrameView`, O-O2-2 landed
//   mirror cycle 126): model rect, else the model's panel rect,
//   else the trunk fallback (100, 100, 480, 360) — the
//   `openFloating` chain in `PcDockedWindow.kt` (D126-O2-1/2).
//   The applier only moves a window when the model rect moved,
//   so a user drag/resize is never fought (D126-O2-3).
// - Side docks are SwiftUI `VStack`s (the Windows adapter's
//   `BoxLayout` stack, translated) — no draggable dividers: a
//   divider would fight the model's equal-split math, exactly as
//   on Windows (G-O2-6 invoked at implementation time). If Joe
//   wants draggable dividers, the model gains divider state
//   first; the adapter follows the model.
// - The legacy strip is a SwiftUI `TabView` ("MORE · LEGACY") in
//   the RIGHT stack, fixed 240-point band, with the RIGHT panels
//   scaled into what is left — the Windows `JTabbedPane` +
//   `STRIP_HEIGHT_DP` 240, translated.
// - The Chat panel's LOCAL / IM / GROUP switcher is a segmented
//   `Picker` in the chat bar header (G-O2-7 implementation
//   choice); GROUP is the chip + GROUPS raise button (the one
//   groups list lives in the Groups panel).
// - The minimap corner is a view of the Map panel, not a second
//   Map: while the Map panel is open the corner stays empty.
// - Zen hides every dock, floating window and the minimap corner;
//   the system menu bar stays (D122-O1-4) and the Zen button
//   itself stays (48-point hit target, top-right, Ctrl+Cmd+Z).
// - Swift has no exceptions across the view-builder boundary, so
//   unavailability is `nil` from the provider — never a throw —
//   and the adapter shows the honest placeholder in the slot
//   (D-O2-9). The provider returns view VALUES, so there is no
//   expensive construction to cache the way Kotlin caches
//   components; the V-O2-10 drill becomes "nil yields the
//   placeholder, the window still opens".
// - The flag is read once, at session-window build time
//   (`SessionView` captures it in `dockedLayoutAtBuild` on first
//   appear); toggling takes effect at the next login, never
//   mid-session (D-O2-1/D-O2-2).
//
// Apple proof pending: no Xcode compile on this VM. Verified by
// the Part AN vectors (Python mirrors of the V-O2 goldens + the
// floating-window state machine + Swift surface pins + balance +
// pbxproj pins) and the local OpenSim leg.
//
// TODO(first-Xcode-build): confirm the `dismissWindow(id:value:)`
// overload + the `WindowGroup(id:for:)` value form against the
// deployment target (two-parameter `onChange` + `dismissWindow`
// need macOS 14); confirm the `TabView` string-selection binding
// renders tabs in the 240-point strip; confirm the module name /
// export shapes on first build.
//
// Cycle 126 (O-O2-2/3/4): the floating frame now comes from the
// model's float rect via `MacFloatingWindowFrameView` (D126-O2-1..
// D126-O2-4); pack switches re-geometry the docked root live
// through `MacDockedSessionStore.applyPack`, wired from the
// Settings Appearance pane's onChange (D126-O2-5); the dock width
// follows the pack variant (D126-O2-6) and the local-chat view
// (`DockedLocalChatView.swift`, D126-O2-7..D126-O2-11) sits in the
// bottom chat dock as the Chat panel's LOCAL mode.
//
// Cycle 131 (O5): `switchPack` (D-O5-3 per-pack memory over the
// existing docked-window model — the O5 piece is the switch entry
// point + quick-switcher + per-pack persistence, not the
// re-geometry, which cycle 126 already landed) + the header
// quick-switcher Picker beside ZEN + the merge-save /
// `fromPropertiesForPack` named-pack loader in the properties
// layer (the trunk's C-O5-7 fix) + `chromePlacementFor` (the §4.2
// navChrome table as data). The Settings Appearance pane's onChange
// now calls `switchPack` (load-or-default) instead of `applyPack`
// (re-geometry of the current state) — D131-O5-4.
//
// Cycle 145 (O4 pass 2): the PANELS launcher + the pass-2
// migrations (D145-1..D145-6, parity spec
// `docs/O4-PANELS-LAUNCHER-MACOS.md`): `migratedPanelIds` gains
// the 14 pass-2 panels, so the legacy strip holds only
// `asset_upload`; the launcher is a header-row Menu + a menu-bar
// Panels menu in `LinkpointApp` (both built live from
// `panelLauncherEntries()`); a closed migrated panel's home is
// the launcher (`MacDockedPanelHome.launcher`, D145-3);
// `mute_list` defaults to FLOATING in `LayoutModel.swift` (D145-5,
// the pc's `PcLayoutModel.kt:184` change); the provider is
// consulted once per id per provider (D145-6, the pc
// guarded-builder once-only rule). No new file, no pbxproj change.

// MARK: - Panel content provider

/// One panel's content, or nil when the shell has no embeddable
/// content for it yet — nil yields the honest placeholder in its
/// slot, never a trap (D-O2-9).
public typealias MacDockedPanelContent = (String) -> AnyView?

/// The Chat panel's modes (spec §2): LOCAL is the local-chat
/// content, IM is the Messages content, GROUP is the chip + GROUPS
/// raise button.
public enum MacDockedChatMode: String, CaseIterable {
    case local
    case im
    case group
}

/// Where one of the 25 O2 tab slots lives right now (V-O2-4).
/// `.launcher` (O4 pass 2, mirror cycle 145): a closed migrated
/// panel whose home is the PANELS launcher — it raises on click
/// there (the pc's "a closed migrated panel's home is the PANELS
/// launcher", `PcDockedWindow.kt` slice 7).
public enum MacDockedPanelHome: String, Equatable {
    case base
    case chatMode
    case floating
    case corner
    case docked
    case strip
    case launcher
    case nowhere
}

// MARK: - Properties persistence (O1 §7 schema)

/// The layout state's `.properties` file, next to the appearance
/// file's convention: per-account, under Application Support.
/// The key schema is byte-identical to the Windows schema, so a
/// layout saved on one desktop shell loads on the other
/// (D122-O1-5). The writer emits sorted `key=value` lines and no
/// escapes; the reader is fail-open — garbage lines load defaults,
/// and only a malformed `\u` escape fails the whole file (the Java
/// `Properties.load` behaviour the V-O2-9 corrupt case pins).
public enum MacDockedLayoutProperties {

    public static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("Layout")
            .appendingPathComponent(MacAppearanceStore.sanitizedAccount(account))
    }

    public static func fileURL(for account: String) -> URL {
        directory(for: account).appendingPathComponent("layout.properties")
    }

    /// Load the persisted layout state, or the pack default when
    /// no file (or a corrupt one) exists — fail-open, O1 D-O1-9.
    /// The viewport comes from the shell (the live window size) —
    /// O7-a slice 1 (mirror cycle 138, D-O7-8) records the saved
    /// viewport in the file (`layout.viewportWidthDp` /
    /// `layout.viewportHeightDp`) and loads against it when both
    /// keys are present and positive, so a wide-monitor layout is
    /// never crushed by a small live viewport; files without the
    /// keys load against the live viewport exactly as before.
    /// The default pack is the store's `defaultPackKey` (D126-O2-5):
    /// the appearance layoutKey, not a hardcoded polished — the
    /// trunk constructs its docked window once from
    /// `AppConfig.load().layoutKey` (Main.kt:2940).
    public static func load(
        viewport: MacViewport, file: URL?,
        defaultPackKey: String = MacAppearanceSettings.defaultLayoutKey
    ) -> MacLayoutState {
        guard let file = file,
              let text = try? String(contentsOf: file, encoding: .utf8),
              let map = parse(text) else {
            return MacLayoutModel.defaultState(
                packKey: defaultPackKey, viewport: viewport)
        }
        return MacLayoutModel.fromProperties(map, viewport: viewport)
    }

    /// Load the persisted layout state FOR THE NAMED PACK, or that
    /// pack's defaults when no file (or a corrupt one) exists —
    /// fail-open, O1 D-O1-9. O5: this loads the named pack's
    /// namespaced keys (see `MacLayoutModel.fromPropertiesForPack`);
    /// the pre-O5 `load` reads the file's top-level packKey instead,
    /// so a switch into lcars loaded polished's stored panels.
    public static func loadForPack(
        _ packKey: String, viewport: MacViewport, file: URL?,
        currentPaletteKey: String = "ink"
    ) -> MacLayoutState {
        guard let file = file,
              let text = try? String(contentsOf: file, encoding: .utf8),
              let map = parse(text) else {
            return MacLayoutModel.defaultState(
                packKey: packKey, viewport: viewport)
        }
        return MacLayoutModel.fromPropertiesForPack(
            map, packKey: packKey, viewport: viewport,
            currentPaletteKey: currentPaletteKey)
    }

    /// Persist the layout state (per-pack namespaced keys, O1 §7).
    /// O5: MERGE, never overwrite — the file holds one namespaced
    /// state per pack, and a plain overwrite would destroy every
    /// other pack's stored state on the first switch (D-O5-3 needs
    /// per-pack memory). This pack's stale keys are dropped first
    /// (a panel that stopped floating leaves floatXdp behind
    /// otherwise); every other pack's keys survive untouched. The
    /// top-level layout.packKey/paletteKey/zen are the last-saved
    /// session values, as before. A file that fails to parse starts
    /// from an empty map (fail-open, O1 D-O1-9) rather than keeping
    /// corrupt keys.
    @discardableResult
    public static func save(_ state: MacLayoutState, file: URL?) -> Bool {
        guard let file = file else { return false }
        var merged: [String: String] = [:]
        if let text = try? String(contentsOf: file, encoding: .utf8),
           let existing = parse(text) {
            merged = existing
        }
        let prefix = "layout.pack.\(state.packKey)."
        for key in merged.keys where key.hasPrefix(prefix) {
            merged.removeValue(forKey: key)
        }
        for (key, value) in MacLayoutModel.toProperties(state) {
            merged[key] = value
        }
        let text = render(merged)
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            // O7-a slice 1 (mirror cycle 138, D-O7-9): the write is
            // already atomic — Foundation's `atomically: true` writes
            // a temp file beside the target and renames it over the
            // target, so a crash mid-write can never truncate the
            // only copy of all packs' state (the trunk's
            // `AtomicFiles.write`, PcDockedWindow.kt, pc `c257520`).
            // What the trunk adds and this mirror now matches is the
            // failure half: log via MacLog and return false instead
            // of failing in silence.
            try text.write(to: file, atomically: true, encoding: .utf8)
            return true
        } catch {
            MacLog.e("layout", "layout save failed: \(file.path)", error: error)
            return false
        }
    }

    /// Parse `key=value` lines into a map, or nil when the text
    /// carries a malformed `\u` escape. A line with no separator
    /// is a key with an empty value (the Java `Properties.load`
    /// rule — the V-O2-9 garbage line is harmless); `#`/`!` lines
    /// are comments.
    public static func parse(_ text: String) -> [String: String]? {
        if hasMalformedUnicodeEscape(text) { return nil }
        var out: [String: String] = [:]
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix("!") { continue }
            if let eq = line.firstIndex(of: "=") {
                let key = String(line[..<eq]).trimmingCharacters(in: .whitespaces)
                let value = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
                if !key.isEmpty { out[key] = value }
            } else if let colon = line.firstIndex(of: ":") {
                let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
                let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                if !key.isEmpty { out[key] = value }
            } else {
                out[line] = ""
            }
        }
        return out
    }

    /// Render a map as sorted `key=value` lines. Values in the O1
    /// schema contain no `=`, newline or backslash, so no escaping
    /// is ever emitted.
    public static func render(_ map: [String: String]) -> String {
        map.keys.sorted().map { "\($0)=\(map[$0] ?? "")" }.joined(separator: "\n") + "\n"
    }

    /// True when any `\u` is not followed by exactly four hex
    /// digits — the one malformed input that fails the whole file.
    static func hasMalformedUnicodeEscape(_ text: String) -> Bool {
        var idx = text.startIndex
        while idx < text.endIndex {
            if text[idx] == "\\" {
                let next = text.index(after: idx)
                if next < text.endIndex && text[next] == "u" {
                    var j = text.index(after: next)
                    var count = 0
                    while j < text.endIndex && count < 4 && text[j].isHexDigit {
                        count += 1
                        j = text.index(after: j)
                    }
                    if count != 4 { return true }
                    idx = j
                    continue
                }
            }
            idx = text.index(after: idx)
        }
        return false
    }
}

// MARK: - The docked session window store

/// The O2 docked session window (spec §2/§4).
///
/// Owns one `MacLayoutState` + the floating-window sets + the chat
/// mode, and renders the model state into containers. The session
/// frame, header, status line and the scaffold's diagnostics stay
/// the session host's — the store never touches frame chrome
/// (D-O2-7). The model is the only source of dock truth (D-O2-11):
/// every gesture is a model transition, persisted on every change,
/// and the floating windows follow the model through
/// `syncFloatingWindows` (the `syncDialogVisibility` mirror).
///
/// Floating windows, macOS shape (D125-O2-10): `floatingIds` is the
/// set of live windows (it drives the `WindowGroup(id:
/// "docked-floating", for: String.self)` scene); `knownFloatingIds`
/// is the handle map — every panel that has ever had a window, kept
/// hidden-but-alive after close so reopening re-shows the SAME
/// window value at its saved rect. Closing hides the window and
/// moves the panel to HIDDEN — it never disposes the panel. The
/// map is cleared only by `disposeFloatingWindows` at frame close.
/// `storeDismissedIds` marks windows the store dismissed (Zen,
/// dispose, dock) so their `onDisappear` knows the close was not
/// the user's — a user close (red button) is the only disappear
/// that moves the panel to HIDDEN. Each window's frame comes from
/// the model's float rect through `MacFloatingWindowFrameView`
/// (cycle 126, D126-O2-1..D126-O2-4); `floatingFrameRevision`
/// bumps when a transition moves a known floating rect, so a pack
/// switch re-frames the live windows from their re-clamped rects.
@MainActor
@Observable
public final class MacDockedSessionStore { // c628 batch 11

    /// The session window's first-run size (Windows `Main.kt`
    /// `preferredSize` 880x560, spec §4) — the store's viewport
    /// until the root view reports the live window size.
    public static let defaultViewport = MacViewport(widthPx: 880, heightPx: 560)

    /// The legacy strip's fixed band in the RIGHT stack (an O2
    /// adapter choice — the model holds no strip rect; the panels
    /// stay visible and nothing clips, at the cost of the model's
    /// equal-split heights shrinking while the strip is present).
    public static let legacyStripHeightPt = 240

    /// The header-strip height the model reserves (48 points, O1).
    public static let headerStripPt: Int = MacLayoutModel.headerStripDp

    /// Panels migrated in O2 (spec §3): chat (BOTTOM, with IM
    /// mode), friends (LEFT), radar (RIGHT, Nearby is its alias
    /// view), map (RIGHT/corner), world_3d (BASE),
    /// offers/settings/camera/voice (FLOATING).
    ///
    /// O4 pass 2 (mirror cycle 145, the pc's
    /// `migratedPanelIds()` in `PcDockedWindow.kt` slice 7 — one
    /// source for the legacy strip + the launcher): profile,
    /// groups, transactions, search, inventory, mute_list,
    /// area_search, blacklist, animation_override, poser,
    /// photo_tools, material_editor, automation, text_mode.
    /// `asset_upload` is NOT migrated — it stays in the strip.
    public static let migratedPanelIds: Set<String> = [
        "world_3d", "chat", "chat.im", "friends", "radar", "map",
        "offers", "settings", "camera", "voice",
        "profile", "groups", "transactions", "search", "inventory",
        "mute_list", "area_search", "blacklist", "animation_override",
        "poser", "photo_tools", "material_editor", "automation",
        "text_mode",
        // Mirror cycle 662: Sound registry panel
        // (MacSoundPanel662), provider-served.
        "sound",
    ]

    /// The 25 O2 tab slots (Windows `Main.kt`'s 25 `addTab` ids,
    /// in build order) — the V-O2-4 home check runs over exactly
    /// these. "chat.im" is the IM-mode content of the Chat panel
    /// (the Messages tab); "asset_upload" is the bridge extra
    /// added after O1, with no registry entry.
    public static let o2TabIds: [String] = [
        "world_3d", "chat", "chat.im", "friends", "radar", "map",
        "offers", "groups", "transactions", "mute_list", "inventory",
        "search", "profile", "area_search", "blacklist",
        "animation_override", "poser", "photo_tools", "material_editor",
        "asset_upload", "settings", "automation", "text_mode", "camera",
        "voice",
    ]

    public private(set) var state: MacLayoutState
    /// Live floating windows, one per panel id. Drives the
    /// `docked-floating` WindowGroup scene.
    public private(set) var floatingIds: Set<String> = []
    public private(set) var chatMode: MacDockedChatMode = .local
    /// c661 host wiring: retained collapsed-pane
    /// state (c660 policy). The header chip and the
    /// Window-menu item present it; activation
    /// raises the exact panel exactly once.
    public private(set) var reopenState660 =
        MacDockedPaneReopen660.State660()
    public private(set) var reopenFocusRequest661 =
        MacDockedPaneReopenHost661.FocusRequest661()
    public var reopenPresentation660:
        MacDockedPaneReopen660.Presentation660 {
        MacDockedPaneReopen660.present(reopenState660.facts)
    }
    /// The strip tab the TabView shows (the `legacyStripTabIndex`
    /// call site, folded into the store — D125-O2-15).
    public var selectedLegacyPanelId: String?

    public private(set) var account: String?

    /// The pack a fresh layout defaults to when no layout file
    /// exists (D126-O2-5): the appearance layoutKey, set by the
    /// app on login before `setAccount` loads. A persisted layout
    /// file's own packKey always wins over this default.
    public private(set) var defaultPackKey: String = MacAppearanceSettings.defaultLayoutKey

    /// The floating-frame revision (D126-O2-4): bumped whenever a
    /// transition moves a known floating panel's rect, so the
    /// floating windows re-resolve their AppKit frames from the
    /// new model rects (pack switch re-clamps them).
    public private(set) var floatingFrameRevision: Int = 0

    /// The handle map (D-O2-10): every panel that has ever had a
    /// floating window. A closed window stays in this map (hidden,
    /// undisposed) so reopening re-shows the SAME window value.
    @ObservationIgnored private var knownFloatingIds: Set<String> = []
    /// Windows the store dismissed (Zen, dispose, dock) — their
    /// `onDisappear` consumes the mark and does nothing, so only a
    /// user close moves the panel to HIDDEN.
    @ObservationIgnored private var storeDismissedIds: Set<String> = []

    /// The session host's panel-content provider (set by the docked
    /// root view on appear — the floating WindowGroup reads it from
    /// here). Nil for a panel with no embeddable content yet.
    /// Replacing the provider clears the placeholder cache below
    /// (D145-6): a new provider may serve ids the old one could
    /// not, so cached nil answers must not survive the swap.
    @ObservationIgnored public var panelContent: MacDockedPanelContent = { _ in nil } {
        didSet { placeholderIds.removeAll() }
    }

    /// Panel ids whose provider already answered nil (O4 pass 2,
    /// D145-6 — the pc guarded-builder once-only rule, translated):
    /// the provider is consulted once per id per provider, and a
    /// nil answer is cached as the honest placeholder, so a later
    /// render never re-invokes a provider that already answered
    /// nil. Safe because the host provider is a pure switch on id
    /// (`SessionView.dockedPanelContent` — chat / map / teleport-
    /// when-logged-in, nil for everything else): a nil answer can
    /// only turn into content across a session change, and a
    /// session change re-assigns the provider (the root view's
    /// `onAppear`), which clears this cache. The provider returns
    /// view VALUES, never throws and logs nothing (D-O2-9), so
    /// there is no throwing builder to re-run and no re-log —
    /// the cache pins the once-only half, the placeholder pins
    /// the guarded half.
    @ObservationIgnored private var placeholderIds: Set<String> = []
    /// The ids the provider serves (the V-O2-4 home check + the
    /// strip's non-registry arm read this, not the registry alone).
    // c662: "sound" is provider-served but was
    // never an O2 tab; union it so the launcher
    // offers it (registry order, after offers).
    public var panelIds: Set<String> =
        Set(o2TabIds).union(["sound"])

    public init(account: String? = nil, viewport: MacViewport = defaultViewport) {
        self.account = account
        if let account = account {
            self.state = MacDockedLayoutProperties.load(
                viewport: viewport,
                file: MacDockedLayoutProperties.fileURL(for: account),
                defaultPackKey: defaultPackKey)
        } else {
            self.state = MacLayoutModel.defaultState(
                packKey: defaultPackKey, viewport: viewport)
        }
        self.selectedLegacyPanelId = legacyStripIds.first
    }

    /// Point the store at the appearance layout pack (D126-O2-5):
    /// the default pack for a fresh layout. Called by the app on
    /// login, before `setAccount` loads — the app already points
    /// the appearance store at the new account by then, so its
    /// layoutKey is the new account's. Never re-geometries a live
    /// layout on its own; a live pack switch goes through
    /// `applyPack`.
    public func setDefaultPackKey(_ key: String) {
        if defaultPackKey != key { defaultPackKey = key }
    }

    /// Point the store at another account (called when the login
    /// changes): the old account's floating windows die with its
    /// session, and that account's layout file loads (or the
    /// defaults when it has none). A nil account clears back to
    /// the defaults — another account's layout never leaks in.
    public func setAccount(_ account: String?) {
        disposeFloatingWindows()
        if self.account != account { self.account = account }
        let viewport = state.viewport
        if let account = account {
            state = MacDockedLayoutProperties.load(
                viewport: viewport,
                file: MacDockedLayoutProperties.fileURL(for: account),
                defaultPackKey: defaultPackKey)
        } else {
            state = MacLayoutModel.defaultState(
                packKey: defaultPackKey, viewport: viewport)
        }
        if chatMode != .local { chatMode = .local }
        let firstStrip = legacyStripIds.first
        if selectedLegacyPanelId != firstStrip {
            selectedLegacyPanelId = firstStrip
        }
    }

    // ---- Panel construction (lazy + guarded, D-O2-9) ----

    /// The content for a panel id, or the honest placeholder when
    /// the provider has none — the window still opens. A nil
    /// answer is cached per provider (D145-6): the provider is
    /// consulted once per id, never re-invoked for an id it
    /// already answered nil on.
    public func panelView(_ id: String) -> AnyView {
        let title = id == "chat.im" ? "Messages" : (MacLayoutModel.def(id)?.title ?? id)
        if placeholderIds.contains(id) {
            return AnyView(MacDockedPanelPlaceholderView(title: title))
        }
        if let content = panelContent(id) {
            return content
        }
        placeholderIds.insert(id)
        return AnyView(MacDockedPanelPlaceholderView(title: title))
    }

    // ---- Rendering (D-O2-11: the model is the only source of truth) ----

    /// The MORE · LEGACY strip ids (D-O2-4, O4 pass 2): every
    /// registry panel not migrated in O2 or O4 that the provider
    /// serves, in registry order, plus provider ids with no
    /// registry entry (bridge extras added after O1) in O2 tab
    /// order. After pass 2 the strip holds only `asset_upload`
    /// (the pc's slice-7 pin: migrated panels leave the strip,
    /// asset_upload stays). Panels that were never tabs (Notices,
    /// Teleport, Objects, Parcel, Cache, Diagnostics) are NOT
    /// here — the provider does not serve them, so the strip
    /// never hosts them (G-O2-1).
    public var legacyStripIds: [String] {
        var ids = MacLayoutModel.registry
            .filter { !Self.migratedPanelIds.contains($0.id) && panelIds.contains($0.id) }
            .map { $0.id }
        for id in Self.o2TabIds where MacLayoutModel.def(id) == nil
            && panelIds.contains(id) && !ids.contains(id)
            && !Self.migratedPanelIds.contains(id) {
            ids.append(id)
        }
        return ids
    }

    /// The legacy strip's tab index for `id`, or -1 when the panel
    /// is not in the strip (the raise path selects it there).
    public func legacyStripIndex(_ id: String) -> Int {
        legacyStripIds.firstIndex(of: id) ?? -1
    }

    /// Where one of the 25 O2 tab slots lives right now (V-O2-4):
    /// exactly one home per slot, or NOWHERE. STRIP is checked
    /// before the floating-default arm, so the one unmigrated
    /// panel the provider serves (asset_upload) maps to the strip,
    /// where the adapter hosts it today; a closed panel whose def
    /// floats and which is NOT in the strip is a migrated floating
    /// panel (offers/settings/camera/voice) — its home is the window
    /// it opens on raise. The live slot reads HIDDEN for every closed
    /// panel (O1 V-O1-6), so the FLOATING arm above cannot see it.
    /// O4 pass 2 (D145-3): a closed migrated panel whose default
    /// slot is NOT floating and which is NOT in the strip has its
    /// home in the PANELS launcher (it raises on click there) —
    /// this arm sits after the strip check, so a migrated panel
    /// still tabbed (none after pass 2) would keep the strip,
    /// and before the floating-default arm, so a migrated panel
    /// whose def floats keeps its floating home (offers /
    /// settings / camera / voice / profile / transactions /
    /// search / mute_list / the bridge extras).
    public func homeFor(_ id: String) -> MacDockedPanelHome {
        if id == "world_3d" { return .base }
        if id == "chat.im" { return .chatMode }
        if state.panels[id]?.slot == .floating { return .floating }
        if id == "map" && state.panels[id]?.open == false { return .corner }
        if state.panels[id]?.open == true { return .docked }
        if legacyStripIndex(id) >= 0 { return .strip }
        if Self.migratedPanelIds.contains(id)
            && MacLayoutModel.def(id)?.defaultSlot != .floating {
            return .launcher
        }
        if MacLayoutModel.def(id)?.defaultSlot == .floating { return .floating }
        return .nowhere
    }

    /// How many floating windows are known (live + hidden handles
    /// — the `floatingCount` test seam: exactly one handle per
    /// floating panel).
    public func floatingCount() -> Int {
        knownFloatingIds.count
    }

    /// True when `id` has a live floating window right now.
    public func isFloatingOpen(_ id: String) -> Bool {
        floatingIds.contains(id)
    }

    // ---- Gestures (D-O2-11: every gesture is a model transition) ----

    private func transition(_ next: MacLayoutState) {
        if next == state { return }
        noteFloatRectChange(from: state, to: next)
        state = next
        reopenState660.setZen(next.zen)
        if MacDockedPaneReopenHost661.retentionIsStale(
            reopenState660,
            panelOpen: { next.panels[$0]?.open == true }) {
            reopenState660.facts.collapsedPane = nil
        }
        syncFloatingWindows()
        saveLayoutState()
    }

    /// Bump the floating-frame revision when a state change moved
    /// any known floating panel's rect (D126-O2-4): the floating
    /// windows re-resolve their AppKit frames from the new model
    /// rects. Pack switch re-clamps them; a user drag/resize never
    /// reaches the model, so it never bumps here.
    private func noteFloatRectChange(from old: MacLayoutState, to next: MacLayoutState) {
        for id in knownFloatingIds {
            if old.panels[id]?.floatRectDp != next.panels[id]?.floatRectDp {
                floatingFrameRevision += 1
                return
            }
        }
    }

    /// Floating-window visibility follows the model: a floating
    /// window is live exactly when its panel is open, floating,
    /// and Zen is off. Docked/closed/hidden panels never show a
    /// window. Known handles are re-shown here too — reopening a
    /// closed floating panel re-shows its SAME window (V-O2-7).
    private func syncFloatingWindows() {
        for id in knownFloatingIds {
            let panel = state.panels[id]
            let visible = !state.zen && panel?.open == true && panel?.slot == .floating
            if visible {
                if !floatingIds.contains(id) {
                    floatingIds.insert(id)
                }
            } else if floatingIds.contains(id) {
                storeDismissedIds.insert(id)
                floatingIds.remove(id)
            }
        }
    }

    /// Open a panel (restores its previous slot — O1 V-O1-3).
    public func openPanel(_ id: String) {
        transition(MacLayoutModel.openPanel(state, id: id))
    }

    /// Close a panel (moves it to HIDDEN, keeps placement — O1
    /// V-O1-3). A floating panel closes through its window (hide,
    /// keep the handle for reopening); a docked panel closes in
    /// the model.
    public func closePanel(_ id: String) {
        // c669: user close cue (launcher / Window
        // menu / keyboard funnel here); the
        // dispatcher coalesces duplicate surfaces
        // and stays silent when not key/active.
        MacUiCueCallSitePlayer669.shared
            .panelClosed(panelId: id, trigger: .menu)
        // c661: an open docked panel closing is a
        // collapsed pane — retain it for the reopen
        // chip before the model moves it to HIDDEN.
        if let panel = state.panels[id],
           let pane = MacDockedPaneReopenHost661
               .retainedPane(panelId: id,
                             open: panel.open,
                             slot: panel.slot) {
            reopenState660.collapse(pane)
        }
        if knownFloatingIds.contains(id) {
            closeFloating(id)
        } else {
            transition(MacLayoutModel.closePanel(state, id: id))
        }
    }

    /// c661: the docked root reports its presence;
    /// docked + handler facts follow the live host,
    /// the retained pane survives host loss (c660).
    public func noteReopenHost661(
        docked: Bool, handler: Bool
    ) {
        reopenState660.setDocked(docked)
        reopenState660.setHandler(handler)
        reopenState660.setZen(state.zen)
    }

    /// c661: chip / Window-menu activation. Hidden
    /// verdicts consume nothing; a Shown activation
    /// raises the exact panel once and requests
    /// keyboard focus into it.
    @discardableResult
    public func activateReopen660() -> Bool {
        guard let pane = reopenState660.activate(),
              let id = MacDockedPaneReopenHost661
                  .panelId(for: pane)
        else { return false }
        raisePanel(id)
        reopenFocusRequest661 =
            MacDockedPaneReopenHost661.nextFocusRequest(
                after: reopenFocusRequest661, panelId: id)
        return true
    }

    /// Float a panel at a rect (clamped to the viewport — O1 V-O1-13).
    public func floatPanel(_ id: String, rect: MacRect) {
        transition(MacLayoutModel.floatPanel(state, id: id, rect: rect))
        _ = openFloating(id)
    }

    /// Dock a panel into a slot (float rect discarded — O1 V-O1-4).
    /// Docking disposes the floating window (the panel is leaving
    /// the floating world; closing-to-HIDDEN is for closes, not
    /// docks).
    public func dockPanel(_ id: String, slot: MacDockSlot) {
        if knownFloatingIds.contains(id) {
            storeDismissedIds.insert(id)
            if floatingIds.contains(id) { floatingIds.remove(id) }
            knownFloatingIds.remove(id)
        }
        transition(MacLayoutModel.dockPanel(state, id: id, slot: slot))
    }

    /// Zen toggle (O1 §6): Zen never mutates panels, so toggling
    /// twice round-trips to the identical state by construction.
    /// The windows follow through `syncFloatingWindows`: Zen ON
    /// hides them, Zen OFF re-shows the known ones.
    public func toggleZen() {
        // c669: Zen rise/fall cue (c667 policy).
        MacUiCueCallSitePlayer669.shared
            .zenChanged(enteringZen: !state.zen)
        transition(MacLayoutModel.setZen(state, on: !state.zen))
    }

    /// Pack switch (O1 D-O1-8): open panels stay open, floating
    /// rects re-clamp, dock sizes re-derive from the new pack.
    public func applyPack(_ packKey: String) {
        transition(MacLayoutModel.applyPack(state, packKey: packKey))
    }

    /// The nav-chrome placement for a pack (O5 spec §4.2): the
    /// adapter switches on the pack's `navChrome` value, never the
    /// pack key, so a future pack lands in the table by
    /// construction. macOS has no movable toolbar component to
    /// re-home today — the header row is frame chrome (D-O5-8) and
    /// the chat bar is a panel — so this is the placement as data,
    /// pinned by the V-O5-11 vector; the component move waits on a
    /// toolbar component existing (the trunk's C-O5-5).
    public func chromePlacementFor(_ pack: MacLayoutPack) -> MacNavChrome {
        pack.navChrome
    }

    /// The nav-chrome placement for a pack key (unknown keys resolve
    /// to polished, D-O1-10 — the placement follows the resolved pack).
    public func chromePlacementForPackKey(_ key: String) -> MacNavChrome {
        MacLayoutPacks.byKey(MacLayoutModel.resolvedPackKey(key)).navChrome
    }

    /// O5 pack switch (spec §3.1 — the user-facing switcher; the
    /// model half lives here, the theme half lives in the appearance
    /// store, which the host calls after this so geometry lands
    /// before theme — D-O5-10). Steps: resolve (unknown -> polished,
    /// no throw); no-op when already on the pack; load the TARGET
    /// pack's stored state from the layout file (per-pack memory,
    /// D-O5-3) or its defaults on first use (D-O5-4); repair pass via
    /// `MacLayoutModel.applyPack`; transition (persists via the
    /// merge-save, syncs floating-window visibility, re-renders).
    /// Zen and the palette are session-level, not per-pack, so the
    /// current values are carried into the loaded state (D-O5-7,
    /// D-O5-9) — a switch in Zen stays in Zen, and the stored
    /// palette never clobbers the live one. Returns the new state.
    /// The appearance layoutKey persist is the host's step (the
    /// store never touches the appearance store); pass the live
    /// palette through `paletteKey` when the caller knows it (the
    /// Settings pane does), else the state's palette carries.
    @discardableResult
    public func switchPack(
        _ requestedKey: String, paletteKey: String? = nil
    ) -> MacLayoutState {
        let key = MacLayoutModel.resolvedPackKey(requestedKey)
        if key == state.packKey { return state }
        let loaded = MacDockedLayoutProperties.loadForPack(
            key, viewport: state.viewport,
            file: account.map { MacDockedLayoutProperties.fileURL(for: $0) },
            currentPaletteKey: state.paletteKey)
        // Step-4 repair pass (spec §3.1): applyPack is a no-op here by
        // construction — the forced loader already returns the
        // requested pack's state with clamped rects, and the root
        // reads live geometryFor() — but the call pins the sequence,
        // so a future geometry-record change that needs a repair pass
        // has its hook (the trunk's C-O5-8).
        var next = loaded
        next.zen = state.zen
        next.paletteKey = paletteKey ?? state.paletteKey
        next = MacLayoutModel.applyPack(next, packKey: key)
        transition(next)
        return state
    }

    /// The live window size, from the root view's GeometryReader.
    /// Re-runs the narrow rule over the same state; nothing in the
    /// model assumes a single window. Not persisted — the persisted
    /// viewport is whatever the last gesture saved; a resize is
    /// render-only until the next gesture.
    /// Live resize (PC `resizeViewport` V-O2-12, mirror cycle
    /// 137): a non-positive size is ignored — a minimising window
    /// reports 0×0 on some platforms, and that must never become
    /// a viewport. A same-size resize is a no-op, as before.
    public func updateViewport(_ size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let viewport = MacViewport(widthPx: Int(size.width), heightPx: Int(size.height))
        if viewport == state.viewport { return }
        var next = state
        next.viewport = viewport
        next = MacLayoutModel.applyNarrowRule(next)
        if next != state {
            noteFloatRectChange(from: state, to: next)
            state = next
        }
    }

    /// Show a Chat panel mode ("chat", "chat.im", or "chat.group")
    /// — the Messages selection path when the docked window is
    /// live. Opens the Chat panel first when it is closed.
    public func showChatMode(_ mode: MacDockedChatMode) {
        openPanel("chat")
        if chatMode != mode { chatMode = mode }
    }

    // ---- Floating windows (D-O2-10) ----

    /// Open (or re-show) the floating window for `id` at the
    /// model's rect. Closing hides the window and moves the panel
    /// to HIDDEN; reopening re-shows the SAME window value at its
    /// saved rect. Returns false when the panel cannot float or
    /// the model does not have it open and floating.
    @discardableResult
    public func openFloating(_ id: String) -> Bool {
        guard let def = MacLayoutModel.def(id), def.canFloat else { return false }
        guard let panel = state.panels[id], panel.open, panel.slot == .floating else { return false }
        knownFloatingIds.insert(id)
        if !floatingIds.contains(id) { floatingIds.insert(id) }
        return true
    }

    /// Close a floating window to HIDDEN (never disposes the
    /// panel — the handle stays known, hidden, for reopening).
    public func closeFloating(_ id: String) {
        if floatingIds.contains(id) {
            storeDismissedIds.insert(id)
            floatingIds.remove(id)
        }
        transition(MacLayoutModel.closePanel(state, id: id))
    }

    /// A floating window disappeared. A store-dismissed window
    /// (Zen, dispose, dock) consumes its mark and does nothing;
    /// any other disappear is the user closing the window, which
    /// closes the panel to HIDDEN (D-O2-10).
    public func noteFloatingWindowDisappeared(_ id: String) {
        if storeDismissedIds.contains(id) {
            storeDismissedIds.remove(id)
            return
        }
        // c669: red-button / Cmd-W user close;
        // coalesced against the Close button.
        MacUiCueCallSitePlayer669.shared
            .panelClosed(panelId: id, trigger: .mouse)
        closeFloating(id)
    }

    /// Dispose every floating window with the frame (D-O2-8/D-O2-10).
    /// No model change — the frame is dying, not the layout.
    public func disposeFloatingWindows() {
        storeDismissedIds.formUnion(floatingIds)
        if !floatingIds.isEmpty { floatingIds.removeAll() }
        knownFloatingIds.removeAll()
        if selectedLegacyPanelId != nil {
            selectedLegacyPanelId = nil
        }
    }

    /// Raise a panel: floating panels show their window, docked
    /// panels are already visible, legacy-strip panels are
    /// selected in the strip (D125-O2-15).
    public func raisePanel(_ id: String) {
        guard state.panels[id] != nil else { return }
        if state.panels[id]?.open != true {
            openPanel(id)
        }
        // Re-read the state: openPanel() replaced it, so a captured
        // panel state still reads HIDDEN for a freshly opened
        // floating panel — without this, the first raise of a closed
        // floating panel opens it in the model but shows no window
        // (V-O2-11).
        if state.panels[id]?.slot == .floating {
            _ = openFloating(id)
        } else if legacyStripIndex(id) >= 0 {
            if selectedLegacyPanelId != id {
                selectedLegacyPanelId = id
            }
        }
    }

    // ---- The PANELS launcher (O4 pass 2, mirror cycle 145) ----

    /// The panels the PANELS launcher offers (D145-1): every
    /// migrated panel the provider serves, in registry order,
    /// bridge extras last — the pc's `panelLauncherEntries()`
    /// (`PcDockedWindow.kt` slice 7), with `panelIds` in place of
    /// the pc's `panelBuilders` map (the macOS provider is a
    /// closure + an id set, not a builder map). Extras are the
    /// migrated ids with no registry entry (`chat.im` — the IM
    /// mode of the Chat panel), in O2 tab order, so the order is
    /// deterministic. Pure bookkeeping over `panelIds` + the
    /// registry — pinned by the R54 vectors.
    public func panelLauncherEntries() -> [String] {
        let registryOrder = MacLayoutModel.registry
            .map { $0.id }
            .filter { Self.migratedPanelIds.contains($0) }
        let extras = Self.o2TabIds.filter {
            panelIds.contains($0)
                && Self.migratedPanelIds.contains($0)
                && MacLayoutModel.def($0) == nil
        }
        return (registryOrder + extras).filter { panelIds.contains($0) }
    }

    /// Whether the launcher shows `id` as open (D145-2): the
    /// model's open flag, except `chat.im`, which is open when
    /// the Chat panel is open in IM mode.
    public func isLauncherOpen(_ id: String) -> Bool {
        if id == "chat.im" {
            return state.panels["chat"]?.open == true && chatMode == .im
        }
        return state.panels[id]?.open == true
    }

    /// The launcher's label for `id` (D145-2): "Close <title>"
    /// when open, the bare title when closed — the pc's menu
    /// text, verbatim. `chat.im` titles as "Messages".
    public func launcherTitle(for id: String) -> String {
        let title = id == "chat.im" ? "Messages" : (MacLayoutModel.def(id)?.title ?? id)
        return isLauncherOpen(id) ? "Close \(title)" : title
    }

    /// Toggle a launcher panel (D145-2): open panels close,
    /// closed panels raise — the pc's
    /// `togglePanelFromLauncher`, translated. `chat.im` toggles
    /// the Chat panel's IM mode: closing it closes the Chat
    /// panel, opening it shows the IM mode (which opens Chat
    /// first when closed).
    public func togglePanelFromLauncher(_ id: String) {
        if id == "chat.im" {
            if isLauncherOpen(id) {
                closePanel("chat")
            } else {
                // c670: Messages raise is the macOS
                // bell translation — one button-tap
                // (launcher / menu-bar funnel);
                // closing above cues panel-close
                // only, never bell + close stacked.
                MacUiCueCallSitePlayer670.shared
                    .bellPressed()
                showChatMode(.im)
            }
            return
        }
        if isLauncherOpen(id) {
            closePanel(id)
        } else {
            raisePanel(id)
        }
    }

    // ---- Persistence ----

    private func saveLayoutState() {
        guard let account = account else { return }
        _ = MacDockedLayoutProperties.save(
            state, file: MacDockedLayoutProperties.fileURL(for: account))
    }
}

extension Notification.Name {
    /// O7-a slice 1 (mirror cycle 138, D-O7-3): the menu-bar
    /// "Hide / Show HUD" item (View menu, Ctrl+Option+H — the
    /// trunk's Ctrl+Alt+H chord translated to macOS modifier
    /// names) posts this; the session host observes it and calls
    /// the docked store's `toggleZen()`. A notification, not a
    /// shared object, because the menu lives in `LinkpointApp`
    /// while the store lives in the session window — the same
    /// action the in-window ZEN button (Ctrl+Cmd+Z) drives.
    /// The old action name `TOGGLE_ZEN_HUD` survives only as the
    /// gamepad-config parse alias (`MacWorldAction.resolve`).
    static let macHudToggleRequested = Notification.Name("com.linkpoint.mac.hudToggleRequested")
}

// MARK: - The floating window frame (O-O2-2, mirror cycle 126)

/// Which arm of the trunk's `openFloating` rect chain supplied a
/// floating window's frame (D126-O2-1).
public enum MacFloatingFrameSource: String, Equatable {
    /// The panel's stored float rect (`state.panels[id]?.floatRectDp`).
    case modelRect
    /// The model's panel rect for the panel (itself the centred
    /// floating default when no rect is stored).
    case panelRect
    /// The trunk fallback — no model rect and no panel rect.
    case fallback
}

/// The floating window's frame, from the model's float rect
/// (O-O2-2). The resolver is pure (no AppKit) so the vectors can
/// mirror it exactly; `MacFloatingWindowFrameView` is the AppKit
/// half that applies the resolved frame to the live window.
public enum MacFloatingWindowFrame {

    /// The trunk fallback rect (`LpRect(100, 100, 480, 360)` in
    /// `PcDockedWindow.kt` `openFloating`).
    public static let fallbackRect = MacRect(xDp: 100, yDp: 100, widthDp: 480, heightDp: 360)

    /// The frame rect for a floating panel (D126-O2-1): the model's
    /// float rect, else the model's panel rect, else the trunk
    /// fallback — the `openFloating` chain, verbatim. For a floating
    /// panel the panel rect itself falls back to the centred
    /// floating default when no rect is stored, so the trunk
    /// fallback only fires when the panel rect is nil (hidden, Zen,
    /// or the BASE) — exactly as on Windows.
    public static func resolveRect(
        for id: String, in state: MacLayoutState
    ) -> (rect: MacRect, source: MacFloatingFrameSource) {
        if let rect = state.panels[id]?.floatRectDp {
            return (rect, .modelRect)
        }
        if let def = MacLayoutModel.def(id),
           let rect = MacLayoutModel.panelRect(state, def) {
            return (rect, .panelRect)
        }
        return (fallbackRect, .fallback)
    }

    /// Convert a model rect (session-window content coords, top-left
    /// origin) to an AppKit screen rect (bottom-left origin) on the
    /// given screen, clamped into the visible frame (D126-O2-2).
    /// The trunk's `setBoundsDp` takes Swing screen coords
    /// (top-left origin, absolute on the display) — the macOS
    /// translation keeps the absolute placement and flips Y against
    /// the screen frame, because AppKit counts up from the screen
    /// bottom; the flip is against the full screen frame (the
    /// trunk's single-display origin) and the clamp is into the
    /// visible frame, so a window never lands under the menu bar or
    /// the Dock. The rect is the window frame (outer bounds, title
    /// bar included), matching the trunk's outer-bounds
    /// `JDialog.setBounds`.
    public static func screenRect(
        for rect: MacRect, screenFrame: CGRect, visibleFrame: CGRect
    ) -> CGRect {
        let width = min(CGFloat(rect.widthDp), visibleFrame.width)
        let height = min(CGFloat(rect.heightDp), visibleFrame.height)
        let x = min(max(CGFloat(rect.xDp), visibleFrame.minX),
                    max(visibleFrame.maxX - width, visibleFrame.minX))
        let flippedY = screenFrame.maxY - CGFloat(rect.yDp) - height
        let y = min(max(flippedY, visibleFrame.minY),
                    max(visibleFrame.maxY - height, visibleFrame.minY))
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

/// Applies the resolved floating frame to the window hosting this
/// view (D126-O2-2/3): the AppKit half of O-O2-2. Installed as a
/// background view of `MacDockedFloatingPanelView`, so it lives in
/// the floating window itself and reaches that window through its
/// own `NSView.window` — no window lookup by title or id, and no
/// scene-level frame API (SwiftUI `WindowGroup` has none).
///
/// The frame is set only when the model rect moved (D126-O2-3):
/// a user drag/resize changes the window frame, never the model
/// rect, so the applier never snaps the window back — and the
/// trunk never syncs dialog bounds back into the model either (no
/// `ComponentListener` in `PcDockedWindow.kt`), so user geometry
/// is session-local on both shells.
public struct MacFloatingWindowFrameView: NSViewRepresentable {
    var store: MacDockedSessionStore
    var panelId: String

    public init(store: MacDockedSessionStore, panelId: String) {
        self.store = store
        self.panelId = panelId
    }

    public func makeNSView(context: Context) -> NSView {
        let view = MacFloatingFrameNSView()
        let coordinator = context.coordinator
        let store = store
        let panelId = panelId
        view.onWindow = { [weak coordinator] window in
            Task { @MainActor in
                coordinator?.applyFrame(
                    window: window, store: store, panelId: panelId)
            }
        }
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        guard let window = nsView.window else { return }
        let coordinator = context.coordinator
        let store = store
        let panelId = panelId
        Task { @MainActor in
            coordinator.applyFrame(window: window, store: store, panelId: panelId)
        }
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    /// Remembers the last model rect applied to this window, so a
    /// re-render that did not move the model rect never touches
    /// the window frame (D126-O2-3).
    public final class Coordinator {
        public var lastAppliedRect: MacRect?
        public var lastAppliedPanelId: String?

        /// Resolve the panel's frame from the model and set it on
        /// the window — only when the model rect moved since the
        /// last apply. The screen is the window's own screen (the
        /// multi-display translation of the trunk's single display);
        /// `NSScreen.main` is the fallback before the window has
        /// one. Reads the store on the main actor; callers from
        /// AppKit callbacks hop through `Task { @MainActor in }`.
        @MainActor
        public func applyFrame(
            window: NSWindow, store: MacDockedSessionStore, panelId: String
        ) {
            guard let screen = window.screen ?? NSScreen.main else { return }
            let resolved = MacFloatingWindowFrame.resolveRect(for: panelId, in: store.state)
            if lastAppliedRect == resolved.rect && lastAppliedPanelId == panelId { return }
            let frame = MacFloatingWindowFrame.screenRect(
                for: resolved.rect, screenFrame: screen.frame,
                visibleFrame: screen.visibleFrame)
            window.setFrame(frame, display: true, animate: false)
            lastAppliedRect = resolved.rect
            lastAppliedPanelId = panelId
        }
    }
}

/// The applier's host view: reports when it gains a window, so the
/// frame is applied on first open even if `updateNSView` ran before
/// the view was installed in the window.
private final class MacFloatingFrameNSView: NSView {
    var onWindow: ((NSWindow) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window = window {
            onWindow?(window)
        }
    }
}

// MARK: - The session window zoom (O2, mirror cycle 137)

/// Zooms the session window once, on first open in docked mode —
/// the macOS translation of the PC's "the docked session window
/// opens MAXIMISED" (modernization 2026-12-04): `NSWindow.zoom`
/// is the native maximise, reached through the standard green
/// traffic-light control, never a Windows-style maximise. One
/// shot per view lifetime: a fresh session window zooms once on
/// open; a user restore (green button again) is never fought,
/// and a later login zooms its own fresh window. Installed as a
/// background view of the docked root by the session host, so it
/// lives in the session window itself and reaches that window
/// through its own `NSView.window` — no window lookup by title
/// or id. The tabbed fallback never installs it.
public struct MacSessionWindowZoomView: NSViewRepresentable {
    public init() {}

    public func makeNSView(context: Context) -> NSView {
        let view = MacSessionZoomNSView()
        let coordinator = context.coordinator
        view.onWindow = { [weak coordinator] window in
            coordinator?.zoomOnce(window: window)
        }
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        guard let window = nsView.window else { return }
        context.coordinator.zoomOnce(window: window)
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    /// Remembers whether this view lifetime already zoomed, so a
    /// re-render never toggles the window back.
    public final class Coordinator {
        public var didZoom = false

        public func zoomOnce(window: NSWindow) {
            guard !didZoom else { return }
            didZoom = true
            window.zoom(nil)
        }
    }
}

/// The zoom applier's host view: reports when it gains a window,
/// so the zoom fires on first open even if `updateNSView` ran
/// before the view was installed in the window.
private final class MacSessionZoomNSView: NSView {
    var onWindow: ((NSWindow) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window = window {
            onWindow?(window)
        }
    }
}

// MARK: - The docked root view

/// The O2 docked root: the session window's content when the
/// `dockedLayoutEnabled` flag is on (spec §2). BASE fills the
/// root; the side docks stack their open panels (model rects,
/// equal split); the Chat panel sits at the BOTTOM; the minimap
/// corner overlays the bottom-right while the Map panel is closed;
/// the MORE · LEGACY strip rides the RIGHT stack. Zen leaves only
/// the BASE and the Zen button. The root reports the live window
/// size into the store and drives the floating-window scene from
/// `store.floatingIds` (open for added ids, dismiss for removed).
public struct MacDockedSessionRootView: View {
    var store: MacDockedSessionStore
    var panelContent: MacDockedPanelContent
    /// O5: the host's theme half of a pack switch — the appearance
    /// layoutKey persist (+ theme re-resolve), called with the landed
    /// pack key after `store.switchPack` (geometry first, theme
    /// second, D-O5-10). SessionView passes the appearance store's
    /// `setLayoutKey`; nil keeps the root standalone (no theme half).
    var onPackSwitch: ((String) -> Void)?
    /// G-D1 (mirror cycle 137): the host's diagnostics lines —
    /// computed by the session host on open (live values only) and
    /// shown in the header's Diagnostics sheet. Nil keeps the
    /// button hidden (the root standalone, no session to report).
    var diagnosticsLines: (() -> [String])? = nil
    @State private var showDiagnosticsSheet = false
    @FocusState private var focusedPanelId661: String?
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow

    public init(
        store: MacDockedSessionStore,
        panelContent: @escaping MacDockedPanelContent,
        onPackSwitch: ((String) -> Void)? = nil,
        diagnosticsLines: (() -> [String])? = nil
    ) {
        self.store = store
        self.panelContent = panelContent
        self.onPackSwitch = onPackSwitch
        self.diagnosticsLines = diagnosticsLines
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                baseView
                    .frame(
                        width: CGFloat(store.state.viewport.width),
                        height: CGFloat(store.state.viewport.height))
                if !store.state.zen {
                    leftDockView
                    rightDockView
                    bottomChatView
                    minimapCornerView
                }
                headerControls
            }
            .onAppear {
                store.panelContent = panelContent
                store.updateViewport(geo.size)
                store.noteReopenHost661(
                    docked: true, handler: true)
            }
            .onDisappear {
                store.noteReopenHost661(
                    docked: false, handler: false)
            }
            .onChange(of: store.reopenFocusRequest661) {
                _, request in
                if !request.panelId.isEmpty {
                    focusedPanelId661 = request.panelId
                }
            }
            .onChange(of: geo.size) { _, newSize in
                store.updateViewport(newSize)
            }
            .onChange(of: store.floatingIds) { oldIds, newIds in
                for id in newIds.subtracting(oldIds) {
                    openWindow(id: "docked-floating", value: id)
                }
                for id in oldIds.subtracting(newIds) {
                    dismissWindow(id: "docked-floating", value: id)
                }
            }
        }
    }

    /// The BASE (the 3D view): kept across renders, never rebuilt
    /// — the M5.1 lesson, applied to the container. While the
    /// Filament world view is unbuilt the BASE is the honest
    /// "could not start" note (D-O2-6), full-viewport, and every
    /// other panel still works.
    private var baseView: some View {
        Group {
            if let content = panelContent("world_3d") {
                content
            } else {
                Text("The 3D view could not start on this machine — the world view is not built yet. Everything else works.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .accessibilityLabel("The 3D view could not start on this machine.")
            }
        }
    }

    /// The content for a panel id in a dock, or the honest
    /// placeholder when the provider has none. Delegates to the
    /// store (D145-6): the store's `panelView` is the once-only
    /// seam — the provider is consulted once per id per provider,
    /// a nil answer cached as the placeholder.
    private func panelView(_ id: String) -> AnyView {
        store.panelView(id)
    }

    /// Open panels in a side dock, in stack order.
    private func sideStack(_ slot: MacDockSlot) -> [MacPanelDef] {
        MacLayoutModel.registry.filter { def in
            guard let panel = store.state.panels[def.id] else { return false }
            return panel.open && panel.slot == slot
        }.sorted {
            (store.state.panels[$0.id]?.stackIndex ?? 0)
                < (store.state.panels[$1.id]?.stackIndex ?? 0)
        }
    }

    /// The LEFT dock: one vertical stack, model rects, equal split
    /// (the Windows `BoxLayout` stack, translated — G-O2-6).
    private var leftDockView: some View {
        let state = store.state
        let geo = MacLayoutModel.geometryFor(state.packKey)
        let panels = sideStack(.left)
        let width = MacLayoutModel.dockWidth(state)
        let stackH = max(state.viewport.height - geo.toolbarHeightDp - geo.chatBarHeightDp, 0)
        return Group {
            if !panels.isEmpty {
                VStack(spacing: 0) {
                    ForEach(panels, id: \.id) { def in
                        panelView(def.id)
                            .focusable()
                            .focused($focusedPanelId661,
                                     equals: def.id)
                            .frame(
                                width: CGFloat(width),
                                height: CGFloat(MacLayoutModel.panelRect(state, def)?.heightDp ?? 0))
                    }
                }
                .frame(width: CGFloat(width), height: CGFloat(stackH), alignment: .top)
                .position(
                    x: CGFloat(width) / 2,
                    y: CGFloat(geo.toolbarHeightDp) + CGFloat(stackH) / 2)
            }
        }
    }

    /// The RIGHT dock: the same stack, with the MORE · LEGACY strip
    /// riding below Radar (spec §2). The strip takes a fixed
    /// 240-point band and the open RIGHT panels scale into what is
    /// left (the Windows `renderSideDock` formula, translated — an
    /// O2 adapter choice; the model gains a strip rect if Joe
    /// wants exact geometry).
    private var rightDockView: some View {
        let state = store.state
        let geo = MacLayoutModel.geometryFor(state.packKey)
        let panels = sideStack(.right)
        let width = MacLayoutModel.dockWidth(state)
        let stackH = max(state.viewport.height - geo.toolbarHeightDp - geo.chatBarHeightDp, 0)
        let stripShown = !store.legacyStripIds.isEmpty
        let stripH = stripShown ? MacDockedSessionStore.legacyStripHeightPt : 0
        let totalModelH = panels
            .compactMap { MacLayoutModel.panelRect(state, $0)?.heightDp }
            .reduce(0, +)
        let panelSpaceH = max(stackH - stripH, 0)
        let scale = totalModelH > 0 ? Double(panelSpaceH) / Double(totalModelH) : 1.0
        return Group {
            if !panels.isEmpty || stripShown {
                VStack(spacing: 0) {
                    ForEach(panels, id: \.id) { def in
                        panelView(def.id)
                            .focusable()
                            .focused($focusedPanelId661,
                                     equals: def.id)
                            .frame(
                                width: CGFloat(width),
                                height: CGFloat(Double(MacLayoutModel.panelRect(state, def)?.heightDp ?? 0) * scale))
                    }
                    if stripShown {
                        legacyStripView
                            .frame(width: CGFloat(width), height: CGFloat(stripH))
                    }
                }
                .frame(width: CGFloat(width), height: CGFloat(stackH), alignment: .top)
                .position(
                    x: CGFloat(state.viewport.width) - CGFloat(width) / 2,
                    y: CGFloat(geo.toolbarHeightDp) + CGFloat(stackH) / 2)
            }
        }
    }

    /// The MORE · LEGACY strip (D-O2-4): a `TabView` holding every
    /// panel that has not migrated yet in O4, in registry order,
    /// plus bridge extras added after O1. Labelled so Joe can see
    /// what is still tabbed; it shrinks panel by panel as O4 lands
    /// and disappears with the last panel.
    private var legacyStripView: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("MORE · LEGACY")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            TabView(selection: Binding(
                get: { store.selectedLegacyPanelId ?? store.legacyStripIds.first ?? "" },
                set: { newId in
                    // c670: user tab switch cues once
                    // on actual change; programmatic
                    // raisePanel selection bypasses
                    // this binding and stays silent.
                    let oldId = store.selectedLegacyPanelId
                        ?? store.legacyStripIds.first ?? ""
                    store.selectedLegacyPanelId = newId
                    MacUiCueCallSitePlayer670.shared
                        .tabChanged(from: oldId, to: newId)
                }
            )) {
                ForEach(store.legacyStripIds, id: \.self) { id in
                    panelView(id)
                        .tabItem { Text(MacLayoutModel.def(id)?.title ?? id) }
                        .tag(id)
                }
            }
        }
    }

    /// The BOTTOM dock: the Chat panel (LOCAL / IM / GROUP modes
    /// in one panel, spec §2).
    private var bottomChatView: some View {
        Group {
            if let def = MacLayoutModel.def("chat"),
               let rect = MacLayoutModel.panelRect(store.state, def) {
                MacDockedChatPanelView(store: store, panelContent: panelContent)
                    .focusable()
                    .focused($focusedPanelId661,
                             equals: def.id)
                    .frame(width: CGFloat(rect.widthDp), height: CGFloat(rect.heightDp))
                    .position(
                        x: CGFloat(rect.xDp) + CGFloat(rect.widthDp) / 2,
                        y: CGFloat(rect.yDp) + CGFloat(rect.heightDp) / 2)
            }
        }
    }

    /// The minimap corner: the Map panel's compact form — it IS the
    /// map content, re-hosted (a view of the Map panel, not a
    /// second Map). While the Map panel is open the corner stays
    /// empty: the full map is visible in the dock.
    private var minimapCornerView: some View {
        Group {
            if store.state.panels["map"]?.open == false,
               store.panelIds.contains("map"),
               let corner = MacLayoutModel.chromeRects(store.state).last {
                panelView("map")
                    .frame(width: CGFloat(corner.widthDp), height: CGFloat(corner.heightDp))
                    .position(
                        x: CGFloat(corner.xDp) + CGFloat(corner.widthDp) / 2,
                        y: CGFloat(corner.yDp) + CGFloat(corner.heightDp) / 2)
            }
        }
    }

    /// The header controls (O5, D-O5-5): the layout-pack
    /// quick-switcher beside the ZEN button, top-right, docked mode
    /// only — this view IS the docked root. The Picker lists the six
    /// layout packs (the ones with geometry records); orbital/compact
    /// are appearance packs, not layout packs (D122-O1-1), and keep
    /// their identity in the Settings pane. The Picker stays enabled
    /// in Zen (D-O5-9): Joe may pick the pack he returns to, and the
    /// switch lands under Zen until Zen toggles off. Geometry first,
    /// theme second (D-O5-10): the store switches the layout, then
    /// the host persists the appearance key (the theme half). The
    /// row stays visible in Zen — it is the way back out, with the
    /// ZEN button.
    private var headerControls: some View {
        HStack(spacing: 8) {
            // The PANELS launcher (O4 pass 2, mirror cycle 145,
            // D145-4): the pc's top-left "PANELS ▾" JButton,
            // translated to macOS parameters — a header-row Menu
            // (leading end of the header cluster, beside the pack
            // quick-switcher) plus the menu-bar Panels menu in
            // `LinkpointApp` (the primary keyboard surface: the
            // menu bar is keyboard-navigable by the standard
            // macOS menu keys, and this Menu is arrow-key
            // navigable once open). The menu is built on open
            // from the LIVE state (`panelLauncherEntries()` +
            // `launcherTitle(for:)`), so a panel that leaves the
            // legacy strip is always reachable; no per-panel
            // chord (24 entries, no chord space — the pc has
            // none either). Stays enabled in Zen (D-O5-9's
            // reason, verbatim): it is a way back to a panel,
            // like the pack switcher is a way back out of Zen.
            // c661 reopen chip: shown only on the c660
            // Shown verdict, pane's own label, mirrored
            // by the Window-menu item in LinkpointApp.
            if store.reopenPresentation660.visible {
                Button(store.reopenPresentation660.label) {
                    store.activateReopen660()
                }
                .frame(
                    minWidth: CGFloat(
                        store.reopenPresentation660.minWidthPt),
                    minHeight: CGFloat(
                        store.reopenPresentation660.minHeightPt))
                .accessibilityIdentifier(
                    store.reopenPresentation660.identifier)
                .accessibilityLabel(
                    store.reopenPresentation660
                        .accessibilityLabel)
                .help(store.reopenPresentation660
                    .accessibilityLabel)
            }
            Menu("Panels") {
                ForEach(store.panelLauncherEntries(), id: \.self) { id in
                    Button(store.launcherTitle(for: id)) {
                        store.togglePanelFromLauncher(id)
                    }
                }
            }
            .help("Open or close panels — every migrated panel, always reachable.")
            Picker("Layout pack", selection: Binding(
                get: { store.state.packKey },
                set: { requested in
                    // c670: selection tick only when
                    // the pack actually changes
                    // (before/after, so a rejected
                    // switch stays silent).
                    let before = store.state.packKey
                    store.switchPack(requested)
                    MacUiCueCallSitePlayer670.shared
                        .selectionChanged(
                            from: before,
                            to: store.state.packKey)
                    onPackSwitch?(store.state.packKey)
                }
            )) {
                ForEach(MacLayoutModel.packKeys, id: \.self) { key in
                    Text(MacLayoutPacks.byKey(key).name).tag(key)
                }
            }
            .pickerStyle(.menu)
            .frame(width: 180)
            .help("Switch layout pack — each pack remembers its own panels; the switch is live, no relogin.")
            // Diagnostics (modernization 2026-12-04, G-D1, mirror
            // cycle 137): the header button in the docked shape —
            // the scaffold's button row is the other shape's. The
            // dialog is the reachable surface today (the
            // registry's Diagnostics panel stays HIDDEN until its
            // O4 migration, the PC's reason verbatim).
            if diagnosticsLines != nil {
                Button("Diagnostics") {
                    showDiagnosticsSheet = true
                }
                .help("Open the diagnostics dialog — version, grid, region, queued bug reports, cache limit, log ring, and the honest SimStats line.")
            }
            zenButton
        }
        .frame(
            width: CGFloat(store.state.viewport.width), height: 48,
            alignment: .trailing)
        .padding(.trailing, 8)
        .position(
            x: CGFloat(store.state.viewport.width) / 2,
            y: 24)
        .sheet(isPresented: $showDiagnosticsSheet) {
            MacDiagnosticsSheetView(lines: diagnosticsLines?() ?? [])
        }
    }

    /// The Zen toggle (spec §2): 48-point hit target, Ctrl+Cmd+Z.
    /// It is the one control that stays in Zen — the viewport is the
    /// world only plus the toggle itself. It rides in
    /// `headerControls` beside the pack quick-switcher (O5).
    private var zenButton: some View {
        Button(store.state.zen ? "Exit Zen" : "ZEN") {
            store.toggleZen()
        }
        .keyboardShortcut("z", modifiers: [.control, .command])
        .help(store.state.zen
            ? "Leave Zen — restore the docks and floating panels."
            : "Zen — hide every dock and floating panel, leaving only the 3D view.")
        .frame(minWidth: 48, minHeight: 48)
    }
}

// MARK: - The Chat panel (LOCAL / IM / GROUP modes)

/// The Chat panel: LOCAL / IM / GROUP modes in one panel (spec
/// §2). LOCAL is the local-chat content, IM is the Messages
/// content, GROUP is a chip + a GROUPS raise button (the one
/// groups list lives in the Groups panel — O4-groups D-O4-groups-2
/// — so GROUP mode carries a chip + a GROUPS raise button, not a
/// second list).
public struct MacDockedChatPanelView: View {
    var store: MacDockedSessionStore
    var panelContent: MacDockedPanelContent

    public init(store: MacDockedSessionStore, panelContent: @escaping MacDockedPanelContent) {
        self.store = store
        self.panelContent = panelContent
    }

    public var body: some View {
        VStack(spacing: 0) {
            Picker("Chat mode", selection: Binding(
                get: { store.chatMode },
                set: { newMode in
                    // c670: LOCAL/IM/GROUP is a tab
                    // switch — cue on actual change
                    // only; programmatic showChatMode
                    // callers stay silent.
                    let before = store.chatMode
                    store.showChatMode(newMode)
                    MacUiCueCallSitePlayer670.shared
                        .tabChanged(
                            from: before,
                            to: store.chatMode)
                }
            )) {
                Text("LOCAL").tag(MacDockedChatMode.local)
                Text("IM").tag(MacDockedChatMode.im)
                Text("GROUP").tag(MacDockedChatMode.group)
            }
            .pickerStyle(.segmented)
            .padding(4)
            Divider()
            Group {
                switch store.chatMode {
                case .local:
                    chatContent("chat")
                case .im:
                    chatContent("chat.im")
                case .group:
                    HStack {
                        Text("Group chat lives in the Groups panel — pick a group there.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("GROUPS") {
                            store.raisePanel("groups")
                        }
                        .help("Raise the Groups panel.")
                    }
                    .padding(8)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func chatContent(_ id: String) -> AnyView {
        if let content = panelContent(id) {
            return content
        }
        let title = id == "chat.im" ? "Messages" : (MacLayoutModel.def(id)?.title ?? id)
        return AnyView(MacDockedPanelPlaceholderView(title: title))
    }
}

// MARK: - One floating panel window

/// One floating panel's window (`WindowGroup(id:
/// "docked-floating", for: String.self)` in `LinkpointApp`):
/// title + content + a Close button that closes to HIDDEN. The
/// window disappearing for any other reason (the red button) is
/// the same close — the store tells the two apart by the
/// store-dismissed mark (see `MacDockedSessionStore`).
public struct MacDockedFloatingPanelView: View {
    var store: MacDockedSessionStore
    var panelId: String

    public init(store: MacDockedSessionStore, panelId: String) {
        self.store = store
        self.panelId = panelId
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(MacLayoutModel.def(panelId)?.title ?? panelId)
                    .font(.headline)
                Spacer()
                Button("Close") {
                    // c669: exactly one panel-close
                    // cue; onDisappear is store-
                    // dismissed and stays silent.
                    MacUiCueCallSitePlayer669.shared
                        .panelClosed(
                            panelId: panelId,
                            trigger: .mouse)
                    store.closeFloating(panelId)
                }
                .keyboardShortcut(.cancelAction)
                .help("Close this panel — it hides, keeping its place for reopening.")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            Divider()
            Group {
                if let content = store.panelContent(panelId) {
                    content
                } else {
                    MacDockedPanelPlaceholderView(
                        title: MacLayoutModel.def(panelId)?.title ?? panelId)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(MacFloatingWindowFrameView(store: store, panelId: panelId))
        .onDisappear {
            store.noteFloatingWindowDisappeared(panelId)
        }
    }
}

// MARK: - The honest placeholder (D-O2-9)

/// A panel whose provider has no content: the honest "not
/// available" label in its slot, never a trap, never a crash.
/// The window still opens around it.
public struct MacDockedPanelPlaceholderView: View {
    var title: String

    public init(title: String) {
        self.title = title
    }

    public var body: some View {
        Text("The \(title) panel is not available in this build.")
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .accessibilityLabel("The \(title) panel is not available in this build.")
    }
}

