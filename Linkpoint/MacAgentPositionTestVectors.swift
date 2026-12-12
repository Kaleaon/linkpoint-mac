import Foundation

// Mirror cycle 465 (macOS) pinned vectors: Android PR #119
// feature c3e6f7b5 — SessionRobustnessTest fixtures
// (AgentMovementComplete x=10, TeleportLocal 100/90/40,
// followOwnAvatar 200/55/33, walk 120/80/25, sub-0.01 m
// jitter 120.004/80.004/25.004, step 121.5/80/25, zero
// region emissions while walking, teardown nil). Socket
// cases themselves excluded; values transcribed. First
// Xcode run must execute pinnedVectors465();
// UNVERIFIED-ON-APPLE.

public enum MacAgentPositionTestVectors465 {
    public static func pinnedVectors465() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacAgentPositionPolicy465
        func v(_ x: Float, _ y: Float, _ z: Float)
            -> MacVec3_465 { MacVec3_465(x: x, y: y, z: z) }

        check("cadence", P.followCadenceMs == 100)
        check("threshold", P.thresholdMeters == 0.01)
        check("defaults", P.defaultPosition == v(128, 128, 30)
            && P.zOrDefault(nil) == 30
            && P.zOrDefault(nil, fallback: P.defaultZ25) == 25
            && P.positionOrDefault(nil) == v(128, 128, 30)
            && P.positionOrDefault(v(1, 2, 3)) == v(1, 2, 3))

        // Readers: all position readers on the channel,
        // breadcrumb on metadata only.
        let positionReaders: [MacAgentPositionReader465] = [
            .minimapAutopilot, .worldMap, .radarPeople, .mcp,
            .sound, .areaSearch, .info, .chat, .renderer]
        check("readers", positionReaders.allSatisfy(
            P.readerUsesPositionChannel)
            && !P.readerUsesPositionChannel(.regionBreadcrumb))

        // Breadcrumb: distinct non-blank (handle, name).
        let meta = MacRegionMetadata465(
            name: "Testville", access: 13, handle: 42,
            waterHeight: 20, hasTerrain: true)
        check("breadcrumb",
            P.breadcrumbEntry(meta)?.handle == 42
            && P.breadcrumbEntry(meta)?.name == "Testville"
            && P.breadcrumbEntry(nil) == nil
            && P.breadcrumbEntry(MacRegionMetadata465(
                name: "  ", access: nil, handle: 42,
                waterHeight: nil, hasTerrain: false)) == nil
            && P.breadcrumbEntry(MacRegionMetadata465(
                name: nil, access: nil, handle: 42,
                waterHeight: nil, hasTerrain: false)) == nil)

        // Map fraction/label (MapScreen).
        check("mapFractionNil",
            P.mapSelfFraction(nil).x == 0.5
            && P.mapSelfFraction(nil).y == 0.5)
        check("mapFraction",
            P.mapSelfFraction(v(128, 64, 30)).x == 0.5
            && P.mapSelfFraction(v(128, 64, 30)).y == 0.25
            && P.mapSelfFraction(v(300, -5, 30)).x == 1
            && P.mapSelfFraction(v(300, -5, 30)).y == 0)
        check("mapText", P.mapPositionText(nil) == ""
            && P.mapPositionText(v(100.9, 90.5, 40.1))
                == " (100, 90, 40)")

        // Channel lifecycle + sources (Android fixtures).
        let ch = MacAgentPositionChannel465()
        check("initialNil", ch.position == nil
            && ch.regionMetadata == nil)
        ch.applyRegionMetadata(meta)
        check("metadataOnce", ch.regionEmissions == 1)
        ch.applyRegionMetadata(meta)
        check("metadataDedup", ch.regionEmissions == 1)

        // AgentMovementComplete fixture: x = 10.
        check("amc", ch.apply(
            source: .agentMovementComplete,
            components: [10, 20, 30])
            && ch.position == v(10, 20, 30))
        // TeleportLocal fixture: 100/90/40, metadata kept.
        check("teleportLocal", ch.apply(
            source: .teleportLocal, components: [100, 90, 40])
            && ch.position == v(100, 90, 40)
            && ch.regionMetadata?.name == "Testville"
            && ch.regionEmissions == 1)
        // enterSimulator initial position.
        check("enterSimulator", ch.apply(
            source: .enterSimulator, components: [128, 128, 26])
            && ch.position == v(128, 128, 26))
        // Short arrays ignored on every source.
        check("shortIgnored", !ch.apply(
            source: .agentMovementComplete, components: [1, 2])
            && !ch.apply(source: .teleportLocal,
                         components: [])
            && ch.position == v(128, 128, 26))
        // followOwnAvatar fixture: 200/55/33.
        check("follow", ch.apply(
            source: .followOwnAvatar, position: v(200, 55, 33))
            && ch.position == v(200, 55, 33))
        // Seated / parented guard.
        check("seatedGuard", !ch.apply(
            source: .followOwnAvatar, position: v(201, 55, 33),
            isSeated: true)
            && !ch.apply(source: .followOwnAvatar,
                         position: v(201, 55, 33),
                         isParented: true)
            && ch.position == v(200, 55, 33))

        // Walking: position emits, metadata never does
        // (Android walkingUpdatesAgentPositionWithout-
        // EmittingRegionMetadata).
        let walk = MacAgentPositionChannel465()
        walk.applyRegionMetadata(meta)
        walk.apply(source: .agentMovementComplete,
                   components: [10, 80, 25])
        let regionBefore = walk.regionEmissions
        check("walkStep1", walk.apply(
            source: .followOwnAvatar, position: v(120, 80, 25))
            && walk.position == v(120, 80, 25))
        let posBefore = walk.positionEmissions
        check("walkJitter", !walk.apply(
            source: .followOwnAvatar,
            position: v(120.004, 80.004, 25.004))
            && walk.positionEmissions == posBefore
            && walk.position == v(120, 80, 25))
        // One axis at/above threshold is enough to emit.
        check("walkOneAxis", walk.apply(
            source: .followOwnAvatar,
            position: v(120.02, 80, 25)))
        check("walkStep2", walk.apply(
            source: .followOwnAvatar, position: v(121.5, 80, 25))
            && walk.position == v(121.5, 80, 25))
        check("walkNoMetadata",
            walk.regionEmissions == regionBefore)

        // Connect/teardown nil reset.
        walk.resetForTeardown()
        check("teardownNil", walk.position == nil)
        walk.apply(source: .enterSimulator,
                   components: [128, 128, 26])
        walk.resetForConnect()
        check("connectNil", walk.position == nil)
        // Reset when already nil emits nothing.
        let posCount = walk.positionEmissions
        walk.resetForTeardown()
        check("resetDedup", walk.positionEmissions == posCount)

        return failures
    }
}
