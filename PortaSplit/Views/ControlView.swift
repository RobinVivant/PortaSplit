import SwiftUI

struct ControlView: View {
    @Environment(PortaSplitStore.self) private var store
    @State private var confirmSelfClean = false
    @Namespace private var modeNamespace

    private var accentColor: Color {
        ModeTheme.accent(powerOn: store.state.powerOn, mode: store.state.mode)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    statusHeaderCard

                    if let error = store.lastErrorMessage, !store.isDemoMode {
                        errorBanner(error)
                    }

                    if store.state.filterAlert {
                        filterBanner
                    }

                    TemperatureDialView(
                        targetTemperature: store.state.targetTemperature,
                        minTemperature: store.capabilities.minTemperature,
                        maxTemperature: store.capabilities.maxTemperature,
                        indoorTemperature: store.state.indoorTemperature,
                        powerOn: store.state.powerOn,
                        mode: store.state.mode,
                        useFahrenheit: store.preferences.useFahrenheit,
                        activeWatts: store.activeWatts,
                        onChange: { store.setTargetTemperature($0) },
                        onStep: { store.stepTargetTemperature(by: $0) }
                    )
                    .padding(.vertical, 4)

                    powerButtonRow

                    modeSelectorBar

                    fanControlCard

                    quickActionsSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await store.syncNow(includeExtended: store.preferences.extendedTelemetryEnabled)
            }
            .navigationTitle(store.pairedDevice?.displayName ?? "PortaSplit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    connectionPill
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if store.isSyncing || store.isApplying {
                        ProgressView()
                            .controlSize(.small)
                    } else if store.isDemoMode {
                        Button("Pair Real") {
                            store.showingSetupSheet = true
                        }
                        .font(.caption.weight(.semibold))
                    } else {
                        Button {
                            Task {
                                await store.syncNow(includeExtended: store.preferences.extendedTelemetryEnabled)
                            }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .accessibilityLabel("Refresh unit state")
                    }
                }
            }
            .confirmationDialog(
                "Start Self-Clean Cycle?",
                isPresented: $confirmSelfClean,
                titleVisibility: .visible
            ) {
                Button("Start Self-Clean") {
                    store.startSelfClean()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Self-Clean freezes and dries the indoor evaporator coil for ~30 minutes.")
            }
        }
    }

    private var connectionPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(statusDotColor)
                .frame(width: 8, height: 8)
            Text(store.connectionStatus.badgeTitle)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .glassEffect(.regular, in: Capsule())
    }

    private var statusDotColor: Color {
        switch store.connectionStatus {
        case .connected: return .green
        case .demo: return .cyan
        case .connecting, .reconnecting: return .orange
        case .disconnected, .error: return .red
        }
    }

    private var statusHeaderCard: some View {
        HStack(spacing: 12) {
            metricPill(
                icon: "thermometer.medium",
                title: "Indoor",
                value: TemperatureFormatter.formatSensor(store.state.indoorTemperature, useFahrenheit: store.preferences.useFahrenheit)
            )
            metricPill(
                icon: "thermometer.sun.fill",
                title: "Outdoor",
                value: TemperatureFormatter.formatSensor(store.state.outdoorTemperature, useFahrenheit: store.preferences.useFahrenheit)
            )
            metricPill(
                icon: "bolt.fill",
                title: "Power",
                value: store.activeWatts.map { "\(Int($0.rounded())) W" } ?? "--"
            )
        }
    }

    private func metricPill(icon: String, title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .foregroundStyle(.primary)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button("Retry") {
                Task { await store.reconnectAndSync() }
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.glass)
        }
        .padding(12)
        .glassEffect(.regular.tint(.orange.opacity(0.2)), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var filterBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text("Filter cleaning reminder active on unit")
                .font(.caption.weight(.medium))
            Spacer()
        }
        .padding(12)
        .glassEffect(.regular.tint(.yellow.opacity(0.18)), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private var powerButtonRow: some View {
        if store.state.powerOn {
            Button {
                store.setPower(false)
            } label: {
                Label("Power On — Tap to Turn Off", systemImage: "power")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(accentColor)
            .sensoryFeedback(.impact(weight: .medium), trigger: store.state.powerOn)
        } else {
            Button {
                store.setPower(true)
            } label: {
                Label("Turn On PortaSplit", systemImage: "power")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glass)
            .sensoryFeedback(.impact(weight: .medium), trigger: store.state.powerOn)
        }
    }

    private var modeSelectorBar: some View {
        let modes = store.capabilities.supportedModes.filter { $0 != .smartDry }
        return GlassEffectContainer(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(modes) { mode in
                    let isSelected = store.state.mode == mode
                    Button {
                        store.setMode(mode)
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: mode.symbolName)
                                .font(.body.weight(.semibold))
                            Text(mode.title)
                                .font(.caption2.weight(.semibold))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .foregroundStyle(isSelected ? .primary : .secondary)
                    }
                    .glassEffect(
                        isSelected
                            ? .regular.tint(ModeTheme.accent(powerOn: true, mode: mode).opacity(0.55)).interactive()
                            : .regular.interactive(),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                    .glassEffectID(mode.id, in: modeNamespace)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: store.state.mode)
    }

    private var fanControlCard: some View {
        let adjustable = store.state.isFanSpeedAdjustable
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Fan Speed", systemImage: "fan.fill")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(adjustable ? store.state.fanSpeedDescription : "Auto (mode locked)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(store.capabilities.supportedFanSpeeds) { preset in
                            let selected = store.state.fanSpeedRaw == preset.rawValue
                            Button {
                                store.setFanSpeedRaw(preset.rawValue)
                            } label: {
                                Text(preset.title)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                            }
                            .glassEffect(
                                selected ? .regular.tint(accentColor.opacity(0.5)).interactive() : .regular.interactive(),
                                in: Capsule()
                            )
                        }
                    }
                }
            }
            .disabled(!adjustable)
            .opacity(adjustable ? 1.0 : 0.45)

            if store.capabilities.supportsCustomFanSpeed && adjustable {
                let isAuto = store.state.fanSpeedRaw == FanSpeedPreset.auto.rawValue
                let sliderBinding = Binding<Double>(
                    get: {
                        isAuto ? 50.0 : Double(min(100, max(1, Int(store.state.fanSpeedRaw))))
                    },
                    set: { newValue in
                        store.setFanSpeedRaw(UInt8(clamping: Int(newValue.rounded())), debounced: true)
                    }
                )
                HStack(spacing: 10) {
                    Image(systemName: "tortoise.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Slider(value: sliderBinding, in: 1...100, step: 1)
                        .tint(accentColor)
                    Image(systemName: "hare.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(16)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var quickActionsSection: some View {
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return VStack(alignment: .leading, spacing: 10) {
            Text("Comfort & Modes")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            GlassEffectContainer(spacing: 10) {
                LazyVGrid(columns: columns, spacing: 10) {
                    if store.capabilities.supportsIECO {
                        actionToggleChip(
                            title: "iECO",
                            subtitle: store.state.ieco ? "Active" : "Off",
                            icon: "wand.and.stars",
                            isActive: store.state.ieco,
                            tint: .green
                        ) {
                            store.setIECO(!store.state.ieco)
                        }
                    }

                    if store.capabilities.supportsOutSilent {
                        actionToggleChip(
                            title: "Outdoor Mute",
                            subtitle: store.state.outSilent ? "Quiet" : "Normal",
                            icon: "speaker.slash.fill",
                            isActive: store.state.outSilent,
                            tint: .indigo
                        ) {
                            store.setOutSilent(!store.state.outSilent)
                        }
                    }

                    if store.capabilities.supportsTurbo {
                        actionToggleChip(
                            title: "Boost",
                            subtitle: store.state.turbo ? "Max Power" : "Off",
                            icon: "bolt.circle.fill",
                            isActive: store.state.turbo,
                            tint: .orange
                        ) {
                            store.setTurbo(!store.state.turbo)
                        }
                    }

                    if store.capabilities.supportsECO {
                        actionToggleChip(
                            title: "ECO",
                            subtitle: store.state.eco ? "Saving" : "Off",
                            icon: "leaf.fill",
                            isActive: store.state.eco,
                            tint: .mint
                        ) {
                            store.setECO(!store.state.eco)
                        }
                    }

                    actionToggleChip(
                        title: "Sleep",
                        subtitle: store.state.sleep ? "Night Curve" : "Off",
                        icon: "moon.stars.fill",
                        isActive: store.state.sleep,
                        tint: .purple
                    ) {
                        store.setSleep(!store.state.sleep)
                    }

                    swingActionChip

                    if store.capabilities.supportsDisplayControl {
                        actionToggleChip(
                            title: "Unit Display",
                            subtitle: store.state.displayOn ? "LED On" : "LED Off",
                            icon: store.state.displayOn ? "lightbulb.fill" : "lightbulb.slash",
                            isActive: store.state.displayOn,
                            tint: .yellow
                        ) {
                            store.toggleDisplay()
                        }
                    }

                    actionToggleChip(
                        title: "Unit Beep",
                        subtitle: store.state.sound ? "Audible" : "Muted",
                        icon: store.state.sound ? "speaker.wave.2.fill" : "speaker.slash",
                        isActive: store.state.sound,
                        tint: .teal
                    ) {
                        store.setSound(!store.state.sound)
                    }

                    if store.capabilities.supportedRateSelects.count > 1 {
                        gearLimitChip
                    }

                    if store.capabilities.supportsFreezeProtection {
                        actionToggleChip(
                            title: "8°C Protect",
                            subtitle: store.state.freezeProtection ? "Active" : "Off",
                            icon: "thermometer.snowflake",
                            isActive: store.state.freezeProtection,
                            tint: .cyan
                        ) {
                            store.setFreezeProtection(!store.state.freezeProtection)
                        }
                    }

                    if store.capabilities.supportsSelfClean {
                        actionToggleChip(
                            title: "Self-Clean",
                            subtitle: store.state.selfCleanActive ? "Running" : "Idle",
                            icon: "bubbles.and.sparkles.fill",
                            isActive: store.state.selfCleanActive,
                            tint: .blue
                        ) {
                            confirmSelfClean = true
                        }
                    }
                }
            }
        }
    }

    private func actionToggleChip(
        title: String,
        subtitle: String,
        icon: String,
        isActive: Bool,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isActive ? tint : .secondary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .glassEffect(
            isActive ? .regular.tint(tint.opacity(0.32)).interactive() : .regular.interactive(),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
    }

    @ViewBuilder
    private var swingActionChip: some View {
        let modes = store.capabilities.supportedSwingModes
        if modes.count > 1 || store.capabilities.supportsVerticalSwingAngle {
            Menu {
                Section("Oscillation") {
                    ForEach(modes) { mode in
                        Button {
                            store.setSwingMode(mode)
                        } label: {
                            if store.state.swingMode == mode {
                                Label(mode.title, systemImage: "checkmark")
                            } else {
                                Text(mode.title)
                            }
                        }
                    }
                }
                if store.capabilities.supportsVerticalSwingAngle {
                    Section("Vertical Angle") {
                        ForEach(SwingAngle.allCases) { angle in
                            Button {
                                store.setVerticalSwingAngle(angle)
                            } label: {
                                if store.state.verticalSwingAngle == angle {
                                    Label(angle.title, systemImage: "checkmark")
                                } else {
                                    Text(angle.title)
                                }
                            }
                        }
                    }
                }
            } label: {
                let isActive = store.state.swingMode != .off
                HStack(spacing: 10) {
                    Image(systemName: "arrow.up.and.down")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(isActive ? accentColor : .secondary)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Swing")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(store.state.swingMode.title)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
            }
            .glassEffect(
                store.state.swingMode != .off ? .regular.tint(accentColor.opacity(0.32)).interactive() : .regular.interactive(),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
        }
    }

    private var gearLimitChip: some View {
        Menu {
            ForEach(store.capabilities.supportedRateSelects) { rate in
                Button {
                    store.setRateSelect(rate)
                } label: {
                    if store.state.rateSelect == rate {
                        Label(rate.title, systemImage: "checkmark")
                    } else {
                        Text(rate.title)
                    }
                }
            }
        } label: {
            let isLimited = store.state.rateSelect != .off
            HStack(spacing: 10) {
                Image(systemName: "gauge.with.needle.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isLimited ? .orange : .secondary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Power Cap")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(store.state.rateSelect.title)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .glassEffect(
            store.state.rateSelect != .off ? .regular.tint(.orange.opacity(0.3)).interactive() : .regular.interactive(),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
    }
}
