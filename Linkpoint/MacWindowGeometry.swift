import AppKit
import Foundation
import SwiftUI

// MARK: - Saved window geometry (mirror cycle 138, O7-a slice 1)
//
// The trunk's saved viewport (O7 D-O7-8) records the viewport a
// layout was saved at; the macOS translation also persists the
// WINDOW geometry itself — position, size, and maximised (zoomed)
// state per window, restored on launch — because on macOS the
// window IS the viewport's frame (multi-window, traffic lights,
// menu bar; the DIFFERENT PARAMETERS RULE). The trunk has no
// window to persist (one Swing frame); the macOS shell does, and
// a returning user expects the session window where they left it.
//
// The model + store are pure (no AppKit); `MacSessionWindowGeometryView`
// is the AppKit half that applies the saved frame to the live window
// and saves on move/resize — the `MacFloatingWindowFrame` /
// `MacSessionWindowZoomView` split (D126-O2-2, cycle 137).

/// One window's persisted geometry (D138-O7-1).
///
/// The frame is AppKit screen coords (bottom-left origin, points)
/// — the `NSWindow.frame` as saved, not the layout model's
/// top-left content coords. `zoomed` is the macOS maximise
/// (`window.zoom(nil)` / `window.isZoomed`).
public struct MacWindowGeometry: Codable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public var zoomed: Bool

    /// The smallest restorable window (the login column is 480 pt
    /// wide; a saved frame smaller than this is corrupt, not a
    /// window the user placed).
    public static let minWidth: Double = 320
    public static let minHeight: Double = 240

    public init(x: Double, y: Double, width: Double, height: Double, zoomed: Bool) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.zoomed = zoomed
    }

    public init(frame: CGRect, zoomed: Bool) {
        self.init(x: Double(frame.origin.x), y: Double(frame.origin.y),
                  width: Double(frame.width), height: Double(frame.height),
                  zoomed: zoomed)
    }

    public var frame: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    /// Fail-open decode (the layout D-O1-9 rule): non-finite or
    /// undersized values, or malformed JSON, decode to nil — the
    /// caller falls back to the one-shot zoom, never a corrupt
    /// frame.
    public static func decode(_ data: Data) -> MacWindowGeometry? {
        guard let value = try? JSONDecoder().decode(MacWindowGeometry.self, from: data),
              value.isSane else { return nil }
        return value
    }

    public func encode() -> Data? {
        guard isSane else { return nil }
        return try? JSONEncoder().encode(self)
    }

    public var isSane: Bool {
        x.isFinite && y.isFinite && width.isFinite && height.isFinite
            && width >= Self.minWidth && height >= Self.minHeight
    }

    /// Clamp the saved frame into the visible frame (D138-O7-2):
    /// a window saved on a display that is now unplugged, or under
    /// a taller menu bar / Dock, never lands off-screen or under
    /// chrome. The size shrinks to fit when the visible frame is
    /// smaller than the saved size; the origin clamps inside.
    public func clampedFrame(in visibleFrame: CGRect) -> CGRect {
        let width = min(CGFloat(width), visibleFrame.width)
        let height = min(CGFloat(height), visibleFrame.height)
        let x = min(max(CGFloat(x), visibleFrame.minX),
                    max(visibleFrame.maxX - width, visibleFrame.minX))
        let y = min(max(CGFloat(y), visibleFrame.minY),
                    max(visibleFrame.maxY - height, visibleFrame.minY))
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

/// The per-window geometry store (D138-O7-3).
///
/// Home: `~/Library/Application Support/Linkpoint/WindowGeometry/<window-id>.json`
/// (the sandboxed container's Application Support — allowed
/// without an entitlement, the diagnostics precedent). One file
/// per window id, so the session window and the floating panels
/// never share a frame. Writes are atomic (`atomically: true` —
/// temp file + rename, the D-O7-9 rule) and failures log via
/// `MacLog` and return false instead of failing in silence.
public enum MacWindowGeometryStore {
    public static func directory() -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("WindowGeometry")
    }

    /// The window id as a file stem: app-chosen ids (`session`,
    /// `teleport`, …) pass through; anything else keeps only
    /// letters, digits, `-` and `_`, so a hostile id can never
    /// escape the directory. Empty after sanitising → `window`.
    public static func sanitizedId(_ raw: String) -> String {
        let kept = raw.unicodeScalars.filter {
            CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_"
        }
        let out = String(String.UnicodeScalarView(kept))
        return out.isEmpty ? "window" : out
    }

    public static func fileURL(for windowId: String) -> URL {
        directory().appendingPathComponent("\(sanitizedId(windowId)).json")
    }

    public static func load(windowId: String) -> MacWindowGeometry? {
        guard let data = try? Data(contentsOf: fileURL(for: windowId)) else { return nil }
        return MacWindowGeometry.decode(data)
    }

    @discardableResult
    public static func save(_ geometry: MacWindowGeometry, windowId: String) -> Bool {
        guard let data = geometry.encode() else { return false }
        let url = fileURL(for: windowId)
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            MacLog.e("window-geometry", "could not save window geometry \(url.path)", error: error)
            return false
        }
    }
}

// MARK: - The geometry applier (AppKit half)

/// Applies the saved session-window geometry on first open and
/// saves on move/resize (D138-O7-4).
///
/// Installed as the docked session root's background (replacing
/// the cycle-137 one-shot `MacSessionWindowZoomView`): when a
/// saved geometry exists it is applied (clamped to the screen's
/// visible frame; `zoom(nil)` when the saved state was zoomed);
/// when none exists the window opens zoomed, once per fresh
/// window — the cycle-137 behaviour, preserved as the fallback.
/// The coordinator saves on move / live-resize end / close,
/// only when the frame or zoomed state actually changed, so a
/// drag writes once at the end, not per pixel.
public struct MacSessionWindowGeometryView: NSViewRepresentable {
    var windowId: String

    public init(windowId: String = "session") {
        self.windowId = windowId
    }

    public func makeNSView(context: Context) -> NSView {
        let view = MacGeometryNSView()
        view.onWindow = { [weak contextCoordinator = context.coordinator] window in
            contextCoordinator?.restoreOnce(window: window)
        }
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {
        guard let window = nsView.window else { return }
        context.coordinator.restoreOnce(window: window)
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(windowId: windowId)
    }

    public final class Coordinator {
        let windowId: String
        var didRestore = false
        var lastSaved: MacWindowGeometry?
        private var observations: [NSObjectProtocol] = []

        public init(windowId: String) {
            self.windowId = windowId
        }

        deinit {
            for observation in observations {
                NotificationCenter.default.removeObserver(observation)
            }
        }

        /// Restore once per view lifetime: saved geometry (clamped,
        /// zoom applied) or the one-shot zoom fallback. Registers
        /// the move/resize/close observers on the same window, so a
        /// re-render never restores twice or double-registers.
        public func restoreOnce(window: NSWindow) {
            guard !didRestore else { return }
            didRestore = true
            let visibleFrame = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
                ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
            if let saved = MacWindowGeometryStore.load(windowId: windowId) {
                let frame = saved.clampedFrame(in: visibleFrame)
                window.setFrame(frame, display: true)
                if saved.zoomed && !window.isZoomed {
                    window.zoom(nil)
                }
                // Persist the clamped frame, so a window saved
                // off-screen does not re-clamp on every launch.
                lastSaved = MacWindowGeometry(frame: frame, zoomed: window.isZoomed)
                if lastSaved != saved {
                    _ = MacWindowGeometryStore.save(lastSaved!, windowId: windowId)
                }
            } else {
                window.zoom(nil)
                lastSaved = MacWindowGeometry(frame: window.frame, zoomed: window.isZoomed)
                _ = MacWindowGeometryStore.save(lastSaved!, windowId: windowId)
            }
            let center = NotificationCenter.default
            for name in [NSWindow.didMoveNotification,
                         NSWindow.didEndLiveResizeNotification,
                         NSWindow.didResizeNotification,
                         NSWindow.willCloseNotification] as [NSNotification.Name] {
                observations.append(center.addObserver(
                    forName: name, object: window, queue: .main) { [weak self, weak window] _ in
                    guard let self, let window else { return }
                    self.saveIfChanged(window: window)
                })
            }
        }

        /// Save when the frame or zoomed state moved since the last
        /// save; a no-op otherwise (live resize fires `didResize`
        /// continuously — only a changed frame writes).
        public func saveIfChanged(window: NSWindow) {
            let current = MacWindowGeometry(frame: window.frame, zoomed: window.isZoomed)
            guard current.isSane, current != lastSaved else { return }
            lastSaved = current
            _ = MacWindowGeometryStore.save(current, windowId: windowId)
        }
    }
}

/// The geometry applier's host view: reports when it gains a
/// window, so the restore fires on first open even if
/// `updateNSView` ran before the view was installed in the window
/// (the `MacSessionZoomNSView` pattern, cycle 137).
private final class MacGeometryNSView: NSView {
    var onWindow: ((NSWindow) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let window = window {
            onWindow?(window)
        }
    }
}
