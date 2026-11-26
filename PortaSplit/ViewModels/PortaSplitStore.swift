import Foundation
import Observation
import SwiftUI
import WidgetKit

@MainActor
@Observable
final class PortaSplitStore {
    var pairedDevice: PairedDevice?
    var credentials: StoredCredentials?
    var preferences: AppPreferences
    var connectionStatus: ConnectionStatus = .disconnected
    var capabilities: ACCapabilitiesSnapshot
    var state = ACState()
    var telemetry = ACTelemetry()
    var samples: [TelemetrySample] = []

    var isSyncing = false
    var isApplying = false
    var lastErrorMessage: String?
    var isDemoMode = false
    var showingSetupSheet = false

    private var connection: MideaLANConnection?
    private let frameBuilder = MideaACFrameBuilder()
    private var pollingTask: Task<Void, Never>?
    private var debouncedApplyTask: Task<Void, Never>?
    private var hasPendingLocalControlEdit = false
    private var capabilitiesSyncedThisSession = false
    private var lastStoreSyncDate: Date = .distantPast
    private var lastReloadedWidgetSnapshot: WidgetSnapshot?
    private var lastWidgetReloadDate: Date = .distantPast

    init() {
        DeviceStorage.migrateStandardDefaultsToSharedIfNeeded()

        let loadedPrefs = DeviceStorage.loadPreferences()
        self.preferences = loadedPrefs

        let loadedDevice = DeviceStorage.loadPairedDevice()
        self.pairedDevice = loadedDevice
        self.capabilities = DeviceStorage.loadCachedCapabilities() ?? ACCapabilitiesSnapshot()

        if let loadedDevice {
            self.credentials = DeviceStorage.loadCredentials(forDeviceId: loadedDevice.deviceId)
            self.showingSetupSheet = (self.credentials == nil && loadedDevice.version == 3)
        } else {
            self.showingSetupSheet = true
        }

        publishWidgetSnapshot(reloadWidgets: false)

        #if DEBUG
        if ProcessInfo.processInfo.environment["PORTASPLIT_DEMO"] == "1" {
            enableDemoMode()
        }
        #endif
    }

    var activeWatts: Double? {
        telemetry.activePowerWatts(format: preferences.energyFormat)
    }

    var sessionEnergyKWh: Double? {
        telemetry.sessionEnergyKWh(format: preferences.energyFormat)
    }

    var totalEnergyKWh: Double? {
        telemetry.totalEnergyKWh(format: preferences.energyFormat)
    }

    // MARK: - Lifecycle & Pairing

    func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            if !isDemoMode, pairedDevice != nil {
                if let snap = DeviceStorage.loadWidgetSnapshot(),
                   snap.isPaired,
                   snap.lastUpdated > lastStoreSyncDate {
                    state.powerOn = snap.powerOn
                    state.targetTemperature = snap.targetTemperature
                    state.mode = snap.mode
                    if let indoor = snap.indoorTemperature { state.indoorTemperature = indoor }
                    if let outdoor = snap.outdoorTemperature { state.outdoorTemperature = outdoor }
                }
                startSessionIfReady()
            }
        case .background:
            stopSessionAndDisconnect()
        default:
            break
        }
    }

    func startSessionIfReady() {
        guard !isDemoMode, let device = pairedDevice else { return }
        if device.version == 3, credentials == nil {
            showingSetupSheet = true
            return
        }

        if connection == nil {
            connection = MideaLANConnection(
                host: device.ip,
                port: device.port,
                deviceId: device.deviceId,
                version: device.version,
                tokenHex: credentials?.token,
                keyHex: credentials?.key
            )
        }

        startPollingLoop()
    }

    func stopSessionAndDisconnect() {
        pollingTask?.cancel()
        pollingTask = nil
        debouncedApplyTask?.cancel()
        debouncedApplyTask = nil
        hasPendingLocalControlEdit = false

        let existing = connection
        connection = nil
        if let existing {
            Task {
                await existing.disconnect()
            }
        }
        if !isDemoMode {
            connectionStatus = .disconnected
        }
    }

    func completePairing(device: DiscoveredDevice, token: String?, key: String?) {
        stopSessionAndDisconnect()
        isDemoMode = false
        lastErrorMessage = nil
        capabilitiesSyncedThisSession = false

        let paired = PairedDevice(from: device, customDisplayName: pairedDevice?.customDisplayName)
        self.pairedDevice = paired
        DeviceStorage.savePairedDevice(paired)

        if let token, let key, !token.isEmpty, !key.isEmpty {
            let creds = StoredCredentials(token: token.lowercased(), key: key.lowercased())
            self.credentials = creds
            DeviceStorage.saveCredentials(creds, forDeviceId: paired.deviceId)
        } else {
            self.credentials = nil
            DeviceStorage.deleteCredentials(forDeviceId: paired.deviceId)
        }

        self.samples.removeAll()
        self.showingSetupSheet = false
        publishWidgetSnapshot(forceReload: true)
        startSessionIfReady()
    }

    func updateDeviceName(_ name: String) {
        guard var device = pairedDevice else { return }
        device.customDisplayName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        pairedDevice = device
        DeviceStorage.savePairedDevice(device)
        publishWidgetSnapshot(forceReload: true)
    }

    func updateDeviceIP(_ ip: String, port: UInt16? = nil) {
        let trimmed = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var device = pairedDevice else { return }
        device.ip = trimmed
        if let port {
            device.port = port
        }
        pairedDevice = device
        DeviceStorage.savePairedDevice(device)
        stopSessionAndDisconnect()
        capabilitiesSyncedThisSession = false
        startSessionIfReady()
    }

    func rediscoverPairedDeviceIP() async -> Bool {
        guard let current = pairedDevice else { return false }
        let found = await MideaDiscovery.discoverSubnet(timeout: 2.5)
        if let match = found.first(where: { $0.id == current.deviceId }) {
            updateDeviceIP(match.ip, port: match.port)
            return true
        }
        return false
    }

    func forgetDevice() {
        stopSessionAndDisconnect()
        if let id = pairedDevice?.deviceId {
            DeviceStorage.deleteCredentials(forDeviceId: id)
        }
        pairedDevice = nil
        credentials = nil
        capabilities = ACCapabilitiesSnapshot()
        state = ACState()
        telemetry = ACTelemetry()
        samples.removeAll()
        isDemoMode = false
        lastErrorMessage = nil
        DeviceStorage.savePairedDevice(nil)
        DeviceStorage.saveCachedCapabilities(nil)
        publishWidgetSnapshot(forceReload: true)
        showingSetupSheet = true
    }

    func updatePreferences(_ mutate: (inout AppPreferences) -> Void) {
        mutate(&preferences)
        DeviceStorage.savePreferences(preferences)
        publishWidgetSnapshot(forceReload: true)
        if !isDemoMode, pairedDevice != nil {
            startPollingLoop()
        }
    }

    // MARK: - Demo Mode

    func enableDemoMode() {
        stopSessionAndDisconnect()
        isDemoMode = true
        lastErrorMessage = nil
        connectionStatus = .demo
        showingSetupSheet = false

        capabilities = ACCapabilitiesSnapshot(
            minTemperature: 16.0,
            maxTemperature: 30.0,
            supportedModes: [.cool, .heat, .dry, .fanOnly, .auto],
            supportedFanSpeeds: [.silent, .low, .medium, .high, .max, .auto],
            supportsCustomFanSpeed: true,
            supportedSwingModes: [.off, .vertical],
            supportsVerticalSwingAngle: true,
            supportsHorizontalSwingAngle: false,
            supportsECO: true,
            supportsIECOCool: true,
            supportsIECOHeat: true,
            iecoNumber: 3,
            supportsTurboCool: true,
            supportsTurboHeat: true,
            supportsFreezeProtection: true,
            supportsDisplayControl: true,
            supportsSound: true,
            supportsOutSilent: true,
            supportsSelfClean: true,
            supportsEnergyStats: true,
            supportsHumidity: true,
            supportsTargetHumidity: true,
            supportedRateSelects: [.off, .gear75, .gear50]
        )

        state = ACState(
            powerOn: true,
            targetTemperature: 21.5,
            mode: .cool,
            fanSpeedRaw: 60,
            swingMode: .vertical,
            eco: false,
            turbo: false,
            sleep: false,
            ieco: true,
            outSilent: false,
            freezeProtection: false,
            displayOn: true,
            sound: true,
            followMe: false,
            purifier: false,
            targetHumidity: 48,
            rateSelect: .off,
            verticalSwingAngle: .pos2,
            horizontalSwingAngle: .off,
            indoorTemperature: 23.4,
            outdoorTemperature: 28.6,
            indoorHumidity: 51,
            filterAlert: false,
            selfCleanActive: false,
            errorCode: 0
        )

        telemetry = ACTelemetry(
            realTimePowerBCD: 192.0,
            realTimePowerBinary: 384.0,
            currentEnergyBCD: 0.72,
            currentEnergyBinary: 1.44,
            totalEnergyBCD: 42.10,
            totalEnergyBinary: 84.2,
            outdoorUnitPower: 382.0,
            compressorFrequency: 42,
            targetCompressorFrequency: 44,
            compressorCurrent: 2,
            compressorVoltage: 231,
            indoorCoilTemperature: 10.5,
            outdoorCoilTemperature: 39.0,
            dischargePipeTemperature: 64,
            indoorFanSpeedRPM: 680,
            targetIndoorFanSpeedRPM: 680,
            outdoorFanSpeedRPM: 840,
            waterPumpRunning: false,
            defrostActive: false,
            horizontalLouversAngle: 0,
            verticalLouversAngle: 42
        )

        let now = Date()
        samples = (0..<24).map { idx in
            let t = now.addingTimeInterval(Double(idx - 23) * 15.0)
            let wave = sin(Double(idx) * 0.45)
            return TelemetrySample(
                timestamp: t,
                watts: max(180, 380 + wave * 65),
                indoorTemp: 24.4 - Double(idx) * 0.04,
                outdoorTemp: 28.6,
                compressorHz: max(25, Int(42 + wave * 6))
            )
        }
        publishWidgetSnapshot(forceReload: true)
    }

    func exitDemoMode() {
        isDemoMode = false
        connectionStatus = .disconnected
        publishWidgetSnapshot(forceReload: true)
        if pairedDevice != nil {
            startSessionIfReady()
        } else {
            showingSetupSheet = true
        }
    }

    // MARK: - Polling & Sync

    private func startPollingLoop() {
        pollingTask?.cancel()
        pollingTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.syncNow(includeExtended: self.preferences.extendedTelemetryEnabled)
                let interval = max(3, self.preferences.pollIntervalSeconds)
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    func reconnectAndSync() async {
        stopSessionAndDisconnect()
        capabilitiesSyncedThisSession = false
        startSessionIfReady()
        await syncNow(includeExtended: preferences.extendedTelemetryEnabled)
    }

    func syncNow(includeExtended: Bool) async {
        guard !isDemoMode, let conn = connection else { return }
        if isSyncing { return }

        isSyncing = true
        defer { isSyncing = false }

        if !connectionStatus.isConnectedOrDemo {
            connectionStatus = .connecting
        }

        do {
            if !capabilitiesSyncedThisSession {
                try await fetchCapabilities(using: conn)
                capabilitiesSyncedThisSession = true
            }

            var framesToSend: [Data] = [frameBuilder.buildGetState()]
            if includeExtended {
                framesToSend.append(frameBuilder.buildGetGroupData(1))
                framesToSend.append(frameBuilder.buildGetGroupData(2))
                framesToSend.append(frameBuilder.buildGetGroupData(4))
                framesToSend.append(frameBuilder.buildGetGroupData(5))
                framesToSend.append(frameBuilder.buildGetGroupData(7))
                framesToSend.append(frameBuilder.buildGetGroupData(11))
            } else if capabilities.supportsEnergyStats {
                framesToSend.append(frameBuilder.buildGetGroupData(4))
            }

            let props = capabilities.supportedPropertyIds
            if !props.isEmpty {
                framesToSend.append(frameBuilder.buildGetProperties(props))
            }

            for frame in framesToSend {
                let replies = try await conn.send(frame: frame)
                for reply in replies {
                    if let decoded = try? MideaACResponseParser.decode(frame: reply) {
                        applyDecodedResponse(decoded, preserveLocalControls: hasPendingLocalControlEdit)
                    }
                }
            }

            connectionStatus = .connected(Date())
            lastErrorMessage = nil
            lastStoreSyncDate = Date()
            appendTelemetrySample()
            publishWidgetSnapshot()
        } catch {
            let message = error.localizedDescription
            lastErrorMessage = message
            connectionStatus = .error(message)
            publishWidgetSnapshot()
        }
    }

    private func fetchCapabilities(using conn: MideaLANConnection) async throws {
        let initialReplies = try await conn.send(frame: frameBuilder.buildGetCapabilities(additional: false))
        var mergedCaps: ACCapabilitiesSnapshot?

        for reply in initialReplies {
            if case .capabilities(let caps) = try? MideaACResponseParser.decode(frame: reply) {
                mergedCaps = caps
            }
        }

        if let initial = mergedCaps, initial.additionalCapabilitiesPending {
            let moreReplies = try? await conn.send(frame: frameBuilder.buildGetCapabilities(additional: true))
            if let moreReplies {
                for reply in moreReplies {
                    if case .capabilities(let extra) = try? MideaACResponseParser.decode(frame: reply) {
                        mergedCaps = mergeCapabilities(base: initial, additional: extra)
                    }
                }
            }
        }

        if let finalCaps = mergedCaps {
            self.capabilities = finalCaps
            DeviceStorage.saveCachedCapabilities(finalCaps)
        }
    }

    private func mergeCapabilities(base: ACCapabilitiesSnapshot, additional: ACCapabilitiesSnapshot) -> ACCapabilitiesSnapshot {
        var merged = base
        merged.minTemperature = min(base.minTemperature, additional.minTemperature)
        merged.maxTemperature = max(base.maxTemperature, additional.maxTemperature)
        merged.supportedModes = Array(Set(base.supportedModes + additional.supportedModes)).sorted { $0.rawValue < $1.rawValue }
        merged.supportedFanSpeeds = Array(Set(base.supportedFanSpeeds + additional.supportedFanSpeeds)).sorted { $0.rawValue < $1.rawValue }
        merged.supportsCustomFanSpeed = base.supportsCustomFanSpeed || additional.supportsCustomFanSpeed
        merged.supportedSwingModes = Array(Set(base.supportedSwingModes + additional.supportedSwingModes)).sorted { $0.rawValue < $1.rawValue }
        merged.supportsVerticalSwingAngle = base.supportsVerticalSwingAngle || additional.supportsVerticalSwingAngle
        merged.supportsHorizontalSwingAngle = base.supportsHorizontalSwingAngle || additional.supportsHorizontalSwingAngle
        merged.supportsECO = base.supportsECO || additional.supportsECO
        merged.supportsIECOCool = base.supportsIECOCool || additional.supportsIECOCool
        merged.supportsIECOHeat = base.supportsIECOHeat || additional.supportsIECOHeat
        merged.iecoNumber = max(base.iecoNumber, additional.iecoNumber)
        merged.supportsTurboCool = base.supportsTurboCool || additional.supportsTurboCool
        merged.supportsTurboHeat = base.supportsTurboHeat || additional.supportsTurboHeat
        merged.supportsFreezeProtection = base.supportsFreezeProtection || additional.supportsFreezeProtection
        merged.supportsDisplayControl = base.supportsDisplayControl || additional.supportsDisplayControl
        merged.supportsSound = base.supportsSound || additional.supportsSound
        merged.supportsOutSilent = base.supportsOutSilent || additional.supportsOutSilent
        merged.supportsSelfClean = base.supportsSelfClean || additional.supportsSelfClean
        merged.supportsEnergyStats = base.supportsEnergyStats || additional.supportsEnergyStats
        merged.supportsHumidity = base.supportsHumidity || additional.supportsHumidity
        merged.supportsTargetHumidity = base.supportsTargetHumidity || additional.supportsTargetHumidity
        if additional.supportedRateSelects.count > base.supportedRateSelects.count {
            merged.supportedRateSelects = additional.supportedRateSelects
        }
        merged.additionalCapabilitiesPending = false
        return merged
    }

    // MARK: - Control Mutations

    func setPower(_ powerOn: Bool) {
        state.powerOn = powerOn
        applyStateNow()
    }

    func setTargetTemperature(_ temperatureCelsius: Double) {
        let rounded = (temperatureCelsius * 2.0).rounded() / 2.0
        let clamped = min(capabilities.maxTemperature, max(capabilities.minTemperature, rounded))
        guard clamped != state.targetTemperature else { return }
        state.targetTemperature = clamped
        scheduleDebouncedStateApply()
    }

    func stepTargetTemperature(by delta: Double) {
        setTargetTemperature(state.targetTemperature + delta)
    }

    func setMode(_ mode: OperationalMode) {
        state.mode = mode
        if !state.powerOn {
            state.powerOn = true
        }
        applyStateNow()
    }

    func setFanSpeedRaw(_ raw: UInt8, debounced: Bool = false) {
        state.fanSpeedRaw = raw
        if debounced {
            scheduleDebouncedStateApply()
        } else {
            applyStateNow()
        }
    }

    func setSwingMode(_ swing: SwingMode) {
        state.swingMode = swing
        applyStateNow()
    }

    func setECO(_ enabled: Bool) {
        state.eco = enabled
        if enabled { state.turbo = false }
        applyStateNow()
    }

    func setTurbo(_ enabled: Bool) {
        state.turbo = enabled
        if enabled { state.eco = false }
        applyStateNow()
    }

    func setSleep(_ enabled: Bool) {
        state.sleep = enabled
        applyStateNow()
    }

    func setFreezeProtection(_ enabled: Bool) {
        state.freezeProtection = enabled
        applyStateNow()
    }

    func setIECO(_ enabled: Bool) {
        state.ieco = enabled
        let payload = MideaACFrameBuilder.encodeIECOProperty(iecoNumber: capabilities.iecoNumber, enabled: enabled)
        applyPropertyNow([(.ieco, payload)])
    }

    func setOutSilent(_ enabled: Bool) {
        state.outSilent = enabled
        let payload = MideaACFrameBuilder.encodeOutSilentProperty(enabled: enabled)
        applyPropertyNow([(.outSilent, payload)])
    }

    func setSound(_ enabled: Bool) {
        state.sound = enabled
        if capabilities.supportsSound {
            applyPropertyNow([(.sound, MideaACFrameBuilder.encodeBoolProperty(enabled))])
        }
    }

    func setRateSelect(_ rate: RateSelect) {
        state.rateSelect = rate
        applyPropertyNow([(.rateSelect, MideaACFrameBuilder.encodeByteProperty(rate.rawValue))])
    }

    func setVerticalSwingAngle(_ angle: SwingAngle) {
        state.verticalSwingAngle = angle
        applyPropertyNow([(.swingUDAngle, MideaACFrameBuilder.encodeByteProperty(angle.rawValue))])
    }

    func startSelfClean() {
        state.selfCleanActive = true
        applyPropertyNow([(.selfClean, MideaACFrameBuilder.encodeBoolProperty(true))])
    }

    func toggleDisplay() {
        state.displayOn.toggle()
        guard !isDemoMode, let conn = connection else { return }

        Task {
            isApplying = true
            defer { isApplying = false }
            do {
                let cmd = frameBuilder.buildToggleDisplay(beepOn: state.sound)
                _ = try await conn.send(frame: cmd)
                let replies = try await conn.send(frame: frameBuilder.buildGetState())
                for reply in replies {
                    if let decoded = try? MideaACResponseParser.decode(frame: reply) {
                        applyDecodedResponse(decoded, preserveLocalControls: false)
                    }
                }
                connectionStatus = .connected(Date())
                lastErrorMessage = nil
                lastStoreSyncDate = Date()
                publishWidgetSnapshot(forceReload: true)
            } catch {
                lastErrorMessage = error.localizedDescription
                await syncNow(includeExtended: false)
            }
        }
    }

    // MARK: - Command Dispatch

    private func scheduleDebouncedStateApply() {
        hasPendingLocalControlEdit = true
        debouncedApplyTask?.cancel()
        debouncedApplyTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled, let self else { return }
            await self.performStateApply()
        }
    }

    private func applyStateNow() {
        hasPendingLocalControlEdit = true
        debouncedApplyTask?.cancel()
        debouncedApplyTask = Task { [weak self] in
            guard let self else { return }
            await self.performStateApply()
        }
    }

    private func performStateApply() async {
        defer { hasPendingLocalControlEdit = false }
        guard !isDemoMode, let conn = connection else {
            if isDemoMode { publishWidgetSnapshot(forceReload: true) }
            return
        }

        isApplying = true
        defer { isApplying = false }

        do {
            let cmd = frameBuilder.buildSetState(state.toCommandState())
            let replies = try await conn.send(frame: cmd)
            for reply in replies {
                if let decoded = try? MideaACResponseParser.decode(frame: reply) {
                    applyDecodedResponse(decoded, preserveLocalControls: false)
                }
            }
            connectionStatus = .connected(Date())
            lastErrorMessage = nil
            lastStoreSyncDate = Date()
            publishWidgetSnapshot(forceReload: true)
        } catch {
            lastErrorMessage = error.localizedDescription
            connectionStatus = .error(error.localizedDescription)
            await syncNow(includeExtended: false)
        }
    }

    private func applyPropertyNow(_ props: [(MideaPropertyId, Data)]) {
        guard !isDemoMode, let conn = connection else {
            if isDemoMode { publishWidgetSnapshot(forceReload: true) }
            return
        }

        Task {
            isApplying = true
            defer { isApplying = false }
            do {
                let cmd = frameBuilder.buildSetProperties(props, beepOn: state.sound)
                let replies = try await conn.send(frame: cmd)
                for reply in replies {
                    if let decoded = try? MideaACResponseParser.decode(frame: reply) {
                        applyDecodedResponse(decoded, preserveLocalControls: false)
                    }
                }
                connectionStatus = .connected(Date())
                lastErrorMessage = nil
                lastStoreSyncDate = Date()
                publishWidgetSnapshot(forceReload: true)
            } catch {
                lastErrorMessage = error.localizedDescription
                await syncNow(includeExtended: false)
            }
        }
    }

    // MARK: - State Application

    private func applyDecodedResponse(_ response: MideaDecodedResponse, preserveLocalControls: Bool) {
        switch response {
        case .state(let snapshot):
            if !preserveLocalControls {
                state.powerOn = snapshot.powerOn
                state.targetTemperature = snapshot.targetTemperature
                state.mode = snapshot.mode
                state.fanSpeedRaw = snapshot.fanSpeedRaw
                state.swingMode = snapshot.swingMode
                state.turbo = snapshot.turbo
                state.eco = snapshot.eco
                state.sleep = snapshot.sleep
                state.freezeProtection = snapshot.freezeProtection
                state.followMe = snapshot.followMe
                state.purifier = snapshot.purifier
                if let h = snapshot.targetHumidity {
                    state.targetHumidity = h
                }
            }
            if let indoor = snapshot.indoorTemperature {
                state.indoorTemperature = indoor
            }
            if let outdoor = snapshot.outdoorTemperature {
                state.outdoorTemperature = outdoor
            }
            state.filterAlert = snapshot.filterAlert
            state.displayOn = snapshot.displayOn
            state.errorCode = snapshot.errorCode

        case .capabilities(let caps):
            self.capabilities = caps
            DeviceStorage.saveCachedCapabilities(caps)

        case .properties(let props):
            if let angle = props.verticalSwingAngle { state.verticalSwingAngle = angle }
            if let angle = props.horizontalSwingAngle { state.horizontalSwingAngle = angle }
            if let ieco = props.ieco { state.ieco = ieco }
            if let outSilent = props.outSilent { state.outSilent = outSilent }
            if let sound = props.sound { state.sound = sound }
            if let selfClean = props.selfCleanActive { state.selfCleanActive = selfClean }
            if let rate = props.rateSelect { state.rateSelect = rate }

        case .group1(let g1):
            telemetry.compressorFrequency = g1.compressorFrequency
            telemetry.targetCompressorFrequency = g1.targetCompressorFrequency
            telemetry.compressorCurrent = g1.compressorCurrent
            telemetry.compressorVoltage = g1.compressorVoltage
            telemetry.indoorCoilTemperature = g1.indoorCoilTemperature
            telemetry.outdoorCoilTemperature = g1.outdoorCoilTemperature
            telemetry.dischargePipeTemperature = g1.dischargePipeTemperature

        case .group2(let g2):
            telemetry.targetIndoorFanSpeedRPM = g2.targetIndoorFanSpeed
            telemetry.indoorFanSpeedRPM = g2.indoorFanSpeed
            telemetry.waterPumpRunning = g2.waterPumpRunning

        case .group4(let g4):
            telemetry.realTimePowerBCD = g4.realTimePowerBCD
            telemetry.realTimePowerBinary = g4.realTimePowerBinary
            telemetry.currentEnergyBCD = g4.currentEnergyBCD
            telemetry.currentEnergyBinary = g4.currentEnergyBinary
            telemetry.totalEnergyBCD = g4.totalEnergyBCD
            telemetry.totalEnergyBinary = g4.totalEnergyBinary

        case .group5(let g5):
            if let hum = g5.indoorHumidity {
                state.indoorHumidity = hum
            }
            telemetry.outdoorFanSpeedRPM = g5.outdoorFanSpeed
            telemetry.defrostActive = g5.defrostActive

        case .group7(let g7):
            telemetry.outdoorUnitPower = g7.outdoorUnitPower

        case .group11(let g11):
            telemetry.horizontalLouversAngle = g11.horizontalLouversAngle
            telemetry.verticalLouversAngle = g11.verticalLouversAngle

        case .unknown:
            break
        }
    }

    private func appendTelemetrySample() {
        let sample = TelemetrySample(
            timestamp: Date(),
            watts: activeWatts,
            indoorTemp: state.indoorTemperature,
            outdoorTemp: state.outdoorTemperature,
            compressorHz: telemetry.compressorFrequency
        )
        samples.append(sample)
        if samples.count > 120 {
            samples.removeFirst(samples.count - 120)
        }
    }

    private func publishWidgetSnapshot(reloadWidgets: Bool = true, forceReload: Bool = false) {
        let now = Date()
        let snapshot: WidgetSnapshot
        if isDemoMode {
            snapshot = WidgetSnapshot(
                displayName: pairedDevice?.displayName ?? "PortaSplit",
                ip: pairedDevice?.ip ?? "Demo",
                isPaired: true,
                isReachable: true,
                isDemoMode: true,
                powerOn: state.powerOn,
                targetTemperature: state.targetTemperature,
                minTemperature: capabilities.minTemperature,
                maxTemperature: capabilities.maxTemperature,
                mode: state.mode,
                fanSpeedRaw: state.fanSpeedRaw,
                swingMode: state.swingMode,
                eco: state.eco,
                turbo: state.turbo,
                sleep: state.sleep,
                ieco: state.ieco,
                outSilent: state.outSilent,
                sound: state.sound,
                indoorTemperature: state.indoorTemperature,
                outdoorTemperature: state.outdoorTemperature,
                activeWatts: activeWatts,
                useFahrenheit: preferences.useFahrenheit,
                supportedModes: capabilities.supportedModes,
                supportsIECO: capabilities.supportsIECO,
                supportsOutSilent: capabilities.supportsOutSilent,
                lastUpdated: now,
                errorMessage: nil
            )
        } else if let device = pairedDevice {
            snapshot = WidgetSnapshot(
                displayName: device.displayName,
                ip: device.ip,
                isPaired: true,
                isReachable: connectionStatus.isConnectedOrDemo,
                isDemoMode: false,
                powerOn: state.powerOn,
                targetTemperature: state.targetTemperature,
                minTemperature: capabilities.minTemperature,
                maxTemperature: capabilities.maxTemperature,
                mode: state.mode,
                fanSpeedRaw: state.fanSpeedRaw,
                swingMode: state.swingMode,
                eco: state.eco,
                turbo: state.turbo,
                sleep: state.sleep,
                ieco: state.ieco,
                outSilent: state.outSilent,
                sound: state.sound,
                indoorTemperature: state.indoorTemperature,
                outdoorTemperature: state.outdoorTemperature,
                activeWatts: activeWatts,
                useFahrenheit: preferences.useFahrenheit,
                supportedModes: capabilities.supportedModes,
                supportsIECO: capabilities.supportsIECO,
                supportsOutSilent: capabilities.supportsOutSilent,
                lastUpdated: now,
                errorMessage: lastErrorMessage
            )
        } else {
            snapshot = .unpaired
        }

        DeviceStorage.saveWidgetSnapshot(snapshot)

        guard reloadWidgets else { return }
        let changedMeaningfully = Self.didDisplayFieldsChange(from: lastReloadedWidgetSnapshot, to: snapshot)
        let staleInterval = now.timeIntervalSince(lastWidgetReloadDate) >= 60
        if forceReload || changedMeaningfully || staleInterval {
            lastReloadedWidgetSnapshot = snapshot
            lastWidgetReloadDate = now
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
        }
    }

    private static func didDisplayFieldsChange(from old: WidgetSnapshot?, to new: WidgetSnapshot) -> Bool {
        guard let old else { return true }
        return old.displayName != new.displayName
            || old.isPaired != new.isPaired
            || old.isReachable != new.isReachable
            || old.isDemoMode != new.isDemoMode
            || old.powerOn != new.powerOn
            || old.targetTemperature != new.targetTemperature
            || old.mode != new.mode
            || old.ieco != new.ieco
            || old.outSilent != new.outSilent
            || old.useFahrenheit != new.useFahrenheit
            || old.indoorTemperature != new.indoorTemperature
            || old.outdoorTemperature != new.outdoorTemperature
            || (old.activeWatts?.rounded() != new.activeWatts?.rounded())
    }
}
