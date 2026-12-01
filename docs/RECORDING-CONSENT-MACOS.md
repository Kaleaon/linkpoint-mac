# U-67 recording-consent privacy flag — macOS shell side

**Date:** 2026-12-01 (mirror cycle 22)
**Status:** LANDED (shell half). Remote main: see `docs/MIRROR-CYCLE-22.md`.
**Spec:** `u67-recording-consent-spec.md` (§§0–14, Windows session 178) +
design §14 U-67 (:2276, ABSENT) + the session-339 survey (:3056–3110).
**Code:** `Linkpoint/RecordingConsent.swift` (framework-free) + the
PRIVACY pane wired in `Linkpoint/LinkpointApp.swift`.

## What U-67 is

WolfViewer's "Don't include me in other people's recordings"
(7.2.5.113 "Space Dragon", 2026-11-25): a privacy preference; other
viewers that honour it show a grey shape instead of the resident,
name tag hidden; the recorder is told how many nearby people opted
out (a count, never names); your own screen still shows everyone.
Design §14: "Shell preference + a presence flag on the session.
Quick. Fits the clean record (§15 R-11)." Re-rate (survey): Quick
(local) + blocked (interop) until a distribution channel exists.

## The macOS piece (what landed)

| Piece | Where | State |
|---|---|---|
| PRIVACY pane toggle | Settings window, PRIVACY tab (`RecordingConsentSettingsView`) | LIVE at shell level |
| Per-account store | `~/Library/Application Support/Linkpoint/Privacy/<account>/recording-consent.txt` | LIVE |
| Once-per-login push | `MacRecordingConsentAdapter` closure seam | SEAM ONLY — staged until B8.17 lands |
| Nearby ride-home count | `macOptedOutCount` / `macOptedOutPillText` | LIVE as pure functions; no UI host until the Director panel (M3) |
| Honest-limit sentence | `macRecordingHonestLimitSentence` | LIVE as the verbatim constant |
| Capture-mode render rule | `macCaptureRenderDecision` / `macShowNameTagInCapture` | LIVE as pure decisions; no renderer consumes them until U-73 |
| Director recording panel | U-66 §10, M3 | NOT BUILT — position recorded, no second panel |

## Polarity (spec §2.1, D-U67-4 — the single mapping point)

The toggle is framed as the opt-out; the stored key and the
session action are framed as consent. The mapping lives ONLY in
`MacRecordingConsent.toggleIsOn(forConsent:)` /
`.consent(forToggleIsOn:)` — never an inline `!` at a call site.

| Toggle | Stored `recording_consent` | `lp_set_recording_consent(bool)` |
|---|---|---|
| OFF (default) | `true` | `true` |
| ON (opted out) | `false` | `false` |

K-U67-3: "defaults off" is the opt-out, i.e. consent defaults
TRUE. The inverted reading would grey every Linkpoint user out
of every other Linkpoint user's recordings on first run.

## Store (spec §2.1, D-U67-5/D-U67-6)

- File format (voice-processing v1 shape): `# linkpoint-recording-consent v1`
  + `recording_consent=<bool>`. Tolerant parse: blank lines, `#`
  comments, unknown keys ignored; a missing or unparseable value
  fails safe to consent TRUE.
- Per-account under `Linkpoint/Privacy/<sanitized>/`. The sanitiser
  is SHARED with the voice-processing (U-62), macro (U-59) and
  text-mode (U-60) stores — called, not re-implemented — so an
  account maps to the same directory name in all four.
- No file until the first flip: init only reads. The file appears
  the first time the toggle is flipped.
- The store key persists across logout; the session flag is cleared
  with the session (T17) and re-pushed at the next login (T5).

## Push seam (spec §2.2 — staged, never faked)

No base half exists yet: `lp_set_recording_consent` is
proposed-only (B8.17 claim, 0 new names — §7, freeze 152 stands);
base remote main is the U-63 i18n claim only. `RecordingConsent.swift`
is therefore framework-free BY DESIGN: no `import LinkpointBase`,
no core symbol spelled. `MacRecordingConsentAdapter` holds a
`recordingConsentPushHandler: ((Bool) -> Void)?` closure the session
cycle fills when B8.17 lands. Until then every push is recorded
STAGED:

- `pushOnLogin(consent:loginToken:)` — exactly one push per login
  (repeat calls with the same token are no-ops); always, even when
  the stored value is the default TRUE.
- `pushNow(consent:)` — toggle flipped with a live session.
- `noteLoggedOut()` — forgets the token, resets the state.

## Count pill + sentence (spec §4)

- Count: rows with `recording_consent == false`; absent rows never
  count, `true` rows never count. On SL today the count can only
  ever be 0 or 1 (the self row — D-U67-9). Pill text:
  `N opted out nearby` — a count, never names (D-U67-1).
- Sentence, verbatim (T20): `Other screen-recording programs can't be stopped.`
- Host: the Director recording panel (U-66 §10, M3). No recorder
  exists in M2, so there is no count pill anywhere in M2 (D-U67-10);
  this cycle builds NO Director panel and NO second panel — the
  functions + the constant are provided for that panel to consume.

## Capture-mode render rule (spec §5, M3 — decision only)

`macCaptureRenderDecision(live:recordingConsent:isSelf:isMuted:capturing:)`,
ordered: mute-list HIDDEN first, then capture-mode opt-out →
SILHOUETTE, then the live decision. Never self (D-U67-13); unknown
renders normally (D-U67-8); the live view is untouched. Grey:
`macRecordingOptOutGrey = 0.3` — the core's `jellyColor` 0.3f grey
(`RenderMode.kt:376`); the grey4↔0.3f mapping is unverified
(G-U67-1, re-pin at the claim). Name tag suppressed in the capture
frame only (`macShowNameTagInCapture`); chat bubbles stay (D-U67-15).
The renderer does not exist yet — these are the pure decisions the
world view calls at render time when U-73 capture lands.

## Scope guards honoured (spec §6)

Never hides an avatar from the live view; never blocks recording;
never names who opted out; never travels to the grid in v1 (no
outbound send — the AgentUpdate state-byte carrier is refuted);
never readable by scripts or objects; voice is a separate ask
(no voice symbol in the file — T9); RLVa: no interaction (T18).

## What is NOT decided (spec §12 — open items, untouched)

O-U67-1 carrier standard (Joe's call); O-U67-2 nearby field name +
polarity (claim pins); O-U67-3 settings key name (claim pins);
O-U67-4 grey4 exact value; O-U67-5 WolfViewer default; O-U67-6
U-43 notice link (joins the PRIVACY pane when U-43 lands, G-U67-5).

## Verification (mirror cycle 22)

- `hidden_files/test-vectors/cycle22-macos-u67-vectors.py` (Apple
  goal): T1–T20 translated + 9 file-level honesty checks —
  **60/60 PASS**, first run after one check fix (T19.3: the
  AgentUpdate refutation lives in a comment, not in code — the
  check now inspects code lines only).
- `hidden_files/test-vectors/cycle22-macos-check.py`: proper
  mode-stack Swift scanner over all 40 Swift files (strings with
  `\(...)` interpolation + comments handled) — **0 errors**;
  pbxproj **100 definitions / 100 unique ids, 0 duplicated, 0
  dangling references**, 80 Sources entries, every file on disk
  has a Sources entry and vice versa. New ids above the verified
  section maxima: PBXBuildFile `...0000002C` (max was 0x2B),
  PBXFileReference `...0000002D` (max was 0x2C), both zero prior
  occurrences.
- Local OpenSim answering on `http://127.0.0.1:9000/` (HTTP 404 =
  grid listening) — liveness check only; no live login leg
  (Joe-gated), no live recording leg (U-73 does not exist yet).
- No Xcode compile here — Apple proof pending first Xcode build.

## Pending (not this cycle)

1. B8.17 base half (`lp_set_recording_consent` + the nearby field)
   — the session cycle then attaches the push handler; the staged
   push becomes a real once-per-login push. Until then the pane's
   status line says so honestly.
2. Director recording panel (U-66 §10, M3) — consumes the count
   pill + the verbatim sentence.
3. U-73 capture — consumes the capture-mode render decisions.
4. First Xcode build — confirms the Settings pane + the app-level
   wiring compile (no base symbols are touched, so no FIRST XCODE
   BUILD corrections are expected from this file).
5. U-43 notice link joins the PRIVACY pane when U-43 lands.
