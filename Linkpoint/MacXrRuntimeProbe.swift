// Linkpoint for macOS — the XR runtime probe (Phase 6 spike step 1, mirror cycle 71).
//
// The pure-Swift mirror of the Android trunk's XR seam (`core/.../xr/`,
// design §9, session 274, Dec 2, 2026) — written from the design §9
// semantics directly, in macOS parameters. The trunk seam code is still
// in flight/uncommitted at this leg's start; cycle 72 re-verifies this
// file against the landed trunk and closes any drift.
//
// `probe()` returns `Present(runtimeName)`, `Absent(reason, xrResult)`
// or `LoaderMissing(reason)`; `xrResult` is nullable — null means no
// native probe ran, so no code is invented. The shipped stub is the
// honest degrade: `NoRuntimeMacXrProbe` returns
// `Absent("No XR runtime found on this device", nil)`, the Swift form
// of the oracle's probe behaviour (XR-NOTES.md: on non-XR devices the
// probe returns a non-zero `XrResult` and the activity shows "No XR
// runtime found" with a Back button, never a crash).
//
// The real probe is the native bridge's `nativeProbeRuntime`
// (`xrCreateInstance` → `xrGetSystem` head-mounted-display →
// `xrGetSystemProperties` → `xrDestroyInstance`) — bridge step 2,
// device-gated, not this step. The probe is runtime-agnostic: this
// file decides NO macOS XR runtime. There is no OpenXR loader on
// macOS in this step and no native handle anywhere in the seam.
//
// macOS PARAMETERS: on macOS the honest degrade is the same shape as
// on the phone — "No XR runtime found" with a way back, never a
// crash — but the surface that shows it is a desktop window (menu
// bar, multi-window, mouse + keyboard), not a phone activity with a
// Back button. The probe result itself carries no UI.

/// The result of an XR runtime probe (design §9).
public enum MacXrProbeResult: Equatable {
    /// A runtime is present. Carries its name (e.g. from
    /// `xrGetSystemProperties`).
    case present(runtimeName: String)
    /// No runtime was found. `xrResult` is the native probe's result
    /// code when one ran; nil means no native probe ran, so no code
    /// is invented.
    case absent(reason: String, xrResult: Int32?)
    /// The OpenXR loader itself is missing.
    case loaderMissing(reason: String)

    /// True when a runtime is present.
    public var isPresent: Bool {
        if case .present = self { return true }
        return false
    }
}

/// An XR runtime probe. The real probe is the native bridge's
/// `nativeProbeRuntime`; this interface is what the session
/// controller talks to.
public protocol MacXrRuntimeProbe {
    /// Answers "is an XR runtime present on this device".
    func probe() -> MacXrProbeResult
}

/// The shipped stub: the honest degrade. This machine (and any Mac
/// without an XR runtime) has no runtime to find, so the probe says
/// so and returns no invented result code — exactly the oracle's
/// behaviour on non-XR devices (XR-NOTES.md).
public struct NoRuntimeMacXrProbe: MacXrRuntimeProbe {
    public init() {}

    public func probe() -> MacXrProbeResult {
        .absent(reason: "No XR runtime found on this device", xrResult: nil)
    }
}
