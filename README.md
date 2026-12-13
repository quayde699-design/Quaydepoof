# Quaydepoof

A native iOS location simulation app for developers and testers. Teleport, nudge, play routes, and control via URL schemes or local HTTP API.

## Features

- **Teleport** — Instantly jump to any coordinate with optional micro-jitter
- **Joystick** — 360° virtual thumbstick for continuous movement
- **Route Playback** — Multi-stop routes with road-snapping, loop, and ping-pong modes
- **GPX Import/Export** — Full GPX 1.1 support for routes and waypoints
- **Favorites & History** — Save places, replay routes, view simulation history
- **URL Schemes** — Control via `quaydepoof://` deep links (Shortcuts, NFC, QR codes)
- **Local HTTP API** — REST API on `127.0.0.1:47291` for automation
- **iOS 18.0+ / iOS 27.2+ Ready** — Built with modern Swift 6, SwiftUI, MapKit

## Requirements

- **iOS**: 18.0 or later (tested on iOS 18.x, 26.x, 27.2+)
- **Xcode**: 16.0 or later
- **xcodegen**: `brew install xcodegen`
- **macOS**: For building (Windows can package pre-built .app)

## Project Structure

```
Quaydepoof/
├── App/
│   ├── Info.plist              # App configuration, URL schemes, permissions
│   └── QuaydepoofApp.swift     # @main entry point, URL handling
├── Models/
│   └── GeoModels.swift         # Core data models (GeoCoordinate, SpeedPreset, etc.)
├── Core/
│   ├── GeodesicMath.swift      # Pure geodesic calculations (haversine, bearing, etc.)
│   ├── LocationProviderSink.swift  # Protocol + InAppSimulationSink
│   ├── SimulationEngine.swift  # Teleport, joystick, route playback logic
│   ├── StorageManager.swift    # JSON persistence (favorites, history, routes, settings)
│   └── GPXCodec.swift          # GPX 1.1 import/export
├── API/
│   └── LocalControlServer.swift  # NWListener HTTP server (127.0.0.1:47291)
└── UI/
    ├── Components/
    │   └── HUDStatusPill.swift     # Floating status indicator
    ├── MainMapView.swift           # Full-screen MapKit map with annotations
    ├── FloatingJoystickView.swift  # Draggable 360° joystick overlay
    ├── RoutePlannerSheet.swift     # Multi-stop route builder
    ├── FavoritesAndHistorySheet.swift  # Tabbed places/routes/history
    └── SettingsAndAPISheet.swift   # Settings, API docs, iOS version badge
scripts/
├── build_ipa.sh              # macOS: xcodegen + xcodebuild + IPA packaging
└── package_ipa.ps1           # Windows: packages .app into .ipa
```

## Building

### macOS (Full Build)

```bash
# Clone and enter directory
cd Quaydepoof

# Run build script (generates project, builds, packages IPA)
./scripts/build_ipa.sh

# Output: dist/Quaydepoof.ipa
```

### Manual Build Steps

```bash
# 1. Generate Xcode project
xcodegen generate

# 2. Open in Xcode
open Quaydepoof.xcodeproj

# 3. Build for device (Product > Build For > Running)
# 4. Archive for distribution (Product > Archive)
# 5. Export as IPA via Organizer
```

### Windows (Package Only)

If you have a pre-built `Quaydepoof.app` (from CI or Mac):

```powershell
# Package into IPA
.\scripts\package_ipa.ps1 -AppPath "path/to/Quaydepoof.app" -OutputPath "dist"

# Output: dist/Quaydepoof.ipa
```

## Sideloading

### SideStore (Recommended, No Computer Needed After Setup)
1. Install SideStore on iPhone via [SideStore](https://sidestore.io/)
2. Open SideStore → `+` → Select `Quaydepoof.ipa`
3. Install and trust developer certificate in Settings → General → VPN & Device Management

### AltStore
1. Install AltServer on Mac/Windows
2. Connect iPhone → AltServer → Install AltStore
3. Open AltStore on iPhone → My Apps → `+` → Select IPA

### Sideloadly (Windows/macOS/Linux)
1. Download [Sideloadly](https://sideloadly.io/)
2. Connect iPhone via USB
3. Drag `Quaydepoof.ipa` to Sideloadly
4. Enter Apple ID credentials → Start

### Xcode (macOS Only)
1. Window → Devices and Simulators
2. Select your iPhone → `+` under Installed Apps
3. Select `Quaydepoof.ipa`

## Usage

### Map Interaction
- **Tap** anywhere to drop a target pin
- **Search bar**: Place names or coordinates (`37.7749, -122.4194`)
- **Map style**: Standard / Hybrid / Satellite
- **Bottom dock**: Places & Routes, Route Builder, Joystick, Restore GPS, Settings

### Teleport
1. Tap map → "Teleport Here"
2. Or use URL scheme / API

### Joystick
1. Tap "Joystick" in bottom dock
2. Drag inner knob to move
3. Speed presets: Walk (5), Jog (10), Drive (50) km/h
4. Lock position toggle in top-right

### Route Playback
1. Tap "Route" in bottom dock → "Route Builder"
2. Add waypoints via search or map taps
3. Toggle "Snap to Roads" for road-following
4. Set speed (1–250 km/h), Loop, Ping-Pong
5. Play/Pause/Stop controls

### GPX Import/Export
- **Import**: Route Builder → Import GPX → Paste GPX XML
- **Export**: Route Builder → Export GPX → Share/Copy

## URL Schemes

All schemes use `quaydepoof://` and work from Shortcuts, Safari, NFC tags, QR codes.

| Action | Scheme |
|--------|--------|
| Teleport | `quaydepoof://teleport?lat=37.7749&lng=-122.4194&name=SF&jitter=true` |
| Nudge | `quaydepoof://nudge?bearing=90&meters=100&speedKmh=10` |
| Route | `quaydepoof://route?points=37.7749,-122.4194\|37.7849,-122.4094&speedKmh=50&loop=true` |
| Pause | `quaydepoof://pause` |
| Resume | `quaydepoof://resume` |
| Stop | `quaydepoof://stop` |

**Parameters:**
- `lat`, `lng`: Decimal degrees (required for teleport/route)
- `name`: Optional label
- `jitter`: `true`/`false` for micro-jitter
- `bearing`: Degrees (0=N, 90=E)
- `meters`: Distance to move
- `speedKmh`: Speed in km/h
- `points`: Pipe-separated `lat,lng` pairs
- `loop`: `true`/`false`
- `pingPong`: `true`/`false` (route only)

### Shortcuts Examples

**Teleport to Current Location:**
```
Get Current Location → Get Latitude/Longitude →
Open URL: quaydepoof://teleport?lat={lat}&lng={lng}&name=Current%20Location
```

**Simulate Walk Around Block:**
```
Open URL: quaydepoof://route?points=37.7749,-122.4194|37.7759,-122.4194|37.7759,-122.4184|37.7749,-122.4184&speedKmh=5&loop=true
```

## Local HTTP API

Server runs on `http://127.0.0.1:47291` (configurable in Settings).

### Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/health` | Health check |
| GET | `/api/status` | Full simulation snapshot |
| POST | `/api/teleport` | Teleport to coordinate |
| POST | `/api/nudge` | Single nudge movement |
| POST | `/api/route/start` | Start route playback |
| POST | `/api/route/pause` | Pause route |
| POST | `/api/route/resume` | Resume route |
| POST | `/api/stop` | Stop simulation, restore GPS |
| GET | `/api/favorites` | List saved favorites |
| POST | `/api/favorites` | Add favorite |

### cURL Examples

```bash
# Health check
curl http://127.0.0.1:47291/health

# Get status
curl http://127.0.0.1:47291/api/status

# Teleport
curl -X POST http://127.0.0.1:47291/api/teleport \
  -H "Content-Type: application/json" \
  -d '{"lat": 37.7749, "lng": -122.4194, "name": "San Francisco", "jitter": true}'

# Nudge 100m East at 10 km/h
curl -X POST http://127.0.0.1:47291/api/nudge \
  -H "Content-Type: application/json" \
  -d '{"bearing": 90, "meters": 100, "speedKmh": 10}'

# Start route
curl -X POST http://127.0.0.1:47291/api/route/start \
  -H "Content-Type: application/json" \
  -d '{"name": "Loop", "points": [{"lat": 37.7749, "lng": -122.4194}, {"lat": 37.7849, "lng": -122.4094}], "speedKmh": 50, "loop": true}'

# Pause/Resume/Stop
curl -X POST http://127.0.0.1:47291/api/route/pause
curl -X POST http://127.0.0.1:47291/api/route/resume
curl -X POST http://127.0.0.1:47291/api/stop

# Favorites
curl http://127.0.0.1:47291/api/favorites
curl -X POST http://127.0.0.1:47291/api/favorites \
  -H "Content-Type: application/json" \
  -d '{"name": "Home", "lat": 37.7749, "lng": -122.4194}'
```

### Python Example

```python
import requests, json

BASE = "http://127.0.0.1:47291"

# Teleport
requests.post(f"{BASE}/api/teleport", json={
    "lat": 37.7749, "lng": -122.4194, "name": "SF", "jitter": True
})

# Start route
requests.post(f"{BASE}/api/route/start", json={
    "name": "Commute",
    "points": [{"lat": 37.7749, "lng": -122.4194}, {"lat": 37.7849, "lng": -122.4094}],
    "speedKmh": 50, "loop": True
})

# Get status
status = requests.get(f"{BASE}/api/status").json()
print(f"At: {status['coordinate']['formattedCoordinates']}, Speed: {status['speedKmh']} km/h")
```

## Architecture

### LocationProviderSink Protocol

The simulation engine drives a swappable `LocationProviderSink`:

```swift
protocol LocationProviderSink: Sendable {
    func pushLocation(_ coordinate: GeoCoordinate) async
    func clearSimulatedLocation() async
    var sinkName: String { get }
}
```

**Built-in:** `InAppSimulationSink` — broadcasts to UI and API.

**Custom sinks** can be implemented for:
- External hardware (RTK GPS, simulators)
- VPN/tunnel integration
- Network forwarding
- Debug logging

```swift
// Inject custom sink at startup
let customSink = MyCustomSink()
let engine = SimulationEngine(sink: customSink, storage: storage)
```

### Concurrency Model

- **MainActor**: UI, SimulationEngine, StorageManager, LocalControlServer
- **Sendable**: All models (GeoCoordinate, SimulationMode, etc.)
- **Actor-isolated**: NWListener callbacks → MainActor hops
- **Zero data races**: Swift 6 strict concurrency compliance

## iOS Version Compatibility

| iOS Version | Status |
|-------------|--------|
| 18.0 – 18.x | ✅ Minimum deployment target |
| 19.0 – 26.x | ✅ Fully supported |
| 27.0 – 27.1 | ✅ Fully supported |
| **27.2+** | ✅ **Native modern APIs** |
| Future | ✅ Forward-compatible (no deprecated APIs) |

**Modern APIs used:**
- Swift 6 `@Observable` macro
- SwiftUI `Map` (iOS 17+ MapKit)
- `Observation` framework
- Structured concurrency (`async/await`)
- `UniformTypeIdentifiers` for GPX

## Configuration

### Info.plist Keys

| Key | Value |
|-----|-------|
| `CFBundleDisplayName` | Quaydepoof |
| `CFBundleIdentifier` | com.quaydepoof.app |
| `CFBundleURLSchemes` | quaydepoof |
| `NSLocationWhenInUseUsageDescription` | Map centering, route planning, simulation |
| `NSLocationAlwaysAndWhenInUseUsageDescription` | Map centering, route planning, simulation |
| `NSLocalNetworkUsageDescription` | Local HTTP API on 127.0.0.1 |
| `UIUserInterfaceStyle` | Dark |
| `UTImportedTypeDeclarations` | .gpx (public.gpx, org.topografix.gpx) |

### Settings (Persisted)

| Setting | Default | Description |
|---------|---------|-------------|
| Micro-Jitter | Enabled | Adds 0–3m random offset |
| Jitter Radius | 3.0 m | Max jitter distance |
| Heartbeat | 1000 ms | Teleport location refresh |
| Map Style | Standard | Standard/Hybrid/Satellite |
| API Port | 47291 | Local HTTP server port |
| API Enabled | True | Toggle HTTP server |
| Joystick Locked | False | Prevent accidental drag |

## Troubleshooting

### Build Fails
- Ensure `xcodegen` is installed: `brew install xcodegen`
- Ensure Xcode 16+ command line tools: `xcode-select --install`
- Clean build: `rm -rf build Quaydepoof.xcodeproj && ./scripts/build_ipa.sh`

### App Crashes on Launch
- Check iOS version ≥ 18.0
- Verify provisioning profile includes `com.quaydepoof.app`
- Check device logs in Xcode → Window → Devices → Console

### Location Not Updating
- Grant "Always" location permission in Settings
- Ensure "Precise Location" is on
- Tap "Restore Real GPS" in app to reset

### API Not Accessible
- Enable "Local HTTP API" in Settings
- Check port 47291 not in use
- iOS may block localhost from other apps — use Shortcuts or same-app WebView

### Sideload Fails
- Verify IPA is signed with valid certificate
- Trust developer certificate in Settings
- Try AltStore/SideStore for automatic resigning

## License

MIT License — see [LICENSE](LICENSE) for details.

## Credits

Built with:
- Swift 6, SwiftUI, MapKit, CoreLocation
- Network.framework (NWListener)
- Observation framework (@Observable)
- xcodegen for project generation

---

**Quaydepoof** — Your location, your control. 🗺️