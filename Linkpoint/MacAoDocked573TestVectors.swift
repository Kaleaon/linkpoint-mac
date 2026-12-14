// Mirror cycle 573 (macOS) test vectors for MacAoDocked573.
// Pure checks, no XCTest dependency; runAll() returns the
// names of any failing vectors.

import Foundation

public enum MacAoDocked573TestVectors {
    public static func runAll() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias A = MacAoDocked573
        typealias S = MacAoDockWindowState573

        // Classification: AO docked non-modal, everywhere.
        check("ao-docked", A.isDockedNonModal)
        check("ao-tool-docked", MacDockTool569.ao.isDockedLivePreview)
        check("ao-tool-not-modal", !MacDockTool569.ao.isModalSheet)
        check("modal-set-unchanged",
              MacDockTool569.toolsMenu.isModalSheet
              && MacDockTool569.voiceMixer.isModalSheet
              && MacDockTool569.rlvaAudit.isModalSheet
              && MacDockTool569.lovenseControl.isModalSheet)
        check("no-dim", !A.dimsViewport && !A.blocksViewportInput)
        check("no-focus-trap", !A.trapsFocus)
        check("immediate-apply",
              A.selectionAppliesImmediately
              && !A.hasApplyCancelTransaction)
        check("close-keeps-ao", !A.closeDisablesAo)
        check("menu-params",
              A.menuPath == "View" && A.menuTitle == "Animation Override"
              && A.toggleShortcut == "Command-Option-A"
              && A.detentShortcut(.peek) == "Command-Option-1"
              && A.detentShortcut(.expanded) == "Command-Option-3")
        // Heights delegate to the 569 host (800pt window).
        check("height-peek", A.height(for: .peek, windowHeight: 800) == 44)
        check("height-compact",
              A.height(for: .compact, windowHeight: 800) == 288)
        check("height-expanded",
              A.height(for: .expanded, windowHeight: 800) == 448)
        check("height-unknown-peek",
              A.height(for: .expanded, windowHeight: .nan) == 44)

        // Open restores last non-peek, never collapsed.
        var s = S()
        check("starts-closed", !s.isOpen && !s.livePreviewActive)
        var fx = s.open(invokedFrom: "toolbar-ao")
        check("open-compact", s.isOpen && s.detent == .compact
              && fx.first == .showDock(.compact))
        check("preview-live", s.livePreviewActive)
        _ = s.setDetent(.expanded)
        _ = s.setDetent(.peek)
        check("peek-preview-live", s.livePreviewActive)
        _ = s.close()
        fx = s.open(invokedFrom: nil)
        check("reopen-expanded-not-peek",
              s.detent == .expanded && fx.first == .showDock(.expanded))

        // Toggle + focus return.
        var t = S()
        _ = t.toggle(invokedFrom: "menu-view-ao")
        check("toggle-open", t.isOpen)
        fx = t.toggle(invokedFrom: nil)
        check("toggle-close-focus",
              !t.isOpen && fx == [.closeDock, .returnFocus("menu-view-ao")])
        var u = S()
        _ = u.open(invokedFrom: nil)
        fx = u.close()
        check("close-focus-viewport",
              fx == [.closeDock, .returnFocus("viewport")])
        check("close-closed-none", u.close() == [.none])

        // Ordered Escape: field -> collapse -> close -> none.
        var e = S()
        check("escape-closed-none",
              e.escape(textFieldEditing: false) == [.none])
        _ = e.open(invokedFrom: "toolbar-ao")
        _ = e.setDetent(.expanded)
        check("escape-field-first",
              e.escape(textFieldEditing: true) == [.blurTextField]
              && e.detent == .expanded && e.isOpen)
        check("escape-collapse",
              e.escape(textFieldEditing: false) == [.collapseToPeek]
              && e.detent == .peek && e.isOpen)
        check("escape-close",
              e.escape(textFieldEditing: false)
                  == [.closeDock, .returnFocus("toolbar-ao")]
              && !e.isOpen)

        // Chevron + double-click cycle reach every detent.
        var c = S()
        _ = c.open(invokedFrom: nil)
        _ = c.togglePeek()
        check("chevron-peek", c.detent == .peek)
        _ = c.togglePeek()
        check("chevron-restore", c.detent == .compact)
        _ = c.setDetent(.peek)
        _ = c.cycleDetent(); check("cycle-compact", c.detent == .compact)
        _ = c.cycleDetent(); check("cycle-expanded", c.detent == .expanded)
        _ = c.cycleDetent(); check("cycle-peek", c.detent == .peek)
        var closed = S()
        check("closed-noops",
              closed.setDetent(.expanded) == [.none]
              && closed.togglePeek() == [.none]
              && closed.cycleDetent() == [.none])

        // Suppression collapses + restores, never closes.
        var z = S()
        check("suppress-closed-none", z.setSuppressed(true) == [.none])
        _ = z.open(invokedFrom: nil)
        _ = z.setDetent(.expanded)
        check("suppress-peek",
              z.setSuppressed(true) == [.collapseToPeek]
              && z.detent == .peek && z.isOpen && z.isSuppressed)
        check("suppress-twice-none", z.setSuppressed(true) == [.none])
        _ = z.setSuppressed(false)
        check("unsuppress-restores",
              z.detent == .expanded && !z.isSuppressed)
        check("unsuppress-none", z.setSuppressed(false) == [.none])

        // Per-window independence: two windows, no shared state.
        var w1 = S(); var w2 = S()
        _ = w1.open(invokedFrom: "a"); _ = w1.setDetent(.expanded)
        check("window-isolation", !w2.isOpen && w2.detent == .compact)
        _ = w2.open(invokedFrom: "b")
        check("window-detents-independent",
              w1.detent == .expanded && w2.detent == .compact)

        // Persistence round-trip + strict decode.
        var p = S()
        _ = p.open(invokedFrom: nil); _ = p.setDetent(.expanded)
        let restored = S.restore(from: p.persistedValue())
        check("persist-roundtrip",
              restored?.isOpen == true && restored?.detent == .expanded
              && restored?.lastNonPeek == .expanded)
        let peeked = S.restore(from: ["open": "1", "detent": "peek",
                                      "lastNonPeek": "compact"])
        check("persist-open-peek-restores-compact",
              peeked?.detent == .compact)
        check("persist-bad-detent",
              S.restore(from: ["open": "1", "detent": "huge",
                               "lastNonPeek": "compact"]) == nil)
        check("persist-peek-last",
              S.restore(from: ["open": "1", "detent": "compact",
                               "lastNonPeek": "peek"]) == nil)
        check("persist-bad-open",
              S.restore(from: ["open": "yes", "detent": "compact",
                               "lastNonPeek": "compact"]) == nil)

        return failures
    }
}
