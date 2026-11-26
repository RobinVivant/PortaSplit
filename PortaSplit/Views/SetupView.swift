import SwiftUI

struct SetupView: View {
    enum AuthMethod: String, CaseIterable, Identifiable {
        case cloud = "MSmartHome Sign-In"
        case manual = "Manual Token & Key"
        var id: String { rawValue }
    }

    @Environment(PortaSplitStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var isScanning = false
    @State private var discoveredDevices: [DiscoveredDevice] = []
    @State private var selectedDevice: DiscoveredDevice?

    @State private var manualIP = ""
    @State private var isProbingIP = false

    @State private var authMethod: AuthMethod = .cloud
    @State private var cloudEmail = ""
    @State private var cloudPassword = ""
    @State private var manualToken = ""
    @State private var manualKey = ""

    @State private var isVerifying = false
    @State private var progressMessage = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if isScanning {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Scanning local Wi-Fi for PortaSplit...")
                                .foregroundStyle(.secondary)
                        }
                    }

                    if discoveredDevices.isEmpty && !isScanning {
                        Text("No Midea devices answered automatically. Make sure your iPhone is on the same 2.4 GHz Wi-Fi network, or probe by IP below.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    ForEach(discoveredDevices) { device in
                        Button {
                            selectedDevice = device
                            errorMessage = nil
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(device.name.isEmpty ? "Midea AC" : device.name)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    Text(device.displaySubtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if selectedDevice?.id == device.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                    }

                    HStack {
                        TextField("Probe IP (e.g. 192.168.1.50)", text: $manualIP)
                            .keyboardType(.decimalPad)
                            .autocorrectionDisabled()
                        Button(isProbingIP ? "Probing..." : "Probe") {
                            Task { await probeIP() }
                        }
                        .disabled(manualIP.trimmingCharacters(in: .whitespaces).isEmpty || isProbingIP)
                    }

                    Button {
                        Task { await runScan() }
                    } label: {
                        Label("Rescan Wi-Fi Network", systemImage: "arrow.clockwise")
                    }
                    .disabled(isScanning)
                } header: {
                    Text("1. Select Your PortaSplit")
                }

                if let device = selectedDevice {
                    Section {
                        Picker("Authorization Method", selection: $authMethod) {
                            ForEach(AuthMethod.allCases) { method in
                                Text(method.rawValue).tag(method)
                            }
                        }
                        .pickerStyle(.segmented)

                        if device.version == 2 {
                            Text("V2 protocol detected — no cloud token required. Tap Connect below.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if authMethod == .cloud {
                            TextField("MSmartHome Email", text: $cloudEmail)
                                .textContentType(.emailAddress)
                                .keyboardType(.emailAddress)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()

                            SecureField("MSmartHome Password", text: $cloudPassword)
                                .textContentType(.password)

                            Text("Used once to fetch the local V3 handshake token and key from MSmartHome Cloud. Your password is never saved.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            TextField("Token (128 hex chars)", text: $manualToken)
                                .font(.caption.monospaced())
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()

                            TextField("Key (64 hex chars)", text: $manualKey)
                                .font(.caption.monospaced())
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }

                        if !progressMessage.isEmpty {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text(progressMessage)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }

                        Button {
                            Task { await connectSelectedDevice(device) }
                        } label: {
                            HStack {
                                Spacer()
                                Text(isVerifying ? "Verifying Handshake..." : "Connect Locally")
                                    .fontWeight(.semibold)
                                Spacer()
                            }
                        }
                        .disabled(isVerifying || !canSubmit(for: device))
                    } header: {
                        Text("2. Local Handshake Credentials")
                    }
                }

                if store.pairedDevice == nil && !store.isDemoMode {
                    Section {
                        Button {
                            store.enableDemoMode()
                            dismiss()
                        } label: {
                            Label("Explore Demo Mode Without Unit", systemImage: "sparkles")
                        }
                    }
                }
            }
            .navigationTitle("Pair PortaSplit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if store.pairedDevice != nil || store.isDemoMode {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") {
                            dismiss()
                        }
                    }
                }
            }
            .task {
                if discoveredDevices.isEmpty {
                    await runScan()
                }
            }
        }
        .interactiveDismissDisabled(store.pairedDevice == nil && !store.isDemoMode)
    }

    private func canSubmit(for device: DiscoveredDevice) -> Bool {
        if device.version == 2 { return true }
        switch authMethod {
        case .cloud:
            return !cloudEmail.trimmingCharacters(in: .whitespaces).isEmpty && !cloudPassword.isEmpty
        case .manual:
            return Data(hexString: manualToken)?.isEmpty == false && Data(hexString: manualKey)?.isEmpty == false
        }
    }

    private func runScan() async {
        isScanning = true
        errorMessage = nil
        let found = await MideaDiscovery.discoverSubnet(timeout: 2.8)
        discoveredDevices = found
        if selectedDevice == nil {
            selectedDevice = found.first(where: { $0.isAirConditioner }) ?? found.first
        }
        isScanning = false
    }

    private func probeIP() async {
        isProbingIP = true
        errorMessage = nil
        if let device = await MideaDiscovery.discoverSingle(ip: manualIP, timeout: 2.0) {
            if !discoveredDevices.contains(where: { $0.id == device.id }) {
                discoveredDevices.insert(device, at: 0)
            }
            selectedDevice = device
        } else {
            errorMessage = "No Midea device answered UDP discovery at \(manualIP)."
        }
        isProbingIP = false
    }

    private func connectSelectedDevice(_ device: DiscoveredDevice) async {
        isVerifying = true
        errorMessage = nil
        defer {
            isVerifying = false
            progressMessage = ""
        }

        if device.version == 2 {
            store.completePairing(device: device, token: nil, key: nil)
            dismiss()
            return
        }

        switch authMethod {
        case .manual:
            let cleanToken = manualToken.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let cleanKey = manualKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            progressMessage = "Testing V3 handshake on \(device.ip)..."
            do {
                try await MideaLANConnection.verifyCredentials(
                    ip: device.ip,
                    port: device.port,
                    deviceId: device.id,
                    version: device.version,
                    tokenHex: cleanToken,
                    keyHex: cleanKey
                )
                store.completePairing(device: device, token: cleanToken, key: cleanKey)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }

        case .cloud:
            progressMessage = "Signing in to MSmartHome Cloud..."
            let cloud = MideaCloudClient()
            do {
                let candidates = try await cloud.fetchTokenCandidates(
                    email: cloudEmail,
                    password: cloudPassword,
                    deviceId: device.id,
                    serialNumber: device.sn
                )

                var lastHandshakeError: Error?
                for (index, candidate) in candidates.enumerated() {
                    progressMessage = "Testing local V3 handshake (\(index + 1)/\(candidates.count), \(candidate.endianLabel))..."
                    do {
                        try await MideaLANConnection.verifyCredentials(
                            ip: device.ip,
                            port: device.port,
                            deviceId: device.id,
                            version: device.version,
                            tokenHex: candidate.token,
                            keyHex: candidate.key
                        )
                        cloudPassword = ""
                        store.completePairing(device: device, token: candidate.token, key: candidate.key)
                        dismiss()
                        return
                    } catch {
                        lastHandshakeError = error
                    }
                }

                errorMessage = lastHandshakeError?.localizedDescription ?? "The unit rejected all token/key candidates."
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
