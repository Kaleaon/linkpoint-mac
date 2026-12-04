import SwiftUI

// MARK: - Minimap window (U-79, mirror cycle 44)
//
// The M2 minimap surface in macOS parameters: a resizable
// desktop window (the MAP-tab strip's host until the MAP tab
// lands — the shell has no MAP tab yet, so this window IS the
// minimap surface), opened from the Window menu (Ctrl+⌘+N)
// or the session screen. Mouse + keyboard throughout: click
// the canvas to set the waypoint, Tab walks the controls top
// to bottom, arrow keys move in the marker list, Return
// activates, Escape closes. No touch targets, no safe areas,
// no sheets.
//
// What is drawn is the SL Mini-Map floater's shape, adapted
// (spec §1): live markers per §5, the vector background per
// §4.6, zoom CLOSE/MEDIUM/FAR (§4.2), the WAYPOINT row (§6.5),
// edge arrows + distance (§5.5). The colours are view-local
// choices — the SHAPE + label carries the meaning, never
// colour alone (U-74 F347.5): friend filled circle `#009E73`,
// other-resident hollow diamond `#D55E00` (the U-74 cue
// table), self yellow dot + white ring + `YOU` (the SL
// legend), party purple double ring + `LEADER` word, ping pin
// orange + type word, waypoint flag red.
//
// What is NOT here (the spec's gates, honoured):
// - NO tile image: the view always draws the vector fallback
//   in M2 (water colour + border + name label) — the macOS
//   shell has no tile fetch yet (no MAP tab surface owns it;
//   G-U79-8). The status line says so honestly.
// - NO ROTATE: the toggle is shown disabled with the honest
//   line (D-U79-4). No heading is guessed, and the north
//   indicator points north.
// - NO self arrow (D-U79-5): a plain dot + `YOU`. The camera
//   FOV wedge (pass 2, mirror cycle 141) DOES draw — from the
//   adapter's camera-yaw provider only; with no 3D view yet
//   the provider is nil and no wedge appears (O141-1).
// - NO TELEPORT TO WAYPOINT button (D-U79-8): the row never
//   offers TELEPORT until the direct-handle verb lands. A
//   double-click SETS the waypoint only (§6.4) — it never
//   teleports, and never synthesises one from
//   `teleport(regionName, …)`.
// - NO M3 corner overlay (D-U79-2): specified-not-built — the
//   3D view does not exist yet.
// - NO minimap object blocks (no feed, G-U79-11).
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): the framework module name
// and the session-cycle feed point (`refresh(feed:)`). The
// Canvas drawing is plain SwiftUI; the model is Foundation
// only and vector-verified.

/// The minimap window's content.
struct MinimapView: View {
    @ObservedObject var adapter: MacMinimapSessionAdapter
    /// The signed-in account's full name, or nil when signed
    /// out — passed in from the app so the adapter can be
    /// (re)pointed at the right account when the window opens.
    let account: String?
    @Environment(\.dismiss) private var dismiss

    @State private var selectedMarkerId: String?
    @State private var tapMessage = ""
    /// The region-grid tile with keyboard focus (mirror cycle
    /// 81, PR #7) — arrow keys move it; nil until the grid is
    /// shown. The centre tile is the default focus target.
    @FocusState private var focusedTile: MacMapGridAccessibility.Tile?
    /// The grid tile the user last selected (Return / click) —
    /// announced in the line below the grid. Selecting a tile
    /// never sets a waypoint: a tile in another region has no
    /// coordinates to aim at.
    @State private var selectedTile: MacMapGridAccessibility.Tile?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(adapter.statusLine)
                .foregroundStyle(.secondary)
            if !adapter.isConnected {
                Text("Log in and connect to see the live minimap — the markers come from the session's nearby feed, and there is no session yet.")
                    .foregroundStyle(.secondary)
            }

            // The minimap canvas: a square strip that grows
            // with the window (resizable desktop UI — the
            // WinUI 300×300 px strip is a fixed-size phone
            // shape, not a macOS one). The map is square; in a
            // wider window the canvas keeps its aspect and the
            // geometry uses the smaller dimension.
            GeometryReader { geometry in
                let size = geometry.size
                let mapSize = min(size.width, size.height)
                let centre = MacMapPoint(x: Double(size.width) / 2.0, y: Double(size.height) / 2.0)
                Canvas { context, _ in
                    drawMap(into: &context, size: size, mapSize: mapSize, centre: centre)
                }
                // The canvas is ONE VoiceOver stop — the grid
                // summary (PR #7, Android
                // `mapGridSummarySemantics`): the 25 tiles do not
                // announce individually here; the navigable grid
                // below is their home.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(mapGridDescription)
                .frame(width: size.width, height: size.height)
                .onTapGesture { location in
                    setWaypointFromTap(location, size: size, mapSize: mapSize, centre: centre)
                }
                .onTapGesture(count: 2) { location in
                    // Double-click SETS the waypoint only (§6.4)
                    // — the teleport half waits on the
                    // direct-handle verb. Both gestures do the
                    // same thing, so a double-click's single-tap
                    // half cannot set a different waypoint.
                    setWaypointFromTap(location, size: size, mapSize: mapSize, centre: centre)
                }
                .help("Click to set the waypoint here (same region only). Double-click sets it too — teleport arrives with the direct-handle verb.")
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(minWidth: 240, minHeight: 240)

            // The 5x5 region grid (mirror cycle 81, PR #7): a
            // REAL keyboard-navigable grid around the current
            // region — 25 focusable tile buttons, arrow keys move
            // focus between tiles, each tile labelled "Region
            // <x>, <y>" (centre: "YOU — current region <name>").
            // The canvas above is the visual map; this grid is
            // the keyboard + VoiceOver path to it. Selecting a
            // tile only announces it — a tile in another region
            // has no coordinates, so it never sets a waypoint.
            regionGridSection

            // The radar spatial summary (mirror cycle 81, PR #7):
            // the nearby feed as one line — count + nearest
            // distance + compass bearing — visible and announced.
            // Shown only while connected; disconnected, the
            // "Log in and connect" line above already says so.
            if adapter.isConnected {
                Text(adapter.radarSummary)
                    .accessibilityLabel(adapter.radarSummary)
            }

            // Zoom (spec §4.2): three fixed spans, default
            // MEDIUM. A segmented picker is arrow-key operable
            // — the keyboard path to zoom.
            Picker("Zoom", selection: Binding(
                get: { adapter.zoom },
                set: { adapter.setZoom($0) }
            )) {
                ForEach(MacMinimapZoom.allCases, id: \.self) { zoom in
                    Text(zoom.label).tag(zoom)
                }
            }
            .pickerStyle(.segmented)
            .disabled(!adapter.isConnected)
            .help("Zoom span: CLOSE 64 m, MEDIUM 128 m, FAR 256 m. The exact SL spans are unpinned — these are the shell's stand-in steps.")

            // RINGS (pass 2, mirror cycle 141): the pc's RINGS
            // toggle-button, as a macOS Toggle beside the zoom
            // picker — keyboard-operable, default ON. The rings
            // are the SL chat ranges around your position.
            Toggle("RINGS", isOn: Binding(
                get: { adapter.showRangeRings },
                set: { adapter.setShowRangeRings($0) }
            ))
            .disabled(!adapter.isConnected)
            .help("Whisper / Chat / Shout range rings around your position.")

            // ROTATE (spec §4.3, D-U79-4): shown disabled with
            // the honest line. The minimap stays north-up; no
            // heading is guessed.
            Toggle("ROTATE", isOn: .constant(false))
                .disabled(true)
                .help(MacMinimapSessionAdapter.rotateHonestLine)
            Text(MacMinimapSessionAdapter.rotateHonestLine)
                .foregroundStyle(.secondary)

            // The WAYPOINT row (spec §2 / §6.5): the row text
            // plus CLEAR WAYPOINT. TELEPORT TO WAYPOINT does
            // not exist here — the row never offers TELEPORT
            // until the direct-handle verb lands (D-U79-8).
            HStack {
                Text(adapter.waypointRowText)
                    .font(.body.monospaced())
                Spacer()
                Button("CLEAR WAYPOINT") {
                    adapter.clearWaypoint()
                    tapMessage = "Waypoint cleared."
                }
                .disabled(!adapter.hasWaypoint)
                .help("Clear the waypoint. Setting a new one replaces it.")
            }

            // The muted-avatar dots honest line (spec §11):
            // muted avatars render normally in M2; the setting
            // arrives with the U-79 core.
            Text(MacMinimapSessionAdapter.mutedDotHonestLine)
                .foregroundStyle(.secondary)

            // The marker list: the keyboard path to the
            // markers — arrow keys move, Return selects, the
            // selected row shows the name + distance + bearing
            // + kind word (the hover name, as a row).
            List(adapter.markers, id: \.id, selection: $selectedMarkerId) { marker in
                HStack {
                    Text(marker.kind.shapeDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let name = marker.name {
                        Text(name)
                    }
                    Spacer()
                    if marker.kind == .selfMarker {
                        Text("here")
                            .font(.body.monospaced())
                            .foregroundStyle(.secondary)
                    } else if marker.isEdgeClamped, let edge = marker.edgeDistanceMeters {
                        Text("\(Int(edge.rounded())) m")
                            .font(.body.monospaced())
                            .foregroundStyle(.secondary)
                    } else {
                        Text(marker.kind.kindWord)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .tag(marker.id)
            }
            .frame(minHeight: 90)
            .disabled(!adapter.isConnected)

            if !tapMessage.isEmpty {
                Text(tapMessage)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .help("Close this window (Escape).")
            }
        }
        .padding(16)
        .frame(minWidth: 480, minHeight: 640)
        .onAppear { adapter.setAccount(account) }
        // The 1 s poll (spec §4.7): ping expiry, waypoint
        // arrival, edge-clamp labels — all derived from the
        // stored feed, no event flood.
        .onReceive(Timer.publish(every: MacMinimapSessionAdapter.pollIntervalSeconds, on: .main, in: .common).autoconnect()) { _ in
            if adapter.isConnected { adapter.refreshTick() }
        }
        .navigationTitle("Minimap")
    }

    // MARK: - Region grid (mirror cycle 81, PR #7)

    /// The canvas's single VoiceOver stop: "5 by 5 region map
    /// centered on current region <name>" (or coordinates when
    /// the name has not arrived); the honest no-region line
    /// before the first feed.
    private var mapGridDescription: String {
        guard let handle = adapter.regionHandle else {
            return MacMapGridAccessibility.noRegionDescription
        }
        let coords = MinimapGeometry.gridCoords(handle: handle)
        return MacMapGridAccessibility.formatMapGridDescription(
            regionName: adapter.regionName, gridX: coords.x, gridY: coords.y)
    }

    /// The 5x5 region grid around the current region: 25
    /// focusable tile buttons in a `Grid`, arrow keys moving
    /// focus (up/down/left/right, clamped at the edges),
    /// Return/click selecting a tile to announce it. The centre
    /// tile is the current region ("YOU"). No region yet → the
    /// honest line instead of a fake grid.
    private var regionGridSection: some View {
        Group {
            if let handle = adapter.regionHandle {
                let coords = MinimapGeometry.gridCoords(handle: handle)
                let tiles = MacMapGridAccessibility.tilesAround(gridX: coords.x, gridY: coords.y)
                VStack(alignment: .leading, spacing: 6) {
                    Text(mapGridDescription)
                        .font(.headline)
                    Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                        ForEach(0..<MacMapGridAccessibility.gridSize, id: \.self) { row in
                            GridRow {
                                ForEach(tiles.filter { $0.row == row }, id: \.self) { tile in
                                    Button {
                                        selectedTile = tile
                                    } label: {
                                        Text(tile.isCentre ? MacMapGridAccessibility.centerBadgeLabel : "\(tile.gridX), \(tile.gridY)")
                                            .font(.caption.monospaced())
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 4)
                                    }
                                    .buttonStyle(.bordered)
                                    .focused($focusedTile, equals: tile)
                                    .accessibilityLabel(MacMapGridAccessibility.tileLabel(tile: tile, regionName: adapter.regionName))
                                    .help(tile.isCentre
                                        ? "Current region — the centre of the 5 by 5 grid."
                                        : "Region \(tile.gridX), \(tile.gridY). Selecting a tile only announces it — it never sets a waypoint.")
                                }
                            }
                        }
                    }
                    .onKeyPress(.upArrow) {
                        focusedTile = MacMapGridAccessibility.moveFocus(
                            from: focusedTile ?? MacMapGridAccessibility.centreTile(gridX: coords.x, gridY: coords.y),
                            direction: .up)
                        return .handled
                    }
                    .onKeyPress(.downArrow) {
                        focusedTile = MacMapGridAccessibility.moveFocus(
                            from: focusedTile ?? MacMapGridAccessibility.centreTile(gridX: coords.x, gridY: coords.y),
                            direction: .down)
                        return .handled
                    }
                    .onKeyPress(.leftArrow) {
                        focusedTile = MacMapGridAccessibility.moveFocus(
                            from: focusedTile ?? MacMapGridAccessibility.centreTile(gridX: coords.x, gridY: coords.y),
                            direction: .left)
                        return .handled
                    }
                    .onKeyPress(.rightArrow) {
                        focusedTile = MacMapGridAccessibility.moveFocus(
                            from: focusedTile ?? MacMapGridAccessibility.centreTile(gridX: coords.x, gridY: coords.y),
                            direction: .right)
                        return .handled
                    }
                    .onAppear {
                        // Keyboard-first: the centre tile takes
                        // focus when the grid appears.
                        if focusedTile == nil {
                            focusedTile = MacMapGridAccessibility.centreTile(gridX: coords.x, gridY: coords.y)
                        }
                    }
                    if let selectedTile {
                        Text("Selected \(MacMapGridAccessibility.tileLabel(tile: selectedTile, regionName: adapter.regionName)) — no waypoint set from another region.")
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(mapGridDescription)
            } else {
                Text("Region grid — no region yet. Log in and connect to see the 5 by 5 region grid.")
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Tap

    private func setWaypointFromTap(_ location: CGPoint, size: CGSize, mapSize: Double, centre: MacMapPoint) {
        guard adapter.isConnected else {
            tapMessage = "Not connected — log in to set a waypoint."
            return
        }
        let point = MacMapPoint(x: Double(location.x), y: Double(location.y))
        switch adapter.setWaypointFromMapTap(point: point, mapSize: mapSize) {
        case .set(let waypoint):
            tapMessage = "Waypoint set at <\(Int(waypoint.x)), \(Int(waypoint.y)), \(Int(waypoint.z))>."
        case .noSelfPosition:
            tapMessage = "No position yet — the self marker has not arrived."
        case .noRegion:
            tapMessage = "No region yet — the region name has not arrived."
        }
    }

    // MARK: - Drawing

    /// The vector background (spec §4.6): water colour +
    /// border + name label — the normal rendering on OpenSim
    /// and the honest fallback on SL until the MAP tab lands
    /// the tile fetch. Never a broken-image icon.
    private func drawMap(into context: inout GraphicsContext, size: CGSize, mapSize: Double, centre: MacMapPoint) {
        let rect = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        // `MapTiles.WATER_COLOR 0xFF1B3A5C`.
        context.fill(
            Path(rect),
            with: .color(Color(red: 0x1B / 255.0, green: 0x3A / 255.0, blue: 0x5C / 255.0)))
        context.stroke(
            Path(rect),
            with: .color(.secondary),
            lineWidth: 1)
        // The edge circle the off-map markers clamp to (§5.5).
        let radius = mapSize / 2.0
        context.stroke(
            Path(ellipseIn: CGRect(
                x: centre.x - radius, y: centre.y - radius,
                width: radius * 2, height: radius * 2)),
            with: .color(.secondary.opacity(0.5)),
            lineWidth: 1)
        // Range rings (pass 2, mirror cycle 141): whisper /
        // chat / shout around SELF — a ring larger than the
        // span is not drawn, never clipped into a lie. The
        // label sits just inside the ring's top, the pc's
        // (centre + 3, centre − r + 11) in points.
        if adapter.showRangeRings {
            for ring in MinimapGeometry.visibleRangeRings(
                spanMetres: adapter.zoom.spanMeters, mapSize: mapSize) {
                let ringRadius = MinimapGeometry.ringRadiusPx(
                    rangeMetres: ring.rangeMetres,
                    spanMetres: adapter.zoom.spanMeters, mapSize: mapSize)
                context.stroke(
                    Path(ellipseIn: CGRect(
                        x: centre.x - ringRadius, y: centre.y - ringRadius,
                        width: ringRadius * 2, height: ringRadius * 2)),
                    with: .color(.white.opacity(110.0 / 255.0)),
                    lineWidth: 1)
                context.draw(
                    Text(ring.label).font(.caption).foregroundStyle(.secondary),
                    at: CGPoint(x: centre.x + 3, y: centre.y - ringRadius + 11))
            }
        }
        // Camera-direction wedge (pass 2, mirror cycle 141):
        // where the 3D camera looks, from its real yaw — absent
        // provider, no wedge. Radius 55% of the half-size, the
        // pc's `centre * 0.55`; yellow at the pc's alpha 70.
        if let bearing = adapter.cameraBearing {
            let wedge = MinimapGeometry.cameraWedgePoints(
                centre: centre, bearingDeg: bearing,
                radiusPx: radius * 0.55)
            var wedgePath = Path()
            wedgePath.move(to: CGPoint(x: wedge[0].x, y: wedge[0].y))
            wedgePath.addLine(to: CGPoint(x: wedge[1].x, y: wedge[1].y))
            wedgePath.addLine(to: CGPoint(x: wedge[2].x, y: wedge[2].y))
            wedgePath.closeSubpath()
            context.fill(wedgePath, with: .color(.yellow.opacity(70.0 / 255.0)))
        }
        // North indicator: "N" at the top — north-up only in
        // M2, and the indicator points north, never anywhere
        // a guessed heading would put it.
        context.draw(
            Text("N").font(.caption).foregroundStyle(.secondary),
            at: CGPoint(x: centre.x, y: 10))

        // Cross-region waypoint: the bearing line from the self
        // marker to the edge circle (§6.3) — a region bearing,
        // not a position bearing.
        if let bearing = adapter.waypointRegionBearing {
            let radians = bearing * Double.pi / 180.0
            let end = CGPoint(
                x: centre.x + sin(radians) * radius,
                y: centre.y - cos(radians) * radius)
            var line = Path()
            line.move(to: CGPoint(x: centre.x, y: centre.y))
            line.addLine(to: end)
            context.stroke(line, with: .color(.red), lineWidth: 1.5)
        }

        for marker in adapter.markers {
            drawMarker(marker, into: &context, centre: centre, mapSize: mapSize)
        }
    }

    private func drawMarker(_ marker: MacMinimapMarker, into context: inout GraphicsContext, centre: MacMapPoint, mapSize: Double) {
        // The adapter stores true region-local coords; the view
        // clamps the DRAWN point to the edge circle (§5.5).
        // The self marker is always centred.
        let point: MacMapPoint
        if marker.kind == .selfMarker {
            point = centre
        } else if let selfPosition = adapter.selfPosition {
            // The adapter stores true region-local coords; the
            // view clamps the DRAWN point to the edge circle
            // (§5.5).
            point = MinimapGeometry.clampToEdge(
                offset: (dx: marker.x - selfPosition.x,
                         dy: marker.y - selfPosition.y),
                centre: centre,
                spanMeters: adapter.zoom.spanMeters,
                mapSize: mapSize).point
        } else {
            // No self position, no placement — the adapter
            // never feeds markers without one, so this is
            // defensive only.
            return
        }
        let cg = CGPoint(x: point.x, y: point.y)

        switch marker.kind {
        case .selfMarker:
            // Filled circle + white ring + YOU (§5.1).
            context.fill(Path(ellipseIn: CGRect(x: cg.x - 6, y: cg.y - 6, width: 12, height: 12)), with: .color(.yellow))
            context.stroke(Path(ellipseIn: CGRect(x: cg.x - 6, y: cg.y - 6, width: 12, height: 12)), with: .color(.white), lineWidth: 1.5)
            // The centre-tile reticle (mirror cycle 81, PR #7):
            // a halo ring + ink ring + four ticks around the self
            // marker — Android's `map_center_reticle`, translated
            // (halo white, ink yellow, ring 22% of the marker
            // dot's neighbourhood, ticks to 1.55x the ring).
            let reticleRadius: Double = 14
            context.stroke(Path(ellipseIn: CGRect(x: cg.x - reticleRadius, y: cg.y - reticleRadius, width: reticleRadius * 2, height: reticleRadius * 2)), with: .color(.white), lineWidth: 3)
            context.stroke(Path(ellipseIn: CGRect(x: cg.x - reticleRadius, y: cg.y - reticleRadius, width: reticleRadius * 2, height: reticleRadius * 2)), with: .color(.yellow), lineWidth: 1.5)
            let tickInner = reticleRadius * 0.65
            let tickOuter = reticleRadius * 1.55
            let tickSegments: [(CGPoint, CGPoint)] = [
                (CGPoint(x: cg.x - tickOuter, y: cg.y), CGPoint(x: cg.x - tickInner, y: cg.y)),
                (CGPoint(x: cg.x + tickInner, y: cg.y), CGPoint(x: cg.x + tickOuter, y: cg.y)),
                (CGPoint(x: cg.x, y: cg.y - tickOuter), CGPoint(x: cg.x, y: cg.y - tickInner)),
                (CGPoint(x: cg.x, y: cg.y + tickInner), CGPoint(x: cg.x, y: cg.y + tickOuter)),
            ]
            for (start, end) in tickSegments {
                var tick = Path()
                tick.move(to: start)
                tick.addLine(to: end)
                context.stroke(tick, with: .color(.white), lineWidth: 3)
                context.stroke(tick, with: .color(.yellow), lineWidth: 1.5)
            }
            context.draw(Text("YOU").font(.caption.bold()), at: CGPoint(x: cg.x, y: cg.y + 16))
        case .friend:
            // Filled circle, the U-74 cue `#009E73`.
            context.fill(Path(ellipseIn: CGRect(x: cg.x - 5, y: cg.y - 5, width: 10, height: 10)), with: .color(Color(red: 0x00 / 255.0, green: 0x9E / 255.0, blue: 0x73 / 255.0)))
        case .other:
            // Hollow diamond, the U-74 cue `#D55E00`.
            var diamond = Path()
            diamond.move(to: CGPoint(x: cg.x, y: cg.y - 6))
            diamond.addLine(to: CGPoint(x: cg.x + 6, y: cg.y))
            diamond.addLine(to: CGPoint(x: cg.x, y: cg.y + 6))
            diamond.addLine(to: CGPoint(x: cg.x - 6, y: cg.y))
            diamond.closeSubpath()
            context.stroke(diamond, with: .color(Color(red: 0xD5 / 255.0, green: 0x5E / 255.0, blue: 0x00 / 255.0)), lineWidth: 1.5)
        case .party(let isLeader):
            // Filled circle + double ring (§5.4); the leader
            // carries the `LEADER` word tag — a word, never
            // colour alone.
            context.fill(Path(ellipseIn: CGRect(x: cg.x - 5, y: cg.y - 5, width: 10, height: 10)), with: .color(.purple))
            context.stroke(Path(ellipseIn: CGRect(x: cg.x - 8, y: cg.y - 8, width: 16, height: 16)), with: .color(.purple), lineWidth: 1)
            context.stroke(Path(ellipseIn: CGRect(x: cg.x - 11, y: cg.y - 11, width: 22, height: 22)), with: .color(.purple), lineWidth: 1)
            if isLeader {
                context.draw(Text("LEADER").font(.caption.bold()), at: CGPoint(x: cg.x, y: cg.y + 18))
            }
        case .pingPin(let typeWord):
            // Pin glyph + the type word (§9) — the type is a
            // word, never colour alone.
            context.fill(Path(ellipseIn: CGRect(x: cg.x - 5, y: cg.y - 5, width: 10, height: 10)), with: .color(.orange))
            var tip = Path()
            tip.move(to: CGPoint(x: cg.x - 5, y: cg.y + 3))
            tip.addLine(to: CGPoint(x: cg.x + 5, y: cg.y + 3))
            tip.addLine(to: CGPoint(x: cg.x, y: cg.y + 11))
            tip.closeSubpath()
            context.fill(tip, with: .color(.orange))
            context.draw(Text(typeWord).font(.caption.bold()), at: CGPoint(x: cg.x, y: cg.y - 14))
        case .waypointFlag:
            // Flag glyph (§6) + the bearing line from the self
            // marker to the flag.
            var pole = Path()
            pole.move(to: CGPoint(x: cg.x, y: cg.y + 8))
            pole.addLine(to: CGPoint(x: cg.x, y: cg.y - 10))
            context.stroke(pole, with: .color(.red), lineWidth: 1.5)
            var flag = Path()
            flag.move(to: CGPoint(x: cg.x, y: cg.y - 10))
            flag.addLine(to: CGPoint(x: cg.x + 12, y: cg.y - 6))
            flag.addLine(to: CGPoint(x: cg.x, y: cg.y - 2))
            flag.closeSubpath()
            context.fill(flag, with: .color(.red))
            var line = Path()
            line.move(to: CGPoint(x: centre.x, y: centre.y))
            line.addLine(to: cg)
            context.stroke(line, with: .color(.red.opacity(0.7)), lineWidth: 1)
        case .edgeArrow:
            // The edge-arrow kind is not produced by the
            // adapter (edge arrows are the clamped form of
            // another kind) — this arm is defensive only.
            drawEdgeTriangle(at: cg, into: &context)
        }

        // Edge arrows (§5.5): a marker outside the span is a
        // triangle at the edge circle + a `<N> m` label. The
        // kind's shape is kept in miniature where it matters
        // — waypoint and ping pins keep their flag/pin glyph
        // at the edge (drawn above); avatars keep the
        // triangle, drawn here over the in-map shape.
        if marker.isEdgeClamped, let edge = marker.edgeDistanceMeters {
            switch marker.kind {
            case .friend, .other, .party:
                drawEdgeTriangle(at: cg, into: &context)
            default:
                break
            }
            context.draw(
                Text("\(Int(edge.rounded())) m").font(.caption).foregroundStyle(.secondary),
                at: CGPoint(x: cg.x, y: cg.y + 16))
        }

        // Altitude marks (§4.5): `^` / `v` ride the marker
        // shape, never colour alone.
        if marker.altitudeMark != .none {
            context.draw(
                Text(marker.altitudeMark.glyph).font(.caption.bold()),
                at: CGPoint(x: cg.x, y: cg.y - 14))
        }

        // The selected marker's name — the hover name, as a
        // row selection (keyboard-first: the list, not a
        // hover, is the name's home on macOS).
        if selectedMarkerId == marker.id, let name = marker.name {
            context.draw(
                Text(name).font(.caption),
                at: CGPoint(x: cg.x, y: cg.y + 28))
        }
    }

    private func drawEdgeTriangle(at point: CGPoint, into context: inout GraphicsContext) {
        var triangle = Path()
        triangle.move(to: CGPoint(x: point.x, y: point.y - 7))
        triangle.addLine(to: CGPoint(x: point.x + 7, y: point.y + 6))
        triangle.addLine(to: CGPoint(x: point.x - 7, y: point.y + 6))
        triangle.closeSubpath()
        context.fill(triangle, with: .color(.secondary))
    }
}

// MARK: - Text-mode MARKERS section (spec §10)
//
// Text mode has no rendered map ("no mini-map" — by design,
// not by omission). The U-79 text-mode form is a MARKERS
// section in the MAP tab list: the waypoint + markers with
// distance + bearing as numbers, reusing the nearby list's
// line format — nothing is drawn, nothing is invented as
// ASCII art. The narrator announces the nearest marker + the
// waypoint distance on change (the text-mode spec §16 owns
// the live-region mapping — this section is the rows).

/// The MARKERS section for the text-mode window, reading the
/// same per-session adapter as the minimap window. Nil adapter
/// or disconnected → the honest `Not connected` line.
struct MinimapMarkersSectionView: View {
    @ObservedObject var adapter: MacMinimapSessionAdapter

    var body: some View {
        Section("Markers") {
            if !adapter.isConnected {
                Text("Not connected")
                    .foregroundStyle(.secondary)
            } else if adapter.markerRows.isEmpty && !adapter.hasWaypoint {
                Text("No markers — the list fills as avatars, pings, and party members arrive.")
                    .foregroundStyle(.secondary)
            } else {
                // The radar spatial summary (mirror cycle 81,
                // PR #7) — the same line the minimap window shows
                // above its marker list.
                Text(adapter.radarSummary)
                    .font(.body.monospaced())
                ForEach(adapter.markerRows, id: \.self) { row in
                    Text(row)
                        .font(.body.monospaced())
                }
                if adapter.hasWaypoint {
                    HStack {
                        Button("CLEAR WAYPOINT") {
                            adapter.clearWaypoint()
                        }
                        .help("Clear the waypoint.")
                        // TELEPORT TO WAYPOINT is not offered
                        // here either (D-U79-8) — the row never
                        // offers TELEPORT until the
                        // direct-handle verb lands.
                    }
                }
            }
        }
    }
}
