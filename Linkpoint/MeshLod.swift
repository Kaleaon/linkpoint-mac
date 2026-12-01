import Foundation

// MARK: - Mesh level-of-detail selection (design §6, mirror cycle 13)
//
// Pure-Swift mirror of the Android trunk resolver landed in
// Kaleaon/Linkpoint-Android remote main `122e8a05` (local
// `040245d`, tree `aa2d4d28`; Android sessions 234/235, COMPLETE
// ~22:50 CST Nov 30, 2026): `MeshLod.kt`
// (`core/src/main/kotlin/app/linkpoint/core/scene/MeshLod.kt`).
//
// Design §6 treatment (NEW-VERSION-DESIGN.md §6, spec-capture
// browser-task:e1b3487a, pinned official viewer `cf58687`):
// the viewer picks the LOD from the apparent angle —
// `LLVOVolume::calcLOD()` (`llvovolume.cpp:~1525-1670`) computes
// `tan_angle = (lod_factor*radius)/distance`, rounds it to 0.01
// (`ll_round(tan_angle, 0.01f)`), and `getDetailFromTan()`
// (`LLVolumeLODGroup`, `indra/llmath/llvolumemgr.cpp:328`) maps
// it through the thresholds `{0.03, 0.06, 0.24, 3.0}` — 0 =
// lowest for tan ≤ 0.03, 1 ≤ 0.06, 2 ≤ 0.24, else 3 = highest.
// `RenderVolumeLODFactor` defaults to 1.0
// (`settings.xml:10285-10294`, clamped ≥ 0.01 in
// `llappviewer.cpp:570`; the MAX_LOD_FACTOR upper clamp was not
// pinned, so this port clamps only the lower bound).
// **No hysteresis**: the same thresholds apply both directions;
// a level change applies as soon as the detail changes.
//
// TRAPS NOT COPIED (recorded, not implemented):
//   * The viewer's `sDistanceFactor` / `rampDist` squared-scale /
//     `F_PI/3` distance shaping (values unpinned, no trunk
//     camera model yet), the FOV factor
//     (`DEFAULT_FIELD_OF_VIEW / getDefaultFOV()` unless
//     `IgnoreFOVZoomForLODs`), HUD volumes forcing detail 3,
//     and rigged volumes using the avatar's distance +
//     dynamic-box radius. The resolver is the tan/threshold
//     core; callers supply the distance and radius.
//   * Frustum culling stays a later chunk: the trunk culls by
//     distance only (`MAX_DISTANCE` 192, no AABB test).
//   * `lodFactor` Prefs wiring is a follow-up; the factor lives
//     on the session adapter (`MeshLodSessionAdapter.swift`)
//     until then.
//
// macOS parameters: mouse + keyboard, multi-window resizable
// desktop UI, menu bar — no iOS code, no touch assumptions.
// This file is pure logic (Foundation only); the macOS addition
// over the Android trunk is the rounding-rule pin below, which
// the trunk's Kotlin `round()` leaves implicit.
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): none beyond the shared
// module-name / framework-link pins; this file has no framework
// imports and no platform API surface.

/// The mesh LOD resolver, as pure functions — no Filament, no
/// session, no I/O. Direct mirror of Android `MeshLod`.
enum MacMeshLod {
    /// `LLVolumeLODGroup::getDetailFromTan()` thresholds
    /// (`llvolumemgr.cpp:328`).
    static let detailThresholds: [Float] = [0.03, 0.06, 0.24, 3.0]

    /// `RenderVolumeLODFactor` default (`settings.xml:10294`).
    static let defaultLodFactor: Float = 1.0

    /// Minimum `RenderVolumeLODFactor` (`llappviewer.cpp:570`).
    static let minimumLodFactor: Float = 0.01

    /// LOD header keys in `LlMesh` order, indexed by viewer
    /// detail (0 = lowest).
    static let lodNames = ["lowest_lod", "low_lod", "medium_lod", "high_lod"]

    /// The viewer detail (0 = lowest, 3 = highest) for an object
    /// `distance` metres from the camera with bounding-sphere
    /// `radius` metres, at the given `RenderVolumeLODFactor`.
    /// A non-positive or NaN distance means the camera is inside
    /// the object: highest detail. A zero radius subtends
    /// nothing: lowest detail.
    ///
    /// Rounding rule, pinned (cycle 14 settlement, applied
    /// cycle 15): the viewer's `ll_round(tan_angle, 0.01f)` is
    /// `floor(x + 0.5)` — half AWAY from zero. Swift's default
    /// `.rounded()` is `.toNearestOrAwayFromZero`, the same
    /// rule. Do NOT use `.rounded(.toNearestOrEven)`: it
    /// disagrees with the viewer on exact .5 ties (tan 0.065
    /// rounds to 0.07 here, to 0.06 half-even; tan 0.245 to
    /// 0.25 here, to 0.24 half-even). DELIBERATE DEVIATION
    /// from the trunk: Kotlin's `round()` is `rint`
    /// (half-to-even), so the trunk still rounds the other
    /// way on ties — this port follows the viewer, not the
    /// trunk, on this point. The ties ARE reachable in the
    /// scaled domain: f32(0.065) * 100 is exactly 6.5 and
    /// f32(0.245) * 100 is exactly 24.5, so the fix changes
    /// the resolved detail for tan 0.065 (1 -> 2) and tan
    /// 0.245 (2 -> 3), into agreement with the spec's T7
    /// half-up table — it is a real behaviour change on those
    /// two inputs, not just contract parity (the cycle-14
    /// note that "an F32 cannot hold 0.065 exactly, so the
    /// tie is unreachable" was wrong in the scaled domain:
    /// the unscaled value is 0.06499999..., but *100 lands
    /// exactly on 6.5).
    static func selectDetail(distance: Float, radius: Float, lodFactor: Float = defaultLodFactor) -> Int {
        if distance <= 0 || distance.isNaN { return 3 }
        if radius <= 0 || radius.isNaN { return 0 }
        let factor = max(lodFactor, minimumLodFactor)
        // ll_round(tan_angle, 0.01f): round to the nearest
        // hundredth first — the rounding moves the effective
        // boundaries (e.g. tan 0.0345 rounds to 0.03, so detail 0
        // holds a little past the raw 0.03 threshold).
        let tan = (factor * radius / distance * 100).rounded() / 100
        if tan <= detailThresholds[0] { return 0 }
        if tan <= detailThresholds[1] { return 1 }
        if tan <= detailThresholds[2] { return 2 }
        return 3
    }

    /// The `LlMesh` header key for a viewer `detail`
    /// (0 = lowest, 3 = highest).
    static func lodName(detail: Int) -> String {
        lodNames[min(max(detail, 0), 3)]
    }

    /// The `LlMesh` header key for an object `distance` metres
    /// away. The one-call form.
    static func selectLodName(distance: Float, radius: Float, lodFactor: Float = defaultLodFactor) -> String {
        lodName(detail: selectDetail(distance: distance, radius: radius, lodFactor: lodFactor))
    }
}
