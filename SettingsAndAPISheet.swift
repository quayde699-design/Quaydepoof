import SwiftUI
import Observation

struct SettingsAndAPISheet: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var storageManager: StorageManager
    @EnvironmentObject var simulationEngine: SimulationEngine
    @EnvironmentObject var localControlServer: LocalControlServer

    @State private var settings: AppSettings
    @State private var showingCurlExamples = false

    init(isPresented: Binding<Bool>) {
        self._isPresented = isPresented
        self._settings = State(initialValue: AppSettings())
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 24) {
                        // iOS Version & Compatibility Badge
                        VStack(spacing: 8) {
                            HStack {
                                Image(systemName: "iphone.gen3.radiowaves.left.and.right")
                                    .font(.title2)
                                    .foregroundStyle(.blue)
                                Text("iOS \(simulationEngine.iosVersionString)")
                                    .font(.title2.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            HStack {
                                Image(systemName: "checkmark.shield.fill")
                                    .foregroundStyle(.green)
                                Text(simulationEngine.iosCompatibilityBadge)
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(.green.opacity(0.15))
                            )
                        }
                        .padding(.horizontal)
                        .padding(.top, 8)

                        // Simulation Settings
                        SettingsSection(title: "Simulation", icon: "slider.horizontal.3") {
                            Toggle("Micro-Jitter", isOn: $settings.microJitterEnabled)
                                .onChange(of: settings.microJitterEnabled) { _, _ in saveSettings() }

                            if settings.microJitterEnabled {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Jitter Radius: \(String(format: "%.1f", settings.microJitterRadiusMeters)) m")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Slider(value: $settings.microJitterRadiusMeters, in: 0.5...10, step: 0.5)
                                        .tint(.blue)
                                        .onChange(of: settings.microJitterRadiusMeters) { _, _ in saveSettings() }
                                }
                            }

                            VStack(alignment: .leading, spacing: 8) {
                                Text("Heartbeat Interval")
                                    .font(.subheadline)
                                Picker("", selection: $settings.heartbeatIntervalMs) {
                                    Text("500 ms").tag(500)
                                    Text("1000 ms").tag(1000)
                                    Text("2000 ms").tag(2000)
                                    Text("5000 ms").tag(5000)
                                }
                                .pickerStyle(.segmented)
                                .onChange(of: settings.heartbeatIntervalMs) { _, _ in saveSettings() }
                            }
                        }

                        // Map Settings
                        SettingsSection(title: "Map", icon: "map") {
                            Picker("Map Style", selection: $settings.mapStyle) {
                                ForEach(MapStyle.allCases) { style in
                                    Text(style.displayName).tag(style)
                                }
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: settings.mapStyle) { _, _ in saveSettings() }
                        }

                        // Local HTTP API
                        SettingsSection(title: "Local HTTP API", icon: "network") {
                            Toggle("Enable API Server", isOn: $settings.apiEnabled)
                                .onChange(of: settings.apiEnabled) { _, newValue in
                                    saveSettings()
                                    if newValue {
                                        localControlServer.setPort(settings.apiPort)
                                        localControlServer.start()
                                    } else {
                                        localControlServer.stop()
                                    }
                                }

                            if settings.apiEnabled {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text("Port")
                                        Spacer()
                                        TextField("Port", value: $settings.apiPort, formatter: NumberFormatter())
                                            .textFieldStyle(.roundedBorder)
                                            .frame(width: 100)
                                            .multilineTextAlignment(.trailing)
                                            .onChange(of: settings.apiPort) { _, _ in
                                                saveSettings()
                                                localControlServer.setPort(settings.apiPort)
                                            }
                                    }

                                    Text("Server: \(localControlServer.isRunning ? "Running" : "Stopped") on 127.0.0.1:\(settings.apiPort)")
                                        .font(.caption)
                                        .foregroundStyle(localControlServer.isRunning ? .green : .red)

                                    if let error = localControlServer.lastError {
                                        Text("Error: \(error)")
                                            .font(.caption)
                                            .foregroundStyle(.red)
                                    }
                                }

                                Divider()

                                // API Examples
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("API Examples")
                                        .font(.headline)

                                    Button(action: { showingCurlExamples = true }) {
                                        Label("Copy cURL Examples", systemImage: "doc.on.doc")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)

                                    Button(action: copyURLSchemes) {
                                        Label("Copy URL Schemes", systemImage: "link")
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                        }

                        // Restore Real GPS
                        SettingsSection(title: "Emergency", icon: "exclamationmark.triangle.fill") {
                            Button(action: {
                                simulationEngine.stopAndRestoreRealGPS()
                                isPresented = false
                            }) {
                                HStack {
                                    Image(systemName: "location.slash")
                                    Text("Restore Real GPS Immediately")
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                        }

                        // Data Management
                        SettingsSection(title: "Data", icon: "externaldrive") {
                            Button(action: exportAllData) {
                                Label("Export All Data (JSON)", systemImage: "square.and.arrow.up")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)

                            Button(action: { storageManager.clearHistory() }) {
                                Label("Clear History", systemImage: "trash")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .tint(.red)
                        }

                        // Version Info
                        VStack(spacing: 4) {
                            Text("Quaydepoof v1.0")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("Built for iOS 18.0+ / iOS 27.2+")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.bottom, 20)
                    }
                    .padding(.horizontal)
                }
            }
            .navigationTitle("Settings & API")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { isPresented = false }
                }
            }
            .sheet(isPresented: $showingCurlExamples) {
                CurlExamplesSheet(port: settings.apiPort)
            }
            .onAppear {
                settings = storageManager.settings
            }
        }
    }

    // MARK: - Actions

    private func saveSettings() {
        storageManager.updateSettings(settings)
    }

    private func copyURLSchemes() {
        let schemes = """
            # Quaydepoof URL Schemes

            # Teleport
            quaydepoof://teleport?lat=37.7749&lng=-122.4194&name=San%20Francisco&jitter=true

            # Nudge
            quaydepoof://nudge?bearing=90&meters=100&speedKmh=10

            # Route
            quaydepoof://route?points=37.7749,-122.4194|37.7849,-122.4094&speedKmh=50&loop=true

            # Control
            quaydepoof://pause
            quaydepoof://resume
            quaydepoof://stop
            """

        UIPasteboard.general.string = schemes
    }

    private func exportAllData() {
        let export = DataExport(
            favorites: storageManager.favorites,
            history: storageManager.history,
            savedRoutes: storageManager.savedRoutes,
            settings: storageManager.settings,
            exportedAt: Date()
        )

        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = .prettyPrinted
            let data = try encoder.encode(export)
            let json = String(data: data, encoding: .utf8) ?? ""

            // Share via share sheet
            let activityVC = UIActivityViewController(
                activityItems: [json],
                applicationActivities: nil
            )

            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let rootVC = windowScene.windows.first?.rootViewController {
                rootVC.present(activityVC, animated: true)
            }
        } catch {
            print("Export failed: \(error)")
        }
    }
}

// MARK: - Data Export Model

struct DataExport: Codable {
    let favorites: [SavedPlace]
    let history: [HistoryEntry]
    let savedRoutes: [SavedRoute]
    let settings: AppSettings
    let exportedAt: Date
}

// MARK: - Settings Section

struct SettingsSection<Content: View>: View {
    let title: String
    let icon: String
    let content: Content

    init(title: String, icon: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(.blue)
                Text(title)
                    .font(.headline)
            }

            content
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(.white.opacity(0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(.white.opacity(0.05), lineWidth: 1)
                )
        )
    }
}

// MARK: - cURL Examples Sheet

struct CurlExamplesSheet: View {
    let port: Int
    @Environment(\.dismiss) private var dismiss

    private var baseURL: String { "http://127.0.0.1:\(port)" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(examples, id: \.title) { example in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(example.title)
                                .font(.headline)

                            Text(example.command.replacingOccurrences(of: "http://127.0.0.1:47291", with: baseURL))
                                .font(.system(.caption, design: .monospaced))
                                .padding()
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(.black)
                                )
                                .textSelection(.enabled)
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("cURL Examples")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var examples: [(title: String, command: String)] {
        [
            ("Health Check", """
                curl -X GET http://127.0.0.1:47291/health
                """),
            ("Get Status", """
                curl -X GET http://127.0.0.1:47291/api/status
                """),
            ("Teleport", """
                curl -X POST http://127.0.0.1:47291/api/teleport \\
                  -H "Content-Type: application/json" \\
                  -d '{"lat": 37.7749, "lng": -122.4194, "name": "San Francisco", "jitter": true}'
                """),
            ("Nudge", """
                curl -X POST http://127.0.0.1:47291/api/nudge \\
                  -H "Content-Type: application/json" \\
                  -d '{"bearing": 90, "meters": 100, "speedKmh": 10}'
                """),
            ("Start Route", """
                curl -X POST http://127.0.0.1:47291/api/route/start \\
                  -H "Content-Type: application/json" \\
                  -d '{"name": "My Route", "points": [{"lat": 37.7749, "lng": -122.4194}, {"lat": 37.7849, "lng": -122.4094}], "speedKmh": 50, "loop": true}'
                """),
            ("Pause Route", """
                curl -X POST http://127.0.0.1:47291/api/route/pause
                """),
            ("Resume Route", """
                curl -X POST http://127.0.0.1:47291/api/route/resume
                """),
            ("Stop Simulation", """
                curl -X POST http://127.0.0.1:47291/api/stop
                """),
            ("Get Favorites", """
                curl -X GET http://127.0.0.1:47291/api/favorites
                """),
            ("Add Favorite", """
                curl -X POST http://127.0.0.1:47291/api/favorites \\
                  -H "Content-Type: application/json" \\
                  -d '{"name": "Home", "lat": 37.7749, "lng": -122.4194}'
                """)
        ]
    }
}