import SwiftUI
import Observation

struct FavoritesAndHistorySheet: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var storageManager: StorageManager
    @EnvironmentObject var simulationEngine: SimulationEngine

    @State private var selectedTab = 0

    private let tabs = ["Favorites", "Saved Routes", "History"]

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: 0) {
                    // Tab Picker
                    Picker("", selection: $selectedTab) {
                        ForEach(0..<tabs.count, id: \.self) { index in
                            Text(tabs[index]).tag(index)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.top, 8)

                    // Content
                    TabView(selection: $selectedTab) {
                        // Favorites Tab
                        FavoritesTab()
                            .tag(0)

                        // Saved Routes Tab
                        SavedRoutesTab()
                            .tag(1)

                        // History Tab
                        HistoryTab()
                            .tag(2)
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                }
            }
            .navigationTitle("Places & Routes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { isPresented = false }
                }
            }
        }
    }
}

// MARK: - Favorites Tab

struct FavoritesTab: View {
    @EnvironmentObject var storageManager: StorageManager
    @EnvironmentObject var simulationEngine: SimulationEngine

    var body: some View {
        List {
            if storageManager.favorites.isEmpty {
                ContentUnavailableView(
                    "No Favorites",
                    systemImage: "star",
                    description: Text("Save locations from the map to access them quickly")
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach(storageManager.favorites) { favorite in
                    FavoriteRow(favorite: favorite)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                storageManager.removeFavorite(id: favorite.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

struct FavoriteRow: View {
    let favorite: SavedPlace
    @EnvironmentObject var simulationEngine: SimulationEngine

    var body: some View {
        Button(action: {
            simulationEngine.teleport(to: favorite.coordinate, label: favorite.name)
        }) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(.yellow.gradient)
                        .frame(width: 40, height: 40)
                    Image(systemName: "star.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(favorite.name)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.primary)
                    Text(favorite.coordinate.formattedCoordinates)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Image(systemName: "location.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.blue)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.white.opacity(0.03))
    }
}

// MARK: - Saved Routes Tab

struct SavedRoutesTab: View {
    @EnvironmentObject var storageManager: StorageManager
    @EnvironmentObject var simulationEngine: SimulationEngine

    var body: some View {
        List {
            if storageManager.savedRoutes.isEmpty {
                ContentUnavailableView(
                    "No Saved Routes",
                    systemImage: "map",
                    description: Text("Create routes in the Route Builder")
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach(storageManager.savedRoutes) { route in
                    RouteRow(route: route)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                storageManager.removeRoute(id: route.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

struct RouteRow: View {
    let route: SavedRoute
    @EnvironmentObject var simulationEngine: SimulationEngine

    var body: some View {
        Button(action: {
            simulationEngine.startRoute(
                name: route.name,
                waypoints: route.waypoints,
                snappedCoordinates: route.snappedCoordinates,
                speedKmh: route.speedKmh,
                loop: route.loop,
                pingPong: route.pingPong
            )
        }) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(route.name)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.green)
                }

                HStack(spacing: 16) {
                    Label("\(route.waypoints.count) stops", systemImage: "mappin")
                    Label(formatDistance(route.totalDistanceMeters), systemImage: "ruler")
                    Label("\(Int(route.speedKmh)) km/h", systemImage: "speedometer")
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                if route.loop || route.pingPong {
                    HStack(spacing: 8) {
                        if route.loop {
                            Label("Loop", systemImage: "repeat")
                        }
                        if route.pingPong {
                            Label("Ping-Pong", systemImage: "arrow.left.arrow.right")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.blue)
                }
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.white.opacity(0.03))
    }

    private func formatDistance(_ meters: Double) -> String {
        if meters >= 1000 {
            return String(format: "%.1f km", meters / 1000)
        } else {
            return String(format: "%.0f m", meters)
        }
    }
}

// MARK: - History Tab

struct HistoryTab: View {
    @EnvironmentObject var storageManager: StorageManager
    @EnvironmentObject var simulationEngine: SimulationEngine

    var body: some View {
        List {
            if storageManager.history.isEmpty {
                ContentUnavailableView(
                    "No History",
                    systemImage: "clock",
                    description: Text("Your simulation history will appear here")
                )
                .listRowBackground(Color.clear)
            } else {
                ForEach(storageManager.history) { entry in
                    HistoryRow(entry: entry)
                }

                // Clear button
                Button(action: {
                    storageManager.clearHistory()
                }) {
                    Label("Clear History", systemImage: "trash")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.red)
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

struct HistoryRow: View {
    let entry: HistoryEntry
    @EnvironmentObject var simulationEngine: SimulationEngine

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(entry.mode.displayName)
                    .font(.system(size: 15, weight: .medium))
                Spacer()
                Text(entry.startedAt.formatted(.relative(presentation: .named)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                if let end = entry.endCoordinate {
                    Label("\(formatDistance(entry.distanceMeters))", systemImage: "ruler")
                    Label("\(formatDuration(entry.durationSeconds))", systemImage: "clock")
                }

                Button(action: {
                    replayEntry(entry)
                }) {
                    Label("Replay", systemImage: "play.circle")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .tint(.blue)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.white.opacity(0.03))
    }

    private func replayEntry(_ entry: HistoryEntry) {
        switch entry.mode {
        case .teleported(let target, _):
            simulationEngine.teleport(to: target, label: "History Replay")
        case .joystick(let bearing, let speed):
            simulationEngine.setJoystick(bearingDeg: bearing, speedKmh: speed)
        case .route(let name, _, _, _):
            // Find the saved route and replay
            if let route = storageManager.savedRoutes.first(where: { $0.name == name }) {
                simulationEngine.startRoute(
                    name: route.name,
                    waypoints: route.waypoints,
                    snappedCoordinates: route.snappedCoordinates,
                    speedKmh: route.speedKmh,
                    loop: route.loop,
                    pingPong: route.pingPong
                )
            }
        case .idle:
            break
        }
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