import Foundation
import simd

// Mirror cycle 467 (macOS) pinned vectors: Android PR #121
// feature 738da60b — glTF 2.0 PBR face params/resolution/
// alpha routing/slot+KHR semantics and Sun/Moon shadow
// capability/gating, translated to Filament/Metal (4-cascade
// CSM, cycle-466 prim_lit materials). GLES single-map PCF
// numbers pinned as record only. First Xcode run must
// execute pinnedVectors467(); UNVERIFIED-ON-APPLE.

public enum MacGltfPbrShadowPolicyTestVectors467 {
    public static func pinnedVectors467() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func near(_ a: Float, _ b: Float) -> Bool {
            abs(a - b) < 0.0001
        }

        // Draw-item defaults (GlesDrawList).
        let face = MacGltfPbrFace467()
        check("defaults", !face.isPbr && face.metallic == 0
            && near(face.roughness, 0.85)
            && face.emissive == SIMD3<Float>(0, 0, 0)
            && !face.doubleSided && !face.hasNormalMap
            && !face.hasMetallicRoughnessMap
            && !face.hasEmissiveMap
            && face.transform(for: .baseColor) == nil
            && face.transform(for: .normal) == nil
            && face.transform(for: .metallicRoughness) == nil
            && face.transform(for: .emissive) == nil)

        // Resolution: neither id nor override -> no attempt;
        // id unfetched+unfailed -> pending; fetched or failed
        // -> not pending; override-only never pends.
        check("resolveNone", macPbrResolution467(
            hasMaterialID: false, hasOverride: false,
            fetched: false, fetchFailed: false)
            == MacPbrResolution467(
                attemptsResolve: false, pendingFetch: false))
        check("resolvePending", macPbrResolution467(
            hasMaterialID: true, hasOverride: false,
            fetched: false, fetchFailed: false)
            == MacPbrResolution467(
                attemptsResolve: true, pendingFetch: true))
        check("resolveFetched", !macPbrResolution467(
            hasMaterialID: true, hasOverride: false,
            fetched: true, fetchFailed: false).pendingFetch)
        check("resolveFailed", !macPbrResolution467(
            hasMaterialID: true, hasOverride: false,
            fetched: false, fetchFailed: true).pendingFetch)
        check("resolveOverrideOnly", macPbrResolution467(
            hasMaterialID: false, hasOverride: true,
            fetched: false, fetchFailed: false)
            == MacPbrResolution467(
                attemptsResolve: true, pendingFetch: false))

        // Diagnostics alpha-mode names.
        check("alphaModeNames",
            macPbrAlphaModeName467(.opaque) == "OPAQUE"
            && macPbrAlphaModeName467(.mask) == "MASK"
            && macPbrAlphaModeName467(.blend) == "BLEND"
            && macPbrAlphaModeName467(nil) == nil)

        // Alpha routing: alpha = raw * base alpha clamped;
        // OPAQUE opaque/cutoff 0/effective 1; MASK opaque
        // with material cutoff; BLEND transparent/cutoff 0.
        let opaque = macPbrAlphaRoute467(
            mode: .opaque, materialAlphaCutoff: 0.5,
            rawAlpha: 0.5, baseColorAlpha: 0.5)
        check("routeOpaque", !opaque.isTransparent
            && opaque.alphaCutoff == 0
            && near(opaque.alpha, 0.25)
            && opaque.effectiveAlpha == 1)
        let mask = macPbrAlphaRoute467(
            mode: .mask, materialAlphaCutoff: 0.33,
            rawAlpha: 2, baseColorAlpha: 0.4)
        check("routeMask", !mask.isTransparent
            && near(mask.alphaCutoff, 0.33)
            && near(mask.alpha, 0.8)
            && near(mask.effectiveAlpha, 0.8))
        let blend = macPbrAlphaRoute467(
            mode: .blend, materialAlphaCutoff: 0.33,
            rawAlpha: 0.9, baseColorAlpha: 1)
        check("routeBlend", blend.isTransparent
            && blend.alphaCutoff == 0
            && near(blend.effectiveAlpha, 0.9))

        // Colour multiply + jelly wins, jelly never PBR.
        check("faceColor", macPbrFaceColor467(
            teColor: SIMD3<Float>(0.5, 1, 0.25),
            baseColor: SIMD3<Float>(0.2, 0.5, 1),
            isJelly: false)
            == SIMD3<Float>(0.1, 0.5, 0.25))
        check("jellyColor", macPbrFaceColor467(
            teColor: SIMD3<Float>(1, 1, 1),
            baseColor: SIMD3<Float>(1, 1, 1), isJelly: true)
            == SIMD3<Float>(0.55, 0.62, 0.72))
        check("jellyNotPbr", macPbrIsPbr467(
            resolved: true, isJelly: false)
            && !macPbrIsPbr467(resolved: true, isJelly: true)
            && !macPbrIsPbr467(resolved: false, isJelly: false))

        // Slot gate + white-fallback flag.
        check("slotGate", macPbrSlotLoads467(
            isPbr: true, isJelly: false)
            && !macPbrSlotLoads467(isPbr: true, isJelly: true)
            && !macPbrSlotLoads467(isPbr: false, isJelly: false))
        check("slotFlag", macPbrSlotFlag467(
            hasMap: true, textureBound: true)
            && !macPbrSlotFlag467(
                hasMap: true, textureBound: false)
            && !macPbrSlotFlag467(
                hasMap: false, textureBound: true))

        // Factor clamps.
        check("clamps",
            macPbrClampedMetallic467(-0.5) == 0
            && macPbrClampedMetallic467(1.5) == 1
            && near(macPbrClampedRoughness467(0), 0.04)
            && macPbrClampedRoughness467(2) == 1)

        // MR combine: R occlusion, G*roughness, B*metallic.
        let mr = macPbrCombineMetallicRoughness467(
            mapSample: SIMD3<Float>(0.5, 0.5, 0.25),
            metallicFactor: 0.8, roughnessFactor: 0.6)
        check("mrCombine", near(mr.occlusion, 0.5)
            && near(mr.roughness, 0.3)
            && near(mr.metallic, 0.2))
        let mrNone = macPbrCombineMetallicRoughness467(
            mapSample: nil, metallicFactor: 0,
            roughnessFactor: 0.85)
        check("mrNoMap", mrNone.occlusion == 1
            && near(mrNone.roughness, 0.85)
            && mrNone.metallic == 0)
        check("mrRoughFloor", near(
            macPbrCombineMetallicRoughness467(
                mapSample: SIMD3<Float>(1, 0, 1),
                metallicFactor: 1,
                roughnessFactor: 1).roughness, 0.04))

        // sRGB linearisation + emissive combine.
        check("srgb", macPbrSrgbToLinear467(0) == 0
            && near(macPbrSrgbToLinear467(1), 1)
            && near(macPbrSrgbToLinear467(0.04045), 0.0031308))
        check("emissiveNoMap", macPbrEmissive467(
            factor: SIMD3<Float>(0.2, 0.3, 0.4),
            mapSample: nil)
            == SIMD3<Float>(0.2, 0.3, 0.4))
        let emissive = macPbrEmissive467(
            factor: SIMD3<Float>(0.5, 0.5, 0.5),
            mapSample: SIMD3<Float>(1, 0, 1))
        check("emissiveMap", near(emissive.x, 0.5)
            && emissive.y == 0 && near(emissive.z, 0.5))

        // Normal decode + back-face flip sign.
        check("normalDecode", macPbrDecodedNormal467(
            sample: SIMD3<Float>(0.5, 0.5, 1))
            == SIMD3<Float>(0, 0, 1))
        check("normalFlip",
            macPbrGeometricNormalSign467(
                isFrontFacing: true) == 1
            && macPbrGeometricNormalSign467(
                isFrontFacing: false) == -1)

        // KHR UV: nil identity; scale -> rotate -> offset.
        check("khrIdentity", macPbrKhrUv467(
            uv: SIMD2<Float>(0.3, 0.7), transform: nil)
            == SIMD2<Float>(0.3, 0.7))
        let khr = macPbrKhrUv467(
            uv: SIMD2<Float>(1, 0),
            transform: MacUVTransform(
                offsetU: 0.25, offsetV: 0.5,
                scaleU: 2, scaleV: 3,
                rotation: Float.pi / 2))
        check("khrTransform", near(khr.x, 0.25)
            && near(khr.y, 2.5))

        // PBR materials are cycle-466 canonical Metal set.
        check("pbrMaterials", macPbrMaterialNames467 == [
            "prim_lit", "prim_lit_mask",
            "prim_lit_skinned", "prim_lit_skinned_mask"]
            && macPbrMaterialNames467.allSatisfy {
                MacMaterialPrecompilePolicy466
                    .canonicalNames.contains($0) })

        // Culling: scene / shadow / terrain.
        check("cullScene", macPbrSceneCull467(
            isTransparentPass: false, doubleSided: false)
            && !macPbrSceneCull467(
                isTransparentPass: true, doubleSided: false)
            && !macPbrSceneCull467(
                isTransparentPass: false, doubleSided: true))
        check("cullShadow", macPbrShadowCull467(
            doubleSided: false)
            && !macPbrShadowCull467(doubleSided: true)
            && !macPbrTerrainShadowCull467)

        // Desktop capability: Filament leg, no badges/pill,
        // detail clamped 0...2, options + slider gate.
        let cap = macShadowCapability467
        check("capability", cap.sunMoonEnabled
            && cap.projectorsEnabled
            && cap.sunMoonSummary
                == "4-cascade PCF directional Sun/Moon shadow maps"
            && cap.projectorsSummary
                == "Directional CSM + contact shadows + spot projectors"
            && cap.sunMoonBadge == nil
            && cap.projectorsBadge == nil
            && cap.statusLine == nil)
        check("effectiveDetail",
            cap.effectiveSelectedDetail(rawDetail: -1) == 0
            && cap.effectiveSelectedDetail(rawDetail: 1) == 1
            && cap.effectiveSelectedDetail(rawDetail: 5) == 2)
        check("detailOptions",
            macShadowDetailOptions467.map { $0.detail }
                == [0, 1, 2]
            && macShadowDetailOptions467.map { $0.label } == [
                "None", "Sun / Moon",
                "Sun / Moon + Projectors"]
            && [0, 1, 2].allSatisfy {
                macShadowOptionEnabled467(detail: $0) })
        check("sliderGate",
            !macShadowResolutionSliderVisible467(rawDetail: 0)
            && macShadowResolutionSliderVisible467(rawDetail: 1)
            && macShadowResolutionSliderVisible467(rawDetail: 2))

        // Shadow gate: detail >= 1, saver off, usable light
        // with normalised z > 0.03.
        check("gateOn", macSunMoonShadowGate467(
            shadowDetail: 1,
            lightDirection: SIMD3<Float>(0, 0, 1)))
        check("gateDetail0", !macSunMoonShadowGate467(
            shadowDetail: 0,
            lightDirection: SIMD3<Float>(0, 0, 1)))
        check("gateSaver", !macSunMoonShadowGate467(
            shadowDetail: 2, lowPowerSaverEnabled: true,
            lightDirection: SIMD3<Float>(0, 0, 1)))
        check("gateZeroLight", !macSunMoonShadowGate467(
            shadowDetail: 1,
            lightDirection: SIMD3<Float>(0, 0, 0)))
        check("gateHorizon", !macSunMoonShadowGate467(
            shadowDetail: 1,
            lightDirection: SIMD3<Float>(0, 10, 0.3))
            && macSunMoonShadowGate467(
                shadowDetail: 1,
                lightDirection: SIMD3<Float>(0, 10, 0.31)))

        // Desktop tiers + cascades credited from SunShadow.
        check("tiers", macShadowTier467(shadowDetail: 0)
                == .none
            && macShadowTier467(shadowDetail: 1)
                == .sunMoonCsm
            && macShadowTier467(shadowDetail: 2)
                == .sunMoonCsmProjectors
            && macShadowTier467(shadowDetail: 9)
                == .sunMoonCsmProjectors
            && macSunCascades == 4)

        // Desktop map size: blurHappy max, no 2048 cap.
        check("mapSizeDesktop", macShadowMapSize467(
            viewportWidth: 1920, viewportHeight: 1080,
            resolutionScale: 1) == 1936)
        check("mapSizeRetina", macShadowMapSize467(
            viewportWidth: 3024, viewportHeight: 1964,
            resolutionScale: 1) == 3040)

        // Filament bias starting point.
        check("bias", near(macShadowConstantBias467, 0.001)
            && macShadowNormalBias467 == 1)

        // GLES record: geometry, size formula, PCF kernel.
        typealias R = MacGlesPbrShadowRecord467
        check("glesRecord", R.halfExtent == 48
            && R.lightDistance == 96 && R.nearPlane == 2
            && R.farPlane == 240
            && R.polygonOffsetFactor == 2
            && R.polygonOffsetUnits == 4
            && near(R.upSwitchAbsDirZ, 0.96)
            && R.pcfTapCount == 4
            && near(R.pcfTapOffsetTexels, 0.5)
            && near(R.pcfBias, 0.0025)
            && near(R.pcfStrength, 0.68)
            && near(R.pcfEdgeFadeStart, 0.85)
            && near(R.directLightScale, 2.2)
            && near(R.dielectricF0, 0.04))
        check("glesMapSize", R.mapSize(
            viewportWidth: 3024, viewportHeight: 1964,
            resolutionScale: 1) == 2048
            && R.mapSize(
                viewportWidth: 320, viewportHeight: 240,
                resolutionScale: 1) == 528
            && R.mapSize(
                viewportWidth: 1024, viewportHeight: 768,
                resolutionScale: 0.5) == 528)
        check("glesPcfBias",
            near(R.pcfSlopeBias(ndl: 0), 0.0025)
            && near(R.pcfSlopeBias(ndl: 1), 0.000875))

        return failures
    }
}
