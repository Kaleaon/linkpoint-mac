import Foundation
import simd

// MARK: - HUD placement (HUD contract §4–§6) — macOS shell side
//
// This file is framework-free on purpose: it mirrors the shared
// HUD contract's placement math in plain Swift and is NOT consumed
// by any renderer yet — macOS has no renderer, and no world view
// exists to draw the overlay into. It is the renderer-ready shape
// the future world-view chunk wires the Filament overlay pass
// against; see docs/HUD-MACOS.md for the full parity spec.
//
// The math is the contract's, pinned to Lumiya (Lumiya wins over
// the desktop viewer wherever they disagree — contract §8):
//
//   * bounds by a matrix-stack walk over the displayed linkset,
//     ±scale/2 box corners per prim, root transform included (§5);
//   * fit: size = max(extentY, extentZ); if size > 0.001 the user
//     scale divides by size and applies to y and z ONLY — x (depth)
//     is never scaled (§5);
//   * model translate(−minPos.x, −centreY + offsetX,
//     −centreZ + offsetY) — offsetX feeds local Y, offsetY feeds
//     local Z (Lumiya's naming, kept verbatim) (§5);
//   * axis map SL (x, y, z) → screen (−y, z, −x); orthographic
//     x ∈ [−aspect, +aspect], y ∈ [−1, +1] (§4);
//   * touch conversion normalizes BOTH axes by the viewport WIDTH
//     (§6) — deliberate, do not "fix" it to the height.
//
// The attach point does NOT position the drawn HUD (contract §4):
// the displayed HUD is fitted and centred whichever of the eight
// points it is worn on. The point feeds classification and the §6
// touch conversion only.
//
// Base follow-up (contract §10): linkpoint-base gains
// `core/scene/Hud.kt` with this same math once the in-flight base
// item lands; this shell then adopts the base implementation and
// this file shrinks to the bridging. Until then the math lives
// here, pinned to the contract's vectors (docs/HUD-MACOS.md).

/// One prim of a HUD linkset, in plain Swift values: position and
/// rotation relative to its parent (region space for the root),
/// and its scale — the ±scale/2 box is the prim's bound (contract
/// §5: real prim bounds from the oriented box corners).
struct HudPrimNode {
    var position: SIMD3<Float>
    var rotation: simd_quatf
    var scale: SIMD3<Float>
    var children: [HudPrimNode] = []

    init(position: SIMD3<Float>, rotation: simd_quatf, scale: SIMD3<Float>, children: [HudPrimNode] = []) {
        self.position = position
        self.rotation = rotation
        self.scale = scale
        self.children = children
    }

    /// The prim's local matrix: translate by position, multiply
    /// rotation (contract §5's per-prim stack step). Scale is NOT
    /// part of the stack matrix — it enters through the ±scale/2
    /// corners, exactly as the contract's walk describes.
    var localMatrix: simd_float4x4 {
        var m = simd_float4x4(rotation)
        m.columns.3 = SIMD4<Float>(position, 1)
        return m
    }
}

/// The linkset bounds the §5 walk accumulates, in the linkset's
/// root space (SL axes: x depth-out, y horizontal, z vertical).
struct HudBounds: Equatable {
    var min: SIMD3<Float>
    var max: SIMD3<Float>

    var extentY: Float { max.y - min.y }
    var extentZ: Float { max.z - min.z }
    var centreY: Float { (min.y + max.y) / 2 }
    var centreZ: Float { (min.z + max.z) / 2 }

    /// The fit size: the larger of the Y/Z extents (contract §5).
    var size: Float { Swift.max(extentY, extentZ) }
}

/// The fitted model transform for the displayed HUD (contract §5):
/// a y/z-only scale followed by the model translation. Apply with
/// `apply(to:)`, then map to screen space with
/// `HudPlacement.toScreen(_:)`.
struct HudFit: Equatable {
    /// max(extentY, extentZ) of the source bounds.
    var size: Float
    /// userScale / size when size > 0.001, else 1 (no scaling of a
    /// degenerate linkset — the contract's guard).
    var scaleFactor: Float
    /// (1, s, s): x (depth) is deliberately unscaled.
    var scale: SIMD3<Float> { SIMD3<Float>(1, scaleFactor, scaleFactor) }
    /// (−minPos.x, −centreY + offsetX, −centreZ + offsetY).
    var translation: SIMD3<Float>

    func apply(to point: SIMD3<Float>) -> SIMD3<Float> {
        point * scale + translation
    }
}

enum HudPlacement {
    /// HUD attachment points are ids 31–38 (contract §1). The
    /// authoritative test for a base record is the base surface —
    /// `AttachmentPoint.isHud` — read in
    /// `HudSessionAdapter.swift`; this pure-Swift twin exists so
    /// the placement layer can classify a bare point id without
    /// the framework.
    static let hudPointFirst = 31
    static let hudPointLast = 38

    static func isHudPoint(_ point: Int) -> Bool {
        (hudPointFirst...hudPointLast).contains(point)
    }

    /// The eight HUD points' default positions (contract §1; SL
    /// coords, x = depth-out, y = horizontal with +y = left,
    /// z = vertical). Under the §4 screen mapping the names are
    /// literal screen positions. Nil for a non-HUD point.
    static func defaultPosition(attachPoint: Int) -> SIMD3<Float>? {
        switch attachPoint {
        case 31: return SIMD3<Float>(0, 0, 0)        // Center 2
        case 32: return SIMD3<Float>(0, -0.5, 0.5)   // Top Right
        case 33: return SIMD3<Float>(0, 0, 0.5)      // Top
        case 34: return SIMD3<Float>(0, 0.5, 0.5)    // Top Left
        case 35: return SIMD3<Float>(0, 0, 0)        // Center
        case 36: return SIMD3<Float>(0, 0.5, -0.5)   // Bottom Left
        case 37: return SIMD3<Float>(0, 0, -0.5)     // Bottom
        case 38: return SIMD3<Float>(0, -0.5, -0.5)  // Bottom Right
        default: return nil
        }
    }

    // MARK: Bounds (§5 matrix-stack walk)

    /// Walk the linkset with a matrix stack — per prim, translate
    /// by position and multiply rotation, the root's own transform
    /// included — transforming each prim's ±scale/2 box corners
    /// and accumulating min/max over the whole linkset.
    static func bounds(of root: HudPrimNode) -> HudBounds {
        var minAcc = SIMD3<Float>(repeating: Float.greatestFiniteMagnitude)
        var maxAcc = SIMD3<Float>(repeating: -Float.greatestFiniteMagnitude)
        var stack: [simd_float4x4] = [matrix_identity_float4x4]

        func walk(_ node: HudPrimNode) {
            let parent = stack[stack.count - 1]
            let world = parent * node.localMatrix
            stack.append(world)
            let half = node.scale / 2
            for sx in [Float(-1), Float(1)] {
                for sy in [Float(-1), Float(1)] {
                    for sz in [Float(-1), Float(1)] {
                        let corner = SIMD3<Float>(sx * half.x, sy * half.y, sz * half.z)
                        let p = world * SIMD4<Float>(corner, 1)
                        let v = SIMD3<Float>(p.x, p.y, p.z)
                        minAcc = simd_min(minAcc, v)
                        maxAcc = simd_max(maxAcc, v)
                    }
                }
            }
            for child in node.children {
                walk(child)
            }
            stack.removeLast()
        }

        walk(root)
        return HudBounds(min: minAcc, max: maxAcc)
    }

    // MARK: Fit (§5)

    /// The §5 fit: `size = max(extentY, extentZ)`; if
    /// `size > 0.001`, `s = userScale / size` on y/z only; the
    /// model translation is
    /// `(−minPos.x, −centreY + offsetX, −centreZ + offsetY)` —
    /// offsetX feeds local Y, offsetY feeds local Z.
    ///
    /// Pinned vector: bounds y ∈ [−0.25, 0.25], z ∈ [−0.5, 0.5]
    /// give size 1.0, and at userScale 1.0 with zero offsets the
    /// bounds centre lands at screen (0, 0), and its z-extent spans
    /// NDC [−0.5, +0.5] — half the screen height at scale 1.0, i.e.
    /// the largest side fills exactly half the [−1, +1] view.
    /// (Contract §5, corrected 2026-12-01: an earlier draft said the
    /// z-extent "spans the full NDC height [−1, +1]"; the macOS leg
    /// caught the discrepancy against §5's own formula.
    /// The formula is implemented as pinned; the prose is now
    /// settled, not an open question — see docs/HUD-MACOS.md for
    /// the pinned vector.)
    static func fit(bounds: HudBounds, userScale: Float, offsetX: Float, offsetY: Float) -> HudFit {
        let size = bounds.size
        let s = size > 0.001 ? userScale / size : Float(1)
        return HudFit(
            size: size,
            scaleFactor: s,
            translation: SIMD3<Float>(
                -bounds.min.x,
                -bounds.centreY + offsetX,
                -bounds.centreZ + offsetY))
    }

    // MARK: Screen space (§4)

    /// The axis map both Lumiya and the viewer agree on:
    /// SL (x, y, z) → screen (−y, z, −x). Proper rotation,
    /// determinant +1, no mirror.
    static func toScreen(_ point: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3<Float>(-point.y, point.z, -point.x)
    }

    /// The orthographic half-extents: x ∈ [−aspect, +aspect],
    /// y ∈ [−1, +1] (depth ∈ [−1, +1]). Aspect is viewport
    /// width / height; in portrait the visible x-range shrinks
    /// while y stays ±1 — shells must not rescale geometry to
    /// compensate (contract §4); the user's pan is the remedy.
    static func orthoHalfExtents(aspect: Float) -> (x: Float, y: Float) {
        (x: aspect, y: 1)
    }

    static func aspect(viewportWidth: Float, viewportHeight: Float) -> Float {
        viewportHeight != 0 ? viewportWidth / viewportHeight : 1
    }

    // MARK: Touch conversion (§6)

    /// Convert a click on the displayed HUD to the (hx, hy) pair
    /// HUD scripts read, for the attach point the HUD is worn on:
    ///
    ///     hx = point.y + (viewportW/2 − clickX) / viewportW
    ///     hy = point.z + (viewportW/2 − clickY) / viewportW
    ///
    /// The viewport WIDTH normalizes both axes, including the
    /// vertical one — Lumiya's quirk, kept verbatim (contract §6).
    /// Click coordinates are pixels in viewport space (origin at
    /// the viewport's top-left, as the shell's mouse routing
    /// delivers them).
    ///
    /// Pinned vectors: point 35 (0, 0), viewport 1080×1920, click
    /// at the centre (540, 960) → hx = 0, hy = −0.3889; point 32
    /// (−0.5, +0.5), click at (0, 0) → hx = 0.0, hy = 1.0.
    static func hudTouch(
        point: SIMD3<Float>,
        clickX: Float,
        clickY: Float,
        viewportWidth: Float
    ) -> SIMD2<Float> {
        guard viewportWidth != 0 else { return SIMD2<Float>(point.y, point.z) }
        let hx = point.y + (viewportWidth / 2 - clickX) / viewportWidth
        let hy = point.z + (viewportWidth / 2 - clickY) / viewportWidth
        return SIMD2<Float>(hx, hy)
    }

    /// The same conversion addressed by attach-point id, using the
    /// point's §1 default position. Nil for a non-HUD point.
    static func hudTouch(
        attachPoint: Int,
        clickX: Float,
        clickY: Float,
        viewportWidth: Float
    ) -> SIMD2<Float>? {
        guard let point = defaultPosition(attachPoint: attachPoint) else { return nil }
        return hudTouch(point: point, clickX: clickX, clickY: clickY, viewportWidth: viewportWidth)
    }
}
