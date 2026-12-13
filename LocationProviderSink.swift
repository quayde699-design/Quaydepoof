import Foundation
import CoreLocation
import Observation

/// Protocol for receiving simulated location updates.
/// Conform to this to create custom location sinks (e.g., for debugging, external hardware, VPN integration).
///
/// ## Implementing a Custom Sink
/// ```swift
/// final class MyCustomSink: LocationProviderSink {
///     let sinkName = "MyCustomSink"
///
///     func pushLocation(_ coordinate: GeoCoordinate) async {
///         // Send to hardware, write to file, forward via network, etc.
///         print("[\\(sinkName)] Received: \\(coordinate.formattedCoordinates)")
///     }
///
///     func clearSimulatedLocation() async {
///         // Clean up any active simulation state
///     }
/// }
///
/// // Then inject it:
/// // SimulationEngine.shared.setLocationSink(MyCustomSink())
/// ```
public protocol LocationProviderSink: Sendable {
    /// Called with each simulated location update.
    /// - Parameter coordinate: The new simulated coordinate with full metadata.
    func pushLocation(_ coordinate: GeoCoordinate) async

    /// Called when simulation stops and real GPS should be restored.
    func clearSimulatedLocation() async

    /// Human-readable name for debugging/logging.
    var sinkName: String { get }
}

/// Default in-app simulation sink that broadcasts location updates to the UI and API.
///
/// This sink:
/// - Stores the latest coordinate for UI binding
/// - Tracks update count for debugging
/// - Exposes `isActive` for UI state
/// - Is fully `@Observable` for SwiftUI integration
@Observable
@MainActor
public final class InAppSimulationSink: LocationProviderSink {
    public let sinkName = "InAppSimulationSink"

    /// The most recently pushed coordinate, or nil if no simulation is active.
    public private(set) var latestCoordinate: GeoCoordinate?

    /// Whether a simulation is currently active and pushing locations.
    public private(set) var isActive: Bool = false

    /// Total number of location updates pushed since activation.
    public private(set) var updateCount: Int = 0

    /// Timestamp of the last update.
    public private(set) var lastUpdateTime: Date?

    public init() {}

    public func pushLocation(_ coordinate: GeoCoordinate) async {
        await MainActor.run {
            self.latestCoordinate = coordinate
            self.isActive = true
            self.updateCount += 1
            self.lastUpdateTime = Date()
        }
    }

    public func clearSimulatedLocation() async {
        await MainActor.run {
            self.latestCoordinate = nil
            self.isActive = false
            self.updateCount = 0
            self.lastUpdateTime = nil
        }
    }

    /// Creates a simulation snapshot for API responses.
    public var snapshot: SimulationSnapshot {
        SimulationSnapshot(
            coordinate: latestCoordinate,
            mode: .idle, // Filled in by SimulationEngine
            isSimulating: isActive,
            isPaused: false,
            speedKmh: latestCoordinate?.speedMps ?? 0 * 3.6,
            courseDeg: latestCoordinate?.courseDeg ?? 0,
            distanceTraveledMeters: 0, // Filled in by SimulationEngine
            routeProgress: 0,
            iosVersionString: UIDevice.current.systemVersion
        )
    }
}

// MARK: - Debug Sink (for development)

#if DEBUG
/// A debug sink that logs all location updates to console.
@Observable
@MainActor
public final class DebugLocationSink: LocationProviderSink {
    public let sinkName = "DebugLocationSink"
    public private(set) var log: [String] = []

    public init() {}

    public func pushLocation(_ coordinate: GeoCoordinate) async {
        await MainActor.run {
            let entry = "[\(Date().formatted(.iso8601))] \(coordinate.formattedCoordinates) | \(String(format: "%.1f km/h", coordinate.speedMps * 3.6)) | \(String(format: "%.0f°", coordinate.courseDeg))"
            self.log.append(entry)
            if self.log.count > 100 { self.log.removeFirst() }
            print("🔵 \(entry)")
        }
    }

    public func clearSimulatedLocation() async {
        await MainActor.run {
            self.log.append("[\(Date().formatted(.iso8601))] Simulation cleared")
            print("🔴 Simulation cleared")
        }
    }
}
#endif