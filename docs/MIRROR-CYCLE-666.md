# Mirror cycle 666 (macOS)

Origin: Apple 23c27292..4fe41456 (s1382) — formatting/allowlist CI
conformance only, nothing cross-platform to mirror. This leg lands
the queued macOS follow-up from c665 instead: wiring
`MacFlexiblePrimPolicy665` into a frame consumer.

Landed: `MacFlexiFrameConsumer666` + test vectors, wired into
project.pbxproj (IDs 487/488). One consumer per viewer window
(multi-window macOS parameter), owning its scratch buffers and
frame counter; closed window is inert with the counter frozen,
reopening resumes the floor-mod stagger phase. Caller-supplied Low
Power / thermal flags resolve the c665 divisor; deform is an
injected seam called in input order only for stepped prims, after
scratch capacity is ensured. Guards: non-finite camera/centre/
extents/scale/flex skipped (NaN never slips into a step — the c665
Linux finding), duplicate localIds step at most once per frame,
vertex counts bounded before scratch sizing. No renderer caller
claimed yet; no protocol behaviour invented.

Verification: Swift brace/paren/bracket balance and a python
replica of the stagger/guard checks PASS. No Xcode on this VM —
UNVERIFIED-ON-APPLE.

Catch-up/next: renderer frame-loop call site (per-window consumer
owned by the Metal render instance), per-voice sound / PHASE
attach, Xcode compile.
