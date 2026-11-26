import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(PortaSplitStore.self) private var store

    @State private var editingName = ""
    @State private var editingIP = ""
    @State private var isRediscoveringIP = false
    @State private var rediscoverMessage: String?
    @State private var showSecrets = false
    @State private var copiedFeedback: String?
    @State private var confirmForget = false

    var body: some View {
        NavigationStack {
            Form {
                if store.isDemoMode {
                    Section {
                        HStack {
                            Label("Demo Mode Active", systemImage: "sparkles")
                                .foregroundStyle(.cyan)
                            Spacer()
                            Button("Exit Demo") {
                                store.exitDemoMode()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                }

                if let device = store.pairedDevice {
                    Section("Paired PortaSplit") {
                        HStack {
                            Text("Name")
                            Spacer()
                            TextField("PortaSplit", text: $editingName)
                                .multilineTextAlignment(.trailing)
                                .onSubmit {
                                    store.updateDeviceName(editingName)
                                }
                        }

                        HStack {
                            Text("Local IP")
                            Spacer()
                            TextField("192.168.1.50", text: $editingIP)
                                .multilineTextAlignment(.trailing)
                                .keyboardType(.decimalPad)
                                .monospacedDigit()
                                .onSubmit {
                                    store.updateDeviceIP(editingIP)
                                }
                        }

                        Button {
                            Task {
                                isRediscoveringIP = true
                                rediscoverMessage = nil
                                let found = await store.rediscoverPairedDeviceIP()
                                isRediscoveringIP = false
                                if found, let updated = store.pairedDevice {
                                    editingIP = updated.ip
                                    rediscoverMessage = "Updated to \(updated.ip)"
                                } else {
                                    rediscoverMessage = "Unit not found on current Wi-Fi."
                                }
                            }
                        } label: {
                            HStack {
                                Label("Rediscover IP on Wi-Fi", systemImage: "wifi")
                                Spacer()
                                if isRediscoveringIP {
                                    ProgressView().controlSize(.small)
                                }
                            }
                        }
                        .disabled(isRediscoveringIP)

                        if let rediscoverMessage {
                            Text(rediscoverMessage)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        LabeledContent("Device ID", value: String(device.deviceId))
                            .monospacedDigit()
                        LabeledContent("Protocol", value: "V\(device.version) • Port \(device.port)")
                        if !device.sn.isEmpty {
                            LabeledContent("Serial", value: device.sn)
                                .font(.caption)
                        }

                        Button {
                            store.updateDeviceName(editingName)
                            store.updateDeviceIP(editingIP)
                        } label: {
                            Label("Reconnect & Apply IP", systemImage: "arrow.clockwise")
                        }
                    }
                }

                Section("Preferences") {
                    Picker("Power Decoding", selection: energyFormatBinding) {
                        ForEach(EnergyDataFormat.allCases) { format in
                            Text(format.title).tag(format)
                        }
                    }

                    Toggle("Fahrenheit (°F)", isOn: fahrenheitBinding)

                    Picker("Auto-Refresh", selection: pollIntervalBinding) {
                        Text("5 seconds").tag(5)
                        Text("10 seconds").tag(10)
                        Text("30 seconds").tag(30)
                        Text("60 seconds").tag(60)
                    }

                    Toggle("Extended Inverter Telemetry", isOn: extendedTelemetryBinding)
                }

                if let creds = store.credentials {
                    Section {
                        Toggle("Reveal Token & Key", isOn: $showSecrets)

                        credentialRow(title: "Token", value: creds.token)
                        credentialRow(title: "Key", value: creds.key)

                        if let copiedFeedback {
                            Text(copiedFeedback)
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                    } header: {
                        Text("Keychain Backup")
                    } footer: {
                        Text("Stored securely in iOS Keychain. Keep a copy if you want to skip cloud login later or use another tool.")
                    }
                }

                Section("Discovered Capabilities") {
                    DisclosureGroup("Hardware Feature Map") {
                        LabeledContent("Modes", value: store.capabilities.supportedModes.map(\.title).joined(separator: ", "))
                        LabeledContent("Temp Range", value: "\(Int(store.capabilities.minTemperature))°C – \(Int(store.capabilities.maxTemperature))°C")
                        LabeledContent("iECO", value: store.capabilities.supportsIECO ? "Supported (#\(store.capabilities.iecoNumber))" : "No")
                        LabeledContent("Outdoor Mute", value: store.capabilities.supportsOutSilent ? "Supported" : "No")
                        LabeledContent("Custom Fan %", value: store.capabilities.supportsCustomFanSpeed ? "Supported" : "No")
                        LabeledContent("Self-Clean", value: store.capabilities.supportsSelfClean ? "Supported" : "No")
                    }
                }

                Section {
                    Button {
                        store.showingSetupSheet = true
                    } label: {
                        Label("Pair or Switch Unit", systemImage: "plus.magnifyingglass")
                    }

                    if !store.isDemoMode {
                        Button {
                            store.enableDemoMode()
                        } label: {
                            Label("Preview Demo Mode", systemImage: "sparkles")
                        }
                    }

                    if store.pairedDevice != nil {
                        Button(role: .destructive) {
                            confirmForget = true
                        } label: {
                            Label("Forget Paired Unit", systemImage: "trash")
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Device")
            .onAppear {
                editingName = store.pairedDevice?.customDisplayName ?? ""
                editingIP = store.pairedDevice?.ip ?? ""
            }
            .onChange(of: store.pairedDevice) { _, newDevice in
                editingName = newDevice?.customDisplayName ?? ""
                editingIP = newDevice?.ip ?? ""
            }
            .confirmationDialog(
                "Forget Paired PortaSplit?",
                isPresented: $confirmForget,
                titleVisibility: .visible
            ) {
                Button("Forget Unit & Delete Keys", role: .destructive) {
                    store.forgetDevice()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the stored token and key from your iPhone Keychain.")
            }
        }
    }

    private func credentialRow(title: String, value: String) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                Text(showSecrets ? value : String(repeating: "•", count: 16) + String(value.suffix(6)))
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .textSelection(.enabled)
            }
            Spacer()
            Button {
                UIPasteboard.general.string = value
                copiedFeedback = "Copied \(title) to clipboard."
            } label: {
                Image(systemName: "doc.on.doc")
            }
            .buttonStyle(.borderless)
        }
    }

    private var energyFormatBinding: Binding<EnergyDataFormat> {
        Binding(
            get: { store.preferences.energyFormat },
            set: { newVal in store.updatePreferences { $0.energyFormat = newVal } }
        )
    }

    private var fahrenheitBinding: Binding<Bool> {
        Binding(
            get: { store.preferences.useFahrenheit },
            set: { newVal in store.updatePreferences { $0.useFahrenheit = newVal } }
        )
    }

    private var pollIntervalBinding: Binding<Int> {
        Binding(
            get: { store.preferences.pollIntervalSeconds },
            set: { newVal in store.updatePreferences { $0.pollIntervalSeconds = newVal } }
        )
    }

    private var extendedTelemetryBinding: Binding<Bool> {
        Binding(
            get: { store.preferences.extendedTelemetryEnabled },
            set: { newVal in store.updatePreferences { $0.extendedTelemetryEnabled = newVal } }
        )
    }
}
