import Foundation
import SwiftUI

// MARK: - Accessible form controls + live-region semantics (mirror cycle 90, PR #12)
//
// The trunk's `AccessibleControls.kt` (Linkpoint-Android merge
// 6f17fea9, PR #12 "feat(a11y): add accessible form controls and
// live-region semantics across Compose UI"), translated to macOS
// parameters — never copied from Compose and never copied from
// the iOS leg. WCAG 2.2 SC 4.1.2, 1.3.1, 3.3.2 + SC 4.1.3, 3.3.1,
// 1.4.1, 1.4.3, 1.4.11 govern; the trunk diff governs the
// contract; this file is the translation.
//
// macOS parameters (D-R90-*, full list in
// docs/ACCESSIBILITY-CONTROLS-MACOS.md):
//   * Keyboard-first tab order, Return submits, Escape dismisses
//     (the login + teleport panels already do this; the rows
//     here keep it: every control is a real focusable AppKit-
//     backed SwiftUI control, operable by keyboard alone —
//     Space toggles a switch/checkbox, Space/Return selects a
//     radio row, arrows move a slider).
//   * Multi-window resizable desktop UI + menu bar — no touch
//     targets, no safe areas, no swipe gestures. The trunk's
//     48 dp row floor is kept as a 48 pt row floor (desktop
//     rows have the room; the number is the contract's, not a
//     touch target here).
//   * VoiceOver via SwiftUI accessibility: one accessibility
//     element per control (children combined), label + value +
//     traits. `.accessibilityLiveRegion(.polite/.assertive)` is
//     the macOS live-region mechanism (macOS 14 deployment
//     target; the MacInventoryView precedent already uses it).
//   * Domain-formatted slider values (%, °, MB, mm, m, x) —
//     the trunk's formats, transliterated exactly (see
//     `roundHalfUp`: Kotlin `roundToInt` rounds halves toward
//     +infinity; Swift `.rounded()` rounds halves away from
//     zero, so the formatter uses `floor(x + 0.5)` — identical
//     for every value the trunk tests).
//   * Chat announcement coalescing with "You"/"Incoming"
//     prefixes + the 1500 ms window, over the macOS chat line
//     shape (`MacGroupChatEntry` today; the live local-chat
//     surface does not exist yet — see the parity spec).
//   * Progress + milestone semantics for teleport; contrast
//     re-measured on the macOS surfaces (the Part R vectors run
//     the 240-combination matrix through the macOS theme
//     builder + this file's resolver — the trunk's
//     240-combination claim is NOT carried over).
//
// No Xcode/swiftc on this VM — Apple proof pending. The pure
// models (formatting, milestone resolution + colors, chat
// formatting, coalescer) are transliterated in Python in
// `cycle74-macos-vectors.py` Part R and verified there; the
// SwiftUI view shapes are TODO(first-Xcode-build) pins.

/// Domain value units for `MacLabeledSlider` — the trunk's
/// `SliderValueUnit`, transliterated. PERCENT takes a normalized
/// 0...1 value (the trunk's percent sliders are 0...1); the
/// others take domain values (degrees, MB, mm, m, multiplier,
/// integer).
enum MacSliderValueUnit {
    case percent
    case degrees
    case megabytes
    case millimeters
    case meters
    case multiplier
    case integer
}

/// One teleport milestone — the trunk's `TELEPORT_MILESTONES`
/// (`TeleportModalSheet.kt`): Resolve 15, Contact 40, Prepare
/// 65, Arrive 90.
struct MacTeleportMilestone: Equatable {
    let key: String
    let label: String
    let minPercent: Int
}

/// Contrast-verified foreground, icon, and border colors for a
/// teleport milestone tile — the trunk's
/// `MilestoneAccessibleColors` over `MacRGB` (opaque-only; see
/// D-R90-1).
struct MacMilestoneAccessibleColors: Equatable {
    let effectiveBackground: MacRGB
    let itemBackground: MacRGB
    let borderColor: MacRGB
    let iconTint: MacRGB
    let textTint: MacRGB
}

/// The kind of a chat line, for announcement wording — the
/// trunk's `ChatKind` (LOCAL / IM / SYSTEM / OBJECT_IM).
enum MacChatAnnouncementKind {
    case local
    case im
    case system
    case objectIm
}

/// A chat line the announcer can speak — the trunk's `ChatEntry`
/// shape, trimmed to what macOS lines carry. `chatType` is the
/// trunk's local-chat type (0 whisper, 1 normal, 2 shout);
/// non-local lines ignore it.
protocol MacChatAnnouncementLine {
    var id: Int64 { get }
    var fromName: String { get }
    var fromId: String? { get }
    var text: String { get }
    var outgoing: Bool { get }
    var announcementKind: MacChatAnnouncementKind { get }
    var chatType: Int { get }
}

extension MacChatAnnouncementLine {
    var announcementKind: MacChatAnnouncementKind { .local }
    var chatType: Int { 1 }
}

/// Group chat lines announce as IMs (they arrive over an IM
/// session — the trunk's `formatCoalescedChatAnnouncement`
/// "Incoming message from …" wording).
extension MacGroupChatEntry: MacChatAnnouncementLine {
    var announcementKind: MacChatAnnouncementKind { .im }
}

/// Pure, testable formatting, semantics, live-region coalescing,
/// and contrast helpers — the trunk's
/// `AccessibleControlsDefaults`, translated.
enum MacAccessibleControls {
    /// The trunk's 48 dp row floor, as 48 pt on macOS.
    static let minControlRowHeight: CGFloat = 48
    /// The trunk's 1500 ms chat-announcement throttle.
    static let chatAnnounceThrottleMs: Int64 = 1_500

    /// The trunk's four teleport milestones.
    static let teleportMilestones: [MacTeleportMilestone] = [
        MacTeleportMilestone(key: "initiating", label: "Resolve", minPercent: 15),
        MacTeleportMilestone(key: "contacting", label: "Contact", minPercent: 40),
        MacTeleportMilestone(key: "preparing", label: "Prepare", minPercent: 65),
        MacTeleportMilestone(key: "arriving", label: "Arrive", minPercent: 90),
    ]

    /// Kotlin `roundToInt` (halves toward +infinity) — Swift's
    /// `.rounded()` rounds halves away from zero, which differs
    /// on exact .5 negatives, so the formatter uses this.
    static func roundHalfUp(_ value: Double) -> Int {
        Int(floor(value + 0.5))
    }

    static func formatPercent(_ normalizedValue: Double) -> String {
        "\(roundHalfUp(normalizedValue * 100))%"
    }

    static func formatDegrees(_ degrees: Double) -> String {
        "\(roundHalfUp(degrees))°"
    }

    static func formatMegabytes(_ megabytes: Double) -> String {
        "\(roundHalfUp(megabytes)) MB"
    }

    static func formatMillimeters(_ millimeters: Double) -> String {
        String(format: "%.1f mm", locale: Locale(identifier: "en_US_POSIX"), millimeters)
    }

    static func formatMeters(_ meters: Double) -> String {
        String(format: "%.1f m", locale: Locale(identifier: "en_US_POSIX"), meters)
    }

    static func formatMultiplier(_ multiplier: Double) -> String {
        String(format: "%.2fx", locale: Locale(identifier: "en_US_POSIX"), multiplier)
    }

    static func formatInteger(_ value: Double) -> String {
        "\(roundHalfUp(value))"
    }

    static func formatSliderValue(_ value: Double, unit: MacSliderValueUnit) -> String {
        switch unit {
        case .percent: return formatPercent(value)
        case .degrees: return formatDegrees(value)
        case .megabytes: return formatMegabytes(value)
        case .millimeters: return formatMillimeters(value)
        case .meters: return formatMeters(value)
        case .multiplier: return formatMultiplier(value)
        case .integer: return formatInteger(value)
        }
    }

    /// Resolves "Completed", "In progress", "Pending", or
    /// "Failed" for each teleport stage — the trunk's
    /// `resolveTeleportMilestoneState`, transliterated verbatim
    /// (including the dead-in-practice `clamped >=
    /// nextThreshold` branch: it can never fire while the
    /// milestone is the active one, and it is kept so the two
    /// implementations stay line-for-line comparable).
    static func resolveTeleportMilestoneState(
        milestoneIndex: Int,
        thresholds: [Int],
        percent: Int,
        isFailed: Bool
    ) -> String {
        guard !thresholds.isEmpty, thresholds.indices.contains(milestoneIndex) else {
            return isFailed ? "Failed" : "Pending"
        }
        let clamped = min(max(percent, 0), 100)
        let threshold = thresholds[milestoneIndex]
        let nextThreshold: Int? = milestoneIndex + 1 < thresholds.count
            ? thresholds[milestoneIndex + 1] : nil

        if !isFailed && clamped >= 100 {
            return "Completed"
        }

        // Which milestone is currently active: the highest
        // threshold reached, or 0 while initiating (< first
        // threshold).
        let highestReachedIndex = thresholds.lastIndex(where: { clamped >= $0 }) ?? -1
        let activeIndex = highestReachedIndex >= 0 ? highestReachedIndex : 0

        if milestoneIndex < activeIndex {
            return "Completed"
        }
        if milestoneIndex == activeIndex {
            if isFailed { return "Failed" }
            if let next = nextThreshold, clamped >= next { return "Completed" }
            if clamped >= threshold || milestoneIndex == 0 { return "In progress" }
            return "Pending"
        }
        return "Pending"
    }

    /// Computes contrast-safe colors (>= 4.5:1 text, >= 3.0:1
    /// border and icon) for a teleport milestone tile against
    /// the modal surface — the trunk's
    /// `resolveTeleportMilestoneColors`, translated (D-R90-1):
    /// `MacRGB` is opaque-only, so the trunk's translucent
    /// item background (`surfaceVariant` at 0.5 alpha) is
    /// composited here as `blend(surface, surfaceVariant,
    /// 0.5)` — the exact color the eye sees, and the same
    /// value as `effectiveBackground` when reached; when not
    /// reached the tile is transparent over the surface, so
    /// its background IS the surface. Icon/text/border are
    /// opaque in the trunk's new code (the old code's 0.5-alpha
    /// icon/text tints were dropped by PR #12), so no
    /// compositing is needed for them.
    static func resolveTeleportMilestoneColors(
        reached: Bool,
        isFailed: Bool,
        surface: MacRGB,
        surfaceVariant: MacRGB,
        onSurface: MacRGB,
        onSurfaceVariant: MacRGB,
        primary: MacRGB,
        error: MacRGB,
        outlineVariant: MacRGB
    ) -> MacMilestoneAccessibleColors {
        let itemBackground = reached
            ? MacColorContrast.blend(surface, surfaceVariant, 0.5)
            : surface
        let effectiveBackground = reached
            ? MacColorContrast.blend(surface, surfaceVariant, 0.5)
            : surface
        let rawAccent = isFailed ? error : primary
        let rawBorder = reached ? rawAccent : outlineVariant
        let rawIcon = reached ? rawAccent : onSurfaceVariant
        let rawText = reached ? onSurface : onSurfaceVariant

        let safeBorder = MacColorContrast.ensureMinContrastAgainstBoth(
            rawBorder, surface, effectiveBackground,
            minRatio: MacColorContrast.wcagAAChrome)
        let safeIcon = MacColorContrast.ensureMinContrast(
            rawIcon, effectiveBackground,
            minRatio: MacColorContrast.wcagAAChrome)
        let safeText = MacColorContrast.ensureMinContrast(
            rawText, effectiveBackground,
            minRatio: MacColorContrast.wcagAAText)

        return MacMilestoneAccessibleColors(
            effectiveBackground: effectiveBackground,
            itemBackground: itemBackground,
            borderColor: safeBorder,
            iconTint: safeIcon,
            textTint: safeText)
    }

    /// Non-color authorship prefix ("You" vs "Incoming") so
    /// sender identity is never conveyed by color alone
    /// (WCAG 1.4.1 / 1.3.1).
    static func chatAuthorshipPrefix(outgoing: Bool) -> String {
        outgoing ? "You" : "Incoming"
    }

    static func formatChatSenderHeader<L: MacChatAnnouncementLine>(line: L) -> String {
        let prefix = chatAuthorshipPrefix(outgoing: line.outgoing)
        let sender = line.fromName.trimmingCharacters(in: .whitespaces)
        if sender.isEmpty || sender.caseInsensitiveCompare(prefix) == .orderedSame {
            return prefix
        }
        return "\(prefix) · \(sender)"
    }

    static func formatChatBodyText<L: MacChatAnnouncementLine>(line: L) -> String {
        if line.announcementKind == .local && line.chatType == 0 {
            return "(whispers) \(line.text)"
        }
        if line.announcementKind == .local && line.chatType == 2 {
            return "(shouts) \(line.text)"
        }
        return line.text
    }

    /// Full single-stop spoken description for a chat message
    /// row (authorship + sender, timestamp, message body).
    static func formatChatRowAnnouncement<L: MacChatAnnouncementLine>(
        line: L, formattedTime: String
    ) -> String {
        let header = formatChatSenderHeader(line: line)
        let body = formatChatBodyText(line: line)
        return "\(header), \(formattedTime): \(body)"
    }

    /// Formats one or more newly arrived chat/IM entries
    /// coalesced within a single throttle window.
    static func formatCoalescedChatAnnouncement(
        _ entries: [any MacChatAnnouncementLine]
    ) -> String {
        guard let latest = entries.last else { return "" }
        let latestBody = formatChatBodyText(line: latest)
        let sender = latest.fromName.trimmingCharacters(in: .whitespaces).isEmpty
            ? "Unknown" : latest.fromName
        if entries.count == 1 {
            switch latest.announcementKind {
            case .im:
                return "Incoming message from \(sender): \(latestBody)"
            case .system:
                return "System notice: \(latestBody)"
            case .local, .objectIm:
                return "Incoming from \(sender): \(latestBody)"
            }
        }
        return "\(entries.count) new messages. Latest from \(sender): \(latestBody)"
    }

    /// Milliseconds since the Unix epoch, for the coalescer's
    /// throttle clock.
    static func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }
}

/// Pure state machine that suppresses historical chat scrollback
/// on mount, filters outgoing and muted messages, and coalesces
/// bursts of newly arrived chat/IM messages into rate-limited
/// polite announcements (throttleMs, default 1.5 s) — the
/// trunk's `ChatAnnouncementCoalescer`, transliterated. A class
/// (like the trunk's) so a SwiftUI view can hold it in `@State`
/// and a delayed flush task still mutates the shared instance
/// rather than a struct copy.
final class MacChatAnnouncementCoalescer {
    let throttleMs: Int64

    private var initialized = false
    private var lastSeenId: Int64 = .min
    private var lastEmitMs: Int64 = .min
    private var pending: [any MacChatAnnouncementLine] = []

    var hasPending: Bool { !pending.isEmpty }

    init(throttleMs: Int64 = MacAccessibleControls.chatAnnounceThrottleMs) {
        self.throttleMs = throttleMs
    }

    /// Ingests the current transcript snapshot. On the first
    /// call, establishes the baseline high-water mark so
    /// existing scrollback is not re-announced. Returns true
    /// when new announceable entries were queued. Muted ids
    /// are the sender ids (`fromId`) the grid mute list holds;
    /// macOS has no grid mute list wired to chat yet
    /// (O-R90-1), so callers pass an empty set until it lands.
    func ingest<L: MacChatAnnouncementLine>(
        _ entries: [L], mutedIds: Set<String> = []
    ) -> Bool {
        if !initialized {
            initialized = true
            lastSeenId = entries.map(\.id).max() ?? .min
            return false
        }
        var added = false
        for entry in entries {
            if entry.id <= lastSeenId { continue }
            lastSeenId = entry.id
            if entry.outgoing { continue }
            if let fromId = entry.fromId, mutedIds.contains(fromId) { continue }
            if entry.text.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            pending.append(entry)
            added = true
        }
        return added
    }

    /// Remaining delay in milliseconds before the next
    /// announcement may be emitted at `nowMs`.
    func remainingDelayMs(nowMs: Int64) -> Int64 {
        if pending.isEmpty { return 0 }
        if lastEmitMs == .min { return throttleMs }
        let elapsed = max(nowMs - lastEmitMs, 0)
        return max(throttleMs - elapsed, 0)
    }

    /// Flushes all queued entries if the throttle window has
    /// elapsed (or when `force` is true after a scheduled
    /// delay) and returns the coalesced polite announcement
    /// text.
    func flush(nowMs: Int64, force: Bool = false) -> String? {
        if pending.isEmpty { return nil }
        if !force && lastEmitMs != .min && (nowMs - lastEmitMs) < throttleMs {
            return nil
        }
        let snapshot = pending
        pending.removeAll()
        lastEmitMs = nowMs
        return MacAccessibleControls.formatCoalescedChatAnnouncement(snapshot)
    }
}

// MARK: - Live-region + progress view helpers

extension View {
    /// Polite VoiceOver live region (WCAG 2.2 SC 4.1.3) for
    /// non-urgent status, filter counts, validation feedback,
    /// and progress notices — the trunk's
    /// `linkpointPoliteStatus`. When `announcement` is given it
    /// replaces the visible text as the spoken label (the
    /// trunk's `mergeDescendants` announcement form).
    @ViewBuilder
    func macPoliteStatus(_ announcement: String? = nil) -> some View {
        if let announcement {
            self.accessibilityLiveRegion(.polite).accessibilityLabel(announcement)
        } else {
            self.accessibilityLiveRegion(.polite)
        }
    }

    /// Assertive VoiceOver live region (WCAG 2.2 SC 4.1.3,
    /// 3.3.1) for urgent security prompts and failure alerts —
    /// the trunk's `linkpointAssertiveAlert`.
    @ViewBuilder
    func macAssertiveAlert(_ announcement: String? = nil) -> some View {
        if let announcement {
            self.accessibilityLiveRegion(.assertive).accessibilityLabel(announcement)
        } else {
            self.accessibilityLiveRegion(.assertive)
        }
    }

    /// Determinate progress semantics — the trunk's
    /// `buildDeterminateProgressSemantics`: the spoken
    /// description plus the percent value (SwiftUI's
    /// `ProgressView` already reports its fraction; this pins
    /// the trunk's description string and the percent text).
    func macDeterminateProgress(percent: Int, description: String = "Teleport progress") -> some View {
        self
            .accessibilityLabel(description)
            .accessibilityValue("\(min(max(percent, 0), 100))%")
    }
}

// MARK: - Accessible control rows

/// Accessible >= 48 pt setting row merging title, optional
/// summary, and a switch into a single VoiceOver focus stop —
/// the trunk's `ThemedSwitchRow`, translated: a native macOS
/// `Toggle` with `.switch` style (keyboard: Tab to focus,
/// Space toggles), children combined into one accessibility
/// element (label = title + summary, value = on/off).
struct MacSwitchRow: View {
    let title: String
    @Binding var checked: Bool
    var summary: String? = nil
    var enabled: Bool = true

    var body: some View {
        Toggle(isOn: $checked) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let summary, !summary.isEmpty {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .toggleStyle(.switch)
        .frame(minHeight: MacAccessibleControls.minControlRowHeight)
        .accessibilityElement(children: .combine)
        .disabled(!enabled)
    }
}

/// Accessible >= 48 pt checkbox row merging title, optional
/// summary, and a checkbox into a single VoiceOver focus stop —
/// the trunk's `ThemedCheckboxRow`, translated: a native macOS
/// `Toggle` (the macOS default style IS a checkbox; keyboard:
/// Tab to focus, Space toggles), children combined into one
/// accessibility element.
struct MacCheckboxRow: View {
    let title: String
    @Binding var checked: Bool
    var summary: String? = nil
    var enabled: Bool = true

    var body: some View {
        Toggle(isOn: $checked) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let summary, !summary.isEmpty {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(minHeight: MacAccessibleControls.minControlRowHeight)
        .accessibilityElement(children: .combine)
        .disabled(!enabled)
    }
}

/// Accessible >= 48 pt radio option row merging title, optional
/// summary, and a radio indicator into a single VoiceOver focus
/// stop — the trunk's `ThemedRadioRow`, translated. SwiftUI has
/// no native radio row on macOS, so the row is a plain `Button`
/// (keyboard: Tab to focus, Space/Return selects) with the
/// `.isSelected` trait and a "Selected"/"Not selected" value;
/// groups of `MacRadioRow` are the macOS form of the trunk's
/// `selectableGroup`. The ring uses the ink color and the dot
/// the accent color (both meet the 3:1 chrome floor against the
/// resolved surface — the ring is `Color.primary`, the dot the
/// theme accent).
struct MacRadioRow: View {
    let title: String
    let selected: Bool
    let onClick: () -> Void
    var summary: String? = nil
    var enabled: Bool = true

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .strokeBorder(Color.primary, lineWidth: 1.5)
                    if selected {
                        Circle()
                            .fill(Color.accentColor)
                            .padding(4)
                    }
                }
                .frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .fontWeight(selected ? .bold : .regular)
                        .lineLimit(1)
                    if let summary, !summary.isEmpty {
                        Text(summary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer()
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .frame(minHeight: MacAccessibleControls.minControlRowHeight)
        .accessibilityElement(children: .combine)
        .accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .disabled(!enabled)
    }
}

/// Accessible labeled slider exposing the label as its
/// accessibility label and the domain-formatted value as its
/// accessibility value — the trunk's `ThemedLabeledSlider`,
/// translated. `step` nil means a continuous slider; a value
/// means a stepped one. PERCENT expects a normalized 0...1
/// value (see `MacSliderValueUnit`); the other units take
/// domain values.
struct MacLabeledSlider: View {
    let label: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1
    var step: Double? = nil
    var enabled: Bool = true
    var unit: MacSliderValueUnit = .percent
    var valueFormatter: ((Double) -> String)? = nil
    var summary: String? = nil
    var showHeader: Bool = true

    private var formattedValue: String {
        valueFormatter?(value)
            ?? MacAccessibleControls.formatSliderValue(value, unit: unit)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if showHeader {
                HStack {
                    Text(label)
                        .font(.callout)
                    Spacer()
                    Text(formattedValue)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            if let summary, !summary.isEmpty {
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Group {
                if let step {
                    Slider(value: $value, in: range, step: step)
                } else {
                    Slider(value: $value, in: range)
                }
            }
            .accessibilityLabel(label)
            .accessibilityValue(formattedValue)
            .disabled(!enabled)
        }
    }
}

// MARK: - Teleport milestone row

/// The trunk's four-stage milestone grid
/// (`TeleportModalSheetContent`), translated: one tile per
/// milestone with its contrast-safe colors and its state as the
/// VoiceOver value ("Milestone Resolve", "In progress" — the
/// trunk's `buildMilestoneSemantics`). No stage icons yet: the
/// trunk's Material icons (Place / Radio / Description /
/// Explore) have no pinned SF Symbol mapping on macOS
/// (O-R90-2); the label + state text carries the meaning, and
/// the tile never relies on color alone.
struct MacTeleportMilestoneRow: View {
    let percent: Int
    let isFailed: Bool
    let resolvedTheme: MacResolvedTheme

    var body: some View {
        let thresholds = MacAccessibleControls.teleportMilestones.map(\.minPercent)
        HStack(spacing: 6) {
            ForEach(Array(MacAccessibleControls.teleportMilestones.enumerated()), id: \.element.key) { index, stage in
                let reached = percent >= stage.minPercent
                let state = MacAccessibleControls.resolveTeleportMilestoneState(
                    milestoneIndex: index,
                    thresholds: thresholds,
                    percent: percent,
                    isFailed: isFailed)
                let colors = MacAccessibleControls.resolveTeleportMilestoneColors(
                    reached: reached,
                    isFailed: isFailed,
                    surface: resolvedTheme.surface,
                    surfaceVariant: resolvedTheme.surface2,
                    onSurface: resolvedTheme.ink,
                    onSurfaceVariant: resolvedTheme.ink2,
                    primary: resolvedTheme.primary,
                    error: resolvedTheme.error,
                    outlineVariant: resolvedTheme.outlineVariant)
                VStack(spacing: 2) {
                    Text(stage.label)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                    Text(state)
                        .font(.caption2)
                        .lineLimit(1)
                }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .background(Color(macRGB: colors.itemBackground))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color(macRGB: colors.borderColor), lineWidth: 1))
                .foregroundStyle(Color(macRGB: colors.textTint))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Milestone \(stage.label)")
                .accessibilityValue(state)
            }
        }
    }
}
