# Mirror cycle 644 (macOS leg)

@Observable batch 24, final: MacDirectorStore,
DirectorViewModel, LoginViewModel (the dedicated
form-binding batch), MacAssetUploadViewModel and
MacGridSearchTeleportHost464 migrated end to end —
96/96 on the c615 audit basis, no ObservableObject
store remains in the shell (remaining mentions are
policy-file comments). LinkpointApp owns login +
director with @State; LoginView and DirectorView bind
via @Bindable (grid/name/password/MFA/custom-start/
saved-account selection; keyframe list, loop toggle,
recorder fps/arm); SessionView, JoinView and
MacPresenceViews read the login model plainly; the
upload studio owns its model with @State and binds via
explicit Binding(get:set:), the shape its Copy/Transfer
interlock already used — no environment sites.

@ObservationIgnored only on what no view reads: the
director store's derived directory, the MFA hash +
last-submitted token, the teleport host's task table.
Tracked beyond the old published set: DirectorViewModel
adapter + undoStack (read via isConnected/canUndo/
canRedo) and MacAssetUploadViewModel initialFolderId
(read by the metadata pane) — plain vars on the old
conformance, so those panes never invalidated on them.
MacDirectorRecorderSeam gained Equatable.

Equal-value suppression: director refresh-from-session
(track/playback/camera/frame), disconnect reset, scrub
playhead + offline frame; login MFA clear, ToS refresh/
set, custom-start destination + URI; upload resetFile.
UNVERIFIED-ON-APPLE (no Xcode on this VM).

Catch-up: G-638M-1 live Friends wiring; renderer
begin/complete call sites; first Xcode vectors run.
