import SwiftUI
import MapKit
import Observation

struct MainMapView: View {
    @EnvironmentObject var storageManager: StorageManager
    @EnvironmentObject var simulationEngine: SimulationEngine
    @EnvironmentObject var localControlServer: LocalControlServer

    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var searchText = ""
    @State private var showSearchResults = false
    @State private var searchResults: [MKMapItem] = []
    @State private var selectedMapStyle: MapStyle = .standard
    @State private var targetPinCoordinate: CLLocationCoordinate2D?
    @State private var showTargetPinCard = false
    @State private var mapInteractionMode: MapInteractionModes = .all

    private let locationManager = CLLocationManager()

    var body: some View {
        ZStack(alignment: .top) {
            // Map
            Map(position: $cameraPosition, interactionModes: mapInteractionMode) {
                // Simulated location annotation
                if let coord = simulationEngine.currentCoordinate {
                    Annotation("Simulated Location", coordinate: coord.clLocationCoordinate2D) {
                        SimulatedLocationMarker(
                            isActive: simulationEngine.isSimulating,
                            accuracy: coord.horizontalAccuracy
                        )
                    }
                    .annotationTitles(.hidden)

                    // Accuracy ring
                    MapCircle(center: coord.clLocationCoordinate2D, radius: coord.horizontalAccuracy)
                        .foregroundStyle(.blue.opacity(0.1))
                        .stroke(.blue.opacity(0.5), lineWidth: 2)
                }

                // Route polyline
                if !simulationEngine.snappedPolyline.isEmpty {
                    MapPolyline(coordinates: simulationEngine.snappedPolyline.map(\.clLocationCoordinate2D))
                        .stroke(.purple, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round, dash: [10, 5]))
                }

                // Route waypoints
                ForEach(Array(simulationEngine.activeWaypoints.enumerated()), id: \.element.id) { index, waypoint in
                    Annotation("WP \(index + 1)", coordinate: waypoint.coordinate.clLocationCoordinate2D) {
                        WaypointMarker(number: index + 1, isCurrent: false)
                    }
                    .annotationTitles(.hidden)
                }

                // Target pin
                if let targetPin = targetPinCoordinate {
                    Annotation("Target", coordinate: targetPin) {
                        TargetPinMarker()
                    }
                    .annotationTitles(.hidden)
                }

                // Favorites
                ForEach(storageManager.favorites) { favorite in
                    Annotation(favorite.name, coordinate: favorite.coordinate.clLocationCoordinate2D) {
                        FavoriteMarker(name: favorite.name)
                    }
                    .annotationTitles(.hidden)
                }
            }
            .mapStyle(selectedMapStyle.mapKitStyle)
            .mapControls {
                MapCompass()
                MapScaleView()
                MapUserLocationButton()
            }
            .onMapCameraChange { context in
                cameraPosition = .camera(context.camera)
            }
            .onTapGesture { location in
                // Convert tap to coordinate
                // Note: This is a simplified approach; in production use MapReader
            }
            .overlay(alignment: .top) {
                // Search Bar
                SearchBar(
                    text: $searchText,
                    results: $searchResults,
                    showResults: $showSearchResults,
                    onSelect: { item in
                        selectSearchResult(item)
                    }
                )
                .padding(.top, 60)
                .padding(.horizontal, 16)
                .zIndex(1)
            }
            .overlay(alignment: .bottom) {
                // Map Style Switcher
                MapStylePicker(selectedStyle: $selectedMapStyle)
                    .padding(.bottom, 160)
                    .zIndex(1)
            }

            // Target Pin Action Card
            if showTargetPinCard, let target = targetPinCoordinate {
                VStack {
                    Spacer()
                    TargetPinActionCard(
                        coordinate: GeoCoordinate(latitude: target.latitude, longitude: target.longitude),
                        onTeleport: {
                            simulationEngine.teleport(
                                to: GeoCoordinate(latitude: target.latitude, longitude: target.longitude),
                                label: "Dropped Pin"
                            )
                            showTargetPinCard = false
                            targetPinCoordinate = nil
                        },
                        onAddWaypoint: {
                            // Add to route planner
                            showTargetPinCard = false
                        },
                        onSaveFavorite: {
                            let place = SavedPlace(
                                name: "Favorite \(storageManager.favorites.count + 1)",
                                coordinate: GeoCoordinate(latitude: target.latitude, longitude: target.longitude)
                            )
                            storageManager.addFavorite(place)
                            showTargetPinCard = false
                            targetPinCoordinate = nil
                        },
                        onDismiss: {
                            showTargetPinCard = false
                            targetPinCoordinate = nil
                        }
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 160)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.8), value: showTargetPinCard)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            // Start with user location or default
            if let userLoc = locationManager.location {
                cameraPosition = .region(MKCoordinateRegion(
                    center: userLoc.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
                ))
            } else {
                // Default to San Francisco
                cameraPosition = .region(MKCoordinateRegion(
                    center: CLLocationCoordinate2D(latitude: 37.7749, longitude: -122.4194),
                    span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
                ))
            }

            // Request location permission
            locationManager.requestWhenInUseAuthorization()
        }
    }

    // MARK: - Search

    private func selectSearchResult(_ item: MKMapItem) {
        let coordinate = item.placemark.coordinate
        cameraPosition = .region(MKCoordinateRegion(
            center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        ))
        searchText = ""
        showSearchResults = false
    }
}

// MARK: - Search Bar

struct SearchBar: View {
    @Binding var text: String
    @Binding var results: [MKMapItem]
    @Binding var showResults: Bool
    let onSelect: (MKMapItem) -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 18))

                TextField("Search places or enter coordinates (lat, lng)", text: $text)
                    .font(.system(size: 16))
                    .focused($isFocused)
                    .onSubmit {
                        performSearch()
                    }
                    .onChange(of: text) { _, newValue in
                        if newValue.contains(",") && newValue.split(separator: ",").count == 2 {
                            // Looks like coordinates
                            parseCoordinates(newValue)
                        } else if newValue.count >= 3 {
                            performSearch()
                        } else {
                            results = []
                            showResults = false
                        }
                    }

                if !text.isEmpty {
                    Button(action: { text = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(.white.opacity(0.1), lineWidth: 1)
                    )
            )
            .shadow(radius: 5)

            // Results dropdown
            if showResults && !results.isEmpty {
                VStack(spacing: 0) {
                    ForEach(results.prefix(5), id: \.self) { item in
                        Button(action: { onSelect(item) }) {
                            HStack(spacing: 12) {
                                Image(systemName: item.pointOfInterestCategory?.iconName ?? "mappin.circle")
                                    .foregroundStyle(.blue)
                                    .font(.system(size: 20))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name ?? "Unknown")
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(item.placemark.formattedAddress ?? "")
                                        .font(.system(size: 12))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }
                        .buttonStyle(.plain)

                        if item != results.prefix(5).last {
                            Divider()
                                .padding(.leading, 48)
                        }
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: 16)
                        .fill(.ultraThinMaterial)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(.white.opacity(0.1), lineWidth: 1)
                        )
                )
                .shadow(radius: 5)
                .padding(.top, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.spring(response: 0.2, dampingFraction: 0.8), value: showResults)
        .onAppear { isFocused = true }
    }

    private func performSearch() {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.resultTypes = [.pointOfInterest, .address]

        let search = MKLocalSearch(request: request)
        search.start { response, error in
            if let items = response?.mapItems {
                DispatchQueue.main.async {
                    self.results = items
                    self.showResults = !items.isEmpty
                }
            }
        }
    }

    private func parseCoordinates(_ string: String) {
        let parts = string.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2,
              let lat = Double(parts[0]),
              let lng = Double(parts[1]),
              lat >= -90 && lat <= 90,
              lng >= -180 && lng <= 180 else { return }

        let coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lng)
        DispatchQueue.main.async {
            self.results = []
            self.showResults = false
            // Create a temporary map item for the coordinate
            let placemark = MKPlacemark(coordinate: coordinate)
            let item = MKMapItem(placemark: placemark)
            item.name = "\(lat), \(lng)"
            self.onSelect(item)
        }
    }
}

// MARK: - Map Style Picker

struct MapStylePicker: View {
    @Binding var selectedStyle: MapStyle

    var body: some View {
        HStack(spacing: 8) {
            ForEach(MapStyle.allCases) { style in
                Button(action: {
                    withAnimation(.spring(response: 0.2, dampingFraction: 0.8)) {
                        selectedStyle = style
                    }
                }) {
                    Text(style.displayName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(selectedStyle == style ? .white : .primary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(selectedStyle == style ? .blue.gradient : .ultraThinMaterial)
                                .overlay(
                                    Capsule()
                                        .stroke(.white.opacity(0.1), lineWidth: 1)
                                )
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(.white.opacity(0.1), lineWidth: 1)
                )
        )
        .shadow(radius: 5)
    }
}

// MARK: - Annotations

struct SimulatedLocationMarker: View {
    let isActive: Bool
    let accuracy: Double

    @State private var pulse = false

    var body: some View {
        ZStack {
            // Pulsing accuracy ring
            if isActive {
                Circle()
                    .stroke(.blue, lineWidth: 2)
                    .frame(width: 40, height: 40)
                    .scaleEffect(pulse ? 1.5 : 1.0)
                    .opacity(pulse ? 0 : 0.6)
                    .animation(
                        .easeOut(duration: 1.5).repeatForever(autoreverses: false),
                        value: pulse
                    )
                    .onAppear { pulse = true }
            }

            // Location pin
            ZStack {
                Circle()
                    .fill(.blue.gradient)
                    .frame(width: 28, height: 28)
                    .shadow(radius: 4)

                Circle()
                    .fill(.white)
                    .frame(width: 12, height: 12)
            }
        }
    }
}

struct WaypointMarker: View {
    let number: Int
    let isCurrent: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(isCurrent ? .green.gradient : .purple.gradient)
                .frame(width: 32, height: 32)
                .shadow(radius: 3)

            Text("\(number)")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white)
        }
    }
}

struct TargetPinMarker: View {
    @State private var bounce = false

    var body: some View {
        ZStack {
            // Shadow
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: -10, y: 35))
                path.addLine(to: CGPoint(x: 10, y: 35))
                path.closeSubpath()
            }
            .fill(.black.opacity(0.3))
            .offset(y: 2)

            // Pin
            ZStack {
                Circle()
                    .fill(.red.gradient)
                    .frame(width: 28, height: 28)

                Circle()
                    .fill(.white)
                    .frame(width: 10, height: 10)
            }
            .offset(y: -14)

            // Stem
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: -5, y: 25))
                path.addLine(to: CGPoint(x: 5, y: 25))
                path.closeSubpath()
            }
            .fill(.red.gradient)
            .offset(y: -1)
        }
        .scaleEffect(bounce ? 1.1 : 1.0)
        .animation(.spring(response: 0.3, dampingFraction: 0.5).repeatForever(autoreverses: true), value: bounce)
        .onAppear { bounce = true }
    }
}

struct FavoriteMarker: View {
    let name: String

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .fill(.yellow.gradient)
                    .frame(width: 28, height: 28)
                    .shadow(radius: 3)

                Image(systemName: "star.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
            }

            Text(name)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule()
                        .fill(.ultraThinMaterial)
                )
        }
    }
}

// MARK: - Target Pin Action Card

struct TargetPinActionCard: View {
    let coordinate: GeoCoordinate
    let onTeleport: () -> Void
    let onAddWaypoint: () -> Void
    let onSaveFavorite: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dropped Pin")
                        .font(.system(size: 16, weight: .bold))
                    Text(coordinate.formattedCoordinates)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onDismiss) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)

            Divider()

            // Actions
            HStack(spacing: 0) {
                ActionButton(icon: "location.fill", label: "Teleport", color: .blue) { onTeleport() }
                Divider().frame(height: 40)
                ActionButton(icon: "plus.circle", label: "Add Waypoint", color: .purple) { onAddWaypoint() }
                Divider().frame(height: 40)
                ActionButton(icon: "star", label: "Save Favorite", color: .yellow) { onSaveFavorite() }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 8)
        }
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(.white.opacity(0.1), lineWidth: 1)
                )
        )
        .shadow(radius: 10)
    }
}

struct ActionButton: View {
    let icon: String
    let label: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(color)
                Text(label)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - MapStyle Extension

extension MapStyle {
    var mapKitStyle: MapStyle {
        switch self {
        case .standard: return .standard
        case .hybrid: return .hybrid
        case .imagery: return .imagery
        }
    }
}

// MARK: - MKPointOfInterestCategory Extension

extension MKPointOfInterestCategory {
    var iconName: String {
        switch self {
        case .restaurant: return "fork.knife"
        case .cafe: return "cup.and.saucer"
        case .hotel: return "bed.double"
        case .gasStation: return "fuelpump"
        case .parking: return "parkingsign"
        case .store: return "bag"
        case .bank: return "building.columns"
        case .hospital: return "cross.case"
        case .school: return "graduationcap"
        case .university: return "building.columns"
        case .library: return "books.vertical"
        case .museum: return "building.columns"
        case .theater: return "theatermasks"
        case .stadium: return "sportscourt"
        case .fitnessCenter: return "dumbbell"
        case .beach: return "beach.umbrella"
        case .park: return "leaf"
        case .marina: return "ferry"
        case .airport: return "airplane"
        case .trainStation: return "train.side.front.car"
        case .busStation: return "bus"
        case .subwayStation: return "tram"
        case .ferryTerminal: return "ferry"
        case .harbor: return "ferry"
        case .mountain: return "mountain.2"
        case .campground: return "tent"
        case .rvPark: return "caravan"
        case .nationalPark: return "leaf"
        case .publicPark: return "leaf"
        case .amusementPark: return "ferriswheel"
        case .aquarium: return "fish"
        case .zoo: return "pawprint"
        case .landmark: return "building.columns"
        case .winery: return "wineglass"
        case .brewery: return "mug"
        case .distillery: return "wineglass"
        case .nightlife: return "music.note"
        case .movieTheater: return "tv"
        case .musicVenue: return "music.note"
        case .performingArtsTheater: return "theatermasks"
        case .conventionCenter: return "building"
        case .stadium: return "sportscourt"
        case .arena: return "sportscourt"
        case .casino: return "suit.heart"
        default: return "mappin.circle"
        }
    }
}

// MARK: - MKPlacemark Extension

extension MKPlacemark {
    var formattedAddress: String? {
        var components: [String] = []
        if let thoroughfare = thoroughfare { components.append(thoroughfare) }
        if let locality = locality { components.append(locality) }
        if let administrativeArea = administrativeArea { components.append(administrativeArea) }
        return components.isEmpty ? nil : components.joined(separator: ", ")
    }
}