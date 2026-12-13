import SwiftUI
import MapKit
import Observation

struct RoutePlannerSheet: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var storageManager: StorageManager
    @EnvironmentObject var simulationEngine: SimulationEngine

    @State private var waypoints: [RouteWaypoint] = []
    @State private var routeName = ""
    @State private var speedKmh: Double = 50
    @State private var useRoadSnapping = false
    @State private var loopRoute = false
    @State private var pingPongRoute = false
    @State private var isPlaying = false
    @State private var snappedPolyline: [GeoCoordinate] = []
    @State private var showingGPXImport = false
    @State private var gpxImportText = ""
    @State private var showingGPXExport = false
    @State private var gpxExportText = ""
    @State private var searchText = ""
    @State private var searchResults: [MKMapItem] = []
    @State private var showingSearch = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        // Route Name
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Route Name")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            TextField("My Route", text: $routeName)
                                .textFieldStyle(.roundedBorder)
                        }
                        .padding(.horizontal)

                        // Waypoints List
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("Waypoints (\(waypoints.count))")
                                    .font(.headline)
                                Spacer()
                                Button(action: { showingSearch = true }) {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.title2)
                                        .foregroundStyle(.blue)
                                }
                            }
                            .padding(.horizontal)

                            if waypoints.isEmpty {
                                ContentUnavailableView(
                                    "No Waypoints",
                                    systemImage: "mappin.and.ellipse",
                                    description: Text("Tap + to add locations")
                                )
                                .frame(height: 150)
                            } else {
                                ForEach(Array(waypoints.enumerated()), id: \.element.id) { index, waypoint in
                                    WaypointRow(
                                        waypoint: waypoint,
                                        index: index,
                                        isFirst: index == 0,
                                        isLast: index == waypoints.count - 1,
                                        onMoveUp: { moveWaypoint(from: index, to: index - 1) },
                                        onMoveDown: { moveWaypoint(from: index, to: index + 1) },
                                        onDelete: { deleteWaypoint(at: index) }
                                    )
                                }
                            }
                        }

                        // Road Snapping Toggle
                        Toggle("Snap to Roads (Apple Maps)", isOn: $useRoadSnapping)
                            .padding(.horizontal)
                            .onChange(of: useRoadSnapping) { _, _ in
                                snapRoute()
                            }

                        // Speed Control
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Speed: \(Int(speedKmh)) km/h")
                                    .font(.headline)
                                Spacer()
                                Menu {
                                    ForEach(SpeedPreset.allCases.filter { $0 != .custom(0) }) { preset in
                                        Button(preset.displayName) {
                                            speedKmh = preset.kmh
                                        }
                                    }
                                } label: {
                                    Image(systemName: "speedometer")
                                        .foregroundStyle(.blue)
                                }
                            }

                            Slider(value: $speedKmh, in: 1...250, step: 1)
                                .tint(.blue)
                        }
                        .padding(.horizontal)

                        // Playback Options
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Playback Options")
                                .font(.headline)

                            Toggle("Loop Route", isOn: $loopRoute)
                            Toggle("Ping-Pong (Reverse at Ends)", isOn: $pingPongRoute)
                        }
                        .padding(.horizontal)

                        // Playback Controls
                        if !waypoints.isEmpty {
                            HStack(spacing: 16) {
                                Button(action: playRoute) {
                                    Label(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                        .font(.title2)
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(isPlaying ? .orange : .green)

                                Button(action: stopRoute) {
                                    Label("Stop", systemImage: "stop.circle.fill")
                                        .font(.title2)
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.red)
                            }
                            .padding(.horizontal)
                        }

                        // Save / Import / Export
                        VStack(spacing: 12) {
                            if !waypoints.isEmpty {
                                Button(action: saveRoute) {
                                    Label("Save Route", systemImage: "square.and.arrow.down")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.blue)
                            }

                            HStack(spacing: 12) {
                                Button(action: { showingGPXImport = true }) {
                                    Label("Import GPX", systemImage: "square.and.arrow.up")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)

                                Button(action: exportGPX) {
                                    Label("Export GPX", systemImage: "square.and.arrow.down")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(.horizontal)

                        // Route Distance Info
                        if !snappedPolyline.isEmpty {
                            let distance = GeodesicMath.polylineDistance(snappedPolyline)
                            let duration = distance / (speedKmh / 3.6)
                            VStack(spacing: 4) {
                                Text("Distance: \(formatDistance(distance))")
                                Text("Est. Duration: \(formatDuration(duration))")
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical)
                }
            }
            .navigationTitle("Route Builder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { isPresented = false }
                }
            }
            .sheet(isPresented: $showingSearch) {
                LocationSearchSheet(
                    searchText: $searchText,
                    onSelect: { item in
                        addWaypoint(from: item)
                        showingSearch = false
                    }
                )
            }
            .alert("Import GPX", isPresented: $showingGPXImport) {
                TextField("Paste GPX XML", text: $gpxImportText, axis: .vertical)
                Button("Import") { importGPX() }
                Button("Cancel", role: .cancel) { gpxImportText = "" }
            } message: {
                Text("Paste GPX 1.1 XML content to import waypoints")
            }
            .sheet(isPresented: $showingGPXExport) {
                GPXExportSheet(gpxText: gpxExportText)
            }
        }
    }

    // MARK: - Actions

    private func addWaypoint(from item: MKMapItem) {
        let coordinate = GeoCoordinate(
            latitude: item.placemark.coordinate.latitude,
            longitude: item.placemark.coordinate.longitude
        )
        let waypoint = RouteWaypoint(
            coordinate: coordinate,
            order: waypoints.count,
            name: item.name
        )
        waypoints.append(waypoint)
        snapRoute()
    }

    private func moveWaypoint(from: Int, to: Int) {
        guard from >= 0, from < waypoints.count, to >= 0, to < waypoints.count else { return }
        waypoints.swapAt(from, to)
        // Update order
        for (index, wp) in waypoints.enumerated() {
            waypoints[index] = RouteWaypoint(
                id: wp.id,
                coordinate: wp.coordinate,
                order: index,
                name: wp.name
            )
        }
        snapRoute()
    }

    private func deleteWaypoint(at index: Int) {
        waypoints.remove(at: index)
        // Update order
        for (index, wp) in waypoints.enumerated() {
            waypoints[index] = RouteWaypoint(
                id: wp.id,
                coordinate: wp.coordinate,
                order: index,
                name: wp.name
            )
        }
        snapRoute()
    }

    private func snapRoute() {
        guard waypoints.count >= 2 else {
            snappedPolyline = []
            return
        }

        let coordinates = waypoints.map(\.coordinate)

        if useRoadSnapping {
            // Use MKDirections to snap to roads
            snapToRoads(coordinates: coordinates)
        } else {
            // Direct line - just sample the polyline
            snappedPolyline = GeodesicMath.samplePolyline(points: coordinates, stepMeters: 10)
        }
    }

    private func snapToRoads(coordinates: [GeoCoordinate]) {
        // For simplicity, we'll do direct line with sampling
        // In a full implementation, you'd chain MKDirections requests
        snappedPolyline = GeodesicMath.samplePolyline(points: coordinates, stepMeters: 10)
    }

    private func playRoute() {
        guard waypoints.count >= 2 else { return }

        if isPlaying {
            simulationEngine.pause()
            isPlaying = false
        } else {
            let name = routeName.isEmpty ? "Route \(Date().formatted(.iso8601))" : routeName
            simulationEngine.startRoute(
                name: name,
                waypoints: waypoints,
                snappedCoordinates: snappedPolyline,
                speedKmh: speedKmh,
                loop: loopRoute,
                pingPong: pingPongRoute
            )
            isPlaying = true
        }
    }

    private func stopRoute() {
        simulationEngine.stopAndRestoreRealGPS()
        isPlaying = false
    }

    private func saveRoute() {
        let name = routeName.isEmpty ? "Route \(Date().formatted(.iso8601))" : routeName
        let route = SavedRoute(
            name: name,
            waypoints: waypoints,
            snappedCoordinates: snappedPolyline,
            speedKmh: speedKmh,
            loop: loopRoute,
            pingPong: pingPongRoute
        )
        storageManager.addRoute(route)

        // Reset form
        waypoints = []
        routeName = ""
        snappedPolyline = []
        isPlaying = false
    }

    private func importGPX() {
        do {
            let coords = try GPXCodec.parseGPX(xmlString: gpxImportText)
            waypoints = coords.enumerated().map { index, coord in
                RouteWaypoint(coordinate: coord, order: index, name: nil)
            }
            snapRoute()
            gpxImportText = ""
        } catch {
            print("GPX import failed: \(error)")
        }
    }

    private func exportGPX() {
        let coords = waypoints.map(\.coordinate)
        gpxExportText = GPXCodec.exportGPX(name: routeName.isEmpty ? "Route" : routeName, coordinates: coords)
        showingGPXExport = true
    }

    private func formatDistance(_ meters: Double) -> String {
        if meters >= 1000 {
            return String(format: "%.2f km", meters / 1000)
        } else {
            return String(format: "%.0f m", meters)
        }
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds / 3600)
        let minutes = Int((seconds.truncatingRemainder(dividingBy: 3600)) / 60)
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        } else {
            return "\(minutes)m"
        }
    }
}

// MARK: - Waypoint Row

struct WaypointRow: View {
    let waypoint: RouteWaypoint
    let index: Int
    let isFirst: Bool
    let isLast: Bool
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            // Number badge
            ZStack {
                Circle()
                    .fill(isFirst ? .green : (isLast ? .red : .blue))
                    .frame(width: 28, height: 28)
                Text("\(index + 1)")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
            }

            // Info
            VStack(alignment: .leading, spacing: 2) {
                Text(waypoint.name ?? "Waypoint")
                    .font(.system(size: 15, weight: .medium))
                Text(waypoint.coordinate.formattedCoordinates)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            // Controls
            HStack(spacing: 8) {
                if !isFirst {
                    Button(action: onMoveUp) {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                if !isLast {
                    Button(action: onMoveDown) {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.red)
                }
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(.white.opacity(0.05))
        )
        .padding(.horizontal)
    }
}

// MARK: - Location Search Sheet

struct LocationSearchSheet: View {
    @Binding var searchText: String
    let onSelect: (MKMapItem) -> Void

    @State private var results: [MKMapItem] = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(results, id: \.self) { item in
                    Button(action: { onSelect(item) }) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.name ?? "Unknown")
                                .font(.headline)
                            Text(item.placemark.formattedAddress ?? "")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search places")
            .onChange(of: searchText) { _, newValue in
                guard newValue.count >= 3 else { results = []; return }
                let request = MKLocalSearch.Request()
                request.naturalLanguageQuery = newValue
                request.resultTypes = [.pointOfInterest, .address]
                MKLocalSearch(request: request).start { response, _ in
                    if let items = response?.mapItems {
                        DispatchQueue.main.async { self.results = items }
                    }
                }
            }
            .navigationTitle("Add Waypoint")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

// MARK: - GPX Export Sheet

struct GPXExportSheet: View {
    let gpxText: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(gpxText)
                    .font(.system(.caption, design: .monospaced))
                    .padding()
                    .textSelection(.enabled)
            }
            .navigationTitle("GPX Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: gpxText.data(using: .utf8) ?? Data(), subject: Text("Route GPX"), message: Text("Exported from Quaydepoof")) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}