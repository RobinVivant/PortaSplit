import AppIntents
import SwiftUI
import WidgetKit

struct PortaSplitTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct PortaSplitTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> PortaSplitTimelineEntry {
        PortaSplitTimelineEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (PortaSplitTimelineEntry) -> Void) {
        if context.isPreview {
            let cached = DeviceStorage.loadWidgetSnapshot() ?? .placeholder
            completion(PortaSplitTimelineEntry(date: Date(), snapshot: cached))
            return
        }
        Task {
            let cached = DeviceStorage.loadWidgetSnapshot()
            if let cached, Date().timeIntervalSince(cached.lastUpdated) < 60 {
                completion(PortaSplitTimelineEntry(date: Date(), snapshot: cached))
            } else {
                let fresh = await PortaSplitWidgetClient.shared.refreshSnapshot()
                completion(PortaSplitTimelineEntry(date: Date(), snapshot: fresh))
            }
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<PortaSplitTimelineEntry>) -> Void) {
        Task {
            let snapshot = await PortaSplitWidgetClient.shared.refreshSnapshot()
            let now = Date()
            let nextRefresh = now.addingTimeInterval(15 * 60)
            let entry = PortaSplitTimelineEntry(date: now, snapshot: snapshot)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }
}

struct PortaSplitHomeWidget: Widget {
    let kind = "com.robinvivant.portasplit.widget.home"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PortaSplitTimelineProvider()) { entry in
            PortaSplitWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("PortaSplit")
        .description("Control power, target temperature, and mode for your Midea PortaSplit over local Wi-Fi.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline,
        ])
    }
}

private enum WidgetModePalette {
    static func accent(powerOn: Bool, mode: OperationalMode) -> Color {
        guard powerOn else { return Color(red: 0.48, green: 0.56, blue: 0.68) }
        switch mode {
        case .cool: return Color(red: 0.14, green: 0.72, blue: 0.98)
        case .heat: return Color(red: 1.00, green: 0.46, blue: 0.18)
        case .dry, .smartDry: return Color(red: 0.24, green: 0.78, blue: 0.72)
        case .fanOnly: return Color(red: 0.34, green: 0.80, blue: 0.64)
        case .auto: return Color(red: 0.46, green: 0.52, blue: 0.98)
        }
    }

    static func backgroundGradient(powerOn: Bool, mode: OperationalMode, colorScheme: ColorScheme) -> LinearGradient {
        let isDark = colorScheme == .dark
        let top: Color
        let bottom: Color
        if !powerOn {
            top = isDark ? Color(red: 0.08, green: 0.10, blue: 0.15) : Color(red: 0.90, green: 0.92, blue: 0.96)
            bottom = isDark ? Color(red: 0.05, green: 0.07, blue: 0.11) : Color(red: 0.82, green: 0.86, blue: 0.92)
        } else {
            switch mode {
            case .cool:
                top = isDark ? Color(red: 0.05, green: 0.18, blue: 0.34) : Color(red: 0.80, green: 0.93, blue: 1.00)
                bottom = isDark ? Color(red: 0.03, green: 0.09, blue: 0.19) : Color(red: 0.68, green: 0.87, blue: 0.98)
            case .heat:
                top = isDark ? Color(red: 0.32, green: 0.12, blue: 0.06) : Color(red: 1.00, green: 0.89, blue: 0.80)
                bottom = isDark ? Color(red: 0.16, green: 0.06, blue: 0.04) : Color(red: 0.98, green: 0.79, blue: 0.66)
            case .dry, .smartDry:
                top = isDark ? Color(red: 0.06, green: 0.23, blue: 0.26) : Color(red: 0.82, green: 0.96, blue: 0.94)
                bottom = isDark ? Color(red: 0.03, green: 0.11, blue: 0.14) : Color(red: 0.70, green: 0.91, blue: 0.88)
            case .fanOnly:
                top = isDark ? Color(red: 0.06, green: 0.24, blue: 0.19) : Color(red: 0.84, green: 0.97, blue: 0.91)
                bottom = isDark ? Color(red: 0.03, green: 0.11, blue: 0.09) : Color(red: 0.72, green: 0.92, blue: 0.84)
            case .auto:
                top = isDark ? Color(red: 0.12, green: 0.16, blue: 0.36) : Color(red: 0.85, green: 0.89, blue: 1.00)
                bottom = isDark ? Color(red: 0.06, green: 0.08, blue: 0.20) : Color(red: 0.75, green: 0.82, blue: 0.98)
            }
        }
        return LinearGradient(colors: [top, bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct PortaSplitWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.colorScheme) private var colorScheme

    let snapshot: WidgetSnapshot

    private var accentColor: Color {
        WidgetModePalette.accent(powerOn: snapshot.powerOn, mode: snapshot.mode)
    }

    var body: some View {
        content
            .containerBackground(for: .widget) {
                if renderingMode == .fullColor {
                    WidgetModePalette.backgroundGradient(
                        powerOn: snapshot.powerOn,
                        mode: snapshot.mode,
                        colorScheme: colorScheme
                    )
                } else {
                    Color.clear
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        if !snapshot.isPaired {
            unpairedView
        } else {
            switch family {
            case .systemSmall:
                smallView
            case .systemMedium:
                mediumView
            case .accessoryCircular:
                accessoryCircularView
            case .accessoryRectangular:
                accessoryRectangularView
            case .accessoryInline:
                accessoryInlineView
            default:
                mediumView
            }
        }
    }

    private var unpairedView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "air.conditioner.horizontal")
                .font(.title2)
                .foregroundStyle(.secondary)
                .widgetAccentable()
            Text("PortaSplit")
                .font(.headline)
            Text("Open app to pair on Wi-Fi")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Top bar
            HStack(spacing: 5) {
                Image(systemName: snapshot.powerOn ? snapshot.mode.symbolName : "power")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(snapshot.powerOn ? accentColor : .secondary)
                    .widgetAccentable()

                Text(snapshot.displayName)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)

                Spacer(minLength: 2)

                statusBadge
            }

            Spacer(minLength: 0)

            // Hero Target Temperature
            Text(TemperatureFormatter.formatTarget(snapshot.targetTemperature, useFahrenheit: snapshot.useFahrenheit))
                .font(.system(size: 38, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(snapshot.powerOn ? .primary : .secondary)
                .widgetAccentable()
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            // Indoor / Outdoor temps
            HStack(spacing: 6) {
                Text("In \(TemperatureFormatter.formatSensor(snapshot.indoorTemperature, useFahrenheit: snapshot.useFahrenheit))")
                if let outTemp = snapshot.outdoorTemperature {
                    Text("· Out \(TemperatureFormatter.formatSensor(outTemp, useFahrenheit: snapshot.useFahrenheit))")
                }
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .lineLimit(1)

            Spacer(minLength: 2)

            // Interactive bottom controls
            HStack(spacing: 6) {
                Button(intent: AdjustTemperatureIntent(delta: -0.5)) {
                    Image(systemName: "minus")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.bordered)
                .tint(.secondary)

                Button(intent: TogglePowerIntent()) {
                    Image(systemName: "power")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.borderedProminent)
                .tint(snapshot.powerOn ? accentColor : .secondary.opacity(0.45))

                Button(intent: AdjustTemperatureIntent(delta: 0.5)) {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.bordered)
                .tint(.secondary)
            }
            .controlSize(.mini)
        }
    }

    private var mediumView: some View {
        HStack(spacing: 14) {
            // Left: Primary status & temperature stepper
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: snapshot.powerOn ? snapshot.mode.symbolName : "power")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(snapshot.powerOn ? accentColor : .secondary)
                        .widgetAccentable()

                    Text(snapshot.displayName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    statusBadge
                }

                Spacer(minLength: 0)

                Text(TemperatureFormatter.formatTarget(snapshot.targetTemperature, useFahrenheit: snapshot.useFahrenheit))
                    .font(.system(size: 42, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(snapshot.powerOn ? .primary : .secondary)
                    .widgetAccentable()
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                HStack(spacing: 8) {
                    Label(
                        TemperatureFormatter.formatSensor(snapshot.indoorTemperature, useFahrenheit: snapshot.useFahrenheit),
                        systemImage: "thermometer.medium"
                    )
                    if let out = snapshot.outdoorTemperature {
                        Label(
                            TemperatureFormatter.formatSensor(out, useFahrenheit: snapshot.useFahrenheit),
                            systemImage: "thermometer.sun.fill"
                        )
                    }
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)

                Spacer(minLength: 2)

                HStack(spacing: 6) {
                    Button(intent: AdjustTemperatureIntent(delta: -0.5)) {
                        Image(systemName: "minus")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .buttonStyle(.bordered)

                    Button(intent: TogglePowerIntent()) {
                        Image(systemName: "power")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(snapshot.powerOn ? accentColor : .secondary.opacity(0.45))
                    .accessibilityLabel(snapshot.powerOn ? "Turn Off" : "Turn On")

                    Button(intent: AdjustTemperatureIntent(delta: 0.5)) {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.mini)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Right: Mode grid + refresh footer
            VStack(spacing: 8) {
                let gridModes: [OperationalMode] = [.cool, .heat, .dry, .fanOnly]
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(gridModes) { mode in
                        let selected = snapshot.powerOn && snapshot.mode == mode
                        Button(intent: SetModeIntent(mode: mode)) {
                            VStack(spacing: 3) {
                                Image(systemName: mode.symbolName)
                                    .font(.caption.weight(.semibold))
                                Text(mode.title)
                                    .font(.caption2.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, minHeight: 40)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(
                            selected
                                ? WidgetModePalette.accent(powerOn: true, mode: mode)
                                : Color.primary.opacity(0.10)
                        )
                        .foregroundStyle(selected ? .white : .primary)
                    }
                }

                HStack(spacing: 6) {
                    if snapshot.ieco {
                        miniPill("iECO")
                    }
                    if snapshot.outSilent {
                        miniPill("Quiet")
                    }
                    if !snapshot.isReachable && !snapshot.isDemoMode {
                        miniPill("Offline")
                    }
                    Spacer(minLength: 0)
                    Button(intent: RefreshWidgetIntent()) {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption2.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }
            .frame(width: 138)
        }
    }

    private var accessoryCircularView: some View {
        let span = max(1.0, snapshot.maxTemperature - snapshot.minTemperature)
        let progress = min(1.0, max(0.0, (snapshot.targetTemperature - snapshot.minTemperature) / span))
        return Gauge(value: progress) {
            Image(systemName: snapshot.powerOn ? snapshot.mode.symbolName : "power")
        } currentValueLabel: {
            Text(TemperatureFormatter.formatTarget(snapshot.targetTemperature, useFahrenheit: snapshot.useFahrenheit))
                .font(.system(.caption, design: .rounded, weight: .bold))
                .monospacedDigit()
        }
        .gaugeStyle(.accessoryCircular)
        .widgetAccentable()
    }

    private var accessoryRectangularView: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: snapshot.powerOn ? snapshot.mode.symbolName : "power")
                    .font(.caption2.weight(.bold))
                Text(snapshot.displayName)
                    .font(.caption2.weight(.semibold))
                Spacer()
                Text(snapshot.powerOn ? (snapshot.activeWatts.map { "\(Int($0.rounded()))W" } ?? snapshot.mode.title) : "Off")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(TemperatureFormatter.formatTarget(snapshot.targetTemperature, useFahrenheit: snapshot.useFahrenheit))
                .font(.system(.title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .widgetAccentable()
            Text("In \(TemperatureFormatter.formatSensor(snapshot.indoorTemperature, useFahrenheit: snapshot.useFahrenheit))")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var accessoryInlineView: some View {
        let target = TemperatureFormatter.formatTarget(snapshot.targetTemperature, useFahrenheit: snapshot.useFahrenheit)
        let indoor = TemperatureFormatter.formatSensor(snapshot.indoorTemperature, useFahrenheit: snapshot.useFahrenheit)
        return Label {
            Text(snapshot.powerOn ? "\(target) · In \(indoor)" : "Off · In \(indoor)")
        } icon: {
            Image(systemName: snapshot.powerOn ? snapshot.mode.symbolName : "power")
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if !snapshot.isReachable && !snapshot.isDemoMode {
            Image(systemName: "wifi.slash")
                .font(.caption2)
                .foregroundStyle(.secondary)
        } else if snapshot.powerOn, let watts = snapshot.activeWatts {
            Text("\(Int(watts.rounded()))W")
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
        } else {
            Text(snapshot.powerOn ? snapshot.mode.title : "Off")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }

    private func miniPill(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.08), in: Capsule())
    }
}
