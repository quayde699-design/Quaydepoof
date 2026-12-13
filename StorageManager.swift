import Foundation
import Observation

/// Manages persistent storage for favorites, history, routes, and settings.
/// Uses atomic writes to prevent data corruption.
@Observable
@MainActor
public final class StorageManager {
    // MARK: - File Names

    private let favoritesFile = "favorites.json"
    private let historyFile = "history.json"
    private let routesFile = "saved_routes.json"
    private let settingsFile = "settings.json"

    // MARK: - State

    public private(set) var favorites: [SavedPlace] = []
    public private(set) var history: [HistoryEntry] = []
    public private(set) var savedRoutes: [SavedRoute] = []
    public private(set) var settings: AppSettings = AppSettings()

    // MARK: - URLs

    private var appSupportURL: URL {
        let urls = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
        let base = urls[0].appendingPathComponent("Quaydepoof", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    private var favoritesURL: URL { appSupportURL.appendingPathComponent(favoritesFile) }
    private var historyURL: URL { appSupportURL.appendingPathComponent(historyFile) }
    private var routesURL: URL { appSupportURL.appendingPathComponent(routesFile) }
    private var settingsURL: URL { appSupportURL.appendingPathComponent(settingsFile) }

    // MARK: - Initialization

    public init() {
        loadAll()
    }

    // MARK: - Public API

    /// Loads all data from disk.
    public func loadAll() {
        favorites = load(favoritesURL, default: [])
        history = load(historyURL, default: [])
        savedRoutes = load(routesURL, default: [])
        settings = load(settingsURL, default: AppSettings())
    }

    // MARK: - Favorites

    public func addFavorite(_ place: SavedPlace) {
        favorites.append(place)
        save(favorites, to: favoritesURL)
    }

    public func removeFavorite(id: UUID) {
        favorites.removeAll { $0.id == id }
        save(favorites, to: favoritesURL)
    }

    public func updateFavorite(_ place: SavedPlace) {
        if let index = favorites.firstIndex(where: { $0.id == place.id }) {
            favorites[index] = place
            save(favorites, to: favoritesURL)
        }
    }

    // MARK: - History

    public func addHistoryEntry(_ entry: HistoryEntry) {
        history.insert(entry, at: 0)
        // Keep last 500 entries
        if history.count > 500 {
            history = Array(history.prefix(500))
        }
        save(history, to: historyURL)
    }

    public func completeLastHistoryEntry(endCoordinate: GeoCoordinate) {
        guard var last = history.first else { return }
        let updated = HistoryEntry(
            id: last.id,
            mode: last.mode,
            startCoordinate: last.startCoordinate,
            endCoordinate: endCoordinate,
            distanceMeters: last.distanceMeters,
            durationSeconds: Date().timeIntervalSince(last.startedAt),
            startedAt: last.startedAt,
            endedAt: Date()
        )
        history[0] = updated
        save(history, to: historyURL)
    }

    public func clearHistory() {
        history.removeAll()
        save(history, to: historyURL)
    }

    // MARK: - Saved Routes

    public func addRoute(_ route: SavedRoute) {
        savedRoutes.append(route)
        save(savedRoutes, to: routesURL)
    }

    public func removeRoute(id: UUID) {
        savedRoutes.removeAll { $0.id == id }
        save(savedRoutes, to: routesURL)
    }

    public func updateRoute(_ route: SavedRoute) {
        if let index = savedRoutes.firstIndex(where: { $0.id == route.id }) {
            savedRoutes[index] = route
            save(savedRoutes, to: routesURL)
        }
    }

    // MARK: - Settings

    public func updateSettings(_ newSettings: AppSettings) {
        settings = newSettings
        save(settings, to: settingsURL)
    }

    // MARK: - Generic Load/Save

    private func load<T: Codable>(_ url: URL, default defaultValue: T) -> T {
        guard FileManager.default.fileExists(atPath: url.path) else { return defaultValue }

        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(T.self, from: data)
        } catch {
            print("⚠️ Failed to load \(url.lastPathComponent): \(error)")
            return defaultValue
        }
    }

    private func save<T: Codable>(_ value: T, to url: URL) {
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(value)

            // Atomic write: write to temp file, then rename
            let tempURL = url.appendingPathExtension("tmp")
            try data.write(to: tempURL, options: .atomic)
            try FileManager.default.moveItem(at: tempURL, to: url)
        } catch {
            print("❌ Failed to save \(url.lastPathComponent): \(error)")
        }
    }
}