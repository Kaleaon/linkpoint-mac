import Foundation
import AppKit
import simd

// MARK: - Accessible world surface (mirror cycle 78) — macOS shell side
//
// The Android half (linkpoint-Android remote main `8c719052`
// "Merge pull request #17", 2026-12-02T22:05:34Z = 16:05:34 CST;
// branch commit `06b3d3e9032bb99af829a000a48a6d91159e1581`):
// `WorldSurfaceView.kt` (blob
// `b5bdfc4dc6c3a5fd70594f0fcc607ffe40c5fa47`, NEW, 378 lines),
// `WorldRenderer.kt` (blob
// `a1ccf7cdae361120202948fb9d0204e2cb7bcc67`, +279/−10),
// `HudRenderer.kt` (blob
// `447d8905a3d5ed03d70762fbe972ca5dd087fd9d`, +182/−8).
// Full parity spec + Android surface table with file:line pins:
// `docs/WORLD-INPUT-A11Y-MACOS.md`.
//
// This file is the macOS translation of that half. It is
// renderer-ready, not renderer-wired: macOS has no Filament
// world view yet (SessionView still says so), so nothing here
// is consumed by a renderer — the world-view chunk wires
// `MacWorldSurfaceView` against the Filament overlay pass the
// way Android's `WorldScreen` wires `WorldSurfaceView` into
// `WorldRenderer.attach` (WorldRenderer.kt:394). Like
// `HudPlacement.swift`, this file is framework-free apart from
// AppKit itself: it compiles without the built framework.
//
// macOS decisions (D-WA-* — full list in
// `docs/WORLD-INPUT-A11Y-MACOS.md`):
// - D-WA-1: virtual nodes are `NSAccessibilityElement`
//   children of the world view (role `.button`, action
//   `.press`), NOT a second view hierarchy. That is the
//   AppKit analogue of Android's ExploreByTouchHelper virtual
//   nodes (WorldSurfaceView.kt:22-44, 143-368) — VoiceOver
//   walks the same list TalkBack walks, one accessible element
//   per HUD prim / nearby interactive object.
// - D-WA-2: coordinates are AppKit view coordinates
//   (origin bottom-left, y up) throughout. Android's Rects
//   are top-left origin (HudRenderer.kt:154-240,
//   WorldRenderer.kt:865-964); the builders below compute
//   the AppKit values directly — `py = (ndcY + 1) * 0.5 * h`
//   where the trunk computes `(1 - ndcY) * 0.5 * h` — and the
//   row sort uses the AppKit "top" (`viewHeight -
//   frame.maxY`), never a flipped copy of a trunk rect.
// - D-WA-3: the world surface is ONE accessible element
//   (role `.group`, label "3D World Viewport") with virtual
//   button children — never a focus trap: Tab / Shift+Tab
//   always leave the viewport (WorldInput.kt:555-556), and
//   the host clears VoiceOver focus when it loses first
//   responder (WorldSurfaceView.kt:116-123).
// - D-WA-4: the same caps as the trunk — at most 20 scene
//   nodes (WorldRenderer.kt:2027), at most 64 m
//   (WorldRenderer.kt:2028), target sync at most 1 Hz
//   (WorldRenderer.kt:2029), node cache 750 ms
//   (WorldSurfaceView.kt:370) — so a 15,000-object region
//   never stalls VoiceOver queries.
// - D-WA-5: ONE minimum target floor — 48 pt for HUD prims
//   AND scene objects (spec S5 / trap T1). The trunk uses
//   36 px for HUD nodes (HudRenderer.kt:176) and 48 px for
//   scene nodes (WorldRenderer.kt:873) — raw pixels, so on a
//   3x-density screen 36 px is ~12 dp, far below any
//   accessibility floor. macOS uses points throughout, so
//   one 48 pt floor applies identically to both builders.
// - D-WA-6: the virtual-id mapping is COLLISION-FREE
//   (spec S2 / trap T2). The trunk masks localId to 28 bits
//   (`& 0x0FFF_FFFF`, WorldSurfaceView.kt:372-376) — two
//   objects sharing low 28 bits would collide. macOS
//   keeps the full id: HUD `2^60 | localId`, scene
//   `2^61 | localId` (SL local ids are 32-bit, so no id
//   ever reaches bit 60); a HUD node and a scene node for
//   the same localId still never collide, and two
//   different localIds never collide either.
// - D-WA-7: the same hit-priority rule — a HUD prim beats
//   a scene object, then higher `hitPriority`, then the
//   smaller rect (WorldSurfaceView.kt:227-237).
// - D-WA-8: HUD projection reuses the macOS placement math
//   (`HudPlacement.fit` + `HudPlacement.toScreen`) — the
//   trunk's `HudLayout.fitMatrix` + `applyMatrix` step
//   (HudRenderer.kt:166-175) expressed in the shell's own
//   pinned functions, never a second copy of the math.

// MARK: - Virtual world node (WorldSurfaceView.kt:22-44)

/// One projected 2D screen node exposed through
/// `MacWorldSurfaceView`'s accessibility children, for worn
/// HUD child prim buttons and bounded nearby interactive 3D
/// objects/avatars. The trunk's `VirtualWorldNode`
/// (WorldSurfaceView.kt:22-44) in AppKit coordinates: `frame`
/// and `center` are view coordinates (origin bottom-left),
/// where the trunk's `boundsInParent` / `centerXPx` /
/// `centerYPx` are top-left origin (D-WA-2).
struct MacVirtualWorldNode: Equatable {
    var virtualId: Int
    var frame: CGRect
    var label: String
    var roleDescription: String?
    var isHudPrim: Bool
    var localId: Int64
    var center: CGPoint
    /// Higher priority wins when hover / click rects overlap
    /// (e.g. a HUD child button over a HUD panel).
    var hitPriority: Float = 0
}

// MARK: - Virtual ids (WorldSurfaceView.kt:372-376)

/// The virtual-id bit layout (WorldSurfaceView.kt:372-376,
/// D-WA-6, spec S2 / trap T2). The trunk masks localId to
/// 28 bits — a latent collision. macOS keeps the FULL id:
/// HUD `2^60 | localId`, scene `2^61 | localId`. SL local
/// ids are 32-bit, so no id ever reaches bit 60 and the two
/// spaces can never collide with each other or within
/// themselves. Both ids stay positive (spec V6).
enum MacWorldVirtualId {
    static let hudBase = 1 << 60
    static let sceneBase = 2 << 60

    static func hudVirtualId(localId: Int64) -> Int {
        hudBase | Int(localId)
    }

    static func sceneVirtualId(localId: Int64) -> Int {
        sceneBase | Int(localId)
    }
}

/// The trunk's hit-priority comparison
/// (WorldSurfaceView.kt:227-237, D-WA-7): a HUD prim beats a
/// scene object; then the higher `hitPriority`; then the
/// smaller rect wins over the larger container rect.
/// Returns a positive number when `a` outranks `b`.
func macCompareWorldNodeHitPriority(_ a: MacVirtualWorldNode, _ b: MacVirtualWorldNode) -> Int {
    if a.isHudPrim != b.isHudPrim { return a.isHudPrim ? 1 : -1 }
    if a.hitPriority != b.hitPriority { return a.hitPriority > b.hitPriority ? 1 : -1 }
    let areaA = a.frame.width * a.frame.height
    let areaB = b.frame.width * b.frame.height
    if areaA == areaB { return 0 }
    return areaA < areaB ? 1 : -1
}

// MARK: - Node cache (WorldSurfaceView.kt:370, 193-208)

/// The virtual-node cache: a rebuild at most every 750 ms
/// for one viewport size (WorldSurfaceView.kt:370,
/// `NODE_CACHE_TTL_MS = 750L` — "refresh virtual nodes at
/// ~1.3 Hz max so 15,000-object scenes never stall TalkBack
/// queries"). `invalidate()` forces the next query to
/// rebuild, which `MacWorldSurfaceView.invalidateVirtualNodes`
/// calls whenever the HUD or the scene changes.
struct MacWorldNodeCache {
    /// Refresh virtual nodes at ~1.3 Hz max (trunk constant).
    static let ttlMs: Int64 = 750

    private(set) var nodes: [MacVirtualWorldNode] = []
    private var cachedAtMs: Int64 = 0
    private var cachedWidth: CGFloat = -1
    private var cachedHeight: CGFloat = -1

    /// The cached nodes when the size matches and the cache
    /// is fresh, else the freshly built nodes (which replace
    /// the cache). `nowMs` is milliseconds since boot
    /// (`DispatchTime.now().uptimeNanoseconds / 1_000_000`).
    mutating func value(
        width: CGFloat, height: CGFloat, nowMs: Int64,
        build: () -> [MacVirtualWorldNode]
    ) -> [MacVirtualWorldNode] {
        if width > 0 && height > 0
            && width == cachedWidth && height == cachedHeight
            && nowMs - cachedAtMs < Self.ttlMs {
            return nodes
        }
        let fresh = build()
        nodes = fresh
        cachedWidth = width
        cachedHeight = height
        cachedAtMs = nowMs
        return fresh
    }

    mutating func invalidate() {
        cachedAtMs = 0
    }
}

// MARK: - Labels (HudRenderer.kt:226-252, WorldRenderer.kt:820-852)

/// The trunk's HUD node label rule
/// (HudRenderer.kt:226-252): known name + hover text when
/// both exist and differ, else whichever exists, else
/// "<root> Button"; the suffix names the HUD and the link
/// number when the linkset has more than one prim, "(Link
/// 1)" for a lone unnamed prim, "(HUD)" otherwise.
func macHudNodeLabel(
    knownName: String?, hoverText: String?,
    rootLabel: String, linkNumber: Int, totalPlacements: Int
) -> String {
    var base: String
    switch (knownName, hoverText) {
    case let (name?, hover?) where name.lowercased() != hover.lowercased():
        base = "\(name): \(hover)"
    case (_, let hover?):
        base = hover
    case (let name?, _):
        base = name
    default:
        base = "\(rootLabel) Button"
    }
    if totalPlacements > 1 {
        return "\(base) (\(rootLabel), Link \(linkNumber))"
    } else if knownName == nil && hoverText == nil {
        return "\(base) (Link 1)"
    }
    return "\(base) (HUD)"
}

/// The first non-empty line of an object's hover text,
/// trimmed to 64 characters (HudRenderer.kt:232-236).
/// Nil when the object carries no hover text.
func macFirstHoverLine(_ text: String?, maxLength: Int = 64) -> String? {
    guard let text else { return nil }
    for rawLine in text.components(separatedBy: .newlines) {
        let line = rawLine.trimmingCharacters(in: .whitespaces)
        if !line.isEmpty {
            return String(line.prefix(maxLength))
        }
    }
    return nil
}

// MARK: - HUD node builder (HudRenderer.kt:154-258)

/// One HUD linkset prim for the accessibility projection:
/// its linkset node (position / rotation / scale — the
/// `HudPrimNode` the placement walk already owns) plus the
/// label sources the trunk reads live from the scene
/// (HudRenderer.kt:180-183, 226-236): the resolved name and
/// the first hover-text line. The renderer supplies the
/// live values; this builder never reads the scene itself.
struct MacHudA11yPlacement {
    var localId: Int64
    var node: HudPrimNode
    var knownName: String?
    var hoverText: String?
}

enum MacWorldHudNodeBuilder {
    /// The ONE minimum target floor, in points — 48 pt for
    /// HUD prims AND scene objects (D-WA-5, spec S5 / trap
    /// T1). The trunk's HUD floor is 36 px
    /// (HudRenderer.kt:176); macOS raises it to the shared
    /// 48 pt floor rather than copying the inconsistency.
    static let minTargetPt: CGFloat = 48

    /// Project the displayed HUD linkset's prims into
    /// `MacVirtualWorldNode`s for the viewport size, using
    /// the shell's own placement math (`HudPlacement.fit` +
    /// `toScreen`, D-WA-8). `fit` is the §5 fit for the
    /// linkset bounds at the current user scale / offsets;
    /// `rootLabel` is the displayed HUD's label ("HUD
    /// <point>" when the name is unknown —
    /// HudRenderer.kt:166-169). Prims fully outside the
    /// viewport are skipped; undersized rects are enlarged
    /// around their centre to the 36 pt minimum. The result
    /// is sorted for VoiceOver traversal: by row (top first,
    /// 24 pt rows), then left, then higher priority first
    /// (HudRenderer.kt:256 — the trunk's top-left sort
    /// translated to AppKit's bottom-left origin, D-WA-2).
    static func hudNodes(
        placements: [MacHudA11yPlacement],
        fit: HudFit,
        viewSize: CGSize,
        rootLabel: String
    ) -> [MacVirtualWorldNode] {
        let viewWidth = viewSize.width
        let viewHeight = viewSize.height
        guard viewWidth > 0 && viewHeight > 0 else { return [] }
        let safeAspect = max(Float(viewWidth / viewHeight), 0.1)
        let minTarget = min(minTargetPt, viewWidth, viewHeight)

        var out: [MacVirtualWorldNode] = []
        out.reserveCapacity(placements.count)
        let cornerOffsets: [Float] = [-1.0, 1.0]

        for (index, placement) in placements.enumerated() {
            let node = placement.node
            var minPx = CGFloat.greatestFiniteMagnitude
            var maxPx = -CGFloat.greatestFiniteMagnitude
            var minPy = CGFloat.greatestFiniteMagnitude
            var maxPy = -CGFloat.greatestFiniteMagnitude
            var frontViewZ: Float = -.greatestFiniteMagnitude

            for sx in cornerOffsets {
                for sy in cornerOffsets {
                    for sz in cornerOffsets {
                        let half = node.scale / 2
                        let corner = SIMD3<Float>(sx * half.x, sy * half.y, sz * half.z)
                        let rotated = node.rotation.act(corner)
                        let hudPt = node.position + rotated
                        let viewPt = HudPlacement.toScreen(fit.apply(to: hudPt))
                        // AppKit y-up (D-WA-2): the trunk's
                        // `(1 - viewPt.y) * 0.5 * h` is the
                        // top-left value; this is its flip.
                        let px = CGFloat((viewPt.x / safeAspect + 1) * 0.5) * viewWidth
                        let py = CGFloat((viewPt.y + 1) * 0.5) * viewHeight
                        minPx = min(minPx, px)
                        maxPx = max(maxPx, px)
                        minPy = min(minPy, py)
                        maxPy = max(maxPy, py)
                        frontViewZ = max(frontViewZ, viewPt.z)
                    }
                }
            }

            if maxPx < 0 || minPx > viewWidth || maxPy < 0 || minPy > viewHeight {
                continue
            }

            let cx = ((minPx + maxPx) / 2).clamped(to: 0...viewWidth)
            let cy = ((minPy + maxPy) / 2).clamped(to: 0...viewHeight)
            var left = Int(minPx.rounded()).clamped(to: 0...(Int(viewWidth) - 1))
            var right = Int(maxPx.rounded()).clamped(to: (left + 1)...Int(viewWidth))
            var top = Int(minPy.rounded()).clamped(to: 0...(Int(viewHeight) - 1))
            var bottom = Int(maxPy.rounded()).clamped(to: (top + 1)...Int(viewHeight))

            if CGFloat(right - left) < minTarget {
                let halfSpan = Int(minTarget / 2)
                left = (Int(cx.rounded()) - halfSpan).clamped(to: 0...(max(Int(viewWidth) - Int(minTarget), 0)))
                right = min(left + Int(minTarget), Int(viewWidth))
            }
            if CGFloat(bottom - top) < minTarget {
                let halfSpan = Int(minTarget / 2)
                top = (Int(cy.rounded()) - halfSpan).clamped(to: 0...(max(Int(viewHeight) - Int(minTarget), 0)))
                bottom = min(top + Int(minTarget), Int(viewHeight))
            }

            let linkNumber = index + 1
            let label = macHudNodeLabel(
                knownName: placement.knownName,
                hoverText: placement.hoverText,
                rootLabel: rootLabel,
                linkNumber: linkNumber,
                totalPlacements: placements.count)
            // Child prims outrank the root (HudRenderer.kt:249).
            let priority: Float = (index > 0 ? 10 : 0) + frontViewZ
            out.append(MacVirtualWorldNode(
                virtualId: MacWorldVirtualId.hudVirtualId(localId: placement.localId),
                frame: CGRect(x: CGFloat(left), y: CGFloat(top),
                              width: CGFloat(right - left), height: CGFloat(bottom - top)),
                label: label,
                roleDescription: "HUD button",
                isHudPrim: true,
                localId: placement.localId,
                center: CGPoint(x: cx, y: cy),
                hitPriority: priority))
        }

        // VoiceOver traversal order (HudRenderer.kt:256):
        // row first (AppKit "top" = viewHeight - maxY),
        // then left, then higher priority first.
        out.sort {
            let rowA = Int((viewHeight - $0.frame.maxY) / 24)
            let rowB = Int((viewHeight - $1.frame.maxY) / 24)
            if rowA != rowB { return rowA < rowB }
            if $0.frame.minX != $1.frame.minX { return $0.frame.minX < $1.frame.minX }
            return $0.hitPriority > $1.hitPriority
        }
        return out
    }
}

// MARK: - Scene target selection (WorldRenderer.kt:801-863)

/// One scene candidate for the accessibility selection:
/// the fields the trunk's `selectInteractiveTargets`
/// (WorldRenderer.kt:805-863) reads from its already-sorted
/// `DrawCandidate` list. `distSq` is the squared distance
/// from the camera; the list must arrive sorted by it
/// ascending — the trunk `break`s at the 64 m bound, so an
/// unsorted list would silently drop near objects.
struct MacSceneA11yCandidate {
    var localId: Int64
    var worldPos: SIMD3<Float>
    var worldRot: simd_quatf
    var scale: SIMD3<Float>
    var isAvatar: Bool
    /// True when the object is a child prim (`parentId != 0`
    /// — the trunk skips non-avatar children).
    var hasParent: Bool
    /// True when the object is owned by / attached to an
    /// avatar (`ownerAvatar != null || attachRoot != null` —
    /// the trunk skips those outright).
    var isAttachedOrOwned: Bool
    /// True for the user's own avatar (never a target).
    var isSelf: Bool
    var distSq: Float
    var knownName: String?
    var hoverText: String?
    /// True when the object's update flags carry
    /// FLAG_OBJECT_SCRIPTED (WorldRenderer.kt:2030, 0x4).
    var scripted: Bool
}

/// One selected interactive scene target: the object plus
/// the label and role VoiceOver speaks for it.
struct MacInteractiveSceneTarget {
    var localId: Int64
    var worldPos: SIMD3<Float>
    var worldRot: simd_quatf
    var scale: SIMD3<Float>
    var isAvatar: Bool
    var distMeters: Float
    var label: String
    var roleDescription: String
}

/// The camera pose the scene projection reads (the trunk's
/// `lastCameraPose` — WorldRenderer.kt:242 — eye / center /
/// up, plus the field of view the trunk reads from
/// `cameraRig.fovDegrees`, clamped 25–110° at
/// WorldRenderer.kt:214-216).
struct MacWorldCameraPose {
    var eye: SIMD3<Float>
    var center: SIMD3<Float>
    var up: SIMD3<Float>
    var fovDegrees: Float
}

enum MacWorldSceneNodeBuilder {
    /// At most 20 scene nodes (WorldRenderer.kt:2027).
    static let maxVirtualSceneNodes = 20
    /// At most 64 m from the camera (WorldRenderer.kt:2028).
    static let maxA11ySceneDistance: Float = 64
    /// The scripted-object update flag (WorldRenderer.kt:2030).
    static let flagObjectScripted: Int64 = 0x4
    /// The trunk's minimum scene target, in points — the
    /// same 48 pt floor as the HUD builder (D-WA-5, spec
    /// S5 / trap T1: one floor for both node kinds).
    static let minTargetPt: CGFloat = 48
    /// The trunk's near plane for the projection
    /// (WorldRenderer.kt:2042).
    static let cameraNear: Float = 0.1

    /// Select a bounded set (at most 20) of nearby avatars
    /// and interactive / named / scripted root objects from
    /// the distance-sorted candidates (WorldRenderer.kt:
    /// 805-863): avatars always prioritise; scripted, named,
    /// or hover-text objects prioritise; unnamed unscripted
    /// prims fill only the remaining slots, in distance
    /// order. The sync runs at most 1 Hz on the renderer
    /// side (WorldRenderer.kt:781-784) — this function is
    /// the pure selection, the renderer owns the cadence.
    static func selectInteractiveTargets(
        candidates: [MacSceneA11yCandidate]
    ) -> [MacInteractiveSceneTarget] {
        var prioritized: [MacInteractiveSceneTarget] = []
        prioritized.reserveCapacity(maxVirtualSceneNodes)
        var fallbackPrims: [MacInteractiveSceneTarget] = []
        fallbackPrims.reserveCapacity(maxVirtualSceneNodes)
        let maxDistSq = maxA11ySceneDistance * maxA11ySceneDistance

        for candidate in candidates {
            if candidate.isSelf { continue }
            if candidate.isAttachedOrOwned { continue }
            if !candidate.isAvatar && candidate.hasParent { continue }
            if candidate.distSq > maxDistSq { break }

            let dist = candidate.distSq.squareRoot()
            let knownName = candidate.knownName?.trimmingCharacters(in: .whitespaces)
                .nonEmptyOrNil
            let hoverText = macFirstHoverLine(candidate.hoverText, maxLength: 48)
            let distText = String(format: "%.1f", dist)

            if candidate.isAvatar {
                let name = knownName ?? hoverText ?? "Resident #\(candidate.localId)"
                prioritized.append(MacInteractiveSceneTarget(
                    localId: candidate.localId,
                    worldPos: candidate.worldPos,
                    worldRot: candidate.worldRot,
                    scale: candidate.scale,
                    isAvatar: true,
                    distMeters: dist,
                    label: "\(name), Resident, \(distText) meters",
                    roleDescription: "Resident"))
            } else {
                let baseName = knownName ?? hoverText ?? "Object #\(candidate.localId)"
                let detail: String
                if let knownName, let hoverText, knownName.lowercased() != hoverText.lowercased() {
                    detail = "\(knownName): \(hoverText)"
                } else {
                    detail = baseName
                }
                let suffix = candidate.scripted ? "Interactive object" : "Object"
                let target = MacInteractiveSceneTarget(
                    localId: candidate.localId,
                    worldPos: candidate.worldPos,
                    worldRot: candidate.worldRot,
                    scale: candidate.scale,
                    isAvatar: false,
                    distMeters: dist,
                    label: "\(detail), \(suffix), \(distText) meters",
                    roleDescription: suffix)
                if candidate.scripted || knownName != nil || hoverText != nil {
                    prioritized.append(target)
                } else if fallbackPrims.count < maxVirtualSceneNodes {
                    fallbackPrims.append(target)
                }
            }
            if prioritized.count >= maxVirtualSceneNodes { break }
        }

        if prioritized.count < maxVirtualSceneNodes {
            for fallback in fallbackPrims {
                prioritized.append(fallback)
                if prioritized.count >= maxVirtualSceneNodes { break }
            }
        }
        return prioritized
    }

    /// Project the selected targets into
    /// `MacVirtualWorldNode`s for the viewport size
    /// (WorldRenderer.kt:865-964): the camera basis from
    /// the pose, the vertical half-FOV, the object's eight
    /// oriented-box corners, the 48 pt minimum target, and
    /// the centre within ±1.15 NDC. Targets behind the near
    /// plane or fully outside the viewport are skipped.
    /// Avatars use the trunk's half-extents (0.32 × 0.38 ×
    /// half-height, height clamped 0.6–4.0 m —
    /// WorldRenderer.kt:893-896); objects use half their
    /// scale, each axis at least 0.08 m
    /// (WorldRenderer.kt:897-903).
    static func sceneNodes(
        targets: [MacInteractiveSceneTarget],
        pose: MacWorldCameraPose,
        viewSize: CGSize
    ) -> [MacVirtualWorldNode] {
        let viewWidth = viewSize.width
        let viewHeight = viewSize.height
        guard viewWidth > 0 && viewHeight > 0 else { return [] }
        let fwd = normalize(pose.center - pose.eye)
        let right = normalize(cross(fwd, pose.up))
        let camUp = normalize(cross(right, fwd))
        let halfFov = (pose.fovDegrees * 0.5).clamped(to: 5...85)
        let tanHalfFov = tan(halfFov * .pi / 180)
        let safeAspect = max(Float(viewWidth / viewHeight), 0.2)
        let minTarget = min(minTargetPt, viewWidth, viewHeight)
        let cornerSigns: [Float] = [-1, 1]

        var out: [MacVirtualWorldNode] = []
        out.reserveCapacity(targets.count)

        for target in targets {
            let relCenter = target.worldPos - pose.eye
            let centerDepth = dot(relCenter, fwd)
            if centerDepth <= cameraNear { continue }

            let half: SIMD3<Float>
            if target.isAvatar {
                let h = target.scale.z.clamped(to: 0.6...4.0)
                half = SIMD3<Float>(0.32, 0.38, h * 0.5)
            } else {
                half = SIMD3<Float>(
                    max(target.scale.x * 0.5, 0.08),
                    max(target.scale.y * 0.5, 0.08),
                    max(target.scale.z * 0.5, 0.08))
            }

            var minPx = CGFloat.greatestFiniteMagnitude
            var maxPx = -CGFloat.greatestFiniteMagnitude
            var minPy = CGFloat.greatestFiniteMagnitude
            var maxPy = -CGFloat.greatestFiniteMagnitude
            var anyInFront = false

            for sx in cornerSigns {
                for sy in cornerSigns {
                    for sz in cornerSigns {
                        let worldCorner = target.worldPos
                            + target.worldRot.act(SIMD3<Float>(sx * half.x, sy * half.y, sz * half.z))
                        let v = worldCorner - pose.eye
                        let zCam = dot(v, fwd)
                        if zCam <= cameraNear { continue }
                        anyInFront = true
                        let ndcX = dot(v, right) / (zCam * safeAspect * tanHalfFov)
                        let ndcY = dot(v, camUp) / (zCam * tanHalfFov)
                        let px = CGFloat((ndcX + 1) * 0.5) * viewWidth
                        // AppKit y-up (D-WA-2): the trunk's
                        // `(1 - ndcY) * 0.5 * h` is the
                        // top-left value; this is its flip.
                        let py = CGFloat((ndcY + 1) * 0.5) * viewHeight
                        minPx = min(minPx, px)
                        maxPx = max(maxPx, px)
                        minPy = min(minPy, py)
                        maxPy = max(maxPy, py)
                    }
                }
            }

            if !anyInFront || maxPx < 0 || minPx > viewWidth || maxPy < 0 || minPy > viewHeight {
                continue
            }

            let centerNdcX = dot(relCenter, right) / (centerDepth * safeAspect * tanHalfFov)
            let centerNdcY = dot(relCenter, camUp) / (centerDepth * tanHalfFov)
            if abs(centerNdcX) > 1.15 || abs(centerNdcY) > 1.15 { continue }

            let cx = CGFloat((centerNdcX + 1) * 0.5) * viewWidth
            let cy = CGFloat((centerNdcY + 1) * 0.5) * viewHeight
            let clampedCx = cx.clamped(to: 0...viewWidth)
            let clampedCy = cy.clamped(to: 0...viewHeight)
            var left = Int(minPx.rounded()).clamped(to: 0...(Int(viewWidth) - 1))
            var rightPx = Int(maxPx.rounded()).clamped(to: (left + 1)...Int(viewWidth))
            var top = Int(minPy.rounded()).clamped(to: 0...(Int(viewHeight) - 1))
            var bottom = Int(maxPy.rounded()).clamped(to: (top + 1)...Int(viewHeight))

            if CGFloat(rightPx - left) < minTarget {
                let halfSpan = Int(minTarget / 2)
                left = (Int(clampedCx.rounded()) - halfSpan).clamped(to: 0...(max(Int(viewWidth) - Int(minTarget), 0)))
                rightPx = min(left + Int(minTarget), Int(viewWidth))
            }
            if CGFloat(bottom - top) < minTarget {
                let halfSpan = Int(minTarget / 2)
                top = (Int(clampedCy.rounded()) - halfSpan).clamped(to: 0...(max(Int(viewHeight) - Int(minTarget), 0)))
                bottom = min(top + Int(minTarget), Int(viewHeight))
            }

            out.append(MacVirtualWorldNode(
                virtualId: MacWorldVirtualId.sceneVirtualId(localId: target.localId),
                frame: CGRect(x: CGFloat(left), y: CGFloat(top),
                              width: CGFloat(rightPx - left), height: CGFloat(bottom - top)),
                label: target.label,
                roleDescription: target.roleDescription,
                isHudPrim: false,
                localId: target.localId,
                center: CGPoint(x: clampedCx, y: clampedCy),
                hitPriority: -target.distMeters))
        }
        return out
    }

    // MARK: Vector helpers (WorldRenderer.kt:999-1017)

    private static func dot(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
        a.x * b.x + a.y * b.y + a.z * b.z
    }

    private static func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
        SIMD3<Float>(
            a.y * b.z - a.z * b.y,
            a.z * b.x - a.x * b.z,
            a.x * b.y - a.y * b.x)
    }

    private static func normalize(_ v: SIMD3<Float>) -> SIMD3<Float> {
        let len = (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot()
        guard len > 1e-6 else { return SIMD3<Float>(1, 0, 0) }
        return v / len
    }
}

// MARK: - HUD layout limits (WorldRenderer.kt:2035-2038, spec S18)

/// The portable HUD geometry numbers (spec §4 S18 / V12):
/// scale clamped [0.4, 1.9], pan clamped ±1.5 view units,
/// reset restores scale 1 / offsets 0, changing the HUD
/// selection resets scale/pan. The renderer chunk applies
/// these; the Controls pane's HUD scale buttons step by
/// `scaleStep` (WorldScreen.kt `HUD_SCALE_STEP = 0.15`).
/// `nudgeHudOffset` is deliberately NOT mirrored — it is
/// dead code in PR #17 (no caller; spec trap T10): HUD pan
/// is only via one-finger drag or the reset button.
enum MacHudLayoutLimits {
    static let scaleMin: Float = 0.4
    static let scaleMax: Float = 1.9
    static let scaleStep: Float = 0.15
    static let offsetMax: Float = 1.5

    static func clampedScale(_ value: Float) -> Float {
        min(max(value, scaleMin), scaleMax)
    }

    static func clampedOffset(_ value: Float) -> Float {
        min(max(value, -offsetMax), offsetMax)
    }
}

// MARK: - The accessible surface (WorldSurfaceView.kt:46-140)

/// One virtual node's VoiceOver element: an
/// `NSAccessibilityElement` whose `.press` action routes
/// through the surface's `virtualNodeClickHandler`. The
/// element keeps the node's id so the surface can find the
/// node again when VoiceOver activates it; the frame is
/// screen coordinates, converted from the node's view frame
/// when the element is built.
final class MacWorldAccessibilityElement: NSAccessibilityElement {
    var virtualId: Int = 0
    weak var surface: MacWorldSurfaceView?

    override func accessibilityPerformPress() -> Bool {
        guard let surface, let node = surface.node(forVirtualId: virtualId) else { return false }
        let size = surface.bounds.size
        return surface.virtualNodeClickHandler?(node, size) ?? false
    }
}

/// The accessible 3D world surface: the AppKit host for the
/// Filament world view and the worn HUD pass, in the shape
/// of Android's `WorldSurfaceView` (WorldSurfaceView.kt:
/// 46-140) translated to macOS parameters — mouse +
/// trackpad instead of touch, a multi-window desktop UI
/// instead of a single phone screen, VoiceOver instead of
/// TalkBack.
///
/// - The surface is ONE accessible element (role `.group`,
///   label "3D World Viewport") with virtual button
///   children (D-WA-1, D-WA-3) — never a focus trap.
/// - A mouse-down on the surface reports through
///   `onViewportMouseDown` so the HUD can release keyboard
///   focus back to the 3D view (WorldSurfaceView.kt:68,
///   `onViewportTouchDown`), and routes the click: a point
///   inside a virtual HUD node rect belongs to the HUD
///   (the node's `.press` action), otherwise the world
///   owns it (`onSurfaceTap`) — the single-pointer split
///   (WorldRenderer.kt:397-410), in macOS form.
/// - First-responder gain / loss reports through
///   `onViewportFocusChanged` (WorldSurfaceView.kt:62,
///   116-123); the window going key / resigning key
///   reports through `onWindowFocusStateChanged`.
/// - A tap is a mouse-up with at most 24 pt Manhattan
///   travel within 500 ms of the mouse-down (spec S10);
///   a drag past the slop reports its delta to the
///   renderer (orbit, or HUD pan when a HUD is displayed
///   — spec S9). While a HUD is displayed the surface
///   gestures address the HUD, so the world-view chunk
///   MUST keep a visible HUD-hide affordance (HUD chip /
///   "None" menu item) or users are trapped behind their
///   HUD (spec trap T4) — this view never hides the HUD
///   itself.
/// - `invalidateVirtualNodes()` clears the 750 ms cache and
///   posts a layout-changed notification, the AppKit
///   analogue of `invalidateRoot()`
///   (WorldSurfaceView.kt:182-185).
///
/// TODO(first-Xcode-build) T-WA-1: confirm on a real Mac
/// that VoiceOver exposes the `.group` host with its
/// `.button` children and that `.press` reaches
/// `accessibilityPerformPress` (the API is AppKit; the
/// behaviour is unproven in this shell until the first
/// build). TODO(first-Xcode-build) T-WA-2: confirm the
/// layout-changed post re-reads the children (the
/// notification is AppKit; the re-read is unproven until
/// the first build).
final class MacWorldSurfaceView: NSView {
    /// Invoked with the view-space click point when the
    /// world owns the click (no HUD node under the point).
    /// Return true when the tap was handled (a HUD touch
    /// or a world pick); the trunk's `onSurfaceTap`
    /// (WorldRenderer.kt:397-410) returns the same bool.
    var onSurfaceTap: ((CGPoint) -> Bool)?

    /// Invoked whenever this view gains or loses
    /// first-responder status (WorldSurfaceView.kt:62).
    var onViewportFocusChanged: ((Bool) -> Void)?

    /// Invoked whenever the hosting window goes key or
    /// resigns key (the macOS form of
    /// `onWindowFocusStateChanged`, WorldSurfaceView.kt:65
    /// — AppKit has no per-view global-focus listener; the
    /// window's key state is the observable equivalent).
    var onWindowFocusStateChanged: ((Bool) -> Void)?

    /// Invoked on a direct mouse-down so HUD overlays can
    /// release keyboard focus back to the 3D view
    /// (WorldSurfaceView.kt:68, `onViewportTouchDown`).
    var onViewportMouseDown: (() -> Void)?

    /// Invoked on a mouse drag that travelled past the tap
    /// slop, with the event's delta in points: the renderer
    /// orbits the camera when no HUD is displayed, or pans
    /// the HUD when one is (WorldRenderer.kt `Touch`
    /// ACTION_MOVE, spec S9). The drag is renderer-owned;
    /// the view only reports the delta — a second pointer
    /// has no macOS equivalent (trackpad pinch is the
    /// optional alternative, never required; spec S8).
    var onWorldDragDelta: ((dx: CGFloat, dy: CGFloat) -> Void)?

    /// Supplies the bounded virtual accessibility nodes for
    /// the current viewport size (WorldSurfaceView.kt:71).
    /// The renderer composes the HUD nodes
    /// (`MacWorldHudNodeBuilder`) and the scene nodes
    /// (`MacWorldSceneNodeBuilder`) here.
    var virtualNodesProvider: ((CGSize) -> [MacVirtualWorldNode])?

    /// Handles `.press` on a virtual node (worn HUD prim
    /// touch or 3D object/avatar action sheet —
    /// WorldSurfaceView.kt:74).
    var virtualNodeClickHandler: ((MacVirtualWorldNode, CGSize) -> Bool)?

    private var nodeCache = MacWorldNodeCache()
    private var childElements: [Int: MacWorldAccessibilityElement] = [:]
    private var windowObservers: [NSObjectProtocol] = []

    /// The tap rule (spec S10 / V10, trunk
    /// WorldRenderer.kt `Touch`: `TAP_SLOP_PX = 24`,
    /// `TAP_MAX_MS = 500`): a tap is a mouse-up with
    /// Manhattan travel at most 24 pt within 500 ms of
    /// the mouse-down. macOS has no touch-exploration
    /// mode, so the trunk's TalkBack duration waiver has
    /// no macOS form (spec trap T6) — the slop test always
    /// applies, the duration test always applies.
    static let tapMaxMs: TimeInterval = 500
    static let tapSlopPt: CGFloat = 24
    private var downPoint: CGPoint?
    private var downTime: TimeInterval = 0
    private var dragged = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    deinit {
        for observer in windowObservers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: Accessibility identity (D-WA-3)

    override var isAccessibilityElement: Bool {
        get { true }
        set { /* The surface is always one accessible element. */ }
    }

    override func accessibilityLabel() -> String? {
        "3D World Viewport"
    }

    override func accessibilityRole() -> NSAccessibility.Role? {
        .group
    }

    override func accessibilityRoleDescription() -> String? {
        "3D world viewport"
    }

    override func accessibilityChildren() -> [Any]? {
        currentNodes().map { node in
            if let existing = childElements[node.virtualId] {
                existing.setAccessibilityFrame(screenFrame(for: node.frame))
                existing.setAccessibilityLabel(node.label)
                if let role = node.roleDescription {
                    existing.setAccessibilityRoleDescription(role)
                }
                return existing
            }
            let element = MacWorldAccessibilityElement()
            element.virtualId = node.virtualId
            element.surface = self
            element.setAccessibilityParent(self)
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(node.label)
            if let role = node.roleDescription {
                element.setAccessibilityRoleDescription(role)
            }
            element.setAccessibilityFrame(screenFrame(for: node.frame))
            childElements[node.virtualId] = element
            return element
        }
    }

    /// The node for a virtual id, or nil when the id is not
    /// in the current node list (a stale VoiceOver element).
    func node(forVirtualId virtualId: Int) -> MacVirtualWorldNode? {
        currentNodes().first { $0.virtualId == virtualId }
    }

    /// The node under a view-space point, honouring the
    /// hit-priority rule (WorldSurfaceView.kt:214-225,
    /// D-WA-7) — or nil when no node covers the point.
    func node(at point: CGPoint) -> MacVirtualWorldNode? {
        var best: MacVirtualWorldNode?
        for node in currentNodes() {
            if node.frame.contains(point) {
                if let current = best {
                    if macCompareWorldNodeHitPriority(node, current) > 0 {
                        best = node
                    }
                } else {
                    best = node
                }
            }
        }
        return best
    }

    /// Notify VoiceOver that the virtual nodes may have
    /// updated (WorldSurfaceView.kt:182-185,
    /// `invalidateRoot()`): clear the cache and post a
    /// layout-changed notification for this element. Call
    /// on ANY HUD transform change — select, scale, reset,
    /// AND drag-pan (spec trap T11: the trunk invalidates
    /// on select/scale/reset only, leaving TalkBack bounds
    /// stale across a drag-pan) — and whenever the scene
    /// targets re-select (at most 1 Hz).
    func invalidateVirtualNodes() {
        nodeCache.invalidate()
        childElements.removeAll()
        NSAccessibility.post(element: self, notification: .layoutChanged)
    }

    /// VoiceOver activation of the viewport itself (the
    /// trunk's TalkBack double-tap on the bare viewport,
    /// WorldSurfaceView.kt:113-122 `performClick()`): tap
    /// the viewport centre through `onSurfaceTap`. The
    /// returned Bool is the tap-handled signal — the view
    /// never reports "tap succeeded" merely because the
    /// press was delivered (spec trap T5: `performClick`
    /// always returns true on Android; the handled signal
    /// is `onSurfaceTap`'s Boolean, not the press's).
    override func accessibilityPerformPress() -> Bool {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        return onSurfaceTap?(center) ?? false
    }

    // MARK: Focus (WorldSurfaceView.kt:116-123, 151-156)

    override var acceptsFirstResponder: Bool { true }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            onViewportFocusChanged?(true)
        }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned {
            onViewportFocusChanged?(false)
        }
        return resigned
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        for observer in windowObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        windowObservers = []
        guard let window else { return }
        windowObservers = [
            NotificationCenter.default.addObserver(
                forName: NSWindow.didBecomeKeyNotification, object: window,
                queue: .main) { [weak self] _ in
                self?.onWindowFocusStateChanged?(true)
            },
            NotificationCenter.default.addObserver(
                forName: NSWindow.didResignKeyNotification, object: window,
                queue: .main) { [weak self] _ in
                self?.onWindowFocusStateChanged?(false)
            },
        ]
    }

    // MARK: Pointer (WorldRenderer.kt:397-410, 1659-1673)

    override func mouseDown(with event: NSEvent) {
        onViewportMouseDown?()
        let point = convert(event.locationInWindow, from: nil)
        downPoint = point
        downTime = event.timestamp
        dragged = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let down = downPoint else { return }
        let point = convert(event.locationInWindow, from: nil)
        let travel = abs(point.x - down.x) + abs(point.y - down.y)
        if travel > Self.tapSlopPt {
            dragged = true
        }
        if dragged {
            onWorldDragDelta?(dx: event.deltaX, dy: event.deltaY)
        }
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            downPoint = nil
            dragged = false
            super.mouseUp(with: event)
        }
        guard let down = downPoint else { return }
        let point = convert(event.locationInWindow, from: nil)
        let travel = abs(point.x - down.x) + abs(point.y - down.y)
        // The tap rule (spec S10): not dragged AND within
        // 500 ms. A drag ends here with no tap; the drag
        // itself was already reported delta by delta.
        // Pointer capture releases on mouse-up: the world
        // drag ends here, and the next down re-decides the
        // owner (see `MacPointerCapture` in
        // MacWorldInputFocus.swift). AppKit delivers the
        // drag/up sequence to the down view regardless; the
        // split is decided once, at mouse-down, and the tap
        // is routed once, here.
        let elapsedMs = (event.timestamp - downTime) * 1000
        guard !dragged && travel <= Self.tapSlopPt && elapsedMs < Self.tapMaxMs else { return }
        // A HUD node under the point owns the click: route
        // it through the node's `.press` action (the
        // single-pointer split — the trunk's onSurfaceTap
        // checks displayedHudId first,
        // WorldRenderer.kt:401-404).
        if let node = node(at: point) {
            _ = virtualNodeClickHandler?(node, bounds.size)
            return
        }
        // Otherwise the world owns the click: the tap
        // handler picks the world (or the HUD ray-pick when
        // a HUD is displayed — the renderer decides, as the
        // trunk's onSurfaceTap does). The returned Bool is
        // the handled signal (spec trap T5); the view
        // reports nothing itself.
        _ = onSurfaceTap?(point)
    }

    // MARK: Private

    private func currentNodes() -> [MacVirtualWorldNode] {
        let size = bounds.size
        guard size.width > 0 && size.height > 0 else { return [] }
        let nowMs = Int64(DispatchTime.now().uptimeNanoseconds / 1_000_000)
        return nodeCache.value(width: size.width, height: size.height, nowMs: nowMs) {
            virtualNodesProvider?(size) ?? []
        }
    }

    private func screenFrame(for viewFrame: CGRect) -> NSRect {
        guard let window else { return viewFrame }
        let windowRect = convert(viewFrame, to: nil)
        return window.convertToScreen(windowRect)
    }
}

// MARK: - Small helpers

private extension CGFloat {
    /// Clamp to a closed range (the trunk's `coerceIn`).
    func clamped(to range: ClosedRange<CGFloat>) -> CGFloat {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

private extension Int {
    /// Clamp to a closed range (the trunk's `coerceIn`).
    func clamped(to range: ClosedRange<Int>) -> Int {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

private extension Float {
    /// Clamp to a closed range (the trunk's `coerceIn`).
    func clamped(to range: ClosedRange<Float>) -> Float {
        min(max(self, range.lowerBound), range.upperBound)
    }
}

private extension String {
    /// Nil when the trimmed string is empty (the trunk's
    /// `trim()?.takeIf { it.isNotEmpty() }`).
    var nonEmptyOrNil: String? {
        let trimmed = trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }
}
