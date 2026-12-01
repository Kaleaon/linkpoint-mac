import Foundation

// MARK: - Smooth asset streaming, priority + LOD — the streaming half (U-69, design §14)
//
// A pure-Swift mirror of the Windows session-180 spec
// (`u69-asset-streaming-spec.md`, §§0–14, 840 lines — read in
// full this cycle) + the Apple session-342 survey
// (`session342-u69-survey.md`, F342.1–F342.8) + design §14
// U-69 (:2346-2380). The spec is the authority; this file
// translates it into macOS parameters and never re-decides it.
//
// WHAT U-69 IS, STREAMING HALF ONLY (spec §§2/6, D-U69-6):
// the official viewer orders its texture fetch queue by ONE
// number — on-screen pixel area (`mMaxVirtualSize`, F342.2) —
// with boost classes breaking ties, reprioritizes live as the
// camera moves, and serves only the highest-priority request
// (F342.1: a priority queue, not a FIFO). Textures arrive
// coarse and refine as they grow on screen (discard levels,
// F342.3); meshes fetch header-first, then only the byte
// range of the LOD the camera needs (F342.4); a frame-budget
// pump (`update(maxTimeMs)`) caps streaming work per frame
// so a loading region never freezes the frame (F342.1);
// user-requested textures jump the queue (Firestorm
// on-demand, F342.5). The LOD half is NOT this file — the
// resolver, the LOD Settings section and the debug overlay
// live in `MeshLod.swift` / `LodSettings.swift` /
// `LodDebugOverlay.swift` (mirror cycles 13/14); this file
// cross-references them and covers the streaming/priority
// half only.
//
// NO BASE SURFACE (this cycle): U-69 has no base-side
// landing — the fetchers are FIFO, priority-free and
// LOD-blind at fetch time (F342.6): `TextureFetcher` is a
// `Semaphore(2)` FIFO with `request(id)` only, `MeshFetcher`
// / `MaterialFetcher` / `SculptFetcher` the same request-once
// shape, zero `updatePriority` / `maxVirtualSize` /
// `virtualSize` / `BOOST_` hits in commonMain, and
// `TextureFetcher` / `SculptFetcher` are unwired (K-U69-1).
// The shell piece here is the model + UI over a core that
// does not exist yet — the adapter (`AssetStreamingSession
// Adapter.swift`) records honestly where the shell cannot
// call the core, and nothing here fakes a queue, a pump, or
// a rate.
//
// THE C-ABI PROPOSALS (spec §8, proposed-only — NOT frozen,
// NOT called): `lp_streaming_json` + `lp_streaming_
// capabilities_json` (2 getters, §8.1) and
// `lp_streaming_fetch_now` + `lp_streaming_tick` (2 actions,
// §8.3). COUNT DISCREPANCY, recorded not resolved: the
// spec's §8/§8.4 arithmetic counts U-69 as +3 (2 getters +
// 1 action, 152 → 163 proposed max on the Session 179
// counting) while §8.3 defines TWO actions — the tick is
// the extra name. The B8 claim pre-stage owns the running
// proposed total (G-U69-8) and must settle whether the tick
// is the +1 action and fetch-now rides another claim, or
// the total is 164. Nothing in this file calls any of these
// names — they are recorded in
// `docs/ASSET-STREAMING-MACOS.md` §8, and the first Xcode
// build must confirm the module name + export spellings
// before any call is written.
//
// macOS PARAMETERS (translation, never an iOS copy):
// - Mouse + keyboard input, multi-window resizable desktop
//   UI, menu bar, macOS entitlements/sandbox and file-access
//   conventions. The Diagnostics surface is a card in the
//   session window (the macOS diagnostics surface — the iOS
//   app shows it on a Diagnostics screen instead); the
//   Settings surface is a NETWORK pane of the menu-bar
//   Settings window (⌘,) — the iOS app has no menu bar and
//   no Settings window.
// - Keyboard-first: Tab moves through the controls in order,
//   Return commits a typed value, Escape closes the Settings
//   window (standard macOS behaviour). Disabled rows are
//   skipped by Tab; nothing here is a touch target, there
//   are no safe areas, no sheets.
// - No file is written in M2 (spec §6): the card, the pill
//   and the on-demand action write no per-account file. The
//   persistent-cache file (§5.3) is the follow-up claim's
//   storage, not this file's.
// - The frame callback is CVDisplayLink, not iOS's
//   CADisplayLink (see `LightFade.swift` — the fade piece's
//   frame-interval shape, reused here for the tick seam).
//
// FIRST XCODE BUILD items: this file is Foundation only, no
// bridge — but the module name, the framework link, and every
// core-export spelling (`lp_streaming_json`, the §8
// capabilities/action names) are TODO(first-Xcode-build)
// pins. Nothing here has compiled.
//
// Scope guards (spec §2, design §14 (7) — enforced in the
// core, restated here so the shell never asks for an
// exception): priority orders, never drops; demotion is
// delay, never a drop, unless the object left the region
// (the one cancellation the design allows); on-demand bursts
// are capped so they never starve the scene queue; the U-60
// `noAssetFetch` gate is the same seam (priority zero).

/// The one capabilities key for the whole streaming section
/// (spec §8.1/§9, D-U69-3 — the milestone-true rule: a key is
/// true only when the capability is live in the running
/// build, never when it is specced). `false` in M2, `true` at
/// the U-69 milestone with a live session.
let macAssetStreamingAvailable: Bool = false

/// The streaming card's tag (spec §3.1): the Diagnostics
/// screen's LCARS label pattern, kept; the number is
/// spec-assigned, not a canonical screen code.
let macStreamingCardTag = "[NET-03-STRM]"

/// The on-demand honest-limit sentence (spec §4), verbatim
/// wherever the shell describes on-demand (the Inventory drag
/// hint in M3, the 3D-view tooltip). The Firestorm 15–30 s →
/// 2 s figure is a 2021 measurement on another viewer, never
/// a Linkpoint promise — it appears in the spec as a
/// citation, never in UI copy.
let macStreamingOnDemandHonestLine = "On-demand fetch jumps the queue; it cannot make the grid serve faster."

/// The U-60 gate line (spec §3.2, O-U69-2): if U-60's option
/// is named differently when it lands, this line follows the
/// landed name — the shell does not coin the option's display
/// name here.
let macStreamingGateLine = "Asset fetching off (text mode — U-60)"

/// The frame-budget pump's honest line (spec §3.1): the
/// budget row stays NOT CONNECTED until the pump lands.
let macStreamingBudgetHonestLine = "Frame-budget pump arrives with the priority queue (U-69 base claim)"

/// The on-demand row's honest line (spec §3.1): the row
/// stays NOT CONNECTED until on-demand lands.
let macStreamingOnDemandHonestLine = "On-demand fetch arrives with the 3D view (M3)"

/// The cache/bandwidth pointer (spec §9): the Cache screen's
/// rows stay NOT CONNECTED until their fetchers are wired,
/// and the Settings Maximum Bandwidth row stays DISABLED
/// until the bandwidth-adaptation claim lands (spec §5.3).
/// macOS has no Cache screen yet — the pointer lives on the
/// STREAMING card and in the NETWORK pane until one lands.
let macStreamingCachePointerLine = "Streaming priority for these rows is the U-69 surface — the rows stay NOT CONNECTED until their fetchers are wired."

// MARK: - The priority model (spec §2)

/// The asset kinds the queue carries (spec §8.1
/// `top_waiting.kind`): texture | mesh | material | sculpt.
enum MacStreamingAssetKind: String, CaseIterable, Equatable {
    case texture
    case mesh
    case material
    case sculpt
}

/// The boost classes (spec §2, D-U69-1): ON_DEMAND > AVATAR >
/// UI > WORLD. Shell-side ordering classes until the landing
/// pins the official `EBoostLevel` enum (G-U69-1 — the enum
/// members are unpinned, `llgltexture.h` 404'd in the
/// survey); if the official enum has more members the table
/// extends, it does not re-derive. Boost breaks ties; it
/// never overrides virtual size (T3).
enum MacStreamingBoostClass: Int, CaseIterable, Comparable, Equatable {
    case world = 0
    case ui = 1
    case avatar = 2
    case onDemand = 3

    static func < (lhs: MacStreamingBoostClass, rhs: MacStreamingBoostClass) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// The display label (spec §2): the class name, never a
    /// wire value.
    var label: String {
        switch self {
        case .world: return "WORLD"
        case .ui: return "UI"
        case .avatar: return "AVATAR"
        case .onDemand: return "ON_DEMAND"
        }
    }
}

/// The priority model as pure functions — no session, no
/// I/O. Virtual size is the ordering key; boost is the
/// tie-breaker; distance is already inside the number.
enum MacStreamingPriority {
    /// A texture's virtual size: the pixel area it occupies
    /// on screen (spec §2, T1). A 1024×1024 texture drawn at
    /// 256×256 screen px has virtual size 65,536 px.
    static func virtualSize(screenWidthPx: Double, screenHeightPx: Double) -> Double {
        screenWidthPx * screenHeightPx
    }

    /// Distance scaling (spec §2, T2): the same object at
    /// twice the distance occupies a quarter of the area
    /// (1/d²). `distanceFactor` is the distance multiplier
    /// (2 = twice as far); the shell never computes a
    /// separate "distance priority".
    static func virtualSizeAtDistance(_ virtualSize: Double, distanceFactor: Double) -> Double {
        virtualSize / (distanceFactor * distanceFactor)
    }

    /// True when a request with (`virtualSize`, `boost`)
    /// outranks one with (`otherVirtualSize`, `otherBoost`)
    /// (spec §2, T3): the larger virtual size wins; at equal
    /// virtual size the higher boost class wins. An avatar
    /// texture at 65,536 px outranks a world texture at
    /// 65,536 px; a world texture at 262,144 px outranks an
    /// avatar texture at 65,536 px — boost breaks ties, it
    /// does not override size.
    static func outranks(
        virtualSize: Double, boost: MacStreamingBoostClass,
        otherVirtualSize: Double, otherBoost: MacStreamingBoostClass
    ) -> Bool {
        if virtualSize != otherVirtualSize { return virtualSize > otherVirtualSize }
        return boost > otherBoost
    }
}

// MARK: - Discard refinement (spec §5.2)

/// Discard levels are the texture LOD (F342.3): a texture
/// first arrives coarse and refines as it grows on screen.
/// Discard is halving per level (spec §5.2, T4): 1024 → 512
/// is 1 level, → 256 is 2, → 128 is 3; 2048 → 512 is 2.
/// Discard is a level count, never a pixel count.
enum MacStreamingDiscard {
    /// The discard levels between `fromPixels` and
    /// `toPixels` (the halving loop). 0 when the target is
    /// already reached or coarser than the start.
    static func levels(fromPixels: Int, toPixels: Int) -> Int {
        guard fromPixels > toPixels, toPixels > 0 else { return 0 }
        var levels = 0
        var current = fromPixels
        while current > toPixels {
            current /= 2
            levels += 1
        }
        return levels
    }
}

// MARK: - Frame budget + on-demand cap (spec §§4–5.1)

/// The frame-budget pump's arithmetic (spec §5.1, T5). The
/// budget value itself is the base claim's number, not this
/// file's — the shell displays `budget_ms` from the
/// snapshot, never a hardcoded 8. The 2 ms/request figure
/// is illustrative (T5's arithmetic, not a measurement).
enum MacStreamingFrameBudget {
    /// Requests served per pump at `budgetMs` with
    /// `msPerRequest` per request (T5: 8 ms budget, 2 ms per
    /// request → 4 requests per pump). 0 when the budget
    /// cannot serve even one request.
    static func requestsPerPump(budgetMs: Double, msPerRequest: Double) -> Int {
        guard msPerRequest > 0 else { return 0 }
        return Int(budgetMs / msPerRequest)
    }

    /// Frames needed to drain `requestCount` requests at
    /// `perPump` per frame (T5: a 200-texture region-entry
    /// burst at 4 per frame needs ≥ 50 frames). `Int.max`
    /// when the pump serves nothing and there is anything to
    /// drain — the burst never drains, and the card must show
    /// that, not a fake number.
    static func framesToDrain(requestCount: Int, perPump: Int) -> Int {
        if requestCount <= 0 { return 0 }
        guard perPump > 0 else { return Int.max }
        return (requestCount + perPump - 1) / perPump
    }
}

/// The on-demand cap (spec §4, D-U69-2, T6): 1 on-demand
/// slot of the texture gate's 2 — with the gate at
/// `Semaphore(2)`, the scene queue always keeps ≥ 1 slot.
/// The cap value is this spec's number, revisable at the
/// landing if the base claim changes the gate size; the
/// *rule* (scene keeps a slot) is not revisable.
enum MacStreamingOnDemand {
    /// The texture gate's slots (`TextureFetcher`
    /// `Semaphore(2)`, F342.6).
    static let textureGateSlots = 2
    /// The on-demand cap: 1 of the gate's 2 slots (D-U69-2).
    static let cap = 1

    /// Scene-queue slots kept free by the cap (T6: 2 − 1 = 1).
    /// A burst of 5 on-demand requests therefore has at most
    /// 1 in flight and 4 waiting on-demand — still ahead of
    /// the scene queue in order, never ahead of it in
    /// concurrency.
    static var sceneSlotsKept: Int { textureGateSlots - cap }

    /// On-demand requests in flight for a burst of
    /// `requested` (at most the cap).
    static func inFlight(requested: Int) -> Int {
        min(max(requested, 0), cap)
    }
}

// MARK: - Snapshot + capabilities (spec §8.1)

/// The top-waiting asset (spec §8.1 `top_waiting`): asset id
/// (short UUID) + kind + virtual size, with the requested vs
/// decoded discard reported separately when refinement
/// lands (T19). Null when the queue is empty.
struct MacStreamingTopWaiting: Equatable {
    var id: String
    var kind: MacStreamingAssetKind
    var virtualSize: Double
    /// The discard the queue asked for; null until
    /// refinement lands (§5.2).
    var requestedDiscard: Int?
    /// The discard actually decoded; null until refinement
    /// lands. A texture whose decoded discard is coarser
    /// than requested is mid-refinement, not broken.
    var decodedDiscard: Int?

    /// True while the texture is mid-refinement: decoded
    /// coarser than requested (T19). False when either
    /// number is missing — the two are never merged into one
    /// "quality" figure.
    var isMidRefinement: Bool {
        guard let requested = requestedDiscard, let decoded = decodedDiscard else { return false }
        return decoded > requested
    }
}

/// The streaming snapshot (spec §8.1 `lp_streaming_json`):
/// flat snake_case keys, counts as queue lengths, never
/// estimates. `budget_ms` is null until the pump lands; the
/// discard fields are null until refinement lands;
/// `top_waiting` is null when the queue is empty. The
/// adapter holds this as an Optional — nil before the first
/// poll means "—", never a zero that means "measured zero"
/// (spec §3.2).
struct MacStreamingSnapshot: Equatable {
    var texturesPending: Int = 0
    var meshesPending: Int = 0
    var materialsPending: Int = 0
    var sculptsPending: Int = 0
    var bytesDownloadedSession: Int = 0
    var topWaiting: MacStreamingTopWaiting?
    var budgetMs: Int?
    var budgetOverrunsSession: Int = 0
    var onDemandInFlight: Int = 0
    var onDemandCap: Int = MacStreamingOnDemand.cap
    /// The U-60 gate state, from the same snapshot (spec
    /// §3.2): the shell never infers it from the zeros.
    var noAssetFetch: Bool = false

    /// The pill count (spec §7, T20): textures + meshes +
    /// materials + sculpts. 12 + 5 + 3 + 0 = 20.
    var totalPending: Int {
        texturesPending + meshesPending + materialsPending + sculptsPending
    }

    /// The staleness rule (diagnostics §5, spec §3.2, T17):
    /// a snapshot older than 10 s shows "—" on every row.
    static let stalenessSeconds: TimeInterval = 10

    /// The Diagnostics 1 s poll cadence (spec §3, D-U69-3):
    /// the card + pill poll on the 1 s timer — no new event.
    static let pollIntervalSeconds: TimeInterval = 1

    /// True when the snapshot is older than the staleness
    /// rule (T17). The 1 s poll keeps this rare; a stalled
    /// base is visible, not papered over.
    func isStale(ageSeconds: TimeInterval) -> Bool {
        ageSeconds > Self.stalenessSeconds
    }
}

/// The streaming capabilities (spec §8.1
/// `lp_streaming_capabilities_json` + §9 settings JSON):
/// flat snake_case booleans, every key false until its base
/// half lands. `mesh_lod_fetch` flips with the Session 169
/// base claim, not with this spec. The milestone-true rule
/// (Session 172 pattern): a key is true only when the
/// capability is live in the running build, never when it is
/// specced.
struct MacStreamingCapabilities: Equatable {
    var priorityQueue: Bool = false
    var liveReprioritization: Bool = false
    var onDemand: Bool = false
    var discardRefinement: Bool = false
    var frameBudgetPump: Bool = false
    var persistentCache: Bool = false
    var bandwidthAdaptation: Bool = false
    var meshLodFetch: Bool = false
    /// The settings JSON key (spec §9): `"streaming": false`
    /// — the streaming card is M2-live for counts; the key
    /// flips when the priority queue lands.
    var streaming: Bool = false
}
