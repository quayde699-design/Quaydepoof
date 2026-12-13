import Foundation
import CoreLocation

/// Pure Sendable geodesic math utilities for coordinate calculations.
/// All methods are stateless and thread-safe.
public enum GeodesicMath {
    /// Earth's mean radius in meters (WGS84).
    public static let earthRadiusMeters: Double = 6_371_000.0

    // MARK: - Distance & Bearing

    /// Calculates the haversine distance between two coordinates in meters.
    /// - Parameters:
    ///   - from: Starting coordinate
    ///   - to: Ending coordinate
    /// - Returns: Distance in meters
    public static func haversineDistance(from: GeoCoordinate, to: GeoCoordinate) -> Double {
        let lat1 = from.latitude * .pi / 180
        let lat2 = to.latitude * .pi / 180
        let deltaLat = (to.latitude - from.latitude) * .pi / 180
        let deltaLng = (to.longitude - from.longitude) * .pi / 180

        let a = sin(deltaLat / 2) * sin(deltaLat / 2) +
                cos(lat1) * cos(lat2) *
                sin(deltaLng / 2) * sin(deltaLng / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))
        return earthRadiusMeters * c
    }

    /// Calculates the initial bearing from one coordinate to another in degrees [0, 360).
    /// - Parameters:
    ///   - from: Starting coordinate
    ///   - to: Ending coordinate
    /// - Returns: Bearing in degrees (0 = North, 90 = East)
    public static func initialBearing(from: GeoCoordinate, to: GeoCoordinate) -> Double {
        let lat1 = from.latitude * .pi / 180
        let lat2 = to.latitude * .pi / 180
        let deltaLng = (to.longitude - from.longitude) * .pi / 180

        let y = sin(deltaLng) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(deltaLng)
        let bearing = atan2(y, x) * 180 / .pi
        return (bearing + 360).truncatingRemainder(dividingBy: 360)
    }

    // MARK: - Destination Point

    /// Calculates the destination point given a starting point, bearing, and distance.
    /// Uses the spherical law of cosines.
    /// - Parameters:
    ///   - from: Starting coordinate
    ///   - bearingDeg: Bearing in degrees (0 = North)
    ///   - distanceMeters: Distance to travel in meters
    /// - Returns: Destination coordinate with updated timestamp
    public static func destinationPoint(from: GeoCoordinate, bearingDeg: Double, distanceMeters: Double) -> GeoCoordinate {
        let lat1 = from.latitude * .pi / 180
        let lng1 = from.longitude * .pi / 180
        let bearing = bearingDeg * .pi / 180
        let angularDistance = distanceMeters / earthRadiusMeters

        let lat2 = asin(sin(lat1) * cos(angularDistance) +
                       cos(lat1) * sin(angularDistance) * cos(bearing))
        let lng2 = lng1 + atan2(sin(bearing) * sin(angularDistance) * cos(lat1),
                                cos(angularDistance) - sin(lat1) * sin(lat2))

        let newLat = lat2 * 180 / .pi
        let newLng = lng2 * 180 / .pi

        // Calculate new course (same as bearing for great circle)
        let newCourse = (bearingDeg + 360).truncatingRemainder(dividingBy: 360)

        return GeoCoordinate(
            latitude: newLat,
            longitude: newLng,
            altitude: from.altitude,
            horizontalAccuracy: from.horizontalAccuracy,
            speedMps: from.speedMps,
            courseDeg: newCourse,
            timestamp: Date()
        )
    }

    // MARK: - Polyline Utilities

    /// Samples a polyline at regular intervals.
    /// - Parameters:
    ///   - points: Array of coordinates defining the polyline
    ///   - stepMeters: Sampling interval in meters
    /// - Returns: Sampled coordinates along the polyline
    public static func samplePolyline(points: [GeoCoordinate], stepMeters: Double = 10.0) -> [GeoCoordinate] {
        guard points.count >= 2, stepMeters > 0 else { return points }

        var result: [GeoCoordinate] = [points[0]]
        var remainingDistance = 0.0

        for i in 1..<points.count {
            let segmentStart = points[i - 1]
            let segmentEnd = points[i]
            let segmentDistance = haversineDistance(from: segmentStart, to: segmentEnd)
            let bearing = initialBearing(from: segmentStart, to: segmentEnd)

            var distanceCovered = remainingDistance
            while distanceCovered < segmentDistance {
                let nextPoint = destinationPoint(from: segmentStart, bearingDeg: bearing, distanceMeters: distanceCovered)
                result.append(nextPoint)
                distanceCovered += stepMeters
            }
            remainingDistance = distanceCovered - segmentDistance
        }

        // Ensure the last point is included
        if let last = points.last, !result.contains(where: { $0 == last }) {
            result.append(last)
        }

        return result
    }

    /// Calculates total distance of a polyline.
    public static func polylineDistance(_ points: [GeoCoordinate]) -> Double {
        guard points.count >= 2 else { return 0 }
        var total: Double = 0
        for i in 1..<points.count {
            total += haversineDistance(from: points[i - 1], to: points[i])
        }
        return total
    }

    /// Interpolates a position along a polyline at a given progress fraction (0.0 to 1.0).
    /// - Parameters:
    ///   - points: Polyline coordinates
    ///   - progressFraction: Progress along the polyline (0.0 = start, 1.0 = end)
    /// - Returns: Tuple of (coordinate, courseDeg, distanceMeters from start)
    public static func interpolatedPosition(along points: [GeoCoordinate], progressFraction: Double) -> (coordinate: GeoCoordinate, courseDeg: Double, distanceMeters: Double) {
        guard !points.isEmpty else {
            return (GeoCoordinate(latitude: 0, longitude: 0), 0, 0)
        }
        guard points.count >= 2 else {
            return (points[0], points[0].courseDeg, 0)
        }

        let clampedProgress = max(0, min(1, progressFraction))
        let totalDistance = polylineDistance(points)
        let targetDistance = totalDistance * clampedProgress

        var accumulatedDistance: Double = 0

        for i in 1..<points.count {
            let segmentStart = points[i - 1]
            let segmentEnd = points[i]
            let segmentDistance = haversineDistance(from: segmentStart, to: segmentEnd)
            let bearing = initialBearing(from: segmentStart, to: segmentEnd)

            if accumulatedDistance + segmentDistance >= targetDistance {
                let remainingInSegment = targetDistance - accumulatedDistance
                let interpolated = destinationPoint(from: segmentStart, bearingDeg: bearing, distanceMeters: remainingInSegment)
                return (interpolated, bearing, targetDistance)
            }

            accumulatedDistance += segmentDistance
        }

        // At or past the end
        let last = points.last!
        return (last, last.courseDeg, totalDistance)
    }

    // MARK: - Micro-Jitter

    /// Applies realistic micro-jitter to a coordinate for GPS simulation realism.
    /// - Parameters:
    ///   - coordinate: Base coordinate
    ///   - radiusMeters: Maximum jitter radius in meters (typically 1-5m)
    /// - Returns: Jittered coordinate with same metadata
    public static func applyMicroJitter(to coordinate: GeoCoordinate, radiusMeters: Double) -> GeoCoordinate {
        guard radiusMeters > 0 else { return coordinate }

        // Generate random angle and distance within radius (uniform distribution in circle)
        let angle = Double.random(in: 0..<2 * .pi)
        let distance = sqrt(Double.random(in: 0...1)) * radiusMeters

        let latOffset = (distance * cos(angle)) / earthRadiusMeters * 180 / .pi
        let lngOffset = (distance * sin(angle)) / (earthRadiusMeters * cos(coordinate.latitude * .pi / 180)) * 180 / .pi

        return GeoCoordinate(
            latitude: coordinate.latitude + latOffset,
            longitude: coordinate.longitude + lngOffset,
            altitude: coordinate.altitude,
            horizontalAccuracy: coordinate.horizontalAccuracy,
            speedMps: coordinate.speedMps,
            courseDeg: coordinate.courseDeg,
            timestamp: Date()
        )
    }
}