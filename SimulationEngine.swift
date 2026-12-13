import Foundation
import CoreLocation
import Observation
import Combine

/// Main simulation engine managing all location simulation modes.
///
/// Handles:
/// - Teleport: Instant location jump with heartbeat
/// - Joystick: Continuous movement along a bearing
/// - Route: Multi-stop route playback with loop/ping-pong
/// - History logging
/// - Real GPS restoration
@Observable
@MainActor
public final class SimulationEngine {
    // MARK: - Published State

    /// Current simulated coordinate (nil when idle).
    public private(set) var currentCoordinate: GeoCoordinate?

    /// Current simulation mode.
    public private(set) var mode: SimulationMode = .idle

    /// Whether any simulation is actively running.
    public var isSimulating: Bool { mode.isActive }

    /// Whether route playback is paused.
    public private(set) var isPaused: Bool = false

    /// Current speed in km/h.
    public private(set) var speedKmh: Double = 0

    /// Current course/bearing in degrees.
    public private(set) var courseDeg: Double = 0

    /// Total distance traveled during current session (meters).
    public private(set) var distanceTraveledMeters: Double = 0

    /// Route progress fraction (0.0 to 1.0).
    public private(set) var routeProgress: Double = 0

    /// Active route waypoints.
    public private(set) var activeWaypoints: [RouteWaypoint] = []

    /// Road-snapped polyline for current route.
    public private(set) var snappedPolyline: [GeoCoordinate] = []

    /// Last error message (cleared on new operation).
    public private(set) var errorMessage: String?

    /// Current iOS version string.
    public let iosVersionString = UIDevice.current.systemVersion

    /// iOS 27.2+ compatibility badge.
    public var iosCompatibilityBadge: String {
        let version = UIDevice.current.systemVersion
        let majorVersion = Int(version.split(separator: ".").first ?? "0") ?? 0
        if majorVersion >= 27 {
            return "iOS 18.0+ / iOS 27.2+ Ready"
        } else if majorVersion >= 18 {
            return "iOS 18.0+ Ready"
        } else {
            return "iOS \(version) - Minimum 18.0 Required"
        }
    }

    // MARK: - Dependencies

    private let sink: LocationProviderSink
    private let storage: StorageManager

    // MARK: - Timers

    private var heartbeatTimer: Timer?
    private var movementTimer: Timer?
    private var routeTimer: Timer?

    // MARK: - Route State

    private var routeStartTime: Date?
    private var routeDirection: Int = 1 // 1 = forward, -1 = reverse
    private var routeSegmentIndex: Int = 0

    // MARK: - Initialization

    public init(sink: LocationProviderSink, storage: StorageManager) {
        self.sink = sink
        self.storage = storage
    }

    // MARK: - Public API

    /// Teleports to a coordinate instantly with optional jitter and heartbeat.
    /// - Parameters:
    ///   - coordinate: Target coordinate
    ///   - label: Optional label for display
    ///   - jitterOverride: Override micro-jitter setting (nil = use settings)
    public func teleport(to coordinate: GeoCoordinate, label: String? = nil, jitterOverride: Bool? = nil) {
        stopAllTimers()
        clearError()

        let jitterEnabled = jitterOverride ?? storage.settings.microJitterEnabled
        let finalCoordinate = jitterEnabled
            ? coordinate.withJitter(radiusMeters: storage.settings.microJitterRadiusMeters)
            : coordinate

        currentCoordinate = finalCoordinate
        mode = .teleported(target: finalCoordinate, label: label)
        speedKmh = 0
        courseDeg = 0
        distanceTraveledMeters = 0
        routeProgress = 0
        activeWaypoints = []
        snappedPolyline = []

        // Log to history
        let historyEntry = HistoryEntry(
            mode: mode,
            startCoordinate: finalCoordinate,
            startedAt: Date()
        )
        storage.addHistoryEntry(historyEntry)

        // Start heartbeat timer
        startHeartbeat(for: finalCoordinate)

        // Push initial location
        Task { await sink.pushLocation(finalCoordinate) }
    }

    /// Sets continuous joystick movement.
    /// - Parameters:
    ///   - bearingDeg: Movement bearing in degrees (0 = North)
    ///   - speedKmh: Speed in km/h
    public func setJoystick(bearingDeg: Double, speedKmh: Double) {
        stopAllTimers()
        clearError()

        guard speedKmh > 0 else {
            clearJoystick()
            return
        }

        let bearing = (bearingDeg + 360).truncatingRemainder(dividingBy: 360)

        if currentCoordinate == nil {
            // Default to a coordinate if none exists (e.g., Apple Park)
            currentCoordinate = GeoCoordinate(latitude: 37.3349, longitude: -122.0090)
        }

        mode = .joystick(bearingDeg: bearing, speedKmh: speedKmh)
        self.speedKmh = speedKmh
        self.courseDeg = bearing
        isPaused = false

        startMovementTimer()
    }

    /// Clears joystick mode and stops movement.
    public func clearJoystick() {
        stopAllTimers()
        mode = .idle
        speedKmh = 0
        courseDeg = 0
    }

    /// Performs a single nudge movement.
    /// - Parameters:
    ///   - bearingDeg: Movement bearing
    ///   - meters: Distance to move
    ///   - speedKmh: Speed for the movement
    public func nudgeOnce(bearingDeg: Double, meters: Double, speedKmh: Double) {
        clearError()

        guard let current = currentCoordinate else {
            errorMessage = "No current location. Teleport first."
            return
        }

        let bearing = (bearingDeg + 360).truncatingRemainder(dividingBy: 360)
        let newCoord = GeodesicMath.destinationPoint(from: current, bearingDeg: bearing, distanceMeters: meters)

        currentCoordinate = newCoord
        courseDeg = bearing
        distanceTraveledMeters += meters

        // Log nudge as history
        let historyEntry = HistoryEntry(
            mode: .joystick(bearingDeg: bearing, speedKmh: speedKmh),
            startCoordinate: current,
            endCoordinate: newCoord,
            distanceMeters: meters,
            durationSeconds: meters / (speedKmh / 3.6),
            startedAt: Date()
        )
        storage.addHistoryEntry(historyEntry)

        Task { await sink.pushLocation(newCoord) }
    }

    /// Starts route playback.
    /// - Parameters:
    ///   - name: Route name
    ///   - waypoints: Route waypoints
    ///   - snappedCoordinates: Pre-calculated road-snapped polyline (or empty for direct)
    ///   - speedKmh: Playback speed
    ///   - loop: Whether to loop the route
    ///   - pingPong: Whether to reverse at endpoints
    public func startRoute(
        name: String,
        waypoints: [RouteWaypoint],
        snappedCoordinates: [GeoCoordinate],
        speedKmh: Double,
        loop: Bool = false,
        pingPong: Bool = false
    ) {
        stopAllTimers()
        clearError()

        guard waypoints.count >= 2 else {
            errorMessage = "Route requires at least 2 waypoints"
            return
        }

        let polyline = snappedCoordinates.isEmpty ? waypoints.map(\.coordinate) : snappedCoordinates
        let totalDistance = GeodesicMath.polylineDistance(polyline)

        activeWaypoints = waypoints
        snappedPolyline = polyline
        self.speedKmh = speedKmh
        routeDirection = 1
        routeSegmentIndex = 0
        routeStartTime = Date()
        routeProgress = 0

        if let first = polyline.first {
            currentCoordinate = first
            courseDeg = polyline.count > 1
                ? GeodesicMath.initialBearing(from: first, to: polyline[1])
                : 0
        }

        mode = .route(
            name: name,
            totalDistanceMeters: totalDistance,
            progressFraction: 0,
            isPaused: false
        )
        isPaused = false

        startRouteTimer()
    }

    /// Updates the route playback speed.
    public func updateRouteSpeed(kmh: Double) {
        speedKmh = kmh
    }

    /// Pauses route playback.
    public func pause() {
        guard case .route = mode, !isPaused else { return }
        isPaused = true
        stopRouteTimer()

        if case .route(let name, let distance, let progress, _) = mode {
            mode = .route(name: name, totalDistanceMeters: distance, progressFraction: progress, isPaused: true)
        }
    }

    /// Resumes route playback.
    public func resume() {
        guard case .route = mode, isPaused else { return }
        isPaused = false
        routeStartTime = Date() // Reset start time for accurate progress

        if case .route(let name, let distance, let progress, _) = mode {
            mode = .route(name: name, totalDistanceMeters: distance, progressFraction: progress, isPaused: false)
        }

        startRouteTimer()
    }

    /// Stops all simulation and restores real GPS.
    public func stopAndRestoreRealGPS() {
        stopAllTimers()

        let wasSimulating = isSimulating
        let finalCoordinate = currentCoordinate

        mode = .idle
        isPaused = false
        speedKmh = 0
        courseDeg = 0
        distanceTraveledMeters = 0
        routeProgress = 0
        activeWaypoints = []
        snappedPolyline = []
        currentCoordinate = nil

        Task { await sink.clearSimulatedLocation() }

        // Complete history entry if we were simulating
        if wasSimulating, let coord = finalCoordinate {
            storage.completeLastHistoryEntry(endCoordinate: coord)
        }
    }

    // MARK: - Private Timer Management

    private func startHeartbeat(for coordinate: GeoCoordinate) {
        let interval = storage.settings.heartbeatIntervalMs
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: interval / 1000.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                var updated = coordinate
                updated = GeoCoordinate(
                    latitude: coordinate.latitude,
                    longitude: coordinate.longitude,
                    altitude: coordinate.altitude,
                    horizontalAccuracy: coordinate.horizontalAccuracy,
                    speedMps: coordinate.speedMps,
                    courseDeg: coordinate.courseDeg,
                    timestamp: Date()
                )
                if self.storage.settings.microJitterEnabled {
                    updated = updated.withJitter(radiusMeters: self.storage.settings.microJitterRadiusMeters)
                }
                self.currentCoordinate = updated
                await self.sink.pushLocation(updated)
            }
        }
    }

    private func startMovementTimer() {
        // Update at 10Hz for smooth movement
        movementTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let current = self.currentCoordinate else { return }

                let dt = 0.1 // seconds
                let speedMps = self.speedKmh / 3.6
                let distance = speedMps * dt

                let newCoord = GeodesicMath.destinationPoint(
                    from: current,
                    bearingDeg: self.courseDeg,
                    distanceMeters: distance
                )

                // Apply jitter if enabled
                var finalCoord = newCoord
                if self.storage.settings.microJitterEnabled {
                    finalCoord = finalCoord.withJitter(radiusMeters: self.storage.settings.microJitterRadiusMeters)
                }

                self.currentCoordinate = finalCoord
                self.distanceTraveledMeters += distance
                await self.sink.pushLocation(finalCoord)
            }
        }
    }

    private func startRouteTimer() {
        // Update at 10Hz for smooth route following
        routeTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.isPaused, !self.snappedPolyline.isEmpty else { return }
                self.advanceRoute()
            }
        }
    }

    private func advanceRoute() {
        guard let current = currentCoordinate else { return }

        let speedMps = speedKmh / 3.6
        let dt = 0.1
        let stepDistance = speedMps * dt

        // Calculate total route distance
        let totalDistance = GeodesicMath.polylineDistance(snappedPolyline)
        let progressDistance = routeProgress * totalDistance
        let newProgressDistance = progressDistance + stepDistance * Double(routeDirection)

        // Handle loop/ping-pong
        if newProgressDistance >= totalDistance {
            if mode.loop {
                routeProgress = 0
                routeDirection = 1
                routeSegmentIndex = 0
            } else if mode.pingPong && routeDirection > 0 {
                routeDirection = -1
                routeProgress = 1.0
            } else {
                // End of route
                pause()
                return
            }
        } else if newProgressDistance <= 0 {
            if mode.pingPong && routeDirection < 0 {
                routeDirection = 1
                routeProgress = 0
            } else if mode.loop {
                routeProgress = 1.0
                routeDirection = -1
            } else {
                pause()
                return
            }
        } else {
            routeProgress = newProgressDistance / totalDistance
        }

        // Interpolate position
        let result = GeodesicMath.interpolatedPosition(along: snappedPolyline, progressFraction: routeProgress)
        var newCoord = result.coordinate

        // Apply jitter if enabled
        if storage.settings.microJitterEnabled {
            newCoord = newCoord.withJitter(radiusMeters: storage.settings.microJitterRadiusMeters)
        }

        currentCoordinate = newCoord
        courseDeg = result.courseDeg
        distanceTraveledMeters += stepDistance

        // Update mode with new progress
        if case .route(let name, let distance, _, let paused) = mode {
            mode = .route(name: name, totalDistanceMeters: distance, progressFraction: routeProgress, isPaused: paused)
        }

        Task { await sink.pushLocation(newCoord) }
    }

    private func stopAllTimers() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
        movementTimer?.invalidate()
        movementTimer = nil
        routeTimer?.invalidate()
        routeTimer = nil
    }

    private func stopRouteTimer() {
        routeTimer?.invalidate()
        routeTimer = nil
    }

    private func clearError() {
        errorMessage = nil
    }

    // MARK: - Computed Properties for UI

    /// Current mode for display.
    public var modeDisplayName: String {
        mode.displayName
    }

    /// Formatted current coordinate string.
    public var coordinateDisplayString: String {
        currentCoordinate?.formattedCoordinates ?? "—"
    }

    /// Formatted speed string.
    public var speedDisplayString: String {
        String(format: "%.1f km/h", speedKmh)
    }

    /// Whether we can show route controls.
    public var canShowRouteControls: Bool {
        if case .route = mode { return true }
        return false
    }
}