import Foundation
import Network
import Observation

/// Lightweight local HTTP/1.1 server for Quaydepoof automation.
/// Binds to 127.0.0.1 only for security.
@Observable
@MainActor
public final class LocalControlServer {
    // MARK: - State

    public private(set) var isRunning: Bool = false
    public private(set) var port: Int = 47291
    public private(set) var lastError: String?

    // MARK: - Private

    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.quaydepoof.localserver", qos: .userInitiated)
    private weak var simulationEngine: SimulationEngine?
    private weak var storageManager: StorageManager?

    // MARK: - Initialization

    public init(simulationEngine: SimulationEngine, storageManager: StorageManager, port: Int = 47291) {
        self.simulationEngine = simulationEngine
        self.storageManager = storageManager
        self.port = port
    }

    // MARK: - Public API

    /// Starts the HTTP server.
    public func start() {
        guard !isRunning else { return }
        lastError = nil

        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.includePeerToPeer = false

        do {
            listener = try NWListener(using: parameters, on: NWEndpoint.Port(integerLiteral: NWEndpoint.Port.IntegerLiteralType(port)))
        } catch {
            lastError = "Failed to create listener: \(error.localizedDescription)"
            return
        }

        listener?.newConnectionHandler = { [weak self] connection in
            self?.handleConnection(connection)
        }

        listener?.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                switch state {
                case .ready:
                    self?.isRunning = true
                    print("✅ LocalControlServer listening on 127.0.0.1:\(self?.port ?? 47291)")
                case .failed(let error):
                    self?.isRunning = false
                    self?.lastError = "Server failed: \(error.localizedDescription)"
                    print("❌ LocalControlServer failed: \(error)")
                case .cancelled:
                    self?.isRunning = false
                default:
                    break
                }
            }
        }

        listener?.start(queue: queue)
    }

    /// Stops the HTTP server.
    public func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
    }

    /// Updates the port and restarts if running.
    public func setPort(_ newPort: Int) {
        let wasRunning = isRunning
        stop()
        port = newPort
        if wasRunning { start() }
    }

    // MARK: - Connection Handling

    private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        readRequest(connection)
    }

    private func readRequest(_ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { return }

            if let error {
                print("⚠️ Connection receive error: \(error)")
                connection.cancel()
                return
            }

            guard let data, !data.isEmpty else {
                if isComplete { connection.cancel() }
                return
            }

            let requestString = String(decoding: data, as: UTF8.self)
            let response = self.processRequest(requestString)
            self.sendResponse(connection, response: response)

            if !isComplete {
                self.readRequest(connection)
            } else {
                connection.cancel()
            }
        }
    }

    private func processRequest(_ request: String) -> HTTPResponse {
        let lines = request.split(separator: "\r\n")
        guard let firstLine = lines.first else {
            return HTTPResponse(status: 400, body: jsonError("Invalid request"))
        }

        let parts = firstLine.split(separator: " ")
        guard parts.count == 3 else {
            return HTTPResponse(status: 400, body: jsonError("Invalid request line"))
        }

        let method = String(parts[0])
        let path = String(parts[1])

        // Parse query parameters
        let (pathOnly, queryParams) = parsePathAndQuery(path)

        // Route handling
        switch (method, pathOnly) {
        case ("GET", "/health"):
            return handleHealth()

        case ("GET", "/api/status"):
            return handleStatus()

        case ("POST", "/api/teleport"):
            return handleTeleport(queryParams, body: extractBody(from: lines))

        case ("POST", "/api/nudge"):
            return handleNudge(queryParams, body: extractBody(from: lines))

        case ("POST", "/api/route/start"):
            return handleRouteStart(queryParams, body: extractBody(from: lines))

        case ("POST", "/api/route/pause"):
            return handleRoutePause()

        case ("POST", "/api/route/resume"):
            return handleRouteResume()

        case ("POST", "/api/stop"):
            return handleStop()

        case ("GET", "/api/favorites"):
            return handleGetFavorites()

        case ("POST", "/api/favorites"):
            return handleAddFavorite(queryParams, body: extractBody(from: lines))

        default:
            return HTTPResponse(status: 404, body: jsonError("Not found"))
        }
    }

    // MARK: - Route Handlers

    private func handleHealth() -> HTTPResponse {
        let body = """
            {"status":"ok","version":"1.0","service":"Quaydepoof"}
            """
        return HTTPResponse(status: 200, body: body, contentType: "application/json")
    }

    private func handleStatus() -> HTTPResponse {
        guard let engine = simulationEngine else {
            return HTTPResponse(status: 503, body: jsonError("Engine not ready"))
        }

        let snapshot = SimulationSnapshot(
            coordinate: engine.currentCoordinate,
            mode: engine.mode,
            isSimulating: engine.isSimulating,
            isPaused: engine.isPaused,
            speedKmh: engine.speedKmh,
            courseDeg: engine.courseDeg,
            distanceTraveledMeters: engine.distanceTraveledMeters,
            routeProgress: engine.routeProgress,
            iosVersionString: engine.iosVersionString
        )

        do {
            let data = try JSONEncoder().encode(snapshot)
            return HTTPResponse(status: 200, body: String(decoding: data, as: UTF8.self), contentType: "application/json")
        } catch {
            return HTTPResponse(status: 500, body: jsonError("Failed to encode status"))
        }
    }

    private func handleTeleport(_ query: [String: String], body: String?) -> HTTPResponse {
        guard let engine = simulationEngine else {
            return HTTPResponse(status: 503, body: jsonError("Engine not ready"))
        }

        let lat = query["lat"].flatMap(Double.init) ?? (parseJSON(body, key: "lat") ?? 0)
        let lng = query["lng"].flatMap(Double.init) ?? (parseJSON(body, key: "lng") ?? 0)
        let name = query["name"] ?? parseJSON(body, key: "name")
        let jitter = (query["jitter"]?.lowercased() == "true") || (parseJSON(body, key: "jitter") == "true")

        guard lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180 else {
            return HTTPResponse(status: 400, body: jsonError("Invalid coordinates"))
        }

        let coord = GeoCoordinate(latitude: lat, longitude: lng)
        engine.teleport(to: coord, label: name, jitterOverride: jitter)

        return HTTPResponse(status: 200, body: jsonSuccess("Teleported to \(coord.formattedCoordinates)"))
    }

    private func handleNudge(_ query: [String: String], body: String?) -> HTTPResponse {
        guard let engine = simulationEngine else {
            return HTTPResponse(status: 503, body: jsonError("Engine not ready"))
        }

        let bearing = query["bearing"].flatMap(Double.init) ?? (parseJSON(body, key: "bearing") ?? 0)
        let meters = query["meters"].flatMap(Double.init) ?? (parseJSON(body, key: "meters") ?? 10)
        let speedKmh = query["speedKmh"].flatMap(Double.init) ?? (parseJSON(body, key: "speedKmh") ?? 5)

        engine.nudgeOnce(bearingDeg: bearing, meters: meters, speedKmh: speedKmh)

        return HTTPResponse(status: 200, body: jsonSuccess("Nudged \(meters)m at \(bearing)°"))
    }

    private func handleRouteStart(_ query: [String: String], body: String?) -> HTTPResponse {
        guard let engine = simulationEngine, let storage = storageManager else {
            return HTTPResponse(status: 503, body: jsonError("Engine not ready"))
        }

        let name = query["name"] ?? parseJSON(body, key: "name") ?? "Route"
        let speedKmh = query["speedKmh"].flatMap(Double.init) ?? (parseJSON(body, key: "speedKmh") ?? 50)
        let loop = (query["loop"]?.lowercased() == "true") || (parseJSON(body, key: "loop") == "true")
        let pingPong = (query["pingPong"]?.lowercased() == "true") || (parseJSON(body, key: "pingPong") == "true")

        // Parse points from query or body
        var coordinates: [GeoCoordinate] = []

        if let pointsStr = query["points"] ?? parseJSON(body, key: "points") {
            coordinates = parsePoints(pointsStr)
        } else if let bodyData = body?.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any],
                  let pointsArray = json["points"] as? [[String: Double]] {
            coordinates = pointsArray.compactMap { dict in
                guard let lat = dict["lat"], let lng = dict["lng"] else { return nil }
                return GeoCoordinate(latitude: lat, longitude: lng)
            }
        }

        guard coordinates.count >= 2 else {
            return HTTPResponse(status: 400, body: jsonError("Route requires at least 2 points"))
        }

        let waypoints = coordinates.enumerated().map { index, coord in
            RouteWaypoint(coordinate: coord, order: index, name: nil)
        }

        engine.startRoute(
            name: name,
            waypoints: waypoints,
            snappedCoordinates: [], // Direct line - caller should snap if needed
            speedKmh: speedKmh,
            loop: loop,
            pingPong: pingPong
        )

        return HTTPResponse(status: 200, body: jsonSuccess("Route '\(name)' started with \(coordinates.count) points"))
    }

    private func handleRoutePause() -> HTTPResponse {
        guard let engine = simulationEngine else {
            return HTTPResponse(status: 503, body: jsonError("Engine not ready"))
        }
        engine.pause()
        return HTTPResponse(status: 200, body: jsonSuccess("Route paused"))
    }

    private func handleRouteResume() -> HTTPResponse {
        guard let engine = simulationEngine else {
            return HTTPResponse(status: 503, body: jsonError("Engine not ready"))
        }
        engine.resume()
        return HTTPResponse(status: 200, body: jsonSuccess("Route resumed"))
    }

    private func handleStop() -> HTTPResponse {
        guard let engine = simulationEngine else {
            return HTTPResponse(status: 503, body: jsonError("Engine not ready"))
        }
        engine.stopAndRestoreRealGPS()
        return HTTPResponse(status: 200, body: jsonSuccess("Simulation stopped, real GPS restored"))
    }

    private func handleGetFavorites() -> HTTPResponse {
        guard let storage = storageManager else {
            return HTTPResponse(status: 503, body: jsonError("Storage not ready"))
        }
        do {
            let data = try JSONEncoder().encode(storage.favorites)
            return HTTPResponse(status: 200, body: String(decoding: data, as: UTF8.self), contentType: "application/json")
        } catch {
            return HTTPResponse(status: 500, body: jsonError("Failed to encode favorites"))
        }
    }

    private func handleAddFavorite(_ query: [String: String], body: String?) -> HTTPResponse {
        guard let storage = storageManager else {
            return HTTPResponse(status: 503, body: jsonError("Storage not ready"))
        }

        let name = query["name"] ?? parseJSON(body, key: "name") ?? "Favorite"
        let lat = query["lat"].flatMap(Double.init) ?? (parseJSON(body, key: "lat") ?? 0)
        let lng = query["lng"].flatMap(Double.init) ?? (parseJSON(body, key: "lng") ?? 0)

        guard lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180 else {
            return HTTPResponse(status: 400, body: jsonError("Invalid coordinates"))
        }

        let coord = GeoCoordinate(latitude: lat, longitude: lng)
        let place = SavedPlace(name: name, coordinate: coord)
        storage.addFavorite(place)

        return HTTPResponse(status: 201, body: jsonSuccess("Favorite '\(name)' added"))
    }

    // MARK: - Helpers

    private func parsePathAndQuery(_ path: String) -> (String, [String: String]) {
        let parts = path.split(separator: "?", maxSplits: 1).map(String.init)
        let pathOnly = parts[0]
        var query: [String: String] = [:]

        if parts.count > 1 {
            for pair in parts[1].split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
                if kv.count == 2 {
                    query[kv[0]] = kv[1].removingPercentEncoding ?? kv[1]
                }
            }
        }

        return (pathOnly, query)
    }

    private func extractBody(from lines: [String.SubSequence]) -> String? {
        var bodyStarted = false
        var bodyLines: [String] = []

        for line in lines {
            if bodyStarted {
                bodyLines.append(String(line))
            } else if line.isEmpty {
                bodyStarted = true
            }
        }

        return bodyLines.isEmpty ? nil : bodyLines.joined(separator: "\n")
    }

    private func parseJSON(_ body: String?, key: String) -> Double? {
        guard let body, let data = body.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return (json[key] as? NSNumber)?.doubleValue
    }

    private func parseJSON(_ body: String?, key: String) -> String? {
        guard let body, let data = body.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return json[key] as? String
    }

    private func parseJSON(_ body: String?, key: String) -> Bool? {
        guard let body, let data = body.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return json[key] as? Bool
    }

    private func parsePoints(_ string: String) -> [GeoCoordinate] {
        // Format: "lat1,lng1|lat2,lng2|..."
        string.split(separator: "|").compactMap { pair in
            let coords = pair.split(separator: ",").map(String.init)
            guard coords.count == 2,
                  let lat = Double(coords[0]),
                  let lng = Double(coords[1]) else { return nil }
            return GeoCoordinate(latitude: lat, longitude: lng)
        }
    }

    private func sendResponse(_ connection: NWConnection, response: HTTPResponse) {
        let responseString = """
            HTTP/1.1 \(response.status) \(HTTPURLResponse.localizedString(forStatusCode: response.status))
            Content-Type: \(response.contentType)
            Content-Length: \(response.body.utf8.count)
            Access-Control-Allow-Origin: *
            Access-Control-Allow-Methods: GET, POST, OPTIONS
            Access-Control-Allow-Headers: Content-Type
            Connection: close

            \(response.body)
            """

        let data = responseString.data(using: .utf8) ?? Data()
        connection.send(content: data, completion: .contentProcessed { error in
            if let error { print("⚠️ Send error: \(error)") }
            connection.cancel()
        })
    }

    private func jsonSuccess(_ message: String) -> String {
        "{\"success\":true,\"message\":\"\(message)\"}"
    }

    private func jsonError(_ message: String) -> String {
        "{\"success\":false,\"error\":\"\(message)\"}"
    }
}

// MARK: - HTTP Response

private struct HTTPResponse {
    let status: Int
    let body: String
    let contentType: String

    init(status: Int, body: String, contentType: String = "application/json") {
        self.status = status
        self.body = body
        self.contentType = contentType
    }
}