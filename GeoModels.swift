import Foundation
import CoreLocation

// MARK: - GeoCoordinate

/// A geographic coordinate with full location metadata, conforming to Sendable, Codable, and Equatable.
public struct GeoCoordinate: Sendable, Codable, Equatable {
    public let latitude: Double
    public let longitude: Double
    public let altitude: Double
    public let horizontalAccuracy: Double
    public let speedMps: Double
    public let courseDeg: Double
    public let timestamp: Date

    public init(
        latitude: Double,
        longitude: Double,
        altitude: Double = 0,
        horizontalAccuracy: Double = 5.0,
        speedMps: Double = 0,
        courseDeg: Double = 0,
        timestamp: Date = .now
    ) {
        self.latitude = latitude
        self.longitude = longitude
        self.altitude = altitude
        self.horizontalAccuracy = horizontalAccuracy
        self.speedMps = speedMps
        self.courseDeg = courseDeg
        self.timestamp = timestamp
    }

    // MARK: - Computed Properties

    /// Returns a CLLocationCoordinate2D for MapKit/CoreLocation interop.
    public var clLocationCoordinate2D: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    /// Returns a CLLocation with all metadata.
    public var clLocation: CLLocation {
        CLLocation(
            coordinate: clLocationCoordinate2D,
            altitude: altitude,
            horizontalAccuracy: horizontalAccuracy,
            verticalAccuracy: horizontalAccuracy,
            course: courseDeg >= 0 ? courseDeg : -1,
            speed: speedMps >= 0 ? speedMps : -1,
            timestamp: timestamp
        )
    }

    /// Formatted coordinate string for display (e.g., "37.7749° N, 122.4194° W").
    public var formattedCoordinates: String {
        let latDir = latitude >= 0 ? "N" : "S"
        let lngDir = longitude >= 0 ? "E" : "W"
        return String(format: "%.6f° %@, %.6f° %@", abs(latitude), latDir, abs(longitude), lngDir)
    }

    /// Validates that latitude is in [-90, 90] and longitude in [-180, 180].
    public var isValid: Bool {
        latitude >= -90 && latitude <= 90 && longitude >= -180 && longitude <= 180
    }

    // MARK: - Factory Methods

    /// Creates a coordinate from a CLLocation.
    public static func from(_ location: CLLocation) -> GeoCoordinate {
        GeoCoordinate(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            altitude: location.altitude,
            horizontalAccuracy: location.horizontalAccuracy,
            speedMps: max(0, location.speed),
            courseDeg: max(0, location.course),
            timestamp: location.timestamp
        )
    }

    /// Creates a coordinate with micro-jitter applied for realism.
    public func withJitter(radiusMeters: Double) -> GeoCoordinate {
        GeodesicMath.applyMicroJitter(to: self, radiusMeters: radiusMeters)
    }
}

// MARK: - SpeedPreset

/// Common speed presets with conversion between km/h and m/s.
public enum SpeedPreset: Sendable, Codable, CaseIterable, Equatable {
    case walk       // 5 km/h
    case jog        // 10 km/h
    case bike       // 22 km/h
    case cityDrive  // 50 km/h
    case highway    // 110 km/h
    case custom(Double) // km/h

    public var kmh: Double {
        switch self {
        case .walk:       return 5.0
        case .jog:        return 10.0
        case .bike:       return 22.0
        case .cityDrive:  return 50.0
        case .highway:    return 110.0
        case .custom(let v): return v
        }
    }

    public var mps: Double { kmh / 3.6 }

    public static func from(kmh: Double) -> SpeedPreset {
        let presets: [SpeedPreset] = [.walk, .jog, .bike, .cityDrive, .highway]
        if let match = presets.first(where: { abs($0.kmh - kmh) < 0.5 }) {
            return match
        }
        return .custom(kmh)
    }

    public var displayName: String {
        switch self {
        case .walk:       return "Walk (5 km/h)"
        case .jog:        return "Jog (10 km/h)"
        case .bike:       return "Bike (22 km/h)"
        case .cityDrive:  return "City Drive (50 km/h)"
        case .highway:    return "Highway (110 km/h)"
        case .custom(let v): return String(format: "Custom (%.0f km/h)", v)
        }
    }

    public var shortName: String {
        switch self {
        case .walk:       return "Walk"
        case .jog:        return "Jog"
        case .bike:       return "Bike"
        case .cityDrive:  return "Drive"
        case .highway:    return "Highway"
        case .custom:     return "Custom"
        }
    }
}

// MARK: - SimulationMode

/// Current simulation mode with associated data.
public enum SimulationMode: Sendable, Codable, Equatable {
    case idle
    case teleported(target: GeoCoordinate, label: String?)
    case joystick(bearingDeg: Double, speedKmh: Double)
    case route(name: String, totalDistanceMeters: Double, progressFraction: Double, isPaused: Bool)

    public var displayName: String {
        switch self {
        case .idle: return "Idle"
        case .teleported(_, let label): return label ?? "Teleported"
        case .joystick(let bearing, let speed): return String(format: "Joystick %.0f° @ %.0f km/h", bearing, speed)
        case .route(let name, _, let progress, let paused):
            return "\(name) \(Int(progress * 100))%\(paused ? " (Paused)" : "")"
        }
    }

    public var isActive: Bool {
        switch self {
        case .idle: return false
        default: return true
        }
    }
}

// MARK: - SavedPlace

/// A user-saved favorite location.
public struct SavedPlace: Sendable, Codable, Equatable, Identifiable {
    public let id: UUID
    public let name: String
    public let coordinate: GeoCoordinate
    public let createdAt: Date

    public init(id: UUID = UUID(), name: String, coordinate: GeoCoordinate, createdAt: Date = .now) {
        self.id = id
        self.name = name
        self.coordinate = coordinate
        self.createdAt = createdAt
    }
}

// MARK: - RouteWaypoint

/// A single waypoint in a route.
public struct RouteWaypoint: Sendable, Codable, Equatable, Identifiable {
    public let id: UUID
    public let coordinate: GeoCoordinate
    public let order: Int
    public let name: String?

    public init(id: UUID = UUID(), coordinate: GeoCoordinate, order: Int, name: String? = nil) {
        self.id = id
        self.coordinate = coordinate
        self.order = order
        self.name = name
    }
}

// MARK: - SavedRoute

/// A saved multi-stop route with playback options.
public struct SavedRoute: Sendable, Codable, Equatable, Identifiable {
    public let id: UUID
    public let name: String
    public let waypoints: [RouteWaypoint]
    public let snappedCoordinates: [GeoCoordinate] // Road-snapped polyline
    public let speedKmh: Double
    public let loop: Bool
    public let pingPong: Bool
    public let createdAt: Date
    public let totalDistanceMeters: Double

    public init(
        id: UUID = UUID(),
        name: String,
        waypoints: [RouteWaypoint],
        snappedCoordinates: [GeoCoordinate] = [],
        speedKmh: Double = 50.0,
        loop: Bool = false,
        pingPong: Bool = false,
        createdAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.waypoints = waypoints
        self.snappedCoordinates = snappedCoordinates
        self.speedKmh = speedKmh
        self.loop = loop
        self.pingPong = pingPong
        self.createdAt = createdAt
        self.totalDistanceMeters = GeodesicMath.polylineDistance(snappedCoordinates.isEmpty ? waypoints.map(\.coordinate) : snappedCoordinates)
    }
}

// MARK: - HistoryEntry

/// A history entry for past simulations.
public struct HistoryEntry: Sendable, Codable, Equatable, Identifiable {
    public let id: UUID
    public let mode: SimulationMode
    public let startCoordinate: GeoCoordinate
    public let endCoordinate: GeoCoordinate?
    public let distanceMeters: Double
    public let durationSeconds: TimeInterval
    public let startedAt: Date
    public let endedAt: Date?

    public init(
        id: UUID = UUID(),
        mode: SimulationMode,
        startCoordinate: GeoCoordinate,
        endCoordinate: GeoCoordinate? = nil,
        distanceMeters: Double = 0,
        durationSeconds: TimeInterval = 0,
        startedAt: Date = .now,
        endedAt: Date? = nil
    ) {
        self.id = id
        self.mode = mode
        self.startCoordinate = startCoordinate
        self.endCoordinate = endCoordinate
        self.distanceMeters = distanceMeters
        self.durationSeconds = durationSeconds
        self.startedAt = startedAt
        self.endedAt = endedAt
    }
}

// MARK: - AppSettings

/// User-configurable app settings.
public struct AppSettings: Sendable, Codable, Equatable {
    public var microJitterEnabled: Bool
    public var microJitterRadiusMeters: Double
    public var heartbeatIntervalMs: Int
    public var mapStyle: MapStyle
    public var apiPort: Int
    public var apiEnabled: Bool
    public var joystickLocked: Bool

    public init(
        microJitterEnabled: Bool = true,
        microJitterRadiusMeters: Double = 3.0,
        heartbeatIntervalMs: Int = 1000,
        mapStyle: MapStyle = .standard,
        apiPort: Int = 47291,
        apiEnabled: Bool = true,
        joystickLocked: Bool = false
    ) {
        self.microJitterEnabled = microJitterEnabled
        self.microJitterRadiusMeters = microJitterRadiusMeters
        self.heartbeatIntervalMs = heartbeatIntervalMs
        self.mapStyle = mapStyle
        self.apiPort = apiPort
        self.apiEnabled = apiEnabled
        self.joystickLocked = joystickLocked
    }
}

// MARK: - MapStyle

public enum MapStyle: String, Sendable, Codable, CaseIterable, Equatable {
    case standard = "standard"
    case hybrid = "hybrid"
    case imagery = "imagery"

    public var displayName: String {
        switch self {
        case .standard: return "Standard"
        case .hybrid: return "Hybrid"
        case .imagery: return "Satellite"
        }
    }
}

// MARK: - SimulationSnapshot

/// A complete snapshot of simulation state for API/UI.
public struct SimulationSnapshot: Sendable, Codable, Equatable {
    public let coordinate: GeoCoordinate?
    public let mode: SimulationMode
    public let isSimulating: Bool
    public let isPaused: Bool
    public let speedKmh: Double
    public let courseDeg: Double
    public let distanceTraveledMeters: Double
    public let routeProgress: Double
    public let iosVersionString: String
    public let timestamp: Date

    public init(
        coordinate: GeoCoordinate?,
        mode: SimulationMode,
        isSimulating: Bool,
        isPaused: Bool,
        speedKmh: Double,
        courseDeg: Double,
        distanceTraveledMeters: Double,
        routeProgress: Double,
        iosVersionString: String,
        timestamp: Date = .now
    ) {
        self.coordinate = coordinate
        self.mode = mode
        self.isSimulating = isSimulating
        self.isPaused = isPaused
        self.speedKmh = speedKmh
        self.courseDeg = courseDeg
        self.distanceTraveledMeters = distanceTraveledMeters
        self.routeProgress = routeProgress
        self.iosVersionString = iosVersionString
        self.timestamp = timestamp
    }
}