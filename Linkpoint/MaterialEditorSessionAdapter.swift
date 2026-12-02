import Foundation

// MARK: - Live material editor session adapter (design §6, Phase 4
// shell; mirror cycle 60; Android trunk session 263/264, remote
// main `80e6d7ed`, local `4fe3e38`)
//
// The live commit verb + in-flight guard for the material
// editor, behind a class the floater window drives once a
// session is connected. Constructed with the live
// `MacViewerSession` — never before one exists, so the editor
// cannot commit against nothing (the session is the init
// parameter, not a settable the window might forget).
//
// The trunk verb this mirrors (`ViewerSession.
// commitFaceMaterialEdit`, `ViewerSession.kt:974-987`):
// queue the face's merged override document and flush it
// immediately (the viewer's live apply — every control commit
// calls applyToSelection, which queues the modify and flushes
// at llmaterialeditor.cpp:3380; there is no Apply/OK in live
// mode). Returns false while another commit is in flight (the
// `mOverrideInProgress` guard), when the update is invalid, or
// when the flush fails; the queue is cleared on flush either
// way, exactly as `flushMaterialUpdates` does. Callers pass
// the document from `macBuildOverrideDocument` — nil there
// means nothing changed, so no commit is attempted.
//
// FIRST XCODE BUILD / BASE FOLLOW-UP 1 — the transport seam:
// base has NO material-editor half (no
// `commitFaceMaterialEdit`, no `GltfMaterial` export in
// linkpoint-base remote `f251ca87` — verified by grep this
// cycle; base-seed untouched, U-67 + U-52 AO overhaul in
// flight there). So the adapter commits through
// `MacMaterialEditTransport`, whose base-backed
// implementation is the session cycle's work once base lands
// the verb (recorded in `docs/MATERIAL-EDITOR-MACOS.md` as
// base follow-up 1). The guard, the selection-drop rule, and
// the commit sequencing below are REAL Swift — only the
// transport's far end is a seam. Never fake the base half in
// Swift, and never call a base verb that does not exist yet.
//
// macOS parameters (translation, never an iOS copy):
// - The adapter is per-SESSION, not per-window: one editor
//   commit guard per session, shared by every material-editor
//   window of that session (the same single-set shape as the
//   amblit / glow / camera adapters). The floater is
//   single-instance per the viewer (`live_material_editor`),
//   so in practice one window drives one adapter.
// - The session is `MacViewerSession` (one scope per session,
//   per window — see `MacViewerSession.swift`); the adapter
//   holds it strongly for the session's life and is dropped
//   with the window / on logout, never reused after teardown.
// - Selection updates are mouse-driven on macOS; the drop
//   rule below is the viewer's rule, not a touch rule.
//
// Threading: the caller owns the thread (the session cycle
// decides whether the floater drives this on the main actor
// or a background queue). This adapter adds no thread of its
// own. The guard is a plain `Bool` on the caller's thread —
// the same single-threaded shape as the trunk's
// `materialEditInFlight` (a `var` on the session, no lock).

/// The far end of a live material commit: queue the face's
/// merged override document and flush it immediately. The
/// trunk's `ViewerSession.commitFaceMaterialEdit` is the
/// contract; the base-backed implementation lands with base
/// follow-up 1 (see the banner above). Until then no
/// implementation exists — the adapter cannot be constructed
/// without one, so a commit can never silently go nowhere.
protocol MacMaterialEditTransport {
    /// Commit one live material edit for `objectId` face
    /// `side`: queue `material` (the full merged override
    /// document from `macBuildOverrideDocument`) and flush
    /// immediately. Returns false when the update is invalid
    /// or the flush fails.
    func commitFaceMaterialEdit(objectId: UUID, side: Int, material: MacGltfMaterial) async -> Bool
}

/// The live material-edit half of the session, behind a class
/// the floater window drives once a session is connected. It
/// owns the `mOverrideInProgress` guard for the current
/// session — the floater's commit path reads
/// `commitInFlight` from here, never a local flag of its own,
/// so the guard cannot drift between the window and the
/// session.
final class MacMaterialEditorSessionAdapter {
    /// The live session this adapter commits against. Held
    /// for the session's life; never a session that does not
    /// exist yet — the init parameter is the guarantee.
    private let session: MacViewerSession

    /// The transport that performs the queue + flush. Set at
    /// construction by the session cycle (the base-backed
    /// implementation, once base follow-up 1 lands).
    private let transport: MacMaterialEditTransport

    /// The `mOverrideInProgress` guard (trunk
    /// `ViewerSession.kt:209-214`): true while a commit is in
    /// flight. A second commit is refused rather than
    /// interleaved, and selection updates are dropped while
    /// it is set (see `selectionUpdateAllowed`).
    private(set) var commitInFlight = false

    /// Construct the adapter: the live session plus the
    /// transport that performs the queue + flush. Both are
    /// required — an adapter without a live session or without
    /// a transport cannot commit, and must not exist.
    init(session: MacViewerSession, transport: MacMaterialEditTransport) {
        self.session = session
        self.transport = transport
    }

    /// Whether a selection update may be applied right now
    /// (the viewer's rule, llmaterialeditor.cpp:3354-3406):
    /// while a commit is in flight the editor drops selection
    /// updates. The floater asks this before re-resolving the
    /// editor state for a newly selected face; false means
    /// "keep showing the face under edit until the commit
    /// lands".
    func selectionUpdateAllowed() -> Bool {
        !commitInFlight
    }

    /// Commit one live material edit: queue the face's merged
    /// override document and flush it immediately (the
    /// trunk's `ViewerSession.commitFaceMaterialEdit`,
    /// `ViewerSession.kt:974`). Returns false while another
    /// commit is in flight (the `mOverrideInProgress` guard),
    /// when the update is invalid, or when the flush fails.
    /// Callers pass the document from
    /// `macBuildOverrideDocument` — nil there means nothing
    /// changed, so no commit is attempted (the view model
    /// enforces that; this verb takes the document as given).
    /// The guard is cleared in `defer`, so a transport throw
    /// or failure can never leave the editor wedged in flight.
    func commitFaceMaterialEdit(objectId: UUID, side: Int, material: MacGltfMaterial) async -> Bool {
        guard !commitInFlight else { return false }
        guard !session.isTornDown else { return false }
        commitInFlight = true
        defer { commitInFlight = false }
        return await transport.commitFaceMaterialEdit(objectId: objectId, side: side, material: material)
    }

    /// Forget the guard state — call on logout / session
    /// teardown so a fresh session starts with no commit in
    /// flight. Only call when no commit is actually running
    /// (the session cycle calls this after the window's
    /// in-flight Task has returned); it does not cancel a
    /// running commit, it only clears the flag.
    func reset() {
        commitInFlight = false
    }
}
