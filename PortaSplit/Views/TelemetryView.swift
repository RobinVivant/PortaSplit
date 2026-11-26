import Charts
import SwiftUI

struct TelemetryView: View {
    @Environment(PortaSplitStore.self) private var store

    private var accentColor: Color {
        ModeTheme.accent(powerOn: store.state.powerOn, mode: store.state.mode)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    powerHeroCard
                    powerChartCard
                    thermalCircuitSection
                    inverterHardwareSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await store.syncNow(includeExtended: true)
            }
            .navigationTitle("Telemetry")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await store.syncNow(includeExtended: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(store.isSyncing)
                }
            }
        }
    }

    private var powerHeroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Energy & Load", systemImage: "bolt.fill")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(store.preferences.energyFormat == .binary ? "Binary" : "BCD")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .glassEffect(.regular, in: Capsule())
            }

            HStack(spacing: 12) {
                statBlock(
                    title: "Real-Time",
                    value: store.activeWatts.map { "\(Int($0.rounded())) W" } ?? "--",
                    highlight: true
                )
                statBlock(
                    title: "Session",
                    value: store.sessionEnergyKWh.map { String(format: "%.2f kWh", $0) } ?? "--"
                )
                statBlock(
                    title: "Lifetime",
                    value: store.totalEnergyKWh.map { String(format: "%.1f kWh", $0) } ?? "--"
                )
            }
        }
        .padding(16)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func statBlock(title: String, value: String, highlight: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(highlight ? .title3.weight(.bold) : .headline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(highlight ? accentColor : .primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var powerChartCard: some View {
        let powerPoints = store.samples.compactMap { sample -> (Date, Double)? in
            guard let w = sample.watts else { return nil }
            return (sample.timestamp, w)
        }

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Power Draw Trend", systemImage: "chart.xyaxis.line")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(powerPoints.count) samples")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if powerPoints.count >= 2 {
                Chart {
                    ForEach(Array(powerPoints.enumerated()), id: \.offset) { _, point in
                        AreaMark(
                            x: .value("Time", point.0),
                            y: .value("Watts", point.1)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [accentColor.opacity(0.35), accentColor.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .interpolationMethod(.catmullRom)

                        LineMark(
                            x: .value("Time", point.0),
                            y: .value("Watts", point.1)
                        )
                        .foregroundStyle(accentColor)
                        .lineStyle(StrokeStyle(lineWidth: 2.2))
                        .interpolationMethod(.catmullRom)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { val in
                        AxisGridLine().foregroundStyle(Color.primary.opacity(0.08))
                        AxisValueLabel {
                            if let watts = val.as(Double.self) {
                                Text("\(Int(watts))W")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .chartXAxis(.hidden)
                .frame(height: 150)
            } else {
                Text("Live wattage samples accumulate automatically while the app is open.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 84, alignment: .center)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(16)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var thermalCircuitSection: some View {
        let useF = store.preferences.useFahrenheit
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

        return VStack(alignment: .leading, spacing: 10) {
            Text("Thermal Sensors")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            LazyVGrid(columns: columns, spacing: 10) {
                sensorTile(
                    icon: "house.fill",
                    title: "Indoor Ambient",
                    value: TemperatureFormatter.formatSensor(store.state.indoorTemperature, useFahrenheit: useF)
                )
                sensorTile(
                    icon: "sun.max.fill",
                    title: "Outdoor Ambient",
                    value: TemperatureFormatter.formatSensor(store.state.outdoorTemperature, useFahrenheit: useF)
                )
                sensorTile(
                    icon: "snowflake",
                    title: "Indoor Coil (T2)",
                    value: TemperatureFormatter.formatSensor(store.telemetry.indoorCoilTemperature, useFahrenheit: useF)
                )
                sensorTile(
                    icon: "flame",
                    title: "Outdoor Coil (T3)",
                    value: TemperatureFormatter.formatSensor(store.telemetry.outdoorCoilTemperature, useFahrenheit: useF)
                )
                sensorTile(
                    icon: "gauge.high",
                    title: "Discharge Pipe",
                    value: store.telemetry.dischargePipeTemperature.map {
                        TemperatureFormatter.formatSensor(Double($0), useFahrenheit: useF)
                    } ?? "--"
                )
                sensorTile(
                    icon: "humidity.fill",
                    title: "Indoor Humidity",
                    value: store.state.indoorHumidity.map { "\($0)%" } ?? "--"
                )
            }
        }
    }

    private func sensorTile(icon: String, title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var inverterHardwareSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Inverter & Hardware", systemImage: "cpu.fill")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if !store.preferences.extendedTelemetryEnabled {
                    Text("Extended off")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            diagnosticRow(
                "Compressor Frequency",
                value: formattedCompressorHz
            )
            diagnosticRow(
                "Electrical",
                value: formattedElectrical
            )
            diagnosticRow(
                "Indoor / Outdoor Fan",
                value: formattedFanRPMs
            )
            diagnosticRow(
                "Condensate Water Pump",
                value: store.telemetry.waterPumpRunning.map { $0 ? "Running" : "Idle" } ?? "--",
                accent: store.telemetry.waterPumpRunning == true ? .cyan : nil
            )
            diagnosticRow(
                "Defrost",
                value: store.telemetry.defrostActive.map { $0 ? "Active" : "Normal" } ?? "--",
                accent: store.telemetry.defrostActive == true ? .orange : nil
            )
            if let angle = store.telemetry.verticalLouversAngle {
                diagnosticRow("Vertical Louver Angle", value: "\(angle)°")
            }
            diagnosticRow(
                "Error Code",
                value: store.state.errorCode == 0 ? "None (0)" : "Code \(store.state.errorCode)",
                accent: store.state.errorCode == 0 ? .green : .red
            )
        }
        .padding(16)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func diagnosticRow(_ label: String, value: String, accent: Color? = nil) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(accent ?? .primary)
        }
    }

    private var formattedCompressorHz: String {
        switch (store.telemetry.compressorFrequency, store.telemetry.targetCompressorFrequency) {
        case (.some(let actual), .some(let target)):
            return "\(actual) Hz (target \(target) Hz)"
        case (.some(let actual), .none):
            return "\(actual) Hz"
        default:
            return "--"
        }
    }

    private var formattedElectrical: String {
        let amps = store.telemetry.compressorCurrent.map { "\($0) A" }
        let volts = store.telemetry.compressorVoltage.map { "\($0) V" }
        let parts = [volts, amps].compactMap { $0 }
        return parts.isEmpty ? "--" : parts.joined(separator: " • ")
    }

    private var formattedFanRPMs: String {
        let indoor = store.telemetry.indoorFanSpeedRPM.map { "\($0)" } ?? "--"
        let outdoor = store.telemetry.outdoorFanSpeedRPM.map { "\($0)" } ?? "--"
        return "\(indoor) / \(outdoor) RPM"
    }
}
