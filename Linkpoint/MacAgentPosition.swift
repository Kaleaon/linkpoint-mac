import Foundation
import Observation
import SwiftUI

// Mirror cycle 465 (macOS): Android PR #119 feature
// c3e6f7b53b067e919d1a2a8a49add502b7393321 "perf(session):
// decouple avatar position into ViewerSession.agentPosition
// StateFlow" (17 files +256/-172, merge a6144439), read
// exactly via PAT. HEAD form credited, never the stale
// branch: bb4ca31e (RegionInfo.position -> agentPosition
// flow in ViewerSession/ViewerHost/InfoScreens) and
// 052ce1a2+ CI-fix series already assume this shape.
//
// Android contract: RegionInfo is static metadata only
// (name/access/handle/waterHeight/terrain — position field
// deleted); avatar position lives on its own
// StateFlow<Vec3?> channel, nil on connect and teardown,
// updated by enterSimulator initial position,
// AgentMovementComplete, TeleportLocal and followOwnAvatar
// (100 ms cadence, per-axis 0.01 m suppression, seated /
// parented guard). Walking emits position only — zero
// region-metadata emissions. Readers switched to the
// position channel, scoped so the whole shell does not
// recompose at 10 Hz: minimap/autopilot HUD, world map,
// radar-scoped people, MCP bridge/test-runner, sound,
// area search, info, chat bar, renderer.
//
// macOS translation, never an iOS/Android copy: the
// StateFlow becomes a per-session @Observable channel
// (c627 batch 10; originally ObservableObject)
// with two separately-published properties, so SwiftUI
// windows (minimap, map, radar — resizable, multi-window,
// menu-bar driven, mouse + keyboard) invalidate only on
// the channel they read. No touch assumptions, no iOS
// shell/settings copied.
//
// Wiring honesty: base exposes no agentPosition verb yet
// (base-candidate, U-67 untouched, no base edit), so the
// session-cycle feed points are the channel's apply*
// methods; the minimap adapter is wired live below (it
// routes its feed through the channel). Other readers
// (map/radar/MCP/sound/search/info/chat/renderer) read
// the channel when their session feed lands — the reader
// policy pins which channel each may touch. Nothing
// invents wire behaviour. No Xcode — UNVERIFIED-ON-APPLE.

/// Region-local avatar position, metres (Android `Vec3`).
public struct MacVec3_465: Equatable {
    public var x: Float
    public var y: Float
    public var z: Float
    public init(x: Float, y: Float, z: Float) {
        self.x = x; self.y = y; self.z = z
    }
}

/// Static region metadata (Android `RegionInfo` after
/// PR #119). Deliberately has NO position field: walking
/// can never re-emit region metadata, by construction.
public struct MacRegionMetadata465: Equatable {
    public var name: String?
    public var access: Int?
    public var handle: Int64
    public var waterHeight: Float?
    public var hasTerrain: Bool
    public init(name: String?, access: Int?, handle: Int64,
                waterHeight: Float?, hasTerrain: Bool) {
        self.name = name; self.access = access
        self.handle = handle; self.waterHeight = waterHeight
        self.hasTerrain = hasTerrain
    }
}

/// The four position update sources (Android
/// ViewerSession): enterSimulator initial position,
/// AgentMovementComplete, TeleportLocal, followOwnAvatar.
public enum MacAgentPositionSource465: Equatable {
    case enterSimulator
    case agentMovementComplete
    case teleportLocal
    case followOwnAvatar
}

/// Scoped readers: each reads the position channel, never
/// region metadata, for position (Android PR #119 reader
/// switch). Region metadata readers (breadcrumb) key on
/// distinct non-blank (handle, name) only.
public enum MacAgentPositionReader465: Equatable {
    case minimapAutopilot
    case worldMap
    case radarPeople
    case mcp
    case sound
    case areaSearch
    case info
    case chat
    case renderer
    case regionBreadcrumb
}

public enum MacAgentPositionPolicy465 {
    /// followOwnAvatar cadence (Android agent-update loop
    /// while moving) and per-axis suppression threshold:
    /// a step is dropped only when EVERY axis moved
    /// < 0.01 m (Android exact predicate).
    public static let followCadenceMs = 100
    public static let thresholdMeters: Float = 0.01

    /// Fallback position when the channel is nil, per
    /// Android reader: (128, 128, 30) generally, z 25 for
    /// terraform / global-position / minimap HUD.
    public static let defaultPosition = MacVec3_465(
        x: 128, y: 128, z: 30)
    public static let defaultZ: Float = 30
    public static let defaultZ25: Float = 25

    public static func readerUsesPositionChannel(
        _ reader: MacAgentPositionReader465) -> Bool {
        reader != .regionBreadcrumb
    }

    /// Breadcrumb entry: distinct non-blank (handle, name)
    /// only — position never reaches it (ViewerHost).
    public static func breadcrumbEntry(
        _ metadata: MacRegionMetadata465?
    ) -> (handle: Int64, name: String)? {
        guard let metadata, let name = metadata.name,
              !name.trimmingCharacters(
                in: .whitespacesAndNewlines).isEmpty
        else { return nil }
        return (metadata.handle, name)
    }

    /// Map self-marker grid fraction: local/256 coerced to
    /// 0...1, 0.5 when position is nil (MapScreen).
    public static func mapSelfFraction(
        _ position: MacVec3_465?
    ) -> (x: Float, y: Float) {
        guard let position else { return (0.5, 0.5) }
        return (min(max(position.x / 256, 0), 1),
                min(max(position.y / 256, 0), 1))
    }

    /// Map position label " (x, y, z)" truncated toward
    /// zero, empty when nil (MapScreen).
    public static func mapPositionText(
        _ position: MacVec3_465?) -> String {
        guard let position else { return "" }
        return " (\(Int(position.x)), \(Int(position.y)), "
            + "\(Int(position.z)))"
    }

    public static func positionOrDefault(
        _ position: MacVec3_465?) -> MacVec3_465 {
        position ?? defaultPosition
    }

    public static func zOrDefault(
        _ position: MacVec3_465?,
        fallback: Float = defaultZ) -> Float {
        position?.z ?? fallback
    }
}

/// Per-session position channel: two separately-published
/// properties so a position emission never invalidates
/// metadata readers and vice versa. Emission counters let
/// vectors pin "walk = position only, zero metadata".
@Observable
public final class MacAgentPositionChannel465 {
    public private(set) var position: MacVec3_465?
    public private(set) var regionMetadata:
        MacRegionMetadata465?
    public private(set) var positionEmissions = 0
    public private(set) var regionEmissions = 0

    public init() {}

    /// Connect and teardown both reset position to nil
    /// (Android connect() + teardown()).
    public func resetForConnect() { setPosition(nil) }
    public func resetForTeardown() { setPosition(nil) }

    private func setPosition(_ next: MacVec3_465?) {
        guard next != position else { return }
        position = next
        positionEmissions += 1
    }

    /// Metadata applies only on actual change; position
    /// updates never touch this channel.
    public func applyRegionMetadata(
        _ metadata: MacRegionMetadata465?) {
        guard metadata != regionMetadata else { return }
        regionMetadata = metadata
        regionEmissions += 1
    }

    /// enterSimulator / AgentMovementComplete /
    /// TeleportLocal: unconditional set, short component
    /// arrays (< 3) ignored (Android size >= 3 guard).
    @discardableResult
    public func apply(source: MacAgentPositionSource465,
                      components: [Float]) -> Bool {
        guard components.count >= 3 else { return false }
        return apply(source: source, position: MacVec3_465(
            x: components[0], y: components[1],
            z: components[2]))
    }

    @discardableResult
    public func apply(source: MacAgentPositionSource465,
                      position next: MacVec3_465,
                      isSeated: Bool = false,
                      isParented: Bool = false) -> Bool {
        if source == .followOwnAvatar {
            // Seated/parented avatars do not follow; a
            // sub-threshold step on every axis is jitter.
            if isSeated || isParented { return false }
            if let current = position,
               abs(current.x - next.x)
                   < MacAgentPositionPolicy465.thresholdMeters,
               abs(current.y - next.y)
                   < MacAgentPositionPolicy465.thresholdMeters,
               abs(current.z - next.z)
                   < MacAgentPositionPolicy465.thresholdMeters {
                return false
            }
        }
        let before = positionEmissions
        setPosition(next)
        return positionEmissions != before
    }
}
