import Foundation
import simd

// MARK: - Mirror cycle 440 vectors (Android PR61)
//
// Pinned checks for MacWaterMaterialDriver.swift. Run from a
// test target / debug menu on Apple hardware — pinned, not
// executed on the build VM (no Xcode here).

private final class RecordingWaterBackend: MacWaterMaterialBackend {
    var batches: [[MacWaterDriverAction]] = []
    var all: [MacWaterDriverAction] { batches.flatMap { $0 } }
    var names: [String] { all.map { $0.name } }
    func applyWaterDriverActions(_ actions: [MacWaterDriverAction]) {
        batches.append(actions)
    }
}

private final class FakeTexture {}

enum MacWaterMaterialDriverTestVectors {
    static func checkAll() -> Bool {
        pinnedVectors440().allSatisfy { $0 }
    }

    private static func light(sunUp: Bool = true) -> MacEnvironmentLight {
        MacEnvironmentLight(
            lightDirection: SIMD3<Float>(0, 0, 1),
            lightDiffuse: SIMD3<Float>(1, 1, 1),
            sunUp: sunUp, moonUp: !sunUp,
            sunMoonGlowFactor: sunUp ? 1 : 0.25,
            sunDiffuse: SIMD3<Float>(1, 1, 1),
            sunAmbient: SIMD3<Float>(0.2, 0.2, 0.2),
            rawAmbient: SIMD3<Float>(0.1, 0.1, 0.1),
            moonDiffuse: SIMD3<Float>(0.1, 0.1, 0.1),
            moonAmbient: SIMD3<Float>(0.05, 0.05, 0.05))
    }

    private static func params(
        current: UUID, next: UUID? = nil
    ) -> MacWaterSurfaceParams {
        MacWaterSurfaceParams(
            fogColorR: 0.1, fogColorG: 0.2, fogColorB: 0.3,
            fogDensity: 0.01, fogModifier: 1,
            fresnelScale: 0.5, fresnelOffset: 0.1,
            timeSeconds: 2, pixelAngle: 0.001, waterHeight: 20,
            waveDir1X: 1, waveDir1Y: 0, waveDir2X: 0, waveDir2Y: 1,
            normalScaleMapX: 1, normalScaleMapY: 1, normalScaleMapZ: 1,
            normalMapCurrent: current, normalMapNext: next,
            blurMultiplier: 0.25,
            refractionAbove: 0.0299, refractionBelow: 0.2,
            displacerTarget: .region)
    }

    static func pinnedVectors440() -> [Bool] {
        var checks: [Bool] = []
        let idA = UUID()
        let idB = UUID()

        // 1. Params defaults (Android WaterSurfaceParams).
        let p = params(current: idA)
        checks.append(p.normalMapNext == idA)
        checks.append(p.waterBlend == 0 && p.turbulence == 0
            && p.dynamicWaves && p.caustics == 0
            && !p.volumetricLighting && p.displacers.isEmpty
            && p.refractionMode == nil && p.refractionDepth == nil
            && p.dispersion == nil)
        // 2. Prim optional forwarding exact.
        let o1 = MacWaterSurfaceParams.primOptionals(
            turbulence: nil, dynamicWaves: nil,
            caustics: nil, volumetricLighting: nil)
        checks.append(o1.turbulence == 0 && o1.dynamicWaves
            && o1.caustics == 0 && !o1.volumetricLighting)
        let o2 = MacWaterSurfaceParams.primOptionals(
            turbulence: 0.5, dynamicWaves: false,
            caustics: 3, volumetricLighting: true)
        checks.append(o2.turbulence == 0.5 && !o2.dynamicWaves
            && o2.caustics == 3 && o2.volumetricLighting)

        // 3. Init: 25 writes, exact head/tail, nil seeds silent.
        let backend = RecordingWaterBackend()
        let texA = FakeTexture()
        let driver = MacWaterMaterialDriver(
            backend: backend,
            textureProvider: { $0 == idA ? texA : nil })
        checks.append(backend.all.count == 25)
        checks.append(Array(backend.names.prefix(7)) == [
            "uFrequency", "uPhase", "uAmplitude", "uDirection01",
            "uDirection23", "uNormalScale", "uSunUp"])
        checks.append(Array(backend.names.suffix(2))
            == ["uLightDir", "uVolumetric"])
        if case .setFloats(.water, "uFrequency", let v) = backend.all[0] {
            checks.append(v == [17.951958, 12.566371, 8.975979, 15.707963])
        } else { checks.append(false) }
        // Refraction placeholder bind is clampLinear.
        let refrBind = backend.all.first { $0.name == "uRefractionMap" }
        if let refrBind,
           case .bindSampler(_, let t, let ph, let s) = refrBind {
            checks.append(t == nil && ph == .white && s == .clampLinear)
        } else { checks.append(false) }

        // 4. Seeded mid-session instance binds at once.
        let envTex = FakeTexture()
        let refrTex = FakeTexture()
        let backend2 = RecordingWaterBackend()
        let driver2 = MacWaterMaterialDriver(
            backend: backend2, textureProvider: { _ in nil },
            initialEnvironmentMap: envTex,
            initialRefractionMap: refrTex)
        checks.append(backend2.all.count == 29)
        checks.append(Array(backend2.names.suffix(4)) == [
            "uEnvironmentMap", "uUseEnvironmentMap",
            "uRefractionMap", "uUseRefraction"])
        // Same-identity rebind writes nothing; nil unbinds once.
        driver2.bindEnvironmentMap(envTex)
        checks.append(backend2.all.count == 29)
        driver2.bindEnvironmentMap(nil)
        checks.append(backend2.all.count == 31)
        driver2.bindEnvironmentMap(nil)
        checks.append(backend2.all.count == 31)
        driver2.bindRefractionMap(nil)
        checks.append(backend2.all.count == 33)

        // 5. Normal-bind resolver truth table.
        let r1 = MacWaterMaterialDriver.resolveNormalBind(
            currentId: idA, nextId: idB,
            currentReady: false, nextReady: true)
        checks.append(!r1.useNormalMap && r1.currentId == nil
            && r1.nextId == nil)
        let r2 = MacWaterMaterialDriver.resolveNormalBind(
            currentId: idA, nextId: idB,
            currentReady: true, nextReady: false)
        checks.append(r2.useNormalMap && r2.currentId == idA
            && r2.nextId == idA)
        let r3 = MacWaterMaterialDriver.resolveNormalBind(
            currentId: idA, nextId: idB,
            currentReady: true, nextReady: true)
        checks.append(r3.useNormalMap && r3.nextId == idB)

        // 6. Update order + underwater swap flips once.
        let before = backend.all.count
        driver.update(light: light(), camera: SIMD3<Float>(0, 0, 25),
                      params: p, wantUnderwater: false)
        let upd = Array(backend.all.dropFirst(before))
        checks.append(upd.first?.name == "atmosphere")
        checks.append(upd.map { $0.name }.contains("applyDisplacers"))
        // Normal map ready (idA): both slots + enable.
        checks.append(upd.map { $0.name }.filter { $0 == "uNormalMap" }.count == 1)
        checks.append(upd.map { $0.name }.contains("uUseNormalMap"))
        // 9 underwater writes ride the sync.
        let uw = upd.filter {
            if case .setFloats(.underwater, _, _) = $0 { return true }
            return false
        }
        checks.append(uw.count == 9)
        checks.append(!driver.isUnderwater)
        driver.update(light: light(), camera: SIMD3<Float>(0, 0, 10),
                      params: p, wantUnderwater: true)
        checks.append(driver.isUnderwater)
        checks.append(backend.names.filter { $0 == "swap:underwater" }.count == 1)
        // Invalid entity instance: no swap write, state flips.
        driver.update(light: light(), camera: SIMD3<Float>(0, 0, 25),
                      params: p, wantUnderwater: false,
                      entityInstanceValid: false)
        checks.append(!driver.isUnderwater)
        checks.append(backend.names.filter { $0 == "swap:water" }.isEmpty)

        // 7. onBeforeDestroyTexture: replacement rebinds,
        //    nil replacement disables the map path.
        let beforeDestroy = backend.all.count
        driver.onBeforeDestroyTexture(texA, replacement: nil)
        let destroyActions = Array(backend.all.dropFirst(beforeDestroy))
        checks.append(destroyActions.map { $0.name }
            == ["uNormalMap", "uNormalMap2", "uUseNormalMap"])
        // Unrelated texture: silent.
        let n = backend.all.count
        driver.onBeforeDestroyTexture(FakeTexture(), replacement: nil)
        checks.append(backend.all.count == n)

        // 8. Destroy + guard validator.
        driver.destroy()
        checks.append(backend.names.last == "destroy")
        let clean = MacWaterMaterialDriverGuard.validate(
            driver: "uCaustics uDynamicWaves uVolumetric bindRefractionMap clampLinear",
            region: "MacWaterMaterialDriver",
            prim: "caustics volumetricLighting",
            world: "bindWaterEnvironmentMap(nil) uninstall")
        checks.append(clean.isEmpty)
        let dirty = MacWaterMaterialDriverGuard.validate(
            driver: "", region: "setParameter(\"uRefractionMap\"",
            prim: "", world: "")
        checks.append(dirty.count >= 5)

        return checks
    }
}
