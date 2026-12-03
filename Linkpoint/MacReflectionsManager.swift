import Foundation
import simd

// MARK: - Killer Frost water prims, reflections cubemap manager (cycle 93)
//
// A framework-free Swift mirror of the Android trunk's
// `ReflectionsManager.kt` (app, at remote main `84017d51`, tree
// `993924d9`; blob `d0709bbf`, 9,275 B), grounded in design §6,
// W-3 (dynamic sky IBL, step 3 — the reflections cubemap and the
// skybox, regenerated from the resolved sky). Trunk refs:
// `hidden_files/c93-ref-android-mac/`
// (`commit-84017d51.json`, `ReflectionsManager.kt` blob
// `d0709bbf`, `DynamicCubemap.kt` blob `8cf2fe1c`,
// `WorldRenderer.kt` blob `8691321d` — all blob SHAs recomputed
// with `git hash-object` and matching the commit tree JSON
// exactly).
//
// Owns the scene's cubemap texture and the skybox built from it.
// `update` regenerates the cubemap from the resolved sky and
// rebuilds the texture + skybox — but only when the sky actually
// moved, gated on the same SH fingerprint the IndirectLight
// rebuild uses (`macIblFingerprint`, the `DynamicSH.fingerprint`
// mirror in `AmblitMaterial.swift` — the caller fingerprints
// with the probe-scale-aware intensity, so the reflections, the
// skybox and the irradiance SH all change on the same sync).
// The fingerprint is an INPUT here: the manager never sees the
// SH itself, so the world view computes it from the same sample
// the IndirectLight takes, on the same sync.
//
// T91-2 ANSWER (the trap the cycle-91 leg recorded as most
// dangerous): the identity gate in the water binds assumes the
// cubemap is rebuilt as a FRESH texture object on
// SH-fingerprint change — and this manager answers it exactly
// that way. `update` ALWAYS builds a brand-new texture object
// (never re-uploads into the old one); the old texture is
// retired, not destroyed, until `destroyRetired` runs after the
// water + IndirectLight have rebound in the same sync — so a
// shell that re-uploads in place would silently never rebind,
// and this manager cannot do that by construction. The retired
// texture is destroyed only after the consumers switch (the
// trunk's `destroyRetired` contract), never in the same call
// that installs the new one.
//
// macOS parameters: there is NO Filament world view in the shell
// yet (O85-1), so this file holds the pure half — the rebuild
// state machine — behind a `MacReflectionsManagerBackend`
// protocol the Filament Metal world view implements when it
// lands (the `MacWaterPrimRendererBackend` precedent: the shell
// computes values, the backend owns GPU handles). The texture
// and skybox handles are opaque `AnyObject`s (the backend casts
// them to its Metal types); the manager never sees a Filament
// type. Per-session, not per-window: one manager per session,
// shared by every world-view window of that session — the same
// single-set shape as the water-prim plan cache.
//
// No Xcode compile exists on this VM — Apple proof pending.

// MARK: - Backend

/// The Filament Metal side of the reflections cubemap, owned by
/// the future world view. The manager calls these on the ~1/s
/// environment cadence; the backend owns the texture, the
/// skybox, and the scene's skybox slot.
///
/// Upload shape (trunk `ReflectionsManager.buildTexture`):
/// the cubemap uploads one face at a time through the per-face
/// `setImage` path (zoffset is the face index) — Filament 1.81
/// removed the face-offsets overload from the API entirely, and
/// its APIGEN JNI layer takes the buffer size from the buffer
/// instead of computing it, so the 1.53.4 double-shift bug (the
/// JNI layer halving the buffer size at level 1) no longer
/// exists and the per-face path is safe again. The backend
/// takes the packed words from `MacCubemap.faceWords(level:face:)`
/// and uploads them per face / per level (Metal:
/// `replaceRegion` per face slice + mipmap level).
protocol MacReflectionsManagerBackend: AnyObject {
    /// True when the device supports R11F_G11F_B10F cubemaps
    /// (the trunk's `Texture.isTextureFormatSupported` check —
    /// run once, cached by the manager). False leaves the
    /// previous skybox (or the flat colour) in place.
    func reflectionsFormatSupported() -> Bool
    /// Build a mip-mapped SAMPLER_CUBEMAP texture from
    /// `cubemap` and upload all faces / levels; nil on any
    /// failure (a half-built texture is destroyed first —
    /// never throws, never leaves a half-built texture).
    func createReflectionsTexture(cubemap: MacCubemap) -> AnyObject?
    /// Build a skybox from `texture` (showSun false — the sun
    /// and moon discs are already baked into the generated
    /// cubemap, and a second drawn sun would double them);
    /// nil on failure (the new texture is destroyed first).
    func buildCubemapSkybox(texture: AnyObject) -> AnyObject?
    /// Build a flat-colour skybox from `skyColor` (the
    /// flag-off path — `Lighting.sky`); the manager keeps
    /// owning the returned skybox exactly as it did the
    /// world view's original flat skybox.
    func buildFlatSkybox(skyColor: SIMD3<Float>) -> AnyObject?
    /// Point the scene at `skybox` (nil clears the scene's
    /// skybox slot on teardown).
    func installSceneSkybox(_ skybox: AnyObject?)
    /// Destroy a cubemap texture.
    func destroyReflectionsTexture(_ texture: AnyObject)
    /// Destroy a skybox (a skybox does not own its texture —
    /// Lumiya session 30 — so the texture is destroyed
    /// separately, and after the skybox).
    func destroySkybox(_ skybox: AnyObject)
}

// MARK: - Manager

/// The reflections cubemap + skybox, regenerated from the
/// resolved sky. Mirrors the trunk's `ReflectionsManager`.
final class MacReflectionsManager {
    /// The cubemap texture feeding the water binds and the
    /// IndirectLight, or null while unavailable (format
    /// unsupported, first build failed, or torn down).
    private(set) var reflections: AnyObject? = nil
    /// The skybox currently installed in the scene (the
    /// cubemap skybox once installed, else the flat-colour
    /// one the manager owns from construction).
    private var skybox: AnyObject?
    /// A replaced reflections cubemap, kept alive until every
    /// consumer (water, IndirectLight) has rebound to the new
    /// texture — destroyed by `destroyRetired`, never by the
    /// call that installs the replacement.
    private var retiredTexture: AnyObject? = nil
    /// The fingerprint of the sky the current cubemap was
    /// built from, or nil before the first build / after a
    /// teardown (so the next update after the flag comes back
    /// on rebuilds from scratch).
    private var lastFingerprint: Int64? = nil
    private var formatChecked = false
    private var formatSupported = false

    /// True once a cubemap skybox has replaced the initial
    /// flat-colour skybox.
    var installed: Bool { reflections != nil }

    /// Cubemap rebuilds since creation (surfaced as
    /// `WorldStats.reflectionsRebuilds` on the trunk).
    private(set) var rebuilds = 0

    /// Takes ownership of the scene skybox from construction:
    /// the flat-colour skybox the world view starts with is
    /// destroyed when the first cubemap skybox is installed,
    /// and `destroy` tears the current skybox down before its
    /// texture.
    init(initialSkybox: AnyObject?) {
        self.skybox = initialSkybox
    }

    /// Applies one environment sample's reflections. Returns
    /// true when the cubemap (and the skybox built from it)
    /// was rebuilt; false when the sky was unchanged, the
    /// format is unsupported, or the build failed. `cubemap`
    /// is the freshly generated cubemap for this sample
    /// (`MacDynamicCubemap.generate`); `fingerprint` is the
    /// sample's SH fingerprint (`macIblFingerprint` with the
    /// probe-scale-aware intensity — the same value the
    /// IndirectLight rebuild uses, so the two agree). Never
    /// throws: an unsupported format or a failed build leaves
    /// the previous skybox (or the flat colour) in place and
    /// returns false, so a device that cannot do
    /// R11F_G11F_B10F cubemaps still renders.
    ///
    /// Install order (trunk `update`, verbatim): point the
    /// scene at the new skybox first, then destroy the old
    /// skybox; the old texture is RETIRED, not destroyed —
    /// `destroyRetired` runs after the water + IndirectLight
    /// have switched to the new texture in the same sync.
    func update(cubemap: MacCubemap, fingerprint: Int64, backend: MacReflectionsManagerBackend) -> Bool {
        if fingerprint == lastFingerprint { return false }
        if !formatChecked {
            formatSupported = backend.reflectionsFormatSupported()
            formatChecked = true
        }
        if !formatSupported { return false }
        guard let newTexture = backend.createReflectionsTexture(cubemap: cubemap) else { return false }
        guard let newSkybox = backend.buildCubemapSkybox(texture: newTexture) else {
            backend.destroyReflectionsTexture(newTexture)
            return false
        }
        let oldSkybox = skybox
        let oldTexture = reflections
        skybox = newSkybox
        reflections = newTexture
        backend.installSceneSkybox(newSkybox)
        if let oldSkybox { backend.destroySkybox(oldSkybox) }
        if let retired = retiredTexture { backend.destroyReflectionsTexture(retired) }
        retiredTexture = oldTexture
        lastFingerprint = fingerprint
        rebuilds += 1
        return true
    }

    /// Destroys a replaced reflections cubemap once all
    /// consumers have rebound (called from the world view's
    /// environment sync AFTER the water binds and the
    /// IndirectLight rebuild in the same sync — trunk
    /// `WorldRenderer.syncEnvironment`, after
    /// `ibl.update`).
    func destroyRetired(backend: MacReflectionsManagerBackend) {
        if let retired = retiredTexture {
            backend.destroyReflectionsTexture(retired)
            retiredTexture = nil
        }
    }

    /// Flag-off path (design §6 "Dynamic sky lighting"): tears
    /// the cubemap skybox and its texture down and installs a
    /// fresh flat-colour skybox from `skyColor`
    /// (`Lighting.sky`), returning it so the caller can keep
    /// calling setColor on it while the flag is off. Resets the
    /// fingerprint, so the next `update` after the flag comes
    /// back on rebuilds from scratch. The manager keeps owning
    /// the returned skybox: a later `update` destroys it when
    /// the first cubemap skybox installs, exactly as it did the
    /// world view's original flat skybox. Returns nil when the
    /// backend cannot build the flat skybox — in that case
    /// nothing is torn down (the trunk's `uninstall` cannot
    /// fail; the macOS backend can, so the failure is a
    /// no-op, D-93-4).
    @discardableResult
    func uninstall(skyColor: SIMD3<Float>, backend: MacReflectionsManagerBackend) -> AnyObject? {
        guard let flat = backend.buildFlatSkybox(skyColor: skyColor) else { return nil }
        let oldSkybox = skybox
        let oldTexture = reflections
        skybox = flat
        reflections = nil
        backend.installSceneSkybox(flat)
        if let oldSkybox { backend.destroySkybox(oldSkybox) }
        if let oldTexture { backend.destroyReflectionsTexture(oldTexture) }
        destroyRetired(backend: backend)
        lastFingerprint = nil
        return flat
    }

    /// Tears the manager down (renderer teardown — the trunk's
    /// `ReflectionsManager.destroy`, called from
    /// `WorldRenderer.destroy`): clears the scene skybox slot,
    /// destroys the skybox before its texture, destroys the
    /// texture, destroys any retired texture, and resets the
    /// fingerprint.
    func destroy(backend: MacReflectionsManagerBackend) {
        backend.installSceneSkybox(nil)
        if let skybox { backend.destroySkybox(skybox) }
        self.skybox = nil
        if let reflections { backend.destroyReflectionsTexture(reflections) }
        self.reflections = nil
        destroyRetired(backend: backend)
        lastFingerprint = nil
    }
}
