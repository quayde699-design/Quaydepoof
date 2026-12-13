import SwiftUI
import Observation

struct FloatingJoystickView: View {
    @Binding var isPresented: Bool
    @EnvironmentObject var simulationEngine: SimulationEngine
    @EnvironmentObject var storageManager: StorageManager

    @State private var dragOffset: CGSize = .zero
    @State private var isDragging = false
    @State private var joystickPosition: CGPoint = CGPoint(x: 100, y: UIScreen.main.bounds.height - 200)
    @State private var showSpeedPresets = true

    private let baseRadius: CGFloat = 100
    private let knobRadius: CGFloat = 40

    var body: some View {
        ZStack {
            // Background tap to dismiss
            Color.black.opacity(0.01)
                .ignoresSafeArea()
                .onTapGesture {
                    if !isDragging {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            isPresented = false
                        }
                    }
                }

            // Joystick base
            ZStack {
                // Outer ring
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: baseRadius * 2, height: baseRadius * 2)
                    .overlay(
                        Circle()
                            .stroke(.white.opacity(0.2), lineWidth: 2)
                    )
                    .shadow(radius: 10)

                // Compass marks
                ForEach(0..<8) { i in
                    let angle = Double(i) * 45.0
                    CompassMark(angle: angle)
                }

                // Cardinal directions
                ForEach(["N", "E", "S", "W"], id: \.self) { direction in
                    let angle = directionAngle(direction)
                    Text(direction)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .offset(
                            x: cos(angle * .pi / 180) * (baseRadius - 20),
                            y: sin(angle * .pi / 180) * (baseRadius - 20)
                        )
                }

                // Knob
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.blue, .purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: knobRadius * 2, height: knobRadius * 2)
                    .shadow(color: .blue.opacity(0.5), radius: 8, x: 0, y: 4)
                    .overlay(
                        Circle()
                            .stroke(.white.opacity(0.3), lineWidth: 1)
                    )
                    .offset(dragOffset)
                    .scaleEffect(isDragging ? 1.1 : 1.0)
                    .animation(.spring(response: 0.2, dampingFraction: 0.6), value: isDragging)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                isDragging = true
                                let distance = sqrt(value.translation.width * value.translation.width +
                                                    value.translation.height * value.translation.height)
                                let clampedDistance = min(distance, baseRadius - knobRadius)
                                let angle = atan2(value.translation.height, value.translation.width)

                                dragOffset = CGSize(
                                    width: cos(angle) * clampedDistance,
                                    height: sin(angle) * clampedDistance
                                )

                                updateJoystick(angle: angle, distance: clampedDistance)
                            }
                            .onEnded { _ in
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    isDragging = false
                                    dragOffset = .zero
                                }
                                simulationEngine.clearJoystick()
                            }
                    )

                // Center indicator
                Circle()
                    .fill(.white.opacity(0.1))
                    .frame(width: 8, height: 8)
            }
            .position(joystickPosition)
            .gesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { value in
                        if !storageManager.settings.joystickLocked {
                            joystickPosition = CGPoint(
                                x: max(baseRadius + 20, min(UIScreen.main.bounds.width - baseRadius - 20, value.location.x)),
                                y: max(baseRadius + 100, min(UIScreen.main.bounds.height - baseRadius - 100, value.location.y))
                            )
                        }
                    }
            )

            // Speed presets panel
            if showSpeedPresets {
                VStack {
                    Spacer()
                    HStack(spacing: 12) {
                        ForEach(SpeedPreset.allCases.filter { $0 != .custom(0) }.prefix(3)) { preset in
                            SpeedPresetButton(preset: preset) {
                                applySpeedPreset(preset)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Lock toggle
            VStack {
                HStack {
                    Spacer()
                    Button(action: {
                        storageManager.updateSettings(AppSettings(
                            microJitterEnabled: storageManager.settings.microJitterEnabled,
                            microJitterRadiusMeters: storageManager.settings.microJitterRadiusMeters,
                            heartbeatIntervalMs: storageManager.settings.heartbeatIntervalMs,
                            mapStyle: storageManager.settings.mapStyle,
                            apiPort: storageManager.settings.apiPort,
                            apiEnabled: storageManager.settings.apiEnabled,
                            joystickLocked: !storageManager.settings.joystickLocked
                        ))
                    }) {
                        Image(systemName: storageManager.settings.joystickLocked ? "lock.fill" : "lock.open")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(.primary)
                            .padding(10)
                            .background(
                                Circle()
                                    .fill(.ultraThinMaterial)
                                    .overlay(Circle().stroke(.white.opacity(0.1), lineWidth: 1))
                            )
                    }
                    .padding(.trailing, 20)
                    .padding(.top, 60)
                }
                Spacer()
            }
        }
        .onAppear {
            // Position joystick in bottom-left by default
            joystickPosition = CGPoint(x: 120, y: UIScreen.main.bounds.height - 220)
        }
    }

    // MARK: - Helpers

    private func directionAngle(_ direction: String) -> Double {
        switch direction {
        case "N": return -90
        case "E": return 0
        case "S": return 90
        case "W": return 180
        default: return 0
        }
    }

    private func updateJoystick(angle: Double, distance: CGFloat) {
        let bearing = (angle * 180 / .pi + 90).truncatingRemainder(dividingBy: 360)
        let maxSpeed = 50.0 // km/h at full deflection
        let speed = (distance / (baseRadius - knobRadius)) * maxSpeed

        if speed > 1 {
            simulationEngine.setJoystick(bearingDeg: bearing, speedKmh: speed)
        } else {
            simulationEngine.clearJoystick()
        }
    }

    private func applySpeedPreset(_ preset: SpeedPreset) {
        guard isDragging else { return }
        let angle = atan2(dragOffset.height, dragOffset.width)
        let bearing = (angle * 180 / .pi + 90).truncatingRemainder(dividingBy: 360)
        simulationEngine.setJoystick(bearingDeg: bearing, speedKmh: preset.kmh)
    }
}

// MARK: - Compass Mark

struct CompassMark: View {
    let angle: Double

    var body: some View {
        let isCardinal = angle.truncatingRemainder(dividingBy: 90) == 0
        let length = isCardinal ? 20.0 : 10.0
        let width = isCardinal ? 2.0 : 1.0

        Rectangle()
            .fill(.white.opacity(isCardinal ? 0.4 : 0.2))
            .frame(width: width, height: length)
            .offset(y: -100 + length / 2)
            .rotationEffect(.degrees(angle))
    }
}

// MARK: - Speed Preset Button

struct SpeedPresetButton: View {
    let preset: SpeedPreset
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text(preset.shortName)
                    .font(.system(size: 12, weight: .bold))
                Text("\(Int(preset.kmh)) km/h")
                    .font(.system(size: 10))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay(Capsule().stroke(.white.opacity(0.1), lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }
}