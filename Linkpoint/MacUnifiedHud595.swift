import Foundation

// Mirror cycle 595 (macOS): unified HUD presentation contract,
// translated from Android PR #842 (merge e9ac03e4, head 0024513a)
// into macOS parameters. Policy only — no live renderer consumes
// this yet (HudPlacement.swift still carries the legacy
// bounds-normalized fit; wiring is G-595-1). UNVERIFIED-ON-APPLE.
//
// Origin semantics mirrored:
//  * Native SL HUD space: no linkset-bounds normalization. 1.0 SL
//    HUD metre = 2.0 orthographic view units = full window height
//    at userScale 1, so scripted llSetPos/llSetScale minimize and
//    slide animations keep their authored size and position
//    relative to the attachment-point anchor.
//  * Axis map SL (x, y, z) -> screen (-y, z, -x); x-depth is
//    compressed into a bounded Z slab thinner than the inter-HUD
//    layer step, preserving intra-HUD depth order.
//  * One projection matrix drives drawing, mouse picking, and
//    projected hovertext, so they can never disagree.
//  * Animated-texture HUD faces get per-prim isolated material
//    instances (no HUD exclusion), retired on rebuild/detach.
//  * Snapshot capture temporarily suppresses all visible HUDs and
//    restores the exact prior order/active target without touching
//    the manually-hidden set.
//  * Stereo preview blocks HUD click/grab dispatch.
//
// macOS translation (never an Android/iOS copy): the viewport is a
// resizable desktop window, so aspect comes from the window's
// content size in points and is recomputed on resize; edge padding
// is where the menu bar / toolbar / Dock-side insets land; picking
// is a mouse click in window points, not a touch; suppression and
// visibility state are per window (multi-window), keyed by the
// caller, not a single global list.
//
// Defects in the origin deliberately NOT copied:
//  * Non-finite prim position/scale was clamped to 0, teleporting
//    the prim to the HUD origin and corrupting extents. Here such
//    prims are dropped and counted, never relocated.
//  * Negative scale magnitudes passed the clamp. Here scale
//    magnitude is absolute-valued with the sign reported, and a
//    zero/non-finite scale drops the prim.
//  * fitScale(extents:) silently ignored its extents argument.
//    Here the native scale function takes no extents at all.
//  * A negative userScale silently clamped to the positive floor
//    (flipping intent); NaN became 1. Here invalid userScale is a
//    typed rejection the caller must surface.
//  * Restore invented an active target (last visible) when the
//    snapshot had none or it was filtered out, and an empty worn
//    set disabled filtering so detached HUDs resurrected. Here
//    restore never invents an active target, filtering always
//    applies against the current worn set, and snapshots are
//    single-use with a generation check.
//  * Hovertext used unclamped live scale and pinned the label to
//    the prim's top edge inside the window. Here corners come
//    from sanitized extents and the label anchors above the prim,
//    clamped into the window.

struct MacHudVec595: Equatable {
    var x: Float
    var y: Float
    var z: Float
}

struct MacHudExtents595: Equatable {
    var min: MacHudVec595
    var max: MacHudVec595
    var sizeX: Float { max.x - min.x }
}

/// One HUD prim as the shell knows it: placement in HUD space
/// (relative to the HUD root, root included) plus authored scale.
struct MacHudPrim595 {
    var localId: UInt64
    var position: MacHudVec595
    var scale: MacHudVec595
    var hoverText: String?
    var hoverAlpha: Float
    var isWaterMarker: Bool
    var hasAnimatedTexture: Bool
}

enum MacHudScaleResult595: Equatable {
    case ok(Float)
    case rejected
}

enum MacUnifiedHud595 {
    /// 1.0 SL HUD metre spans the full window height ([-1, +1]).
    static let nativeHudScale: Float = 2
    static let minUserScale: Float = 0.05
    static let maxUserScale: Float = 10
    /// Scripted llSetPos/llSetScale coordinates beyond this are
    /// clamped per axis (finite values only; non-finite drops).
    static let maxExtentCoord: Float = 64
    static let layerZStep: Float = 0.02
    /// Z-slab thickness per HUD, thinner than the layer step.
    static let layerZSlab: Float = 0.01
    static let maxEdgePadding: Float = 0.35

    // MARK: Sanitizing

    static func clampCoord(_ v: Float) -> Float? {
        guard v.isFinite else { return nil }
        return min(max(v, -maxExtentCoord), maxExtentCoord)
    }

    /// Sanitized (position, |scale|, wasNegativeScale), or nil when
    /// the prim must be dropped (non-finite position/scale, or a
    /// zero scale axis). Never relocates a prim to the origin.
    static func sanitize(_ p: MacHudPrim595)
        -> (position: MacHudVec595, scale: MacHudVec595, negative: Bool)? {
        guard let px = clampCoord(p.position.x),
              let py = clampCoord(p.position.y),
              let pz = clampCoord(p.position.z),
              p.scale.x.isFinite, p.scale.y.isFinite, p.scale.z.isFinite
        else { return nil }
        let negative = p.scale.x < 0 || p.scale.y < 0 || p.scale.z < 0
        let s = MacHudVec595(
            x: min(abs(p.scale.x), maxExtentCoord),
            y: min(abs(p.scale.y), maxExtentCoord),
            z: min(abs(p.scale.z), maxExtentCoord))
        guard s.x > 0, s.y > 0, s.z > 0 else { return nil }
        return (MacHudVec595(x: px, y: py, z: pz), s, negative)
    }

    /// Axis-aligned extents over sanitized prim boxes (rotation is
    /// the renderer's concern; the contract bounds the unrotated
    /// box, matching the origin's corner walk for identity roots).
    /// Returns nil when no prim survives; dropped/negative counts
    /// are reported, never silently absorbed.
    static func extents(_ prims: [MacHudPrim595])
        -> (extents: MacHudExtents595, dropped: Int, negativeScale: Int)? {
        var lo: MacHudVec595?
        var hi: MacHudVec595?
        var dropped = 0
        var negative = 0
        for p in prims {
            guard let s = sanitize(p) else {
                dropped += 1
                continue
            }
            if s.negative { negative += 1 }
            let half = MacHudVec595(x: s.scale.x / 2, y: s.scale.y / 2,
                                    z: s.scale.z / 2)
            let a = MacHudVec595(x: s.position.x - half.x,
                                 y: s.position.y - half.y,
                                 z: s.position.z - half.z)
            let b = MacHudVec595(x: s.position.x + half.x,
                                 y: s.position.y + half.y,
                                 z: s.position.z + half.z)
            if let curLo = lo, let curHi = hi {
                lo = MacHudVec595(x: min(curLo.x, a.x),
                                  y: min(curLo.y, a.y),
                                  z: min(curLo.z, a.z))
                hi = MacHudVec595(x: max(curHi.x, b.x),
                                  y: max(curHi.y, b.y),
                                  z: max(curHi.z, b.z))
            } else {
                lo = a
                hi = b
            }
        }
        guard let lo, let hi else { return nil }
        return (MacHudExtents595(min: lo, max: hi), dropped, negative)
    }

    // MARK: Native scale + anchor

    /// Native HUD-to-view scale. Takes no extents: bounds never
    /// normalize the authored size. Invalid userScale (non-finite
    /// or <= 0) is rejected, not silently repaired; finite values
    /// clamp into [minUserScale, maxUserScale].
    static func nativeScale(userScale: Float) -> MacHudScaleResult595 {
        guard userScale.isFinite, userScale > 0 else { return .rejected }
        let clamped = min(max(userScale, minUserScale), maxUserScale)
        return .ok(clamped * nativeHudScale)
    }

    static func safeAspect(windowWidthPoints: Float,
                           windowHeightPoints: Float) -> Float? {
        guard windowWidthPoints.isFinite, windowHeightPoints.isFinite,
              windowWidthPoints > 0, windowHeightPoints > 0
        else { return nil }
        return max(windowWidthPoints / windowHeightPoints, 0.1)
    }

    /// Attachment anchor in view units (x in [-aspect, aspect],
    /// y in [-1, 1]). anchorY/anchorZ are the point's authored
    /// offsets (+y left, +z up, origin convention: +/-0.5 at the
    /// edges); padding fractions are the macOS insets (menu bar /
    /// toolbar at top, Dock side, etc.), clamped to maxEdgePadding.
    /// Non-finite inputs reject instead of defaulting to centre.
    static func anchorView(anchorY: Float, anchorZ: Float,
                           aspect: Float, paddingH: Float,
                           paddingTop: Float, paddingBottom: Float)
        -> (x: Float, y: Float)? {
        guard anchorY.isFinite, anchorZ.isFinite, aspect.isFinite,
              aspect > 0, paddingH.isFinite, paddingTop.isFinite,
              paddingBottom.isFinite
        else { return nil }
        let ph = min(max(paddingH, 0), maxEdgePadding)
        let pt = min(max(paddingTop, 0), maxEdgePadding)
        let pb = min(max(paddingBottom, 0), maxEdgePadding)
        // Origin formula: zero padding reduces to
        // (-anchorY * aspect, anchorZ); padding pulls edge anchors
        // inward and gently re-centres a vertically centred HUD.
        let x: Float
        if anchorY > 0 {
            x = (-anchorY + ph) * aspect
        } else if anchorY < 0 {
            x = (-anchorY - ph) * aspect
        } else {
            x = 0
        }
        let y: Float
        if anchorZ > 0 {
            y = anchorZ - pt
        } else if anchorZ < 0 {
            y = anchorZ + pb
        } else {
            y = (pb - pt) * 0.5
        }
        return (x, y)
    }

    // MARK: Fit matrix + picking (one matrix, both directions)

    /// Column-major HUD-space -> view-space matrix (Filament/Metal
    /// order): viewX = -s*p.y - offsetH + anchorX,
    /// viewY = s*p.z + offsetV + anchorY,
    /// viewZ = -depthScale*(p.x - extents.min.x) + zOffset, with
    /// depth compressed into the layer slab. Nil on any invalid
    /// input — the caller keeps the last good matrix.
    static func fitMatrix(extents: MacHudExtents595, userScale: Float,
                          offsetH: Float, offsetV: Float,
                          anchorY: Float, anchorZ: Float,
                          aspect: Float, layerIndex: Int,
                          paddingH: Float, paddingTop: Float,
                          paddingBottom: Float) -> [Float]? {
        guard case .ok(let s) = nativeScale(userScale: userScale),
              offsetH.isFinite, offsetV.isFinite, layerIndex >= 0,
              let anchor = anchorView(anchorY: anchorY, anchorZ: anchorZ,
                                      aspect: aspect, paddingH: paddingH,
                                      paddingTop: paddingTop,
                                      paddingBottom: paddingBottom)
        else { return nil }
        let sizeX = max(extents.sizeX, 0)
        let depthScale = sizeX > layerZSlab ? layerZSlab / sizeX : 1
        let zOffset = Float(layerIndex) * layerZStep
        var m = [Float](repeating: 0, count: 16)
        m[0] = 0; m[1] = 0; m[2] = -depthScale; m[3] = 0
        m[4] = -s; m[5] = 0; m[6] = 0; m[7] = 0
        m[8] = 0; m[9] = s; m[10] = 0; m[11] = 0
        m[12] = -offsetH + anchor.x
        m[13] = offsetV + anchor.y
        m[14] = depthScale * extents.min.x + zOffset
        m[15] = 1
        return m
    }

    static func apply(_ m: [Float], _ p: MacHudVec595) -> MacHudVec595 {
        MacHudVec595(
            x: m[0] * p.x + m[4] * p.y + m[8] * p.z + m[12],
            y: m[1] * p.x + m[5] * p.y + m[9] * p.z + m[13],
            z: m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14])
    }

    /// Mouse pick ray in HUD space for a click at window points
    /// (origin top-left, macOS view coordinates): the exact inverse
    /// of fitMatrix's y/z mapping, origin 1 m in front of the
    /// nearest face, direction +x (into the HUD). Nil outside the
    /// window or on invalid input — a click in the menu bar /
    /// toolbar inset never becomes a HUD pick.
    static func pickRay(clickXPoints: Float, clickYPoints: Float,
                        windowWidthPoints: Float,
                        windowHeightPoints: Float,
                        extents: MacHudExtents595, userScale: Float,
                        offsetH: Float, offsetV: Float,
                        anchorY: Float, anchorZ: Float,
                        paddingH: Float, paddingTop: Float,
                        paddingBottom: Float)
        -> (origin: MacHudVec595, direction: MacHudVec595)? {
        guard clickXPoints.isFinite, clickYPoints.isFinite,
              offsetH.isFinite, offsetV.isFinite,
              let aspect = safeAspect(windowWidthPoints: windowWidthPoints,
                                      windowHeightPoints: windowHeightPoints),
              clickXPoints >= 0, clickXPoints <= windowWidthPoints,
              clickYPoints >= 0, clickYPoints <= windowHeightPoints,
              case .ok(let s) = nativeScale(userScale: userScale),
              let anchor = anchorView(anchorY: anchorY, anchorZ: anchorZ,
                                      aspect: aspect, paddingH: paddingH,
                                      paddingTop: paddingTop,
                                      paddingBottom: paddingBottom)
        else { return nil }
        let viewX = (clickXPoints / windowWidthPoints * 2 - 1) * aspect
        let viewY = 1 - clickYPoints / windowHeightPoints * 2
        let y = -(viewX - anchor.x + offsetH) / s
        let z = (viewY - anchor.y - offsetV) / s
        return (MacHudVec595(x: extents.min.x - 1, y: y, z: z),
                MacHudVec595(x: 1, y: 0, z: 0))
    }

    // MARK: Hovertext projection

    struct HoverLabel: Equatable {
        var localId: UInt64
        var text: String
        /// Window points, anchored above the prim, clamped inside.
        var xPoints: Float
        var yPoints: Float
        var layerIndex: Int
    }

    /// Project visible HUD hovertext into window points, front-most
    /// HUD (highest layer) first. Blank text, zero-alpha text, and
    /// water markers are filtered; unsanitizable prims are skipped.
    /// `matrixFor` supplies each HUD's fit matrix (the same one
    /// drawing/picking use). Labels fully outside the window drop.
    static func hoverLabels(
        layers: [(layerIndex: Int, prims: [MacHudPrim595],
                  matrix: [Float])],
        windowWidthPoints: Float, windowHeightPoints: Float,
        aspect: Float) -> [HoverLabel] {
        guard windowWidthPoints > 0, windowHeightPoints > 0,
              aspect.isFinite, aspect > 0 else { return [] }
        var out: [HoverLabel] = []
        for layer in layers.sorted(by: { $0.layerIndex > $1.layerIndex }) {
            for p in layer.prims {
                guard let raw = p.hoverText,
                      !raw.trimmingCharacters(in: .whitespacesAndNewlines)
                          .isEmpty,
                      p.hoverAlpha > 0, !p.isWaterMarker,
                      let s = sanitize(p)
                else { continue }
                var minPx = Float.greatestFiniteMagnitude
                var maxPx = -Float.greatestFiniteMagnitude
                var minPy = Float.greatestFiniteMagnitude
                var maxPy = -Float.greatestFiniteMagnitude
                for sx in [Float(-0.5), 0.5] {
                    for sy in [Float(-0.5), 0.5] {
                        for sz in [Float(-0.5), 0.5] {
                            let corner = MacHudVec595(
                                x: s.position.x + sx * s.scale.x,
                                y: s.position.y + sy * s.scale.y,
                                z: s.position.z + sz * s.scale.z)
                            let v = apply(layer.matrix, corner)
                            let px = (v.x / aspect + 1) * 0.5
                                * windowWidthPoints
                            let py = (1 - v.y) * 0.5 * windowHeightPoints
                            minPx = min(minPx, px); maxPx = max(maxPx, px)
                            minPy = min(minPy, py); maxPy = max(maxPy, py)
                        }
                    }
                }
                guard minPx.isFinite, maxPx.isFinite,
                      minPy.isFinite, maxPy.isFinite,
                      maxPx >= 0, minPx <= windowWidthPoints,
                      maxPy >= 0, minPy <= windowHeightPoints
                else { continue }
                out.append(HoverLabel(
                    localId: p.localId, text: raw,
                    xPoints: min(max((minPx + maxPx) / 2, 0),
                                 windowWidthPoints),
                    // Above the prim's top edge, clamped in-window.
                    yPoints: min(max(minPy - 4, 0), windowHeightPoints),
                    layerIndex: layer.layerIndex))
            }
        }
        return out
    }

    // MARK: Animated texture isolation + stereo guard

    /// Per-prim isolated material instance key. HUD faces are NOT
    /// excluded (origin #842 removed the !hud exclusion); a prim
    /// without an animated texture shares the base material.
    static func materialIsolationKey(localId: UInt64, isHud: Bool,
                                     hasAnimatedTexture: Bool) -> String? {
        guard hasAnimatedTexture else { return nil }
        return (isHud ? "hud-anim-" : "anim-") + String(localId)
    }

    /// HUD click/grab dispatch is blocked while stereo preview is
    /// active (matches the origin's activateFocusedHudPrim guard,
    /// extended to tap/grab in #842). Keyboard focus activation is
    /// a separate path and is not gated here.
    static func hudPointerDispatchAllowed(stereoPreviewEnabled: Bool)
        -> Bool {
        !stereoPreviewEnabled
    }
}

/// Per-window HUD visibility with atomic temporary suppression for
/// snapshot capture. Manually-hidden ids are never touched by
/// suppression. Snapshots are single-use and generation-checked;
/// restore filters against the CURRENT worn set (always, even when
/// empty) and never invents an active target.
struct MacHudVisibility595 {
    private(set) var visibleIds: [UInt64] = []
    private(set) var activeEditId: UInt64?
    private(set) var manuallyHiddenIds: Set<UInt64> = []
    private(set) var revision: Int = 0
    private var generation: Int = 0
    private var outstandingGeneration: Int?

    struct Snapshot {
        fileprivate var visibleIds: [UInt64]
        fileprivate var activeEditId: UInt64?
        fileprivate var generation: Int
    }

    mutating func setVisible(_ ids: [UInt64], active: UInt64?) {
        var seen = Set<UInt64>()
        visibleIds = ids.filter { seen.insert($0).inserted }
        activeEditId = active.flatMap {
            visibleIds.contains($0) ? $0 : nil
        }
        revision += 1
    }

    mutating func setManuallyHidden(_ id: UInt64, _ hidden: Bool) {
        if hidden {
            manuallyHiddenIds.insert(id)
        } else {
            manuallyHiddenIds.remove(id)
        }
        revision += 1
    }

    /// Hide all visible HUDs for capture. A second suppress while
    /// one is outstanding returns nil instead of overwriting the
    /// restore point.
    mutating func suppressAllTemporarily() -> Snapshot? {
        guard outstandingGeneration == nil else { return nil }
        generation += 1
        outstandingGeneration = generation
        let snap = Snapshot(visibleIds: visibleIds,
                            activeEditId: activeEditId,
                            generation: generation)
        if !visibleIds.isEmpty || activeEditId != nil {
            visibleIds = []
            activeEditId = nil
            revision += 1
        }
        return snap
    }

    /// Restore a snapshot verbatim, filtered to still-worn HUDs.
    /// Returns false (no change) for a stale/reused snapshot.
    /// Active target is restored only if it survives filtering;
    /// otherwise nil — never the last visible HUD by invention.
    mutating func restore(_ snap: Snapshot,
                          currentlyWornIds: Set<UInt64>) -> Bool {
        guard outstandingGeneration == snap.generation else {
            return false
        }
        outstandingGeneration = nil
        var seen = Set<UInt64>()
        let next = snap.visibleIds.filter {
            currentlyWornIds.contains($0) && seen.insert($0).inserted
        }
        let nextActive = snap.activeEditId.flatMap {
            next.contains($0) ? $0 : nil
        }
        if next != visibleIds || nextActive != activeEditId {
            visibleIds = next
            activeEditId = nextActive
            revision += 1
        }
        return true
    }
}
