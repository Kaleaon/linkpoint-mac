import Foundation
import Observation
import SwiftUI

// MARK: - Asset streaming session adapter (U-69, design §14) — macOS shell side
//
// The shell-side model + UI over the U-69 streaming core
// (`AssetStreaming.swift` is the pure model; this file is
// the per-session adapter, the Diagnostics card, the NETWORK
// Settings pane, and the frame-tick seam). Translates the
// Windows session-180 spec (`u69-asset-streaming-spec.md`,
// §§0–14) into macOS parameters — never a copy of the
// WinUI shapes, never iOS code.
//
// WHERE THE SHELL CANNOT CALL THE CORE (honest record):
// U-69 has no base half — no `lp_streaming_json`, no
// `lp_streaming_fetch_now`, no `lp_streaming_tick` in any
// build (F342.6; the spec's §8 names are proposed-only).
// Until the base claim lands:
//   * the adapter's `snapshot` stays nil — the card shows
//     "—" on every row, never a zero that means "measured
//     zero" (spec §3.2);
//   * `fetchNow` returns `.unsupported` — the on-demand
//     entry points (§4) are contract-only in M2: no 3D view,
//     no prim to drop onto, no drag handle, no "fetch now"
//     affordance, and the double-click has no target;
//   * the frame driver counts frames and sends NOTHING —
//     there is no `lp_streaming_tick` to call and no Timer
//     stands in for the renderer;
//   * the NETWORK pane's Maximum Bandwidth row stays
//     DISABLED (G8 — no base throttle exists) and the Disk
//     Cache Capacity row shows "—" (no base budget is
//     published yet — spec §5.3, cache spec K4).
// The session cycle attaches the live snapshot feed here
// when the core export lands; until then the adapter is the
// model + the honest empty state, and the vectors pin the
// model, not a live feed.
//
// macOS PARAMETERS: the Diagnostics card lives in the
// session window (below the mesh-LOD diagnostics — the
// session window is this tree's diagnostics surface); the
// NETWORK pane is a tab of the menu-bar Settings window
// (⌘,) — keyboard-first, Tab through the rows, Return
// commits a typed value, Escape closes the window (standard
// macOS behaviour, no custom handler). Per-account data
// lives in the app's Application Support container when a
// file ever exists — this cycle writes NO file (spec §6),
// so there is no store here at all. The frame callback is
// CVDisplayLink, not iOS's CADisplayLink.
//
// FIRST XCODE BUILD items: the `lp_streaming_json` /
// `lp_streaming_fetch_now` / `lp_streaming_tick` export
// spellings, the `LinkpointBase` module name, and the
// snapshot's Kotlin→Swift bridging are
// TODO(first-Xcode-build) pins. Nothing here has compiled.

/// The on-demand fetch outcome (spec §4/§8.3): the one-shot
/// `lp_streaming_fetch_now` contract. M2 returns
/// `.unsupported` for every id — the entry points do not
/// exist yet and the base has no call to make. The shell
/// never retries it on a timer; a failed on-demand fetch
/// surfaces through `failure(id)` and the normal retry path,
/// not a second on-demand call.
enum MacStreamingOnDemandResult: Equatable {
    /// Queued or already in flight (the base's request-once
    /// shape: calling twice for the same id while it is
    /// already on-demand in flight returns success with no
    /// second request). Unreachable in M2.
    case queued
    /// Already on-demand in flight — success, no second
    /// request. Unreachable in M2.
    case alreadyInFlight
    /// Not available: in M2 builds, and for non-texture ids
    /// until the mesh/material follow-up lands (O-U69-3);
    /// also the U-60 gate's answer while `noAssetFetch` is
    /// on. The reason is the display string — never a bare
    /// code.
    case unsupported(reason: String)
}

/// The per-session asset-streaming adapter: owns the latest
/// streaming snapshot (nil before the first poll), the
/// capabilities (all false until the base halves land), the
/// on-demand seam, and the diagnostics the session window
/// and the menu bar's GPU menu read. Mirrors the mesh-LOD
/// adapter's shape (`MeshLodSessionAdapter.swift`): one
/// adapter per session, diagnostics as a value, the world
/// view / session cycle feeding it when the feed exists.
@Observable
final class MacAssetStreamingAdapter {
    /// The latest streaming snapshot, or nil before the
    /// first poll (spec §3.2: "—" before the first real
    /// arrival, never a zero that means "measured zero").
    /// A count of 0 after a successful poll is a real zero
    /// (empty queue).
    private(set) var snapshot: MacStreamingSnapshot?

    /// Seconds since the snapshot was polled, or nil before
    /// the first poll. Over 10 s the card shows "—" on every
    /// row with the stale line (spec §3.2, T17).
    private(set) var snapshotAgeSeconds: TimeInterval?

    /// The streaming capabilities (spec §8.1): all false
    /// until the base halves land.
    private(set) var capabilities = MacStreamingCapabilities()

    /// The live diagnostics the session window and GPU menu
    /// read. Updated on every snapshot note.
    private(set) var diagnostics = MacStreamingDiagnostics()

    /// True once the session cycle has attached the live
    /// snapshot feed (the `lp_streaming_json` poll). False
    /// until then — the adapter holds the model only, and
    /// the card says so.
    private(set) var feedAttached: Bool = false

    /// Ingest one polled snapshot (the session cycle's call,
    /// once per second on the Diagnostics timer — spec §3,
    /// D-U69-3: no new event). The snapshot is stored as
    /// polled; staleness is judged from `ageSeconds` at
    /// display time, never by dropping the snapshot here.
    func noteSnapshot(_ snapshot: MacStreamingSnapshot, ageSeconds: TimeInterval) {
        if self.snapshot != snapshot { self.snapshot = snapshot }
        if self.snapshotAgeSeconds != ageSeconds { self.snapshotAgeSeconds = ageSeconds }
        if self.feedAttached != true { self.feedAttached = true }
        refreshDiagnostics()
    }

    /// Attach the live feed (the session cycle's call when
    /// the core export lands). Until this is called the card
    /// is the honest empty state — no snapshot is ever
    /// invented to fill it.
    func attachFeed() {
        if feedAttached != true { feedAttached = true }
        refreshDiagnostics()
    }

    /// The on-demand fetch seam (spec §4/§8.3): one-shot,
    /// idempotent, textures only in M3 (D-U69-7 — a mesh id
    /// returns `.unsupported` until the O-U69-3 follow-up
    /// lands). CONTRACT-ONLY in M2: no 3D view exists, so
    /// there is no entry point to call this from, and no
    /// core call behind it — every call returns
    /// `.unsupported` with the reason, and the caller never
    /// retries on a timer. The cap (D-U69-2: 1 of the
    /// texture gate's 2 slots) is enforced by the base when
    /// the call exists; the shell never enforces a cap it
    /// cannot see.
    func fetchNow(id: String, kind: MacStreamingAssetKind) -> MacStreamingOnDemandResult {
        guard kind == .texture else {
            return .unsupported(reason: "On-demand fetch is textures only — meshes and materials arrive with a later claim (O-U69-3).")
        }
        if snapshot?.noAssetFetch == true {
            return .unsupported(reason: macStreamingGateLine)
        }
        return .unsupported(reason: macStreamingOnDemandHonestLine)
    }

    /// Drop all tracking — logout / session teardown. The
    /// snapshot goes back to nil ("—"), never to a fake zero.
    func reset() {
        if snapshot != nil { snapshot = nil }
        if snapshotAgeSeconds != nil { snapshotAgeSeconds = nil }
        if capabilities != MacStreamingCapabilities() { capabilities = MacStreamingCapabilities() }
        if feedAttached != false { feedAttached = false }
        refreshDiagnostics()
    }

    private func refreshDiagnostics() {
        let next = MacStreamingDiagnostics(
            snapshot: snapshot,
            snapshotAgeSeconds: snapshotAgeSeconds,
            feedAttached: feedAttached)
        if diagnostics != next { diagnostics = next }
    }
}

/// The streaming diagnostics as a value — what the session
/// window and the menu bar's GPU menu read. Never invents a
/// number: every field comes from the adapter's snapshot, and
/// "—" is the value before the first poll (spec §3.2).
struct MacStreamingDiagnostics: Equatable {
    var snapshot: MacStreamingSnapshot?
    var snapshotAgeSeconds: TimeInterval?
    var feedAttached: Bool = false

    /// True while the snapshot is stale (T17): older than 10 s.
    var isStale: Bool {
        guard let age = snapshotAgeSeconds else { return false }
        return snapshot?.isStale(ageSeconds: age) ?? false
    }

    /// "STREAMING — no data yet" / "STREAMING 0 pending · 0 bytes this session" / the stale line.
    var summaryLine: String {
        guard let snapshot else {
            return "Streaming — no data yet: the priority queue has no base half, so the card shows — until the first poll."
        }
        if isStale {
            let age = Int(snapshotAgeSeconds ?? 0)
            return "Streaming data stale — last update \(age)s ago."
        }
        if snapshot.noAssetFetch {
            return "Streaming — \(macStreamingGateLine)."
        }
        return "Streaming \(snapshot.totalPending) pending · \(snapshot.bytesDownloadedSession) bytes this session."
    }

    /// The honest line under the summary: the gate state, the
    /// stale state, or the M2 shape (counts live, budget +
    /// on-demand NOT CONNECTED).
    var detailLine: String {
        guard let snapshot else {
            return "The U-69 priority queue has not landed in the base — TextureFetcher and SculptFetcher are unwired and the queue has no numbers to show. The card fills in when the base claim lands."
        }
        if isStale {
            return "A snapshot older than 10 s shows — on every row. The 1 s poll keeps this rare; a stalled base is visible, not papered over."
        }
        if snapshot.noAssetFetch {
            return "Asset fetching is off (text mode — U-60). The queue is suppressed, not empty — the pending rows show —, not 0. Nearby and scene flows stay alive."
        }
        return "Counts are live; the frame-budget and on-demand rows stay NOT CONNECTED until the priority-queue claim lands. No rate, no ETA, no percentage anywhere — bytes this session only."
    }
}

// MARK: - Frame-contract seam (M3; the world view drives it)

/// The per-frame streaming-tick seam (spec §5.1): one
/// `lp_streaming_tick()` per rendered frame, from the
/// Filament render loop, sharing the tick with U-68's
/// `lp_motion_tick()` — one call per frame, not a second
/// loop, not a timer, not a background thread the shell
/// starts. No Filament world view exists yet, so this driver
/// is the call site the world view will drive — on macOS its
/// frame callback is a CVDisplayLink callback (the same
/// shape the fade piece uses for its frame interval in
/// `LightFade.swift`), not iOS's CADisplayLink.
///
/// THE CALL SITE, for the world view (do not call this from
/// anywhere else — one tick per rendered frame, never per
/// timer, never per event):
/// ```swift
/// // In the world view's CVDisplayLink callback, per frame:
/// streamingDriver.noteFrameRendered()
/// // ...once the core export lands (the §8 C-ABI claim),
/// // the same callback also fires:
/// // lp_streaming_tick(session)   // NO `maxTimeMs`
/// //   argument (D-U69-3 shape) — the budget lives in the
/// //   base claim, and the shell reads `budget_ms` back from
/// //   the snapshot.
/// ```
/// Until then this driver counts frames and sends NOTHING:
/// `ticksSent` stays 0, there is no Timer, no default dt, and
/// no live tick is faked. The pump also drives the priority
/// recompute (camera moved → priorities changed → queue
/// re-sorted) — with no renderer there is no camera to move,
/// so there is nothing to recompute, and the driver claims
/// none of it.
final class MacStreamingFrameDriver {
    /// Frames the world view has rendered since the driver
    /// was created (or last reset). Incremented once per
    /// rendered frame by the CVDisplayLink callback.
    private(set) var framesRendered: Int = 0

    /// Ticks actually sent to the core. 0 until
    /// `lp_streaming_tick` exists — this file never claims a
    /// tick was sent, because none can be.
    private(set) var ticksSent: Int = 0

    /// One rendered frame. Called once per frame by the
    /// world view's CVDisplayLink callback — and nowhere else.
    func noteFrameRendered() {
        framesRendered += 1
    }

    /// True while the core has no `lp_streaming_tick` export
    /// to call (no U-69 surface in base yet). While true,
    /// `noteFrameRendered` is the whole contract: count the
    /// frame, send nothing.
    var tickNotYetAvailable: Bool { true }

    /// Clear the frame count (logout / region change).
    func reset() {
        framesRendered = 0
    }
}

// MARK: - Diagnostics STREAMING card (Diagnostics · 5020, §3)
//
// The one M2-live streaming surface (spec §3.1): a detail
// card below the mesh-LOD diagnostics in the session window,
// fed by `lp_streaming_json` (§8.1), polled on the 1 s
// timer — no new event (diagnostics D1: no 1 Hz event
// flood). Rows in the spec's order; "—" before the first
// real arrival, never a zero that means "measured zero";
// the U-60 gate line when `no_asset_fetch` is on; the stale
// line when the snapshot is older than 10 s. Logged out,
// the card shows the probe section only — in this tree the
// card lives inside the logged-in branch of the session
// window, so it is simply absent while logged out (the
// diagnostics §4 rule: telemetry belongs to the connected
// grid).
//
// What the card does NOT do (spec §3.3): no per-asset list
// (counts + the single top-waiting asset only); no
// "PRIORITISE" button (reprioritization is the camera's
// job); no cache numbers (persistent-cache state belongs
// on the Cache screen — macOS has none yet, so the pointer
// lives here until one lands); COPY TELEMETRY already
// covers this card when the diagnostics snapshot file
// exists.

struct StreamingDiagnosticsView: View {
    var adapter: MacAssetStreamingAdapter

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(macStreamingCardTag) ASSET STREAMING")
                .font(.headline)
            if let snapshot = adapter.snapshot, !adapter.diagnostics.isStale {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow("Textures pending") { Text("\(snapshot.texturesPending)") }
                    GridRow("Meshes pending") { Text("\(snapshot.meshesPending)") }
                    GridRow("Materials pending") { Text("\(snapshot.materialsPending)") }
                    GridRow("Sculpts pending") { Text("\(snapshot.sculptsPending)") }
                    GridRow("Bytes downloaded this session") { Text("\(snapshot.bytesDownloadedSession)") }
                    GridRow("Highest-priority waiting") { Text(topWaitingText(snapshot.topWaiting)) }
                    GridRow("Frame budget") { Text(budgetText(snapshot)) }
                    GridRow("On-demand in flight") { Text(onDemandText(snapshot)) }
                }
                .font(.body.monospaced())
                .textSelection(.enabled)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow("Textures pending") { Text("—") }
                    GridRow("Meshes pending") { Text("—") }
                    GridRow("Materials pending") { Text("—") }
                    GridRow("Sculpts pending") { Text("—") }
                    GridRow("Bytes downloaded this session") { Text("—") }
                    GridRow("Highest-priority waiting") { Text("—") }
                    GridRow("Frame budget") { Text("—") }
                    GridRow("On-demand in flight") { Text("—") }
                }
                .font(.body.monospaced())
                .textSelection(.enabled)
            }
            Text(adapter.diagnostics.summaryLine)
                .foregroundStyle(.secondary)
            Text(adapter.diagnostics.detailLine)
                .foregroundStyle(.secondary)
        }
    }

    /// The top-waiting asset: short UUID + kind + virtual
    /// size (spec §3.1); "—" when the queue is empty. The
    /// discard pair rides here when refinement lands (T19);
    /// until then the row shows the size only.
    private func topWaitingText(_ top: MacStreamingTopWaiting?) -> String {
        guard let top else { return "—" }
        let size = String(format: "%.0f", top.virtualSize)
        if let requested = top.requestedDiscard, let decoded = top.decodedDiscard {
            let refining = decoded > requested ? " (refining)" : ""
            return "\(top.id) · \(top.kind.rawValue) · \(size) px · discard \(decoded)/\(requested)\(refining)"
        }
        return "\(top.id) · \(top.kind.rawValue) · \(size) px"
    }

    /// The budget row: "—" + the honest line until the pump
    /// lands (spec §3.1); the count of overruns is shown
    /// once the pump exists — a pump that always overruns is
    /// a base bug the card makes visible, never clamped to
    /// zero.
    private func budgetText(_ snapshot: MacStreamingSnapshot) -> String {
        guard let budgetMs = snapshot.budgetMs else {
            return "— · \(macStreamingBudgetHonestLine)"
        }
        return "\(budgetMs) ms · \(snapshot.budgetOverrunsSession) overruns this session"
    }

    /// The on-demand row: "—" until on-demand lands (spec
    /// §3.1); the in-flight count against the cap once it
    /// does.
    private func onDemandText(_ snapshot: MacStreamingSnapshot) -> String {
        if !adapter.capabilities.onDemand {
            return "— · \(macStreamingOnDemandHonestLine)"
        }
        return "\(snapshot.onDemandInFlight) / \(snapshot.onDemandCap) in flight"
    }
}

// MARK: - Settings NETWORK pane (menu-bar Settings window, keyboard-first)
//
// macOS parameters: this is the NETWORK pane of the app's
// Settings window (opened from the menu bar, ⌘, — the iOS
// app has no menu bar and no Settings window; its network
// UI is a Preferences screen instead). Mouse + keyboard
// first: Tab moves through the controls in order, Return
// commits a typed value, Escape closes the Settings window
// (standard macOS behaviour). Disabled rows are skipped by
// Tab; there are no touch targets, no safe areas, no sheets
// — a resizable desktop window pane, like the rest of the
// app's settings.
//
// M2 SHAPE (spec §6/§9): NO new rows — the Maximum Bandwidth
// row stays DISABLED (settings spec G8 — no base throttle
// exists). The Disk Cache Capacity row shows the stored cache
// budget (mirror cycle 75 — the persistent-cache claim landed
// at shell level: `MacDiskCache` + `MacAssetCacheManager` +
// the CACHE pane own the budget now; the row is display-only
// here, read from the cache store — the pane still takes no
// onChange and writes no file). When the base cache claim
// lands, the row shows the base-published budget instead;
// until then the shell store is the honest value.
//
// The view takes the cache store read-only: it displays the
// stored limit and points at the CACHE pane for changes.

struct NetworkSettingsView: View {
    var cacheStore: MacCacheSettingsStore

    var body: some View {
        Form {
            Section("Network") {
                TextField("Maximum Bandwidth", text: .constant("—"))
                    .disabled(true)
                    .help("The viewer's Maximum Bandwidth (kbps). Disabled — no base throttle exists yet, so there is nothing honest to set.")
                TextField("Disk Cache Capacity", text: .constant(MacAssetCacheManager.formatMbBudget(cacheStore.settings.totalLimitMb)))
                    .disabled(true)
                    .help("The viewer's Disk Cache Capacity — the stored total cache budget. Set it on the CACHE pane; the base publishes no budget yet, so the shell store is the value.")
                Text("Maximum Bandwidth stays DISABLED — the streaming card on Diagnostics · 5020 shows the queue until the bandwidth-adaptation claim lands (U-69 §5.3). Disk Cache Capacity is set on the CACHE pane (mirror cycle 75).")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("No rate, no ETA, no percentage anywhere — the streaming card shows bytes downloaded this session only. A rate computed from two polls by the shell would be an invention, not a measurement.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section {
                Text("Display only in M2: the bandwidth row is disabled and the cache row shows the stored budget — no settings file is written by this pane, and the section reports streaming false until the priority queue lands. \(macStreamingCachePointerLine)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } footer: {
                Text("Asset streaming (U-69): the queue orders by on-screen pixel area with boost classes breaking ties; priorities re-set live as the camera moves. The card on Diagnostics · 5020 is the detail surface.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 320)
    }
}
