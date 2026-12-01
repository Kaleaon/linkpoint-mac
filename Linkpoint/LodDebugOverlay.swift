import SwiftUI

// MARK: - Mesh LOD debug overlay (LOD UI, design §6 + lod-ui-spec.md §4) — macOS shell side
//
// The 3D-view LOD debug overlay translated to macOS parameters
// from the Windows session-167 spec (`lod-ui-spec.md` §4) —
// translation, never a copy: a SwiftUI overlay view for a
// desktop world-view window (mouse + keyboard, resizable
// multi-window, menu bar), not a phone HUD. It reads state the
// renderer already carries — it computes nothing new (K-LOD-3):
// the view displays the renderer's resolved detail + the inputs
// the renderer reports, and shows "—" for any input the
// renderer cannot report. It never calls the resolver.
//
// HONEST GATING — read this before wiring the overlay in: there
// is NO Filament world view and NO live ViewerSession in the
// macOS shell yet, so this component exists but is NOT attached
// to a live 3D view. The world view calls `snapshot(...)` on
// the session LOD adapter once it lands and presents this view
// over it; until then the per-object card shows "No selection"
// (G-LOD-4) and the histogram shows "—" before the first frame.
// Nothing here fakes a live view.
//
// The snapshot shape mirrors the spec §6.1 `lp_lod_json`
// payload — `lod_factor`, `draw_distance`, `show_lod_debug`,
// the four-count histogram, the selected object — minus
// `lod_name`, which is omitted until the canonical LOD name
// strings are pinned (O-LOD-UI-2). Until then the card shows
// the detail NUMBER only ("LOD 2"), never a guessed name.
// The histogram counts DRAWN objects only; culled objects
// (beyond draw distance) are not counted and are not a fifth
// row. Zero objects at a detail shows 0, never "—"; before
// the first frame the strip shows "—", not zeros.

/// The live histogram of drawn objects by detail level
/// (0 = lowest, 3 = highest). A value exists only after the
/// renderer has produced a frame — nil before the first frame.
struct MacLodHistogram: Equatable {
    var lowest: Int = 0
    var low: Int = 0
    var medium: Int = 0
    var highLod: Int = 0

    var total: Int { lowest + low + medium + highLod }

    /// "12 · 40 · 88 · 5" — lowest · low · medium · high_lod,
    /// in that order. Zeros are 0, never "—".
    var stripText: String {
        "\(lowest) · \(low) · \(medium) · \(highLod)"
    }
}

/// The selected object's LOD readout as the renderer reports
/// it: the resolved detail (the output) plus the inputs that
/// produced it. An input the renderer cannot report is nil
/// and displays as "—" — the overlay never recomputes it
/// (K-LOD-3). The displayed tan is the RAW tan
/// (lodFactor × radius / distance) at 4 decimals — the
/// resolver's 0.01-rounded tan is what the threshold test
/// uses, and the two differ (spec T11: tan 0.2398 displays
/// "0.2398", not "0.2400").
struct MacLodSelectedReadout: Equatable {
    /// The renderer's resolved detail, 0 = lowest, 3 = highest.
    var detail: Int
    /// Camera distance in metres, as the renderer used it.
    var distance: Float?
    /// Bounding-sphere radius in metres (0.5·|scale|).
    var radius: Float?
    /// Raw tan = (lodFactor × radius) / distance. Nil when the
    /// distance is degenerate (≤ 0 / NaN) — no tan exists to
    /// report, so the row shows "—" instead of an infinity.
    var tan: Float?
    /// The live lodFactor value.
    var lodFactor: Float?

    /// "LOD 2" — the detail NUMBER only. The lodName string is
    /// unpinned (O-LOD-UI-2); no name is shown until it is.
    var detailText: String { "LOD \(detail)" }

    /// "4.2 m" — metres, 1 decimal — or "—".
    var distanceText: String {
        distance.map { String(format: "%.1f m", $0) } ?? "—"
    }

    /// "1.00 m" — metres, 2 decimals — or "—".
    var radiusText: String {
        radius.map { String(format: "%.2f m", $0) } ?? "—"
    }

    /// "0.2398" — 4 decimals — or "—".
    var tanText: String {
        tan.map { String(format: "%.4f", $0) } ?? "—"
    }

    /// "1.00" — 2 decimals — or "—".
    var lodFactorText: String {
        lodFactor.map { String(format: "%.2f", $0) } ?? "—"
    }
}

/// One LOD snapshot as the renderer reports it — the payload
/// the overlay displays. Session state, never persisted: on
/// logout it is gone, and on the next login the overlay starts
/// at "—" until the first frame (spec §7).
struct MacLodSnapshot: Equatable {
    var lodFactor: Float = MacLodSettings.defaultLodFactor
    var drawDistance: Int = MacLodSettings.defaultDrawDistance
    var showLodDebug: Bool = false
    /// Nil before the first frame — the strip shows "—".
    var histogram: MacLodHistogram?
    /// Nil when nothing is selected (or selection does not
    /// exist yet) — the card shows "No selection".
    var selected: MacLodSelectedReadout?
}

// MARK: - The overlay view

/// The mesh LOD debug overlay: a per-selected-object card
/// (resolved detail + the inputs that produced it) above a
/// live detail-histogram strip. The snapshot is polled at 1 Hz
/// (the spec §4.3 rule: never per-frame UI churn, never a 1 Hz
/// event flood — the view re-reads the provider on a 1 s
/// timeline, it does not subscribe to per-frame updates).
/// Read-only: no click-to-force-LOD, no tan or threshold
/// editing (spec §4.4) — the thresholds {0.03, 0.06, 0.24, 3.0}
/// are viewer parity, not user prefs.
struct LodDebugOverlayView: View {
    /// The current snapshot, as the renderer reports it. The
    /// view calls it on appear and once a second after that.
    /// The provider must NOT recompute the detail — it returns
    /// the renderer's resolved detail + reported inputs
    /// (K-LOD-3); the adapter's `snapshot(...)` is that
    /// provider once the world view lands.
    var snapshotProvider: () -> MacLodSnapshot

    var body: some View {
        TimelineView(.periodic(from: Date(), by: 1.0)) { _ in
            let snapshot = snapshotProvider()
            VStack(alignment: .leading, spacing: 8) {
                Text("MESH LOD")
                    .font(.headline)
                selectedCard(snapshot.selected)
                histogramStrip(snapshot.histogram)
            }
            .font(.body.monospaced())
            .padding(8)
            .border(.secondary)
        }
    }

    /// The per-selected-object card. Until selection exists
    /// this shows "No selection" and nothing else (spec §4.2,
    /// G-LOD-4). The rows are the resolver's inputs and output
    /// together, so a tester can see WHY an object is at its
    /// LOD. No hysteresis, no debouncing in the display: a
    /// boundary flicker shows as a flicker (K-LOD-6).
    @ViewBuilder
    private func selectedCard(_ selected: MacLodSelectedReadout?) -> some View {
        if let selected {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 2) {
                GridRow { Text("LOD"); Text(selected.detailText) }
                GridRow { Text("Distance"); Text(selected.distanceText) }
                GridRow { Text("Radius"); Text(selected.radiusText) }
                GridRow { Text("tan"); Text(selected.tanText) }
                GridRow { Text("LOD factor"); Text(selected.lodFactorText) }
            }
        } else {
            Text("No selection")
                .foregroundStyle(.secondary)
        }
    }

    /// The detail histogram strip: "lowest N · low N · medium N
    /// · high_lod N" over DRAWN objects only. "—" before the
    /// first frame — zeros would claim a measurement that has
    /// not happened yet (spec §4.3).
    @ViewBuilder
    private func histogramStrip(_ histogram: MacLodHistogram?) -> some View {
        if let histogram {
            Text(histogram.stripText)
                .help("Drawn objects at each mesh LOD detail — lowest · low · medium · high_lod. Culled objects are not counted.")
        } else {
            Text("—")
                .help("No frame yet — the histogram shows dashes until the renderer reports its first frame.")
        }
    }
}
