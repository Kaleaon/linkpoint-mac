import Foundation

// Mirror cycle 595 pinned vectors: unified HUD presentation
// (Android PR #842). Pure Foundation; verified on this VM by the
// python replica recorded in docs/MIRROR-CYCLE-595.md (no Xcode —
// UNVERIFIED-ON-APPLE).

enum MacUnifiedHud595TestVectors {
    static func pinnedVectors595() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias H = MacUnifiedHud595
        func near(_ a: Float, _ b: Float) -> Bool {
            abs(a - b) < 0.0001
        }
        func prim(_ id: UInt64, _ p: MacHudVec595, _ s: MacHudVec595,
                  text: String? = nil, alpha: Float = 1,
                  water: Bool = false, anim: Bool = false)
            -> MacHudPrim595 {
            MacHudPrim595(localId: id, position: p, scale: s,
                          hoverText: text, hoverAlpha: alpha,
                          isWaterMarker: water,
                          hasAnimatedTexture: anim)
        }
        let zero = MacHudVec595(x: 0, y: 0, z: 0)

        out["constants"] = H.nativeHudScale == 2
            && H.minUserScale == 0.05 && H.maxUserScale == 10
            && H.maxExtentCoord == 64 && H.layerZStep == 0.02
            && H.layerZSlab < H.layerZStep && H.maxEdgePadding == 0.35

        // Native scale: bounds never normalize; invalid rejects.
        out["nativeScale"] = H.nativeScale(userScale: 1) == .ok(2)
            && H.nativeScale(userScale: 2) == .ok(4)
            && H.nativeScale(userScale: 0.01) == .ok(0.1)
            && H.nativeScale(userScale: 100) == .ok(20)
            && H.nativeScale(userScale: 0) == .rejected
            && H.nativeScale(userScale: -5) == .rejected
            && H.nativeScale(userScale: .nan) == .rejected
            && H.nativeScale(userScale: .infinity) == .rejected

        // Sanitizing: non-finite/zero drops (never teleports to
        // origin), negative scale absolutes + reports, finite
        // extremes clamp at 64.
        let mixed = [
            prim(1, zero, MacHudVec595(x: 0.05, y: 0.4, z: 0.2)),
            prim(2, MacHudVec595(x: .nan, y: 0, z: 0),
                 MacHudVec595(x: 1, y: 1, z: 1)),
            prim(3, zero, MacHudVec595(x: 1, y: -0.2, z: 1)),
            prim(4, zero, MacHudVec595(x: 1, y: 0, z: 1)),
            prim(5, MacHudVec595(x: 0, y: 1e9, z: 0),
                 MacHudVec595(x: 1, y: 1, z: 1)),
        ]
        if let r = H.extents(mixed) {
            out["extents"] = r.dropped == 2 && r.negativeScale == 1
                && near(r.extents.max.y, 64.5)
                && near(r.extents.min.y, -0.2)
        } else {
            out["extents"] = false
        }
        out["extentsEmpty"] = H.extents([]) == nil
            && H.extents([prim(9, MacHudVec595(x: .infinity, y: 0, z: 0),
                               MacHudVec595(x: 1, y: 1, z: 1))]) == nil

        // Anchor: zero padding = (-anchorY*aspect, anchorZ);
        // padding pulls edges in; centred HUD re-centres.
        let a0 = H.anchorView(anchorY: 0.5, anchorZ: 0.5, aspect: 2,
                              paddingH: 0, paddingTop: 0, paddingBottom: 0)
        let a1 = H.anchorView(anchorY: 0.5, anchorZ: 0, aspect: 2,
                              paddingH: 0.1, paddingTop: 0.2,
                              paddingBottom: 0)
        out["anchor"] = a0 != nil && near(a0!.x, -1) && near(a0!.y, 0.5)
            && a1 != nil && near(a1!.x, -0.8) && near(a1!.y, -0.1)
            && H.anchorView(anchorY: .nan, anchorZ: 0, aspect: 2,
                            paddingH: 0, paddingTop: 0,
                            paddingBottom: 0) == nil

        // Fit matrix: native origin preserved (no centre
        // subtraction), 0.5 m = 1 view unit at userScale 1, axis
        // map (-y, z, -x), depth slab + layer offset.
        let ext = MacHudExtents595(
            min: MacHudVec595(x: 0.02, y: -0.2, z: -0.1),
            max: MacHudVec595(x: 0.06, y: 0.35, z: 0.1))
        let m = H.fitMatrix(extents: ext, userScale: 1, offsetH: 0,
                            offsetV: 0, anchorY: 0, anchorZ: 0,
                            aspect: 16.0 / 9.0, layerIndex: 1,
                            paddingH: 0, paddingTop: 0, paddingBottom: 0)
        if let m {
            let origin = H.apply(m, MacHudVec595(x: 0.02, y: 0, z: 0))
            let top = H.apply(m, MacHudVec595(x: 0.02, y: 0, z: 0.1))
            let right = H.apply(m, MacHudVec595(x: 0.02, y: -0.2, z: 0))
            let far = H.apply(m, MacHudVec595(x: 0.06, y: 0, z: 0))
            out["fitMatrix"] = near(origin.x, 0) && near(origin.y, 0)
                && near(origin.z, 0.02)
                && near(top.y, 0.2) && near(right.x, 0.4)
                && near(far.z, 0.02 - 0.01)
        } else {
            out["fitMatrix"] = false
        }
        out["fitMatrixRejects"] = H.fitMatrix(
            extents: ext, userScale: -1, offsetH: 0, offsetV: 0,
            anchorY: 0, anchorZ: 0, aspect: 2, layerIndex: 0,
            paddingH: 0, paddingTop: 0, paddingBottom: 0) == nil

        // llSetPos/llSetScale minimize: centre shifts by
        // (-2*dy, +2*dz), height shrinks proportionally, and the
        // mouse pick at the new centre inverts to the prim while
        // the old centre no longer does.
        let minExt = MacHudExtents595(
            min: MacHudVec595(x: -0.025, y: 0.2, z: -0.325),
            max: MacHudVec595(x: 0.025, y: 0.3, z: -0.275))
        let pick = H.pickRay(clickXPoints: 400, clickYPoints: 300,
                             windowWidthPoints: 1600,
                             windowHeightPoints: 900,
                             extents: minExt, userScale: 1,
                             offsetH: 0, offsetV: 0, anchorY: 0,
                             anchorZ: 0, paddingH: 0, paddingTop: 0,
                             paddingBottom: 0)
        // Click (400,300) in 1600x900: viewX=-0.888.., viewY=1/3.
        out["pickRay"] = pick != nil
            && near(pick!.origin.y, 0.4444)
            && near(pick!.origin.z, 0.1667)
            && near(pick!.origin.x, -1.025)
            && pick!.direction == MacHudVec595(x: 1, y: 0, z: 0)
            && H.pickRay(clickXPoints: -1, clickYPoints: 0,
                         windowWidthPoints: 1600,
                         windowHeightPoints: 900, extents: minExt,
                         userScale: 1, offsetH: 0, offsetV: 0,
                         anchorY: 0, anchorZ: 0, paddingH: 0,
                         paddingTop: 0, paddingBottom: 0) == nil

        // Hovertext: front-most layer first, blank/zero-alpha/
        // water filtered, label above the prim in window points.
        let ident: [Float] = [0, 0, -1, 0, -2, 0, 0, 0,
                              0, 2, 0, 0, 0, 0, 0, 1]
        let labels = H.hoverLabels(
            layers: [
                (layerIndex: 0, prims: [
                    prim(10, zero, MacHudVec595(x: 0.1, y: 0.2, z: 0.1),
                         text: "back")], matrix: ident),
                (layerIndex: 2, prims: [
                    prim(11, zero, MacHudVec595(x: 0.1, y: 0.2, z: 0.1),
                         text: "front"),
                    prim(12, zero, MacHudVec595(x: 0.1, y: 0.2, z: 0.1),
                         text: "  "),
                    prim(13, zero, MacHudVec595(x: 0.1, y: 0.2, z: 0.1),
                         text: "ghost", alpha: 0),
                    prim(14, zero, MacHudVec595(x: 0.1, y: 0.2, z: 0.1),
                         text: "water", water: true),
                ], matrix: ident),
            ],
            windowWidthPoints: 1600, windowHeightPoints: 900,
            aspect: 16.0 / 9.0)
        out["hoverLabels"] = labels.count == 2
            && labels[0].localId == 11 && labels[1].localId == 10
            && near(labels[0].xPoints, 800)
            && near(labels[0].yPoints, 450 - 45 - 4)

        // Animated HUD faces isolate per prim; static faces share.
        out["materialIsolation"] =
            H.materialIsolationKey(localId: 7, isHud: true,
                                   hasAnimatedTexture: true)
                == "hud-anim-7"
            && H.materialIsolationKey(localId: 7, isHud: false,
                                      hasAnimatedTexture: true)
                == "anim-7"
            && H.materialIsolationKey(localId: 7, isHud: true,
                                      hasAnimatedTexture: false) == nil
        out["stereoGuard"] = !H.hudPointerDispatchAllowed(
                stereoPreviewEnabled: true)
            && H.hudPointerDispatchAllowed(stereoPreviewEnabled: false)

        // Suppression: exact restore, manually-hidden untouched,
        // no invented active, detached filtered even when the
        // worn set is empty, single-use + no nested suppress.
        var vis = MacHudVisibility595()
        vis.setVisible([1, 2, 3], active: 2)
        vis.setManuallyHidden(9, true)
        let snap = vis.suppressAllTemporarily()
        var ok = snap != nil && vis.visibleIds.isEmpty
            && vis.activeEditId == nil
            && vis.suppressAllTemporarily() == nil
        if let snap {
            ok = ok && vis.restore(snap, currentlyWornIds: [1, 2, 3])
                && vis.visibleIds == [1, 2, 3]
                && vis.activeEditId == 2
                && vis.manuallyHiddenIds == [9]
                && !vis.restore(snap, currentlyWornIds: [1, 2, 3])
        }
        var vis2 = MacHudVisibility595()
        vis2.setVisible([1, 2], active: nil)
        if let snap2 = vis2.suppressAllTemporarily() {
            ok = ok && vis2.restore(snap2, currentlyWornIds: [2])
                && vis2.visibleIds == [2]
                && vis2.activeEditId == nil
        } else {
            ok = false
        }
        var vis3 = MacHudVisibility595()
        vis3.setVisible([1], active: 1)
        if let snap3 = vis3.suppressAllTemporarily() {
            ok = ok && vis3.restore(snap3, currentlyWornIds: [])
                && vis3.visibleIds.isEmpty && vis3.activeEditId == nil
        } else {
            ok = false
        }
        out["suppression"] = ok

        return out
    }
}
