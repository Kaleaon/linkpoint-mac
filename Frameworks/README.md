# LinkpointBase.xcframework — where it comes from
#
# This directory is EMPTY on purpose: the linkpoint-base framework is
# a build artifact, not source, and it never gets committed.
#
# How to fill it (on a Mac with Xcode + the Kotlin toolchain):
#   1. Build linkpoint-base for macOS (Kaleaon/linkpoint-base):
#      the macosArm64 + macosX64 framework targets. See that repo's
#      README for the exact Gradle task; the framework must be built
#      from a base HEAD at or after 9942442 (mirror cycle 1) — and,
#      since mirror cycle 658, from a base carrying the current
#      12-parameter ViewerSession surface with
#      docs/linkpoint-base-shellscope-session-params.patch applied
#      to the base checkout first (ShellScope helpers for the
#      complexity dispatcher / network monitor / error recovery
#      manager; skip the patch once the helpers land upstream).
#   2. Drop the resulting `LinkpointBase.xcframework` here, so this
#      path exists: `Frameworks/LinkpointBase.xcframework`.
#   3. Open Linkpoint.xcodeproj in Xcode. The first build's job is to
#      confirm the generated module name and the exported Obj-C
#      selectors against `LinkpointBase.framework/Headers/*-Swift.h`
#      — see the FIRST XCODE BUILD banner in
#      Linkpoint/LinkpointBaseLoginService.swift, and correct the
#      spellings in that ONE file.
#
# Until the framework is here, the project does not build — by design.
# The shell has no fallback login path: shared behaviour travels via
# linkpoint-base, always.
