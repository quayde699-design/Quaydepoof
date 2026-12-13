import SwiftUI
import Observation

struct HUDStatusPill: View {
    @EnvironmentObject var simulationEngine: SimulationEngine

    var body: some View {
        if simulationEngine.isSimulating {
            HStack(spacing: 12) {
                // Mode indicator
                Circle()
                    .fill(modeColor)
                    .frame(width: 10, height: 10)
                    .overlay(
                        Circle()
                            .stroke(modeColor, lineWidth: 2)
                            .scaleEffect(simulationEngine.isPaused ? 1 : 1.5)
                            .opacity(simulationEngine.isPaused ? 1 : 0)
                            .animation(
                                simulationEngine.isPaused ? .none : .easeInOut(duration: 1).repeatForever(autoreverses: true),
                                value: simulationEngine.isPaused
                            )
                    )

                // Mode name
                Text(simulationEngine.modeDisplayName)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Divider()
                    .frame(height: 20)

                // Coordinates
                Text(simulationEngine.coordinateDisplayString)
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Divider()
                    .frame(height: 20)

                // Speed
                HStack(spacing: 4) {
                    Image(systemName: "speedometer")
                        .font(.system(size: 11))
                    Text(simulationEngine.speedDisplayString)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                }
                .foregroundStyle(.secondary)

                Spacer()

                // Stop button
                Button(action: {
                    simulationEngine.stopAndRestoreRealGPS()
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "location.slash")
                            .font(.system(size: 12, weight: .semibold))
                        Text("Restore GPS")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(.red.gradient)
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay(
                        Capsule()
                            .stroke(.white.opacity(0.1), lineWidth: 1)
                    )
            )
            .shadow(color: .black.opacity(0.3), radius: 8, x: 0, y: 4)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private var modeColor: Color {
        switch simulationEngine.mode {
        case .idle: return .gray
        case .teleported: return .blue
        case .joystick: return .green
        case .route: return simulationEngine.isPaused ? .orange : .purple
        }
    }
}