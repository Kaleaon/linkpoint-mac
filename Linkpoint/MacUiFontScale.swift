import AppKit
import Foundation
import ObjectiveC

// MARK: - Whole-UI font scaling (mirror cycle 144, pc be19cf5b slice 6)
//
// A Swift mirror of the pc's `PcUiFontScale`
// (`AccessibilitySettings.kt`, modernization pass 2), translated
// into macOS parameters — never an iOS copy, never a Swing copy.
//
// The pc walks the whole session frame and re-derives every
// component's font from the ORIGINAL size captured on first walk
// (client property "linkpoint.baseFontSize"), so switching scales
// repeatedly never compounds and SYSTEM (1.0x) restores the
// originals exactly. The macOS walk does the same over the
// AppKit view hierarchy: `applyToWindow` walks the window's
// `contentView` subtree, `applyToAllWindows` roots one walk per
// window (multi-window + menu-bar parameters — each window is
// its own tree; the menu bar is app-level, not per-window, and
// is NOT scaled by this walk, O144-2). Original sizes live in
// an associated object on the fonted view/cell, keyed
// "linkpoint.baseFontSize" — the same key the pc uses.
//
// Goldens (the pc's SelfTest vectors, mirrored — R52 pins them):
//   scaledSize(12, .large) == 15, scaledSize(12, .system) == 12,
//   scaledSize(12, .extraLarge) == 18; applyToView EXTRA_LARGE
//   on a 12 pt control -> 18 pt, repeat -> still 18 pt (no
//   compounding), SYSTEM -> 12 pt exactly.
//
// Honest scope (D144-5): SwiftUI-native Text keeps its call-site
// `scaledFontSize(_:)` scaling as the primary path (live since
// cycle 43 — the pane preview and the text sites that bake the
// size at view build). This walk is the net for AppKit-backed
// controls — the NSTextField / NSButton / NSTextView instances
// the hosting view creates for SwiftUI controls, torn-off
// windows, and any NSView-hosted content — and for the table
// header + prototype cells, whose fonts SwiftUI never sees.
// SwiftUI re-applies its own font on the next view update, so a
// walked SwiftUI control can be re-set by SwiftUI afterwards;
// the walk never fights that — it re-derives from the captured
// original on every pass, so the two paths agree on the size.
// Controls whose titles are attributed strings keep their
// attributed font (O144-3): the walk sets `.font`, which an
// attributed title does not follow.

enum MacUiFontScale {
    /// The associated-object key name, mirroring the pc's client
    /// property. The value is an NSNumber holding the original
    /// point size, captured on the first walk.
    static let baseSizeKey = "linkpoint.baseFontSize"

    private static var baseSizeAssociationKey: UInt8 = 0

    /// The scaled size for `basePt` under `scale` (pure;
    /// selftest-pinned: 12 pt LARGE -> 15, EXTRA_LARGE -> 18,
    /// SYSTEM -> 12).
    static func scaledSize(_ basePt: CGFloat, scale: MacAccessibilityTextScale) -> CGFloat {
        basePt * scale.factor
    }

    /// Apply `scale` to every font in the tree rooted at `view`.
    /// Returns the number of views/cells whose font was (re)set
    /// — every fonted view visited, whether or not its size moved
    /// (the pc counts the same way).
    @discardableResult
    static func applyToView(_ view: NSView, scale: MacAccessibilityTextScale) -> Int {
        var count = 0
        if let control = view as? NSControl {
            count += rescaleFont(of: control,
                                 get: { control.font },
                                 set: { control.font = $0 },
                                 scale: scale)
        } else if let textView = view as? NSTextView {
            count += rescaleFont(of: textView,
                                 get: { textView.font },
                                 set: { textView.font = $0 },
                                 scale: scale)
        }
        if let tableView = view as? NSTableView {
            for column in tableView.tableColumns {
                if let headerCell = column.headerCell as? NSTextFieldCell {
                    count += rescaleFont(of: headerCell,
                                         get: { headerCell.font },
                                         set: { headerCell.font = $0 },
                                         scale: scale)
                }
                if let dataCell = column.dataCell as? NSTextFieldCell {
                    count += rescaleFont(of: dataCell,
                                         get: { dataCell.font },
                                         set: { dataCell.font = $0 },
                                         scale: scale)
                }
            }
        }
        for subview in view.subviews {
            count += applyToView(subview, scale: scale)
        }
        return count
    }

    /// Apply `scale` to every font in `window`'s view hierarchy
    /// (0 when the window has no content view yet).
    @discardableResult
    static func applyToWindow(_ window: NSWindow, scale: MacAccessibilityTextScale) -> Int {
        guard let root = window.contentView else { return 0 }
        return applyToView(root, scale: scale)
    }

    /// Apply `scale` to every open window, one walk per window
    /// (multi-window parameter: each window is rooted
    /// separately, so a torn-off window and the main window
    /// each get the full walk). Returns the total count.
    @discardableResult
    static func applyToAllWindows(scale: MacAccessibilityTextScale) -> Int {
        NSApp.windows.reduce(0) { $0 + applyToWindow($1, scale: scale) }
    }

    /// Re-derive one font from its captured original size.
    /// Returns 1 when the object carried a font (counted
    /// whether or not the size moved), 0 when it had none.
    private static func rescaleFont(
        of object: AnyObject,
        get: () -> NSFont?,
        set: (NSFont) -> Void,
        scale: MacAccessibilityTextScale
    ) -> Int {
        guard let font = get() else { return 0 }
        let base: CGFloat
        if let stored = objc_getAssociatedObject(object, &baseSizeAssociationKey) as? NSNumber {
            base = CGFloat(stored.doubleValue)
        } else {
            base = font.pointSize
            objc_setAssociatedObject(object, &baseSizeAssociationKey,
                                     NSNumber(value: Double(base)),
                                     .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        }
        let target = scaledSize(base, scale: scale)
        if abs(target - font.pointSize) > 0.01 {
            set(font.withSize(target))
        }
        return 1
    }
}
