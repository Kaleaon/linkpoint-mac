import Foundation

// MARK: - Killer Frost water prims, reflections cubemap bind (cycle 91)
//
// A framework-free Swift mirror of the Android trunk's
// `EnvironmentMapBind.kt` (landed remote main `0985e441`,
// "feat(app): Killer Frost water prims — reflections cubemap
// bind for prim water", parent `dedb0723`, tree `6ecf5b0b`,
// committed 2026-12-03T06:38:23Z; core blob `37b1c087`),
// grounded in design §6, W-3 (the class2 single-`environmentMap`
// form; Killer Frost water prims, Phase 5 track, step (c)+(d)).
// Trunk refs: `hidden_files/c91-ref-android-mac/`
// (`commit-0985e441.json`, `compare-parsed.json`,
// `EnvironmentMapBind.kt` blob `37b1c087`,
// `EnvironmentMapBindTest.kt` blob `1aa113ee`,
// `WaterPrimRenderer.kt` blob `78825e27`,
// `WorldRenderer.kt` blob `92338cd2` — all four blob SHAs
// recomputed with `git hash-object` and matching the commit
// JSON exactly).
//
// macOS parameters: the resolver is generic over the texture
// type so the pure half stays Filament-free, exactly like the
// trunk's `:core` generic — the shell passes opaque `AnyObject`
// cubemap handles (the Filament Metal world view casts them to
// its texture type when it applies the bind), and the vectors
// pass stand-in objects. The caller owns the applied state —
// it stores the texture it last passed in, and applies the
// result only when `changed` is true.
//
// No Xcode compile exists on this VM — Apple proof pending.

/// Which reflections-cubemap texture a water material instance
/// samples (design §6, W-3).
///
/// The viewer binds one environment map per water surface;
/// Linkpoint's reflections cubemap is rebuilt as a fresh texture
/// object when the SH fingerprint moves, so texture IDENTITY is
/// the rebind trigger — the same object passed every sync in
/// between costs nothing, and the water uses the previous sync's
/// cubemap for one sync after a rebuild (the same sky either
/// way, no pop). A null bind restores the white placeholder and
/// flips `uUseEnvironmentMap` back to 0, so the analytic
/// `atmosphereColor` path resumes.
struct MacEnvironmentMapBind<T: AnyObject> {
    /// The instance's parameters must move this sync; false
    /// writes nothing.
    var changed: Bool
    /// Texture to bind to `uEnvironmentMap` when `changed` is
    /// true; nil restores the white placeholder (the unbind).
    /// Meaningless when `changed` is false.
    var texture: T?
    /// Set `uUseEnvironmentMap` 1 when `changed` is true; false
    /// keeps the analytic path. Meaningless when `changed` is
    /// false.
    var useEnvironmentMap: Bool
}

/// Decide the reflections-cubemap bind for one water material
/// instance from the incoming texture and the one currently
/// applied to it.
///
/// - same identity (including null-to-null) → no change: the
///   instance already shows the right thing, and the flag is
///   never re-set;
/// - a real texture → bind it and set `uUseEnvironmentMap` 1;
/// - null after a real texture → restore the placeholder and
///   set the flag 0 (the analytic path resumes).
///
/// A fresh instance resolves against "nothing applied"
/// (`applied = nil`): with a cubemap already bound it takes the
/// cubemap at once, with none it stays on its white-placeholder
/// defaults — so a prim that appears after the cubemap lands
/// never shows the analytic path until a (possibly
/// never-coming) rebind.
func resolveEnvironmentMapBind<T: AnyObject>(
    texture: T?,
    applied: T?
) -> MacEnvironmentMapBind<T> {
    if texture === applied { return MacEnvironmentMapBind(changed: false, texture: nil, useEnvironmentMap: false) }
    if texture != nil { return MacEnvironmentMapBind(changed: true, texture: texture, useEnvironmentMap: true) }
    return MacEnvironmentMapBind(changed: true, texture: nil, useEnvironmentMap: false)
}
