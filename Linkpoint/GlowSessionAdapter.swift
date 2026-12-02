import Foundation

// MARK: - FIRST XCODE BUILD / OPEN WORLD-VIEW ITEM: the Filament application
//
// This adapter is written against the bloom options as plain-Swift
// values on purpose: the live world view does not exist yet in the
// macOS shell (no Filament view, no `ViewerSession` constructed
// here — `ViewerSession.connect` is the session cycle's work, and
// the base Apple targets are UNVERIFIED). On the first Xcode build
// / the world-view landing, confirm in the world view only:
//   * the module name — Kotlin/Native derives it from the base
//     project name `linkpoint-base`, so it may arrive as
//     `LinkpointBase` or `linkpoint_base` (see
//     `MacViewerSession.swift` — the same open pin);
//   * the macosArm64 / macosX64 frameworks land in `Frameworks/`
//     (the `LinkpointBase.xcframework` reference already in the
//     project — confirm the macOS slices are inside it, not just
//     the iOS ones);
//   * the Filament Metal view's bloom application — the Android
//     `WorldRenderer.syncGlow` shape (`View.setBloomOptions` +
//     `ToneMapping.LINEAR` + post-processing on iff glow is on):
//     the Metal backend's `View` equivalent, its
//     `BloomOptions` spelling (enabled / strength / resolution /
//     levels / threshold / blendMode ADD), and the tone-mapping
//     enum spelling, all read from the generated
//     `LinkpointBase-Swift.h` header — never guessed from the
//     Android JNI spellings;
//   * the `uGlow` additive in the world view's materials (the
//     trunk's `prim.mat:54` `c.rgb * light + c.rgb * uGlow`): a
//     glowing face must exceed 1.0 or the 1.0 threshold never
//     fires on it — until the materials land, bloom is a
//     configured-but-blind post chain.
// Do NOT work around a mismatch by building a custom
// extract/blur/combine chain in Swift — Filament's built-in bloom
// is the decided route (design §6, E-5; `Glow.swift`).
//
// macOS parameters: the adapter is per-SESSION, not per-window —
// one scene's glow state is shared by every world-view window of
// that session, and the Settings pane's store feeds it through the
// session cycle (the LOD `lodFactor` pattern). Selection is
// mouse-driven (click in a world view), not touch; there is no
// touch path into glow at all.
//
// Standing base follow-up, carried NOT landed: the public core
// clock accessor — `animationNow()` is private
// (`ViewerSession.kt:2861`) — renderer chunks only. Nothing in
// this adapter reads the session clock.

/// The glow / bloom half of the base session, behind a class the
/// world view drives once a session is connected. It owns the
/// resolved bloom options for the current session — the renderer
/// remainder (the Filament Metal view's `setBloomOptions`
/// equivalent) reads `syncGlow()` from here.
///
/// The sync runs on the ~1/s environment cadence, not per frame:
/// the options only move when the glow flag or the settings move,
/// so the apply is gated on the last applied options — the
/// Android `WorldRenderer.syncGlow` shape (`appliedGlowBloom`).
/// Post-processing is on iff glow is on (bloom only runs inside
/// the post chain — the viewer's `sRenderGlow` gate,
/// `pipeline.cpp:7370`), and the tone mapping is LINEAR when it is
/// on, because the materials already output display-ready colour
/// and the post chain must not tone-map twice. Off restores the
/// post-processing-off view.
///
/// Threading: the caller owns the thread (the session cycle
/// decides whether the world view updates this on the main actor
/// or a background queue). This adapter adds no thread of its own.
/// Written from the UI thread (the Settings pane's store push),
/// read on the render thread in `syncGlow` — the same
/// cross-thread shape as Android `WorldRenderer.glowOn`.
final class MacGlowSessionAdapter {
    /// The session's glow flag — the `RenderGlow` equivalent. Fed
    /// by the session cycle from the live `ViewerSession`'s
    /// settings (Android `ViewerHost.glowOn`, collected from
    /// `ViewerSession`); defaults to the viewer default (on) until
    /// a session exists, so the pane's preview state is honest
    /// about the default, not about a live value.
    var glowOn: Bool = macGlowDefault

    /// The session's glow settings, from the Settings window's
    /// store via the session cycle (the LOD `lodFactor` pattern).
    /// Defaults are the viewer defaults; the store persists the
    /// user's choices per machine.
    var settings: MacGlowSettings = .viewerDefaults

    /// The bloom options last handed to the world view, or
    /// nothing before the first sync. One per session, shared by
    /// every world-view window of that session (the same
    /// single-set shape as the punctual-light faded set).
    private(set) var appliedOptions: MacGlowBloomOptions?

    /// The post-processing state the world view should hold: on
    /// iff glow is on. Read alongside the options from `syncGlow`
    /// — the view applies both together, never one without the
    /// other, so the post chain is never left on with bloom off
    /// (a double tone-map) or off with bloom on (a blind chain).
    var postProcessingEnabled: Bool {
        appliedOptions?.enabled ?? false
    }

    /// Resolve the current bloom options from the flag + settings
    /// and return them ONLY when they differ from the last applied
    /// set — nil means "nothing to apply this cadence". The caller
    /// (the world view, on the ~1/s environment cadence) applies
    /// the returned options and the matching post-processing state
    /// in one step; it never re-applies an unchanged set.
    ///
    /// The first call always returns the options (nothing applied
    /// yet) — the view starts with post-processing off and bloom
    /// unset, so the first sync is a real apply, not a no-op.
    func syncGlow() -> MacGlowBloomOptions? {
        let options = macResolveGlowBloom(enabled: glowOn, settings: settings)
        guard options != appliedOptions else { return nil }
        appliedOptions = options
        return options
    }

    /// The tone mapping the world view applies alongside the bloom
    /// options: LINEAR while post-processing is on (the materials
    /// already output display-ready colour — the post chain must
    /// not tone-map twice), the view's default otherwise. The
    /// world view owns the enum spelling (see the FIRST XCODE
    /// BUILD banner above); this returns the intent, not the
    /// Filament value.
    var toneMappingIsLinear: Bool {
        appliedOptions?.enabled ?? false
    }

    /// Forget the applied state — call on logout / session teardown
    /// so a fresh session re-applies from scratch instead of
    /// inheriting the previous session's options. Does not touch
    /// `settings` (per-machine preferences survive a logout) or
    /// `glowOn` (the next session feeds its own flag).
    func reset() {
        appliedOptions = nil
    }
}
