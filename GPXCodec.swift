import Foundation
import CoreLocation

/// GPX 1.1 import/export for routes and waypoints.
public enum GPXCodec {
    // MARK: - Export

    /// Exports coordinates as a GPX 1.1 track.
    /// - Parameters:
    ///   - name: Track name
    ///   - coordinates: Coordinates to export
    /// - Returns: Valid GPX XML string
    public static func exportGPX(name: String, coordinates: [GeoCoordinate]) -> String {
        var xml = ""
        xml += "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        xml += "<gpx version=\"1.1\" creator=\"Quaydepoof\" "
        xml += "xmlns=\"http://www.topografix.com/GPX/1/1\" "
        xml += "xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" "
        xml += "xsi:schemaLocation=\"http://www.topografix.com/GPX/1/1 http://www.topografix.com/GPX/1/1/gpx.xsd\">\n"
        xml += "  <metadata>\n"
        xml += "    <name>\(escapeXML(name))</name>\n"
        xml += "    <time>\(ISO8601DateFormatter().string(from: Date()))</time>\n"
        xml += "  </metadata>\n"
        xml += "  <trk>\n"
        xml += "    <name>\(escapeXML(name))</name>\n"
        xml += "    <trkseg>\n"

        for coord in coordinates {
            xml += "      <trkpt lat=\"\(coord.latitude)\" lon=\"\(coord.longitude)\">\n"
            if coord.altitude != 0 {
                xml += "        <ele>\(coord.altitude)</ele>\n"
            }
            xml += "        <time>\(ISO8601DateFormatter().string(from: coord.timestamp))</time>\n"
            if coord.speedMps > 0 || coord.courseDeg > 0 || coord.horizontalAccuracy > 0 {
                xml += "        <extensions>\n"
                if coord.speedMps > 0 {
                    xml += "          <speed>\(coord.speedMps)</speed>\n"
                }
                if coord.courseDeg > 0 {
                    xml += "          <course>\(coord.courseDeg)</course>\n"
                }
                if coord.horizontalAccuracy > 0 {
                    xml += "          <hAcc>\(coord.horizontalAccuracy)</hAcc>\n"
                }
                xml += "        </extensions>\n"
            }
            xml += "      </trkpt>\n"
        }

        xml += "    </trkseg>\n"
        xml += "  </trk>\n"
        xml += "</gpx>\n"

        return xml
    }

    /// Exports waypoints as a GPX 1.1 waypoint list.
    public static func exportWaypointsGPX(name: String, waypoints: [RouteWaypoint]) -> String {
        var xml = ""
        xml += "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        xml += "<gpx version=\"1.1\" creator=\"Quaydepoof\" "
        xml += "xmlns=\"http://www.topografix.com/GPX/1/1\" "
        xml += "xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\" "
        xml += "xsi:schemaLocation=\"http://www.topografix.com/GPX/1/1 http://www.topografix.com/GPX/1/1/gpx.xsd\">\n"
        xml += "  <metadata>\n"
        xml += "    <name>\(escapeXML(name))</name>\n"
        xml += "    <time>\(ISO8601DateFormatter().string(from: Date()))</time>\n"
        xml += "  </metadata>\n"

        for (index, wp) in waypoints.enumerated() {
            let coord = wp.coordinate
            xml += "  <wpt lat=\"\(coord.latitude)\" lon=\"\(coord.longitude)\">\n"
            if coord.altitude != 0 {
                xml += "    <ele>\(coord.altitude)</ele>\n"
            }
            xml += "    <time>\(ISO8601DateFormatter().string(from: coord.timestamp))</time>\n"
            xml += "    <name>\(escapeXML(wp.name ?? "Waypoint \(index + 1)"))</name>\n"
            xml += "  </wpt>\n"
        }

        xml += "</gpx>\n"
        return xml
    }

    // MARK: - Import

    /// Parses a GPX string and extracts track points.
    /// - Parameter xmlString: GPX XML content
    /// - Returns: Array of coordinates from track points
    /// - Throws: GPXError for malformed XML
    public static func parseGPX(xmlString: String) throws -> [GeoCoordinate] {
        let parser = GPXParser()
        let data = xmlString.data(using: .utf8) ?? Data()
        let parserDelegate = GPXParserDelegate()
        let xmlParser = XMLParser(data: data)
        xmlParser.delegate = parserDelegate
        xmlParser.parse()

        if let error = parserDelegate.error {
            throw error
        }

        return parserDelegate.coordinates
    }

    // MARK: - Helpers

    private static func escapeXML(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }
}

// MARK: - GPX Parser

private final class GPXParserDelegate: NSObject, XMLParserDelegate {
    var coordinates: [GeoCoordinate] = []
    var error: Error?

    private var currentElement = ""
    private var currentLat: Double?
    private var currentLon: Double?
    private var currentEle: Double?
    private var currentTime: Date?
    private var currentSpeed: Double?
    private var currentCourse: Double?
    private var currentHAcc: Double?
    private var inTrkpt = false
    private var inWpt = false
    private var inExtensions = false

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        currentElement = elementName

        switch elementName {
        case "trkpt":
            inTrkpt = true
            currentLat = Double(attributeDict["lat"] ?? "")
            currentLon = Double(attributeDict["lon"] ?? "")
        case "wpt":
            inWpt = true
            currentLat = Double(attributeDict["lat"] ?? "")
            currentLon = Double(attributeDict["lon"] ?? "")
        case "extensions":
            inExtensions = true
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        switch currentElement {
        case "ele":
            if inTrkpt || inWpt {
                currentEle = Double(trimmed)
            }
        case "time":
            if inTrkpt || inWpt {
                let formatter = ISO8601DateFormatter()
                formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                if let date = formatter.date(from: trimmed) {
                    currentTime = date
                } else {
                    // Try without fractional seconds
                    let formatter2 = ISO8601DateFormatter()
                    formatter2.formatOptions = [.withInternetDateTime]
                    currentTime = formatter2.date(from: trimmed)
                }
            }
        case "speed":
            if inExtensions {
                currentSpeed = Double(trimmed)
            }
        case "course":
            if inExtensions {
                currentCourse = Double(trimmed)
            }
        case "hAcc":
            if inExtensions {
                currentHAcc = Double(trimmed)
            }
        case "name":
            // Could capture waypoint name if needed
            break
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName {
        case "trkpt", "wpt":
            if let lat = currentLat, let lon = currentLon {
                let coord = GeoCoordinate(
                    latitude: lat,
                    longitude: lon,
                    altitude: currentEle ?? 0,
                    horizontalAccuracy: currentHAcc ?? 5.0,
                    speedMps: currentSpeed ?? 0,
                    courseDeg: currentCourse ?? 0,
                    timestamp: currentTime ?? Date()
                )
                coordinates.append(coord)
            }
            // Reset for next point
            currentLat = nil
            currentLon = nil
            currentEle = nil
            currentTime = nil
            currentSpeed = nil
            currentCourse = nil
            currentHAcc = nil
            inTrkpt = false
            inWpt = false
        case "extensions":
            inExtensions = false
        default:
            break
        }
        currentElement = ""
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        error = GPXError.parseError(parseError.localizedDescription)
    }
}

// MARK: - Errors

public enum GPXError: LocalizedError, Sendable {
    case parseError(String)
    case invalidFormat(String)
    case noCoordinatesFound

    public var errorDescription: String? {
        switch self {
        case .parseError(let msg): return "GPX parse error: \(msg)"
        case .invalidFormat(let msg): return "Invalid GPX format: \(msg)"
        case .noCoordinatesFound: return "No coordinates found in GPX file"
        }
    }
}