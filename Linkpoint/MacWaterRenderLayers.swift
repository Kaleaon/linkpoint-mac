import Foundation

// MARK: - Killer Frost water prims, render-target pass scaffold (cycle 117)
//
// The pure Swift mirror of the trunk's `:core WaterRenderLayers`
// (landed remote main `9ec76b87`, "feat(water): render-target
// pass scaffold — water layer + second View + offscreen
// target", parent `738b1860`, tree `a36a4d0c`, committed
// 2026-12-03T22:59:31Z = 16:59:31 CST; 6 files +288/−3),
// read in full from the GitHub API by the macOS leg itself —
// never briefed from a summary alone; refs in
// `hidden_files/c117-ref-android/` (commit JSON
// `commit-9ec76b87.json`, `WaterRenderLayers.kt` blob
// `e2912daa` (2,947 B), `WaterRenderLayersTest.kt` blob
// `6e9c7e9c` (2,122 B), `RefractionPass.kt` blob `09b1d311`
// (5,052 B), `WorldRenderer.kt` blob `80a62181` (143,756 B),
// `WaterPrimRenderer.kt` blob `16cc7327` (29,622 B),
// `EnvironmentRenderer.kt` blob `befb9893` (46,069 B) — all
// six blob SHAs recomputed and matching the API-reported
// file list; the parent blobs proving the old builder lines
// are in the same dir (`parent-WorldRenderer.kt`
// `390573c0`, `parent-WaterPrimRenderer.kt` `6bf64893`,
// `parent-EnvironmentRenderer.kt` `cff4f24a` — also
// SHA-verified; none of the three carries a
// `WaterRenderLayers` / `setLayerEnabled` / `layerMask`
// reference, so the layer assignment is entirely new in
// this commit).
//
// Filament layers are an 8-bit mask. A renderable defaults
// to layer 0 only (mask 0x01 — RenderableManager.h: "By
// default, this is 0x1") and a View shows only layer 0 by
// default (View.h: "By default, only layer 0 (bitmask
// 0x01) is visible"). So water entities live on their own
// layer bit and both Views opt in/out explicitly:
//
// - the main View shows layer 0 + the water layer
//   ([mainViewLayers]);
// - the refraction View shows layer 0 only
//   ([refractionViewLayers]), so the offscreen target
//   holds the scene behind the water.
//
// Bit 1 is the trunk choice for water; no other layer is
// assigned yet, so bit 1 is free for the whole water set
// (region water, prim-water surfaces and finite-box
// walls). The underwater variant swaps material instances
// on the same surface entity, so it needs no separate
// layer. The macOS backend applies the assignment when it
// builds each water entity (see
// `MacWaterPrimRendererBackend.createWaterPrim` /
// `createWallPrim` and the region-water creation-time rule
// in `MacEnvironmentRenderer.swift`): the entity is built
// with `.layerMask(WATER_LAYER_SELECT,
// WATER_LAYER_VALUES)` — the trunk's call shape, the
// Filament C++ `RenderableManager::Builder::layerMask
// (select, values)` spelling on Metal.
//
// This enum is pure (no Filament dependency) so the
// assignment is pinned by the vectors
// (`cycle74-macos-vectors.py`, Part AH); the app code
// only passes these constants to the Filament builders.
// The ten trunk test contracts
// (`WaterRenderLayersTest`, 10/10 per the commit
// message's verify-plan.sh line — 175 core + 50 material
// tests, WORLD COMPILE OK) are transliterated in Part AH.
//
// macOS parameters: this file is pure model code — no
// window, no menu bar, no entitlements touch it — so
// there is nothing to translate across the iOS/macOS
// parameter split; the per-view application lives in
// `MacRefractionPass.swift`, whose backend owns the two
// Views. No live caller assigns a layer yet (no Filament
// world view — O87-1); the constants + the backend rules
// are the spec the world view must satisfy when it lands.
//
// No Xcode compile exists on this VM — Apple proof pending.

/// The Filament layer assignment for the water
/// render-target pass (cycle 117, trunk
/// `WaterRenderLayers`).
enum MacWaterRenderLayers {

    /// Bit index of the water layer.
    static let waterLayer = 1

    /// Mask with only the water bit set.
    static let waterLayerMask = 0x02

    /// Mask with only the default layer (layer 0) set.
    static let defaultLayerMask = 0x01

    /// Layers the main View shows: default + water.
    static let mainViewLayers = defaultLayerMask | waterLayerMask // 0x03

    /// Layers the refraction View shows: default only —
    /// water excluded.
    static let refractionViewLayers = defaultLayerMask // 0x01

    /// The `select` argument for
    /// `RenderableManager.Builder.layerMask` when moving an
    /// entity onto the water layer: bits 0 and 1 are the
    /// ones this pass owns, everything above bit 1 is left
    /// alone.
    static let waterLayerSelect = defaultLayerMask | waterLayerMask // 0x03

    /// The `values` argument paired with
    /// [waterLayerSelect]: bit 1 set, bit 0 clear — the
    /// entity ends up on the water layer only.
    static let waterLayerValues = waterLayerMask // 0x02

    /// The renderable mask that results from moving `mask`
    /// onto the water layer only: bits 0–1 are replaced by
    /// [waterLayerValues], all higher bits are kept. A
    /// default renderable (0x01) becomes 0x02. Trunk
    /// `WaterRenderLayers.waterOnlyLayerMask`.
    static func waterOnlyLayerMask(_ mask: Int) -> Int {
        (mask & ~waterLayerSelect) | waterLayerValues
    }

    /// True when `mask` has the water bit set. Trunk
    /// `WaterRenderLayers.isOnWaterLayer`.
    static func isOnWaterLayer(_ mask: Int) -> Bool {
        (mask & waterLayerMask) != 0
    }

    /// True when a View showing `visibleLayers` renders
    /// the water layer. Trunk
    /// `WaterRenderLayers.waterVisible`.
    static func waterVisible(_ visibleLayers: Int) -> Bool {
        (visibleLayers & waterLayerMask) != 0
    }
}
