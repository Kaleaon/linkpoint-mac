import Foundation

// Mirror cycle 671 (macOS) — volume / frame-loop
// / filter cue sites, the queued c670 follow-up
// (c670 landed bell/selection/tab; volume slider
// row, renderer frame-loop and the filter
// surface stayed queued).
//
// Contract (M671), following the c670
// origin-aware pattern:
//  - M671-1 volume: the Sound panel slider cues
//    exactly once, on commit (drag end / keyboard
//    step settled), never per drag tick. Only a
//    user change in the key window cues, only
//    when the value actually moves, and only
//    while the c667 interaction gate is on and
//    the new volume is audible (> 0, finite) —
//    UI-sounds off, interaction-cues off, or
//    volume dragged to zero are all silent.
//    Programmatic volume writes (preference
//    restore, defaults reset) are silent. The
//    cue is a selection-tick performed at the
//    NEW volume, so it previews the level just
//    chosen. Master mute does not gate it: c667
//    carries Android effectiveUiOn, which
//    deliberately ignores masterMuted so mute
//    feedback itself stays audible.
//  - M671-2 frame-loop: cues raised while a
//    renderer frame is being built are queued
//    and drained exactly once at frame end.
//    Duplicate cues in one frame coalesce to
//    one (first-seen order kept); programmatic
//    frame events (flexi step, governor tier
//    change, restore) never enqueue; a drain
//    with the interaction gate off, or from a
//    background window, drops the queue
//    silently and clears it — nothing leaks
//    into the next frame. No live renderer
//    caller exists yet (c666: beginFrame has no
//    renderer attach), so the gate is the
//    attach-ready seam, not a claimed wiring.
//  - M671-3 filter: a user filter change in
//    the key window emits the c667
//    selection-tick only on an actual change
//    (Omnifilter rule-set picker, whose binding
//    setter only the picker drives; a refused
//    change — rule errors present — never
//    reaches the cue). Programmatic filter
//    changes (add/delete/import fallback,
//    restore) bypass that setter and stay
//    silent, as do background-window changes.
//
// macOS parameters, translation not copy:
// mouse drag + keyboard slider steps, AppKit
// key-window fact and bound preference settings
// from the c669 facade, c668 performer. No iOS
// shell code, no audio-session categories.
// UNVERIFIED-ON-APPLE: no Xcode/audio hardware
// on this VM.

enum MacUiCueCallSites671 {
    typealias Origin = MacUiCueCallSites670.Origin

    private static func userInKeyWindow(
        _ origin: Origin, _ isKeyWindow: Bool
    ) -> Bool {
        origin == .user && isKeyWindow
    }

    /// M671-1 volume commit = one selection-tick
    /// at the new level. `settings` must already
    /// carry the new volume (the performer reads
    /// effectiveVolume from it).
    static func volumeCommitCues(
        from: Double,
        to: Double,
        origin: Origin,
        isKeyWindow: Bool,
        settings: MacUiCuePolicy667.Settings
    ) -> [MacUiCuePolicy667.Cue] {
        guard userInKeyWindow(origin, isKeyWindow),
              from.isFinite, to.isFinite,
              from != to,
              settings.effectiveVolume > 0
        else { return [] }
        return MacUiCuePolicy667.selectionCues(
            from: from, to: to, settings: settings)
    }

    /// M671-1 drag ticks never cue; the commit
    /// above is the single cue per adjustment.
    static func volumeDragCues(
        from: Double,
        to: Double,
        origin: Origin,
        isKeyWindow: Bool,
        settings: MacUiCuePolicy667.Settings
    ) -> [MacUiCuePolicy667.Cue] {
        []
    }

    /// M671-3 filter change = selection-tick on
    /// an actual user change in the key window.
    static func filterCues<T: Equatable>(
        from: T,
        to: T,
        origin: Origin,
        isKeyWindow: Bool,
        settings: MacUiCuePolicy667.Settings
    ) -> [MacUiCuePolicy667.Cue] {
        guard userInKeyWindow(origin, isKeyWindow)
        else { return [] }
        return MacUiCuePolicy667.selectionCues(
            from: from, to: to, settings: settings)
    }

    /// M671-2 per-frame cue gate: enqueue during
    /// the frame, drain exactly once at frame
    /// end. One gate per viewer window, matching
    /// the c666 per-window frame consumer.
    struct FrameCueGate {
        private var queued: [MacUiCuePolicy667.Cue] = []

        var pendingCount: Int { queued.count }

        /// Only user-origin cues enqueue;
        /// programmatic frame events are dropped
        /// at the door. Duplicates within the
        /// frame coalesce.
        mutating func enqueue(
            _ cue: MacUiCuePolicy667.Cue,
            origin: Origin
        ) {
            guard origin == .user,
                  !queued.contains(cue)
            else { return }
            queued.append(cue)
        }

        /// Frame-end drain: exactly-once (a
        /// second drain is empty), gated by the
        /// c667 interaction switch and the
        /// key-window fact. A gated drain still
        /// clears the queue.
        mutating func drainFrame(
            isKeyWindow: Bool,
            settings: MacUiCuePolicy667.Settings
        ) -> [MacUiCuePolicy667.Cue] {
            defer { queued.removeAll() }
            guard isKeyWindow,
                  settings.effectiveInteractionOn,
                  settings.effectiveVolume > 0
            else { return [] }
            return queued
        }
    }
}

/// M671 facade: volume/filter entry points and
/// the shared frame gate. Settings and the
/// key-window fact come from the c669 facade;
/// performance is the c668 player, exactly as
/// c669/c670.
@MainActor
final class MacUiCueCallSitePlayer671 {
    static let shared = MacUiCueCallSitePlayer671()

    private var frameGate =
        MacUiCueCallSites671.FrameCueGate()

    private init() {}

    /// Slider commit; `settings` carries the new
    /// volume the settings view just wrote.
    func volumeCommitted(
        from: Double,
        to: Double,
        settings: MacUiCuePolicy667.Settings
    ) {
        let base = MacUiCueCallSitePlayer669.shared
        perform(
            cues: MacUiCueCallSites671
                .volumeCommitCues(
                    from: from,
                    to: to,
                    origin: .user,
                    isKeyWindow: base.isKeyWindow,
                    settings: settings),
            settings: settings)
    }

    func filterChanged<T: Equatable>(
        from: T, to: T
    ) {
        let base = MacUiCueCallSitePlayer669.shared
        let settings = base.storedSettings()
        perform(
            cues: MacUiCueCallSites671.filterCues(
                from: from,
                to: to,
                origin: .user,
                isKeyWindow: base.isKeyWindow,
                settings: settings),
            settings: settings)
    }

    /// Frame-loop seam (M671-2): the renderer
    /// enqueues user cues raised mid-frame and
    /// drains once at frame end. No renderer
    /// caller is claimed yet (c666).
    func enqueueFrameCue(
        _ cue: MacUiCuePolicy667.Cue,
        origin: MacUiCueCallSites671.Origin
    ) {
        frameGate.enqueue(cue, origin: origin)
    }

    func drainFrameCues() {
        let base = MacUiCueCallSitePlayer669.shared
        let settings = base.storedSettings()
        perform(
            cues: frameGate.drainFrame(
                isKeyWindow: base.isKeyWindow,
                settings: settings),
            settings: settings)
    }

    private func perform(
        cues: [MacUiCuePolicy667.Cue],
        settings: MacUiCuePolicy667.Settings
    ) {
        #if canImport(AVFoundation)
        MacUiCuePlayer668.shared.perform(
            cues: cues, settings: settings)
        #endif
    }
}
