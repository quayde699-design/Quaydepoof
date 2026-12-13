import SwiftUI
import Observation

@main
struct QuaydepoofApp: App {
    @StateObject private var storageManager = StorageManager()
    @StateObject private var simulationEngine: SimulationEngine
    @StateObject private var localControlServer: LocalControlServer

    @Environment(\.scenePhase) private var scenePhase

    init() {
        let storage = StorageManager()
        let sink = InAppSimulationSink()
        let engine = SimulationEngine(sink: sink, storage: storage)
        let server = LocalControlServer(simulationEngine: engine, storageManager: storage)

        _storageManager = StateObject(wrappedValue: storage)
        _simulationEngine = StateObject(wrappedValue: engine)
        _localControlServer = StateObject(wrappedValue: server)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(storageManager)
                .environmentObject(simulationEngine)
                .environmentObject(localControlServer)
                .onOpenURL { url in
                    handleURL(url)
                }
                .onChange(of: scenePhase) { _, newPhase in
                    handleScenePhaseChange(newPhase)
                }
        }
    }

    // MARK: - URL Scheme Handling

    private func handleURL(_ url: URL) {
        guard url.scheme == "quaydepoof" else { return }

        let host = url.host ?? ""
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []

        func queryValue(_ name: String) -> String? {
            queryItems.first(where: { $0.name == name })?.value
        }

        switch host {
        case "teleport":
            if let latStr = queryValue("lat"),
               let lngStr = queryValue("lng"),
               let lat = Double(latStr),
               let lng = Double(lngStr) {
                let name = queryValue("name")
                let jitter = queryValue("jitter")?.lowercased() == "true"
                let coord = GeoCoordinate(latitude: lat, longitude: lng)
                simulationEngine.teleport(to: coord, label: name, jitterOverride: jitter)
            }

        case "nudge":
            if let bearingStr = queryValue("bearing"),
               let metersStr = queryValue("meters"),
               let bearing = Double(bearingStr),
               let meters = Double(metersStr) {
                let speedKmh = Double(queryValue("speedKmh") ?? "5") ?? 5
                simulationEngine.nudgeOnce(bearingDeg: bearing, meters: meters, speedKmh: speedKmh)
            }

        case "route":
            if let pointsStr = queryValue("points") {
                let coords = parsePoints(pointsStr)
                guard coords.count >= 2 else { return }
                let name = queryValue("name") ?? "URL Route"
                let speedKmh = Double(queryValue("speedKmh") ?? "50") ?? 50
                let loop = queryValue("loop")?.lowercased() == "true"

                let waypoints = coords.enumerated().map { index, coord in
                    RouteWaypoint(coordinate: coord, order: index, name: nil)
                }

                simulationEngine.startRoute(
                    name: name,
                    waypoints: waypoints,
                    snappedCoordinates: [],
                    speedKmh: speedKmh,
                    loop: loop,
                    pingPong: false
                )
            }

        case "pause":
            simulationEngine.pause()

        case "resume":
            simulationEngine.resume()

        case "stop":
            simulationEngine.stopAndRestoreRealGPS()

        default:
            break
        }
    }

    private func parsePoints(_ string: String) -> [GeoCoordinate] {
        string.split(separator: "|").compactMap { pair in
            let coords = pair.split(separator: ",").map(String.init)
            guard coords.count == 2,
                  let lat = Double(coords[0]),
                  let lng = Double(coords[1]) else { return nil }
            return GeoCoordinate(latitude: lat, longitude: lng)
        }
    }

    // MARK: - Scene Phase Handling

    private func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .active:
            // App became active - restart API server if it was enabled
            if localControlServer.port > 0 && storageManager.settings.apiEnabled {
                localControlServer.start()
            }
        case .background:
            // App going to background - keep timers running for simulation
            // Don't stop the server as it may be used by Shortcuts
            break
        case .inactive:
            // App becoming inactive (e.g., phone call)
            break
        @unknown default:
            break
        }
    }
}

// MARK: - Content View (Root View)

struct ContentView: View {
    @EnvironmentObject var storageManager: StorageManager
    @EnvironmentObject var simulationEngine: SimulationEngine
    @EnvironmentObject var localControlServer: LocalControlServer

    @State private var showMap = true
    @State private var showRoutePlanner = false
    @State private var showFavorites = false
    @State private var showSettings = false
    @State private var showJoystick = false

    var body: some View {
        ZStack {
            if showMap {
                MainMapView()
                    .environmentObject(storageManager)
                    .environmentObject(simulationEngine)
                    .environmentObject(localControlServer)
            }

            // Floating HUD
            VStack {
                HUDStatusPill()
                    .environmentObject(simulationEngine)
                    .padding(.top, 50)
                    .padding(.horizontal, 16)
                Spacer()
            }

            // Bottom Dock
            VStack {
                Spacer()
                BottomDock(
                    showRoutePlanner: $showRoutePlanner,
                    showFavorites: $showFavorites,
                    showSettings: $showSettings,
                    showJoystick: $showJoystick
                )
                .environmentObject(simulationEngine)
                .padding(.bottom, 34) // Safe area
                .padding(.horizontal, 16)
            }

            // Sheets
            if showRoutePlanner {
                RoutePlannerSheet(isPresented: $showRoutePlanner)
                    .environmentObject(storageManager)
                    .environmentObject(simulationEngine)
                    .transition(.move(edge: .bottom))
            }

            if showFavorites {
                FavoritesAndHistorySheet(isPresented: $showFavorites)
                    .environmentObject(storageManager)
                    .environmentObject(simulationEngine)
                    .transition(.move(edge: .bottom))
            }

            if showSettings {
                SettingsAndAPISheet(isPresented: $showSettings)
                    .environmentObject(storageManager)
                    .environmentObject(simulationEngine)
                    .environmentObject(localControlServer)
                    .transition(.move(edge: .bottom))
            }

            if showJoystick {
                FloatingJoystickView(isPresented: $showJoystick)
                    .environmentObject(simulationEngine)
                    .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: showRoutePlanner)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: showFavorites)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: showSettings)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: showJoystick)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Bottom Dock

struct BottomDock: View {
    @Binding var showRoutePlanner: Bool
    @Binding var showFavorites: Bool
    @Binding var showSettings: Bool
    @Binding var showJoystick: Bool

    @EnvironmentObject var simulationEngine: SimulationEngine

    var body: some View {
        HStack(spacing: 12) {
            DockButton(icon: "mappin.and.ellipse", label: "Places") {
                showFavorites = true
            }

            DockButton(icon: "map", label: "Route") {
                showRoutePlanner = true
            }

            DockButton(icon: "gamecontroller", label: "Joystick") {
                showJoystick = true
            }

            DockButton(icon: "location.slash", label: "Restore GPS", isDestructive: true) {
                simulationEngine.stopAndRestoreRealGPS()
            }

            DockButton(icon: "gearshape", label: "Settings") {
                showSettings = true
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 24)
                        .stroke(.white.opacity(0.1), lineWidth: 1)
                )
        )
        .shadow(radius: 10)
    }
}

struct DockButton: View {
    let icon: String
    let label: String
    var isDestructive: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(isDestructive ? .red : .primary)
                Text(label)
                    .font(.caption2)
                    .foregroundStyle(isDestructive ? .red : .secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }
}