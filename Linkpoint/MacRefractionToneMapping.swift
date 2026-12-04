import Foundation

// MARK: - Tone-mapping / refraction-pass post-processing fix (cycle 132)
//
// The macOS shape of the trunk's `fix(water): disable
// post-processing on the refraction pass` (landed remote
// main `6d1e7a7f`, "fix(water): disable post-processing
// on the refraction pass", parent `e5839404`, tree
// `2c6867fd`, committed 2026-12-04T11:59:21Z =
// 05:59:21 CST; 3 files +41/−9: new
// `RefractionPass.kt` hunk +15, `WaterRefractionMaterialTest.kt`
// +19/−4, `materials/water.mat` +7/−5), read in full
// from the GitHub API by the macOS leg itself — never
// briefed from a summary alone. The trunk's commit
// message is the behaviour, quoted: "The refraction
// View ran Filament defaults (post ON, ACES_LEGACY tone
// mapping) while the main View runs post OFF (LINEAR =
// no tone mapping when glow is on), so the sampled
// scene carried a single misplaced ACES_LEGACY grade (+
// FXAA on the half-res target) that the directly-visible
// scene never gets. One line in RefractionPass.init:
// view.isPostProcessingEnabled = false (View.h sanctions
// disabling post-processing for custom render targets;
// same trunk convention as the main View and the HUD
// view)."
// The one-line fix, in the trunk's spelling:
// `view.isPostProcessingEnabled = false` — in the
// refraction View's init, beside the
// `setLayerEnabled(WATER_LAYER, false)` the macOS
// scaffold already mirrors (`MacRefractionPassBackend.
// createRefractionView`, cycle 117). The test pin on
// the trunk is a source-text pin
// (`refractionPassDisablesPostProcessing` — the
// renderer source contains
// `view.isPostProcessingEnabled = false`); the KDoc in
// `WaterRefractionMaterialTest` and the `water.mat`
// comment were corrected from the stale
// "double-tone-mapped" wording to "the refraction View
// runs post-processing OFF … and the main view never
// tone-maps the sample either".
//
// macOS state: the shell HAS the refraction scaffold —
// `MacRefractionPass` (cycle 117, the second View +
// half-res offscreen target, water layer deselected) +
// `MacStereoRefractionPasses` (cycle 119, one
// `MacRefractionPass` per eye) + the consumption seam
// (`MacWaterPrimSessionAdapter.syncRefractionMaps` /
// `bindStereoEyeRefractionMap`, cycle 118) — but no
// live Filament View exists yet (no world view, O87-1;
// no `.mat` / `.filamat` in mac-seed), so there is no
// View to grade and no pixel on screen changes. This
// file is the contract + the numbered test vectors as
// the seam for the render-target pass: the rule the
// future Metal backend must satisfy when it creates
// each refraction View, and the check shape the world
// view runs against its observed View state. It does
// NOT extend `MacRefractionPassBackend` — the hook is
// named here (`createRefractionView`, mono + per-eye
// via `MacStereoRefractionPassBackendFactory.
// makeEyeBackend`) and the backend applies the rule
// there, so the scaffold file stays untouched by this
// chunk.
//
// macOS parameters (translation, never a copy of the
// Android surface shape):
// - One refraction View per world-view window (one per
//   surface — the cycle-117 rule: each window has its
//   own viewport + camera, so its own half-res target):
//   the post-OFF rule applies per window, not once per
//   session. Glow, by contrast, is per-session
//   (`MacGlowSessionAdapter` — one scene's glow state
//   shared by every world-view window of that session);
//   the refraction rule must not be folded into the
//   glow sync — a window's refraction View is post OFF
//   whether that session's glow is on or off.
// - Menu bar / keyboard-first: the pass takes no
//   input and the rule has no UI surface — it is not a
//   user setting and gets no Settings pane entry. The
//   driving camera is the active/focused world view's
//   (the one-driving-camera rule), so window focus
//   decides which pass renders; the tone-mapping rule
//   itself is focus-independent — every window's
//   refraction View is post OFF.
// - Never an iOS copy: the iOS leg writes its own
//   contract for its single-window phone/tablet surface
//   (touch input, safe areas, strict lifecycle); the
//   macOS contract is per-window desktop, and the two
//   files must not be merged or copied across.
//
// No Xcode compile exists on this VM — Apple proof pending.

// MARK: - Tone-mapping operator

/// The tone-mapping operator a View applies when its
/// post chain runs — the intent, not the Filament
/// value. The world view owns the enum spelling (see
/// the FIRST XCODE BUILD banner in
/// `GlowSessionAdapter.swift` — the `ToneMapping`
/// spelling is read from the generated
/// `LinkpointBase-Swift.h` header, never guessed from
/// the Android JNI spellings).
enum MacToneMappingOperator {
    /// No tone mapping — the materials already output
    /// display-ready colour. The main View's operator
    /// whenever its post chain is on
    /// (`MacGlowSessionAdapter.toneMappingIsLinear`),
    /// and the refraction View's effective operator
    /// (its post chain never runs, so nothing grades
    /// the sample).
    case linear
    /// Filament's default operator (ColorGrading.h) —
    /// the grade the refraction View used to apply to
    /// its target before this fix. Must never grade
    /// the refraction sample (V-132-TM-3).
    case acesLegacy
}

// MARK: - Contract

/// The tone-mapping contract for the refraction pass
/// (cycle 132, trunk `6d1e7a7f`).
enum MacRefractionToneMapping {

    /// The refraction View runs post-processing OFF —
    /// the fix itself, in the trunk's spelling
    /// (`view.isPostProcessingEnabled = false`). The
    /// backend applies it in `createRefractionView`,
    /// beside `setLayerEnabled(WATER_LAYER, false)`.
    static let refractionPostProcessingEnabled = false

    /// The refraction View's effective tone-mapping
    /// operator: LINEAR — no grade on the sample. This
    /// is the consequence of post OFF, not a separate
    /// setting: with the post chain off, no operator
    /// runs at all, so the target holds the raw scene.
    static let refractionToneMapping: MacToneMappingOperator = .linear

    /// The main View's post-processing default: OFF —
    /// the view starts with post-processing off
    /// (`MacGlowSessionAdapter.syncGlow` — the first
    /// sync is a real apply, not a no-op). Post turns
    /// on only with glow, and then with LINEAR tone
    /// mapping, so the main view never grades either.
    static let mainViewPostProcessingDefaultEnabled = false

    /// V-132-TM-1 — the refraction View disables
    /// post-processing. The fix, observed on the
    /// backend's View state: the refraction View's
    /// `isPostProcessingEnabled` is false.
    static func refractionPostProcessingIsOff(_ state: MacRefractionViewPostState) -> Bool {
        !state.refractionPostProcessingEnabled
    }

    /// V-132-TM-2 — main-view parity: the refraction
    /// sample and the directly-visible scene agree —
    /// neither carries a tone-mapping grade. The main
    /// View is post OFF by default and, when glow
    /// turns its post chain on, LINEAR
    /// (`MacGlowSessionAdapter.postProcessingEnabled`
    /// is on iff glow is on, and
    /// `toneMappingIsLinear` is true exactly then).
    /// The observed state passes when the main View's
    /// post state matches its glow flag (on iff glow
    /// is on — never on with glow off, never off with
    /// glow on) and the refraction View is post OFF
    /// alongside it.
    static func mainViewParity(_ state: MacRefractionViewPostState) -> Bool {
        state.mainPostProcessingEnabled == state.glowOn
            && !state.refractionPostProcessingEnabled
    }

    /// V-132-TM-3 — no ACES_LEGACY grade on the
    /// refraction sample: the refraction View's
    /// effective operator is LINEAR, never
    /// ACES_LEGACY (Filament's default — the misplaced
    /// grade this fix removes).
    static func noAcesLegacyGrade(_ state: MacRefractionViewPostState) -> Bool {
        state.refractionToneMapping == .linear
    }

    /// V-132-TM-4 — no FXAA on the half-res target:
    /// FXAA rides the post chain, so post OFF removes
    /// it along with the grade. The target is half the
    /// viewport size (`MacRefractionTargetSize`), so an
    /// FXAA pass there would blur an already
    /// half-resolution sample before water.mat reads
    /// it. Observed as post OFF (V-132-TM-1) — there
    /// is no separate FXAA flag to read; the vector
    /// pins the implication, not a second switch.
    static func noFxaaOnHalfResTarget(_ state: MacRefractionViewPostState) -> Bool {
        !state.refractionPostProcessingEnabled
    }

    /// V-132-TM-5 — LINEAR alone is the wrong fix:
    /// setting the operator to LINEAR while leaving
    /// post-processing ON does NOT satisfy the
    /// contract — FXAA, dithering, and gamma-encoding
    /// still run on the target (the trunk's commit
    /// message: "Setting LINEAR instead would be the
    /// wrong fix: it leaves FXAA/dithering/
    /// gamma-encoding running on the target"). A state
    /// with operator LINEAR but post ON fails this
    /// vector on purpose — it is the negative pin for
    /// the wrong fix.
    static func linearAloneIsNotTheFix(_ state: MacRefractionViewPostState) -> Bool {
        !state.refractionPostProcessingEnabled
    }

    /// V-132-TM-6 — per-eye parity: each eye's
    /// refraction View in `MacStereoRefractionPasses`
    /// is post OFF too. Each eye backend is its own
    /// `MacRefractionPassBackend`
    /// (`MacStereoRefractionPassBackendFactory.
    /// makeEyeBackend`), so the rule is applied once
    /// per eye at that eye's `createRefractionView` —
    /// a mono-only fix would leave the split-screen
    /// halves graded while the mono sample is raw.
    static func perEyeParity(left: MacRefractionViewPostState, right: MacRefractionViewPostState) -> Bool {
        !left.refractionPostProcessingEnabled
            && !right.refractionPostProcessingEnabled
            && left.refractionToneMapping == .linear
            && right.refractionToneMapping == .linear
    }

    /// V-132-TM-7 — sampled raw: water.mat samples
    /// the target raw, so the contract holds for the
    /// mono pass and both eye passes alike, and the
    /// 360° cubemap capture — which has no pass of its
    /// own and samples the mono texture — inherits the
    /// fix without a rule of its own. Observed as
    /// post OFF + LINEAR on the mono state.
    static func sampledRaw(_ state: MacRefractionViewPostState) -> Bool {
        !state.refractionPostProcessingEnabled
            && state.refractionToneMapping == .linear
    }

    /// All seven vectors against the observed mono
    /// state (+ the per-eye states for V-132-TM-6),
    /// in vector order — the seam the future world
    /// view's test (or the Metal backend's self-check
    /// at View creation) runs. Every vector must pass;
    /// a single failure is the fix not applied.
    static func vectorResults(
        mono: MacRefractionViewPostState,
        leftEye: MacRefractionViewPostState,
        rightEye: MacRefractionViewPostState
    ) -> [(id: String, passed: Bool)] {
        [
            ("V-132-TM-1", refractionPostProcessingIsOff(mono)),
            ("V-132-TM-2", mainViewParity(mono)),
            ("V-132-TM-3", noAcesLegacyGrade(mono)),
            ("V-132-TM-4", noFxaaOnHalfResTarget(mono)),
            ("V-132-TM-5", linearAloneIsNotTheFix(mono)),
            ("V-132-TM-6", perEyeParity(left: leftEye, right: rightEye)),
            ("V-132-TM-7", sampledRaw(mono)),
        ]
    }
}

// MARK: - Observed state

/// The observed post-processing state of one world's
/// Views, as the Metal backend reports it at View
/// creation — the input the vectors check. Pure data:
/// the backend owns the Filament Views; this struct
/// only carries what the backend observed so the
/// contract can be checked without a live View. Until
/// the world view lands (O87-1) no backend reports
/// anything and no vector runs — the contract + the
/// vectors are the spec the backend must satisfy.
struct MacRefractionViewPostState: Equatable {
    /// The refraction View's `isPostProcessingEnabled`
    /// as observed — must be false (V-132-TM-1). The
    /// trunk's fix sets it false in `RefractionPass.
    /// init`; the macOS backend sets it false in
    /// `createRefractionView`.
    var refractionPostProcessingEnabled: Bool
    /// The refraction View's effective tone-mapping
    /// operator as observed — must be LINEAR
    /// (V-132-TM-3). With post OFF no operator runs;
    /// LINEAR is the recorded intent, not a second
    /// switch the backend flips.
    var refractionToneMapping: MacToneMappingOperator
    /// The main View's `isPostProcessingEnabled` as
    /// observed — on iff glow is on
    /// (`MacGlowSessionAdapter.postProcessingEnabled`),
    /// off otherwise (V-132-TM-2).
    var mainPostProcessingEnabled: Bool
    /// The session's glow flag, as the session cycle
    /// feeds it (`MacGlowSessionAdapter.glowOn`) —
    /// the only thing that may turn the main View's
    /// post chain on. Never turns the refraction
    /// View's post chain on.
    var glowOn: Bool

    /// The contract state the backend must report for
    /// a correct world view: refraction post OFF +
    /// LINEAR, main post on iff glow is on.
    static var correct: MacRefractionViewPostState {
        MacRefractionViewPostState(
            refractionPostProcessingEnabled: false,
            refractionToneMapping: .linear,
            mainPostProcessingEnabled: false,
            glowOn: false)
    }

    /// The pre-fix (broken) state, for the negative
    /// pin: the refraction View on Filament defaults —
    /// post ON, ACES_LEGACY — while the main View runs
    /// its linear pipeline. V-132-TM-1, V-132-TM-3,
    /// V-132-TM-4, V-132-TM-5, and V-132-TM-7 all fail
    /// on this state; that is the bug the trunk fixed.
    static var preFixDefaults: MacRefractionViewPostState {
        MacRefractionViewPostState(
            refractionPostProcessingEnabled: true,
            refractionToneMapping: .acesLegacy,
            mainPostProcessingEnabled: false,
            glowOn: false)
    }

    /// The wrong-fix state, for the negative pin of
    /// V-132-TM-5: the operator set to LINEAR while
    /// post-processing stays ON — FXAA, dithering,
    /// and gamma-encoding still run on the target.
    /// V-132-TM-3 passes on this state (the operator
    /// is LINEAR) and V-132-TM-5 fails it — the two
    /// vectors together are what distinguish the real
    /// fix from the wrong one.
    static var linearAloneWrongFix: MacRefractionViewPostState {
        MacRefractionViewPostState(
            refractionPostProcessingEnabled: true,
            refractionToneMapping: .linear,
            mainPostProcessingEnabled: false,
            glowOn: false)
    }
}
