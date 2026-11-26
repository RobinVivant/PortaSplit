import SwiftUI

struct TemperatureDialView: View {
    let targetTemperature: Double
    let minTemperature: Double
    let maxTemperature: Double
    let indoorTemperature: Double?
    let powerOn: Bool
    let mode: OperationalMode
    let useFahrenheit: Bool
    let activeWatts: Double?
    let onChange: (Double) -> Void
    let onStep: (Double) -> Void

    @State private var isDragging = false

    private let dialSize: CGFloat = 276
    private let trackWidth: CGFloat = 20

    private var accentColor: Color {
        ModeTheme.accent(powerOn: powerOn, mode: mode)
    }

    private var gradientColors: [Color] {
        ModeTheme.gradientColors(powerOn: powerOn, mode: mode)
    }

    private var normalizedProgress: Double {
        let span = max(1.0, maxTemperature - minTemperature)
        return min(1.0, max(0.0, (targetTemperature - minTemperature) / span))
    }

    private var indoorProgress: Double? {
        guard let indoorTemperature else { return nil }
        let span = max(1.0, maxTemperature - minTemperature)
        return min(1.0, max(0.0, (indoorTemperature - minTemperature) / span))
    }

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                // Tick marks around the 270° arc
                ForEach(0...28, id: \.self) { index in
                    let fraction = Double(index) / 28.0
                    let isMajor = index % 4 == 0
                    Capsule()
                        .fill(
                            fraction <= normalizedProgress && powerOn
                                ? accentColor.opacity(isMajor ? 0.85 : 0.45)
                                : Color.primary.opacity(isMajor ? 0.22 : 0.10)
                        )
                        .frame(width: isMajor ? 2.5 : 1.5, height: isMajor ? 10 : 6)
                        .offset(y: -(dialSize / 2) + 2)
                        .rotationEffect(.degrees(-135 + fraction * 270))
                }

                // Base 270° track
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(
                        Color.primary.opacity(0.10),
                        style: StrokeStyle(lineWidth: trackWidth, lineCap: .round)
                    )
                    .frame(width: dialSize - 34, height: dialSize - 34)
                    .rotationEffect(.degrees(135))

                // Active gradient arc
                Circle()
                    .trim(from: 0, to: max(0.004, 0.75 * normalizedProgress))
                    .stroke(
                        AngularGradient(
                            colors: gradientColors,
                            center: .center,
                            startAngle: .degrees(135),
                            endAngle: .degrees(405)
                        ),
                        style: StrokeStyle(lineWidth: trackWidth, lineCap: .round)
                    )
                    .frame(width: dialSize - 34, height: dialSize - 34)
                    .rotationEffect(.degrees(135))
                    .shadow(color: powerOn ? accentColor.opacity(0.35) : .clear, radius: 10)
                    .animation(isDragging ? nil : .spring(response: 0.3, dampingFraction: 0.82), value: normalizedProgress)

                // Current indoor temperature marker dot on the arc
                if let indoorProgress {
                    let angleRad = (135.0 + indoorProgress * 270.0) * .pi / 180.0
                    let radius = (dialSize - 34) / 2
                    Circle()
                        .fill(.white.opacity(0.92))
                        .frame(width: 7, height: 7)
                        .shadow(color: .black.opacity(0.35), radius: 2)
                        .offset(
                            x: cos(angleRad) * radius,
                            y: sin(angleRad) * radius
                        )
                }

                // Draggable thumb knob
                let thumbAngleRad = (135.0 + normalizedProgress * 270.0) * .pi / 180.0
                let radius = (dialSize - 34) / 2
                Circle()
                    .fill(.ultraThinMaterial)
                    .overlay(
                        Circle()
                            .strokeBorder(.white.opacity(0.8), lineWidth: 2.5)
                    )
                    .overlay(
                        Circle()
                            .fill(accentColor)
                            .padding(6)
                    )
                    .frame(width: isDragging ? 30 : 26, height: isDragging ? 30 : 26)
                    .shadow(color: .black.opacity(0.28), radius: 6, y: 2)
                    .offset(
                        x: cos(thumbAngleRad) * radius,
                        y: sin(thumbAngleRad) * radius
                    )
                    .animation(.spring(response: 0.2, dampingFraction: 0.75), value: isDragging)

                // Center Liquid Glass medallion
                VStack(spacing: 4) {
                    HStack(spacing: 5) {
                        Image(systemName: mode.symbolName)
                            .font(.caption.weight(.semibold))
                        Text(powerOn ? mode.title.uppercased() : "STANDBY")
                            .font(.caption2.weight(.bold))
                            .tracking(1.1)
                    }
                    .foregroundStyle(powerOn ? accentColor : .secondary)

                    Text(TemperatureFormatter.formatTarget(targetTemperature, useFahrenheit: useFahrenheit))
                        .font(.system(size: 58, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: targetTemperature))
                        .foregroundStyle(powerOn ? .primary : .secondary)

                    HStack(spacing: 10) {
                        Label(
                            TemperatureFormatter.formatSensor(indoorTemperature, useFahrenheit: useFahrenheit),
                            systemImage: "thermometer.medium"
                        )
                        if let activeWatts, powerOn {
                            Label("\(Int(activeWatts.rounded())) W", systemImage: "bolt.fill")
                        }
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                }
                .frame(width: dialSize - 92, height: dialSize - 92)
                .glassEffect(.regular, in: Circle())
            }
            .frame(width: dialSize, height: dialSize)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isDragging = true
                        updateTemperature(from: value.location)
                    }
                    .onEnded { _ in
                        isDragging = false
                    }
            )
            .sensoryFeedback(.selection, trigger: targetTemperature)

            // Precision +/- 0.5° stepper bar
            GlassEffectContainer(spacing: 16) {
                HStack(spacing: 16) {
                    Button {
                        onStep(-0.5)
                    } label: {
                        Image(systemName: "minus")
                            .font(.title3.weight(.semibold))
                            .frame(width: 54, height: 46)
                    }
                    .glassEffect(.regular.interactive(), in: Capsule())
                    .disabled(targetTemperature <= minTemperature)
                    .accessibilityLabel("Decrease target temperature")

                    Text("\(TemperatureFormatter.formatTarget(minTemperature, useFahrenheit: useFahrenheit)) – \(TemperatureFormatter.formatTarget(maxTemperature, useFahrenheit: useFahrenheit))")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: Capsule())

                    Button {
                        onStep(0.5)
                    } label: {
                        Image(systemName: "plus")
                            .font(.title3.weight(.semibold))
                            .frame(width: 54, height: 46)
                    }
                    .glassEffect(.regular.interactive(), in: Capsule())
                    .disabled(targetTemperature >= maxTemperature)
                    .accessibilityLabel("Increase target temperature")
                }
            }
        }
    }

    private func updateTemperature(from location: CGPoint) {
        let center = CGPoint(x: dialSize / 2, y: dialSize / 2)
        let dx = location.x - center.x
        let dy = location.y - center.y
        let distance = hypot(dx, dy)
        // Ignore accidental taps near the dead center medallion
        guard distance >= 46 else { return }

        var angleDeg = atan2(dy, dx) * 180.0 / .pi
        if angleDeg < 0 { angleDeg += 360.0 }

        var relative = angleDeg - 135.0
        if relative < 0 { relative += 360.0 }

        let clampedProgress: Double
        if relative <= 270.0 {
            clampedProgress = relative / 270.0
        } else if relative < 315.0 {
            clampedProgress = 1.0
        } else {
            clampedProgress = 0.0
        }

        let rawTemp = minTemperature + clampedProgress * (maxTemperature - minTemperature)
        let stepped = (rawTemp * 2.0).rounded() / 2.0
        let finalTemp = min(maxTemperature, max(minTemperature, stepped))
        onChange(finalTemp)
    }
}
