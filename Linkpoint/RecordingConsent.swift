import Foundation
import Observation
import SwiftUI

// MARK: - Recording-consent privacy flag (U-67, design §14) — macOS shell side
//
// WolfViewer's "Don't include me in other people's recordings"
// (7.2.5.113 "Space Dragon", published 2026-11-25): a privacy
// preference; other viewers that honour it show a grey shape
// instead of the resident, name tag hidden; the recorder is told
// how many nearby people opted out (a count, never names); your
// own screen still shows everyone. Spec: the Windows
// `u67-recording-consent-spec.md` (§§0–14, session 178) +
// design §14 U-67 (:2276, ABSENT) + the session-339 survey
// (:3056–3110).
//
// This file owns only the macOS half, in macOS parameters:
//   * a PRIVACY pane in the app's Settings window (menu bar,
//     ⌘, — the iOS app has no menu bar and no Settings window;
//     its U-67 UI is a Preferences screen instead). Mouse +
//     keyboard first: Tab moves through the controls in order,
//     Return commits, Escape closes the Settings window
//     (standard macOS behaviour). No touch targets, no safe
//     areas, no sheets — a resizable desktop window pane.
//   * per-account persistence under
//     `~/Library/Application Support/Linkpoint/Privacy/` — the
//     shell owns the file, the core owns the session flag
//     (D-U67-5, the transcriptConsent shape).
//   * the nearby ride-home count (self row only on SL —
//     D-U67-9), the recorder count pill + the verbatim
//     honest-limit sentence, and the capture-mode render rule
//     (mute-list HIDDEN first, never self, name tag suppressed
//     in capture only, bubbles stay).
//
// What this file is NOT, and what it never fakes:
//   * NO base half exists yet. `lp_set_recording_consent` is
//     proposed-only (B8.17 claim, 0 new names from the U-67
//     spec — §7, freeze 152 stands); base remote main is the
//     U-63 i18n claim only. This file is therefore
//     framework-free BY DESIGN: it never imports LinkpointBase
//     and never calls a core symbol. The session push is a
//     closure seam (`MacRecordingConsentAdapter`) the session
//     cycle fills when B8.17 lands — until then every push is
//     recorded as STAGED, never as pushed. No live recording
//     leg is claimed: U-73 capture does not exist yet.
//   * The Director recording panel is M3 (U-66 §10) — this
//     file does NOT build a second panel. It provides the
//     count function + the verbatim sentence for that panel
//     to consume when it exists; the panel's position is
//     recorded in docs/RECORDING-CONSENT-MACOS.md.
//   * No §12 open item is decided here (carrier O-U67-1,
//     field/key names O-U67-2/O-U67-3, grey4 value O-U67-4,
//     WolfViewer default O-U67-5, U-43 link O-U67-6).
//   * The flag never travels to the grid in v1 (D-U67-7): no
//     outbound send on toggle, login, or region crossing —
//     the AgentUpdate state-byte carrier is refuted
//     (Messages.kt:456 hardcodes the state byte to 0).
//   * The flag is never shown on a person row (D-U67-1): no
//     RADAR badge, no Friends column, no chat header, no
//     profile row. The only visible opt-out is the recorder's
//     aggregate count, which names no one.
//
// FIRST XCODE BUILD items: none in this file — it is
// Foundation/SwiftUI-only and vector-verified. When B8.17
// lands, the session cycle attaches the push handler (see
// `MacRecordingConsentAdapter`) — the handler's spelling is
// the claim's `lp_set_recording_consent`, it is NOT spelled
// here, so no symbol in this file needs correcting.

// MARK: - Polarity (spec §2.1, D-U67-4 — the single mapping point)

/// The own recording-consent preference as the macOS shell
/// holds it. The toggle is framed as the opt-out ("Don't
/// include me"); the stored key and the session action are
/// framed as consent (`recording_consent`,
/// `lp_set_recording_consent`). The mapping between the two
/// framings lives ONLY in the two functions below — never an
/// inline `!` at a call site.
///
///   Toggle OFF (default)  → recording_consent TRUE
///   Toggle ON (opted out) → recording_consent FALSE
///
/// K-U67-3: "defaults off" is the opt-out, i.e. consent
/// defaults TRUE. The inverted reading would grey every
/// Linkpoint user out of every other Linkpoint user's
/// recordings on first run.
struct MacRecordingConsent: Equatable {
    /// Consent to be recorded, default TRUE (consent given by
    /// default — D-U67-3, K-U67-3).
    var recordingConsent: Bool = true

    static let viewerDefaults = MacRecordingConsent()

    /// Toggle ON ⇔ opted out ⇔ consent FALSE.
    static func toggleIsOn(forConsent consent: Bool) -> Bool {
        !consent
    }

    /// Toggle ON ⇔ opted out ⇔ consent FALSE.
    static func consent(forToggleIsOn isOn: Bool) -> Bool {
        !isOn
    }

    /// The shell's file format, in the voice-processing v1
    /// shape (`# <name> v1` header + one `key=value` line):
    /// the version header, then the single key. The claim
    /// (B8.17 O5) pins the key name; this file recommends
    /// `recording_consent` (§2.1) and uses it until the claim
    /// pins otherwise.
    func serialize() -> String {
        """
        # linkpoint-recording-consent v1
        recording_consent=\(recordingConsent)
        """
    }

    /// Parses the file format with the voice-processing
    /// store's tolerant rules: blank lines, `#` comments and
    /// unknown keys are ignored; a missing or unparseable
    /// value fails safe to its default (consent TRUE — a bad
    /// file can never silently opt the user out).
    static func parse(_ text: String) -> MacRecordingConsent {
        var consent = viewerDefaults.recordingConsent
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[line.startIndex..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            switch key {
            case "recording_consent":
                if let parsed = parseBool(value) { consent = parsed }
            default:
                continue
            }
        }
        return MacRecordingConsent(recordingConsent: consent)
    }

    /// "true"/"1" → true, "false"/"0" → false, anything else
    /// → nil (keep the default).
    private static func parseBool(_ value: String) -> Bool? {
        switch value.lowercased() {
        case "true", "1": return true
        case "false", "0": return false
        default: return nil
        }
    }
}

// MARK: - Persistence (per account, D-U67-5)

/// Owns the recording-consent file for one account: loads the
/// stored consent (or the viewer default when nothing is
/// stored), persists every change. Per-account, like the saved
/// account profiles — the preference is identity-bound and is
/// never silently shared per-machine. It is NOT cleared on
/// disconnect (the store key persists; the next login
/// re-pushes it — §2.2, T17).
///
/// The store is deliberately file-based, not UserDefaults:
/// the file is a core-format-shaped file the user can read,
/// copy, or hand-edit. The directory is the app's Application
/// Support container — no entitlement, no bookmark, no
/// user-selected-file dance.
///
/// D-U67-6 (no file until a live flip): init only READS — a
/// fresh install creates no file and no key. The file appears
/// the first time the toggle is flipped.
@MainActor
@Observable
final class MacRecordingConsentStore {
    private(set) var consent: MacRecordingConsent

    /// The account this consent belongs to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two
    /// accounts on one Mac keep separate consent.
    private(set) var account: String?

    @ObservationIgnored private var directory: URL?
    @ObservationIgnored private var consentURL: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.consentURL = directory?.appendingPathComponent("recording-consent.txt")
        if let url = consentURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            self.consent = MacRecordingConsent.parse(text)
        } else {
            self.consent = .viewerDefaults
        }
    }

    /// Point the store at another account (called when the
    /// login changes): reloads that account's file, or the
    /// viewer defaults when it has none. A nil account clears
    /// back to the defaults — another account's consent must
    /// never leak into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.consentURL = directory?.appendingPathComponent("recording-consent.txt")
        if let url = consentURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            consent = MacRecordingConsent.parse(text)
        } else {
            consent = .viewerDefaults
        }
    }

    /// Replace the consent and persist it immediately.
    /// Called from the Settings window; the session adapter
    /// pushes the new value into a live session when its
    /// handler is attached (see `RecordingConsentSettingsView`
    /// `onChange`). With no account (signed out) the value
    /// still updates in memory but is not written anywhere —
    /// there is no account to file it under.
    func update(_ newValue: MacRecordingConsent) {
        guard newValue != consent else { return }
        consent = newValue
        save()
    }

    /// Back to the viewer default (consent TRUE, toggle OFF),
    /// persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("Privacy")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// The account-directory sanitiser is SHARED with the
    /// voice-processing (U-62), macro (U-59) and text-mode
    /// (U-60) stores — called here, not re-implemented, so an
    /// account maps to the same directory name in all four.
    static func sanitizedAccount(_ account: String) -> String {
        MacVoiceProcessingSettingsStore.sanitizedAccount(account)
    }

    private func save() {
        guard let directory, let consentURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try consent.serialize().write(
                to: consentURL, atomically: true, encoding: .utf8)
        } catch {
            MacLog.e("recording", "could not save recording consent \(consentURL.path)", error: error)
        }
    }
}

// MARK: - Nearby ride-home + recorder count (spec §3/§4)

/// One nearby avatar's recording-consent state as the shell
/// sees it. `recordingConsent` is nil when the base has never
/// seen the flag — D-U67-8: unknown is absent, never
/// fabricated; unknown renders as "—" wherever a state would
/// be named, and the grey-shape rule treats it as "render
/// normally". On SL/OpenSim the field is populated for the
/// self row only (D-U67-9) — no distribution channel exists,
/// so every other row stays unknown until one does.
struct MacNearbyRecordingConsent: Equatable {
    let id: String
    let recordingConsent: Bool?
    let isSelf: Bool
}

/// The opted-out count the recorder UI shows (spec §4,
/// D-U67-10/D-U67-11): rows with `recording_consent == false`.
/// Absent rows never count; `true` rows never count. On SL
/// today the count can only ever be 0 or 1 (the self row).
/// The pill shows a count, never names (D-U67-1).
func macOptedOutCount(_ rows: [MacNearbyRecordingConsent]) -> Int {
    rows.filter { $0.recordingConsent == false }.count
}

/// The count pill's text: `N opted out nearby` — no names, no
/// UUIDs, no tooltip listing them (T15, B8.17 O13).
func macOptedOutPillText(count: Int) -> String {
    "\(count) opted out nearby"
}

/// The honest-limit sentence, verbatim (spec §4, T20 —
/// byte-identical to the WolfViewer release-notes sentence):
/// `Other screen-recording programs can't be stopped.`
/// The Director recording panel (M3) carries it beside the
/// count pill; no paraphrase, no softening, no "most" or
/// "usually".
let macRecordingHonestLimitSentence = "Other screen-recording programs can't be stopped."

// MARK: - Capture-mode render rule (spec §5, M3 — decision only)

/// The grey the capture-mode override tints opted-out avatars
/// with: the core's `jellyColor` 0.3f grey for
/// `DO_NOT_RENDER`/`MUTE_LIST` (`RenderMode.kt:376`), which
/// the `RECORDING_OPT_OUT` reason returns when the base half
/// lands (T12). The survey's "grey4" label ↔ 0.3f mapping is
/// unverified (G-U67-1) — re-pin at the B8.17 claim.
let macRecordingOptOutGrey: Float = 0.3

/// The capture-mode override on the render decision (D-U67-12):
/// while a recording is running, the shell asks for each
/// nearby avatar's decision with a capture-mode flag. Ordered:
/// mute-list HIDDEN first (a blocked avatar is invisible,
/// never a jelly — `decideRender` D57.1), then the capture-mode
/// opt-out → SILHOUETTE, then the live decision. It does NOT
/// beat HIDDEN and it does NOT apply to self (D-U67-13 — the
/// flag governs OTHERS' recordings of us, not our own).
/// Unknown (`recordingConsent` nil) renders per the live
/// decision (D-U67-8). The live view (`capturing` false) is
/// untouched by every part of this rule: your own screen still
/// shows everyone.
///
/// The renderer does not exist yet (no Filament view) — this
/// is the pure decision the world view calls at render time
/// when U-73 capture lands. It builds no capture, starts no
/// recording, and touches no live frame.
func macCaptureRenderDecision(
    live: MacRenderDecision,
    recordingConsent: Bool?,
    isSelf: Bool,
    isMuted: Bool,
    capturing: Bool
) -> MacRenderDecision {
    if isMuted { return .hidden }
    if capturing && !isSelf && recordingConsent == false { return .silhouette }
    return live
}

/// Name-tag visibility in the capture frame (D-U67-15): while
/// recording, an opted-out avatar's name tag is hidden in the
/// captured frame; the same avatar's name tag is visible in
/// the live view at the same moment. Chat bubbles are NOT
/// suppressed — they are chat content, not identity — so
/// there is no bubble rule here; bubbles stay in every frame.
func macShowNameTagInCapture(
    recordingConsent: Bool?,
    isSelf: Bool,
    capturing: Bool
) -> Bool {
    if capturing && !isSelf && recordingConsent == false { return false }
    return true
}

// MARK: - Session adapter (the once-per-login push seam)

/// Whether the session flag has been pushed for the current
/// login. STAGED is the honest state until B8.17 lands: the
/// preference is stored locally and the push is recorded as
/// waiting, never as done.
enum MacRecordingConsentPushState: Equatable {
    /// No push attempted for this login.
    case notPushed
    /// Handler nil — no live session, or the base half has
    /// not landed yet. The value is stored locally only.
    case staged
    /// The handler ran once for this login.
    case pushed
}

/// The per-session recording-consent adapter. It owns only
/// shell state: the push state for the current login and the
/// status line the Settings pane shows. It invents no live
/// value: until the session cycle attaches the
/// `recordingConsentPushHandler`, every push reports STAGED
/// and starts nothing.
///
/// The handler is the session cycle's seam to the core's
/// `lp_set_recording_consent` (B8.17 — proposed-only until
/// the claim lands). It is a closure, not a session type, so
/// this file stays framework-free and compiles against the
/// current framework: no core symbol is spelled here. When
/// the claim lands, the session cycle sets the handler from
/// the live session and calls `pushOnLogin` once per login;
/// the toggle-flip path calls `pushNow`.
///
/// Write order (§2.2): toggle flipped with a live session →
/// store key written, then the action called immediately
/// (last-write-wins, never blocks on the network); toggle
/// flipped pre-login → store key only, pushed at the next
/// login — always, even when the stored value is the default
/// TRUE (explicit push, no "skip if default" cleverness);
/// logout clears the session flag with the session (the store
/// key persists; the next login re-pushes it — T17).
@Observable
final class MacRecordingConsentAdapter {
    /// The push state for the current login.
    private(set) var pushState: MacRecordingConsentPushState = .notPushed

    /// The one-line status the Settings pane shows.
    private(set) var statusLine: String =
        "Recording consent: stored locally — the session push arrives with the U-67 core."

    /// The session cycle's push seam: the core's
    /// `lp_set_recording_consent` (B8.17), wrapped by the
    /// bridge. Nil until a live session exists AND the base
    /// half has landed — the adapter never calls a push it
    /// has not been given.
    @ObservationIgnored var recordingConsentPushHandler: ((Bool) -> Void)?

    /// The login this push state belongs to (the session
    /// cycle's token — e.g. the login timestamp). A repeat
    /// `pushOnLogin` with the same token is a no-op: exactly
    /// one push per login (T5).
    @ObservationIgnored private var pushedLoginToken: String?

    /// Push the stored consent once for this login. Call
    /// after the session exists (and after attaching the
    /// handler, when B8.17 has landed). With no handler the
    /// push is recorded STAGED — the value stays stored
    /// locally and is pushed at the next login that has one.
    func pushOnLogin(consent: Bool, loginToken: String) {
        guard loginToken != pushedLoginToken else { return }
        pushedLoginToken = loginToken
        if let handler = recordingConsentPushHandler {
            handler(consent)
            if pushState != .pushed { pushState = .pushed }
            if statusLine != "Recording consent: pushed to the session for this login." { statusLine = "Recording consent: pushed to the session for this login." }
        } else {
            if pushState != .staged { pushState = .staged }
            if statusLine != "Recording consent: stored locally — the session push arrives with the U-67 core." { statusLine = "Recording consent: stored locally — the session push arrives with the U-67 core." }
        }
    }

    /// Push a flipped value right now (toggle flipped with a
    /// live session — §2.2). With no handler the flip is
    /// recorded STAGED: the store key is already written by
    /// the store, and the value is pushed at the next login.
    func pushNow(consent: Bool) {
        if let handler = recordingConsentPushHandler {
            handler(consent)
            if pushState != .pushed { pushState = .pushed }
            if statusLine != "Recording consent: pushed to the live session." { statusLine = "Recording consent: pushed to the live session." }
        } else {
            if pushState != .staged { pushState = .staged }
            if statusLine != "Recording consent: stored locally — the session push arrives with the U-67 core." { statusLine = "Recording consent: stored locally — the session push arrives with the U-67 core." }
        }
    }

    /// A new login starts a new push: the old token is
    /// forgotten so the next `pushOnLogin` pushes again, and
    /// the state resets (the session flag was cleared with
    /// the old session — T17).
    func noteLoggedOut() {
        pushedLoginToken = nil
        if pushState != .notPushed { pushState = .notPushed }
        if statusLine != "Recording consent: stored locally — the session push arrives with the U-67 core." { statusLine = "Recording consent: stored locally — the session push arrives with the U-67 core." }
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)
//
// macOS parameters: this is a pane of the app's Settings
// window (opened from the menu bar, ⌘, — the iOS app has no
// menu bar and no Settings window; its U-67 UI is a
// Preferences screen instead). Mouse + keyboard first: Tab
// moves through the controls in order, Return commits,
// Escape closes the Settings window (standard macOS
// behaviour). No touch targets, no safe areas, no sheets — a
// resizable desktop window pane, like the rest of the app's
// settings.
//
// The pane is the PRIVACY pill (D-U67-2 — a sixth pill beside
// the text-mode / camera / LOD / voice-processing panes; the
// U-43 privacy-notice link joins it when U-43 lands, G-U67-5;
// the U-54 chat-history toggle stays in its current home and
// is NOT moved here — K-U67-9, different consent, different
// store, different default framing, never one merged switch).
//
// The Director recording panel (U-66 §10, M3) is the recorder
// UI's second door of this same setting: it shows the same
// toggle, the count pill (`macOptedOutCount` /
// `macOptedOutPillText`) and the verbatim sentence
// (`macRecordingHonestLimitSentence`) — one store, two doors.
// That panel does not exist yet (recording itself is M3), so
// this pane is the only door in v1; no second panel is built
// here.

struct RecordingConsentSettingsView: View {
    var store: MacRecordingConsentStore
    var adapter: MacRecordingConsentAdapter

    /// Called after every change so the session cycle can push
    /// the new consent into a live session (the adapter's
    /// `pushNow`). Nil until a session exists — the consent
    /// still persists locally without one.
    var onChange: ((MacRecordingConsent) -> Void)? = nil

    var body: some View {
        Form {
            Section("Privacy") {
                Toggle("Don't include me in other people's recordings", isOn: toggleBinding())
                    .help("Opt out of other people's recordings. Other Linkpoint viewers that honour this show a grey shape instead of you in their recordings.")
                Text("Other Linkpoint viewers that honour this show a grey shape instead of you in their recordings. Screen-recording programs outside the viewer can't be stopped.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Reset to viewer default") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Restore the default: recordings of you are allowed (toggle off).")
            } footer: {
                Text(adapter.statusLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 320)
    }

    /// A binding onto the toggle: ON ⇔ opted out ⇔ consent
    /// FALSE. The polarity mapping lives in
    /// `MacRecordingConsent` (§2.1, D-U67-4) — this binding
    /// calls it, it never inverts inline.
    private func toggleBinding() -> Binding<Bool> {
        Binding(
            get: { MacRecordingConsent.toggleIsOn(forConsent: store.consent.recordingConsent) },
            set: { newValue in
                var next = store.consent
                next.recordingConsent = MacRecordingConsent.consent(forToggleIsOn: newValue)
                store.update(next)
                onChange?(next)
            }
        )
    }
}
