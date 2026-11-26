import Foundation
import WidgetKit

actor PortaSplitWidgetClient {
    static let shared = PortaSplitWidgetClient()

    private let frameBuilder = MideaACFrameBuilder()

    nonisolated static func clampedTemperature(
        current: Double,
        delta: Double,
        minTemp: Double,
        maxTemp: Double
    ) -> Double {
        let raw = current + delta
        let stepped = (raw * 2.0).rounded() / 2.0
        return min(maxTemp, max(minTemp, stepped))
    }

    func refreshSnapshot() async -> WidgetSnapshot {
        guard let device = DeviceStorage.loadPairedDevice() else {
            if let existing = DeviceStorage.loadWidgetSnapshot(), existing.isDemoMode {
                return existing
            }
            return .unpaired
        }

        let prefs = DeviceStorage.loadPreferences()
        let caps = DeviceStorage.loadCachedCapabilities() ?? ACCapabilitiesSnapshot()
        let previous = DeviceStorage.loadWidgetSnapshot()

        if device.version == 3, DeviceStorage.loadCredentials(forDeviceId: device.deviceId) == nil {
            var snap = previous ?? baseSnapshot(device: device, prefs: prefs, caps: caps)
            snap.isPaired = true
            snap.isReachable = false
            snap.errorMessage = "Open app to sign in"
            DeviceStorage.saveWidgetSnapshot(snap)
            return snap
        }

        let creds = DeviceStorage.loadCredentials(forDeviceId: device.deviceId)
        let conn = MideaLANConnection(
            host: device.ip,
            port: device.port,
            deviceId: device.deviceId,
            version: device.version,
            tokenHex: creds?.token,
            keyHex: creds?.key,
            postHandshakeDelayMs: 350
        )

        do {
            var latestState: ACStateSnapshot?
            var latestWatts: Double? = previous?.activeWatts
            var latestIECO = previous?.ieco ?? false
            var latestOutSilent = previous?.outSilent ?? false

            let stateReplies = try await conn.send(frame: frameBuilder.buildGetState(), retries: 1)
            for reply in stateReplies {
                if case .state(let snap) = try? MideaACResponseParser.decode(frame: reply) {
                    latestState = snap
                }
            }

            if caps.supportsEnergyStats,
               let g4Replies = try? await conn.send(frame: frameBuilder.buildGetGroupData(4), retries: 1) {
                for reply in g4Replies {
                    if case .group4(let g4) = try? MideaACResponseParser.decode(frame: reply) {
                        latestWatts = prefs.energyFormat == .binary
                            ? (g4.realTimePowerBinary ?? g4.realTimePowerBCD)
                            : (g4.realTimePowerBCD ?? g4.realTimePowerBinary)
                    }
                }
            }

            let propIds = [MideaPropertyId.ieco, .outSilent].filter { caps.supportedPropertyIds.contains($0) }
            if !propIds.isEmpty,
               let propReplies = try? await conn.send(frame: frameBuilder.buildGetProperties(propIds), retries: 1) {
                for reply in propReplies {
                    if case .properties(let props) = try? MideaACResponseParser.decode(frame: reply) {
                        if let v = props.ieco { latestIECO = v }
                        if let v = props.outSilent { latestOutSilent = v }
                    }
                }
            }

            await conn.disconnect()

            var updated = mergeSnapshot(
                previous: previous,
                device: device,
                prefs: prefs,
                caps: caps,
                state: latestState,
                watts: latestWatts,
                ieco: latestIECO,
                outSilent: latestOutSilent
            )
            updated.isReachable = true
            updated.errorMessage = nil
            updated.lastUpdated = Date()
            DeviceStorage.saveWidgetSnapshot(updated)
            return updated
        } catch {
            await conn.disconnect()
            var offline = previous ?? baseSnapshot(device: device, prefs: prefs, caps: caps)
            offline.displayName = device.displayName
            offline.ip = device.ip
            offline.isPaired = true
            offline.isReachable = false
            offline.errorMessage = error.localizedDescription
            offline.lastUpdated = Date()
            DeviceStorage.saveWidgetSnapshot(offline)
            return offline
        }
    }

    func togglePower() async -> WidgetSnapshot {
        await mutateState { state, _ in
            state.powerOn.toggle()
        }
    }

    func setPower(_ on: Bool) async -> WidgetSnapshot {
        await mutateState { state, _ in
            state.powerOn = on
        }
    }

    func adjustTemperature(delta: Double) async -> WidgetSnapshot {
        await mutateState { state, caps in
            state.targetTemperature = Self.clampedTemperature(
                current: state.targetTemperature,
                delta: delta,
                minTemp: caps.minTemperature,
                maxTemp: caps.maxTemperature
            )
        }
    }

    func setMode(_ mode: OperationalMode) async -> WidgetSnapshot {
        await mutateState { state, _ in
            state.mode = mode
            state.powerOn = true
        }
    }

    private func mutateState(
        _ transform: @Sendable (inout ACCommandState, ACCapabilitiesSnapshot) -> Void
    ) async -> WidgetSnapshot {
        guard let device = DeviceStorage.loadPairedDevice() else {
            if var demoSnap = DeviceStorage.loadWidgetSnapshot(), demoSnap.isDemoMode {
                var cmd = ACCommandState(
                    powerOn: demoSnap.powerOn,
                    targetTemperature: demoSnap.targetTemperature,
                    mode: demoSnap.mode,
                    fanSpeedRaw: demoSnap.fanSpeedRaw,
                    swingMode: demoSnap.swingMode,
                    eco: demoSnap.eco,
                    turbo: demoSnap.turbo,
                    sleep: demoSnap.sleep,
                    beepOn: demoSnap.sound
                )
                let caps = DeviceStorage.loadCachedCapabilities() ?? ACCapabilitiesSnapshot()
                transform(&cmd, caps)
                demoSnap.powerOn = cmd.powerOn
                demoSnap.targetTemperature = cmd.targetTemperature
                demoSnap.mode = cmd.mode
                demoSnap.lastUpdated = Date()
                DeviceStorage.saveWidgetSnapshot(demoSnap)
                await reloadWidgets()
                return demoSnap
            }
            return .unpaired
        }

        let prefs = DeviceStorage.loadPreferences()
        let caps = DeviceStorage.loadCachedCapabilities() ?? ACCapabilitiesSnapshot()
        let previous = DeviceStorage.loadWidgetSnapshot()
        let creds = DeviceStorage.loadCredentials(forDeviceId: device.deviceId)

        if device.version == 3, creds == nil {
            var snap = previous ?? baseSnapshot(device: device, prefs: prefs, caps: caps)
            snap.isPaired = true
            snap.isReachable = false
            snap.errorMessage = "Open app to sign in"
            DeviceStorage.saveWidgetSnapshot(snap)
            return snap
        }

        let conn = MideaLANConnection(
            host: device.ip,
            port: device.port,
            deviceId: device.deviceId,
            version: device.version,
            tokenHex: creds?.token,
            keyHex: creds?.key,
            postHandshakeDelayMs: 350
        )

        do {
            var fetchedState: ACStateSnapshot?
            let stateReplies = try await conn.send(frame: frameBuilder.buildGetState(), retries: 1)
            for reply in stateReplies {
                if case .state(let snap) = try? MideaACResponseParser.decode(frame: reply) {
                    fetchedState = snap
                }
            }

            var cmdState = buildCommandState(from: fetchedState, fallback: previous)
            transform(&cmdState, caps)

            var resultingState = fetchedState
            let setReplies = try await conn.send(frame: frameBuilder.buildSetState(cmdState), retries: 1)
            for reply in setReplies {
                if case .state(let snap) = try? MideaACResponseParser.decode(frame: reply) {
                    resultingState = snap
                }
            }

            var updatedWatts = previous?.activeWatts
            if caps.supportsEnergyStats,
               let g4Replies = try? await conn.send(frame: frameBuilder.buildGetGroupData(4), retries: 1) {
                for reply in g4Replies {
                    if case .group4(let g4) = try? MideaACResponseParser.decode(frame: reply) {
                        updatedWatts = prefs.energyFormat == .binary
                            ? (g4.realTimePowerBinary ?? g4.realTimePowerBCD)
                            : (g4.realTimePowerBCD ?? g4.realTimePowerBinary)
                    }
                }
            }

            await conn.disconnect()

            var updated = mergeSnapshot(
                previous: previous,
                device: device,
                prefs: prefs,
                caps: caps,
                state: resultingState,
                watts: updatedWatts,
                ieco: previous?.ieco ?? false,
                outSilent: previous?.outSilent ?? false
            )
            // Ensure optimistic command values take precedence if device ack echoed lag
            updated.powerOn = cmdState.powerOn
            updated.targetTemperature = cmdState.targetTemperature
            updated.mode = cmdState.mode
            updated.isReachable = true
            updated.errorMessage = nil
            updated.lastUpdated = Date()

            DeviceStorage.saveWidgetSnapshot(updated)
            await reloadWidgets()
            return updated
        } catch {
            await conn.disconnect()
            var offline = previous ?? baseSnapshot(device: device, prefs: prefs, caps: caps)
            offline.displayName = device.displayName
            offline.ip = device.ip
            offline.isPaired = true
            offline.isReachable = false
            offline.errorMessage = error.localizedDescription
            offline.lastUpdated = Date()
            DeviceStorage.saveWidgetSnapshot(offline)
            await reloadWidgets()
            return offline
        }
    }

    private func reloadWidgets() async {
        await MainActor.run {
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
        }
    }

    private func buildCommandState(from live: ACStateSnapshot?, fallback: WidgetSnapshot?) -> ACCommandState {
        if let live {
            return ACCommandState(
                powerOn: live.powerOn,
                targetTemperature: live.targetTemperature,
                mode: live.mode,
                fanSpeedRaw: live.fanSpeedRaw,
                swingMode: live.swingMode,
                eco: live.eco,
                turbo: live.turbo,
                sleep: live.sleep,
                freezeProtection: live.freezeProtection,
                fahrenheit: false,
                followMe: live.followMe,
                purifier: live.purifier,
                targetHumidity: live.targetHumidity ?? 45,
                beepOn: fallback?.sound ?? true
            )
        }
        return ACCommandState(
            powerOn: fallback?.powerOn ?? false,
            targetTemperature: fallback?.targetTemperature ?? 22.0,
            mode: fallback?.mode ?? .cool,
            fanSpeedRaw: fallback?.fanSpeedRaw ?? FanSpeedPreset.auto.rawValue,
            swingMode: fallback?.swingMode ?? .off,
            eco: fallback?.eco ?? false,
            turbo: fallback?.turbo ?? false,
            sleep: fallback?.sleep ?? false,
            beepOn: fallback?.sound ?? true
        )
    }

    private func baseSnapshot(device: PairedDevice, prefs: AppPreferences, caps: ACCapabilitiesSnapshot) -> WidgetSnapshot {
        WidgetSnapshot(
            displayName: device.displayName,
            ip: device.ip,
            isPaired: true,
            isReachable: false,
            isDemoMode: false,
            powerOn: false,
            targetTemperature: 22.0,
            minTemperature: caps.minTemperature,
            maxTemperature: caps.maxTemperature,
            mode: .cool,
            fanSpeedRaw: FanSpeedPreset.auto.rawValue,
            swingMode: .off,
            eco: false,
            turbo: false,
            sleep: false,
            ieco: false,
            outSilent: false,
            sound: true,
            indoorTemperature: nil,
            outdoorTemperature: nil,
            activeWatts: nil,
            useFahrenheit: prefs.useFahrenheit,
            supportedModes: caps.supportedModes,
            supportsIECO: caps.supportsIECO,
            supportsOutSilent: caps.supportsOutSilent,
            lastUpdated: Date(),
            errorMessage: nil
        )
    }

    private func mergeSnapshot(
        previous: WidgetSnapshot?,
        device: PairedDevice,
        prefs: AppPreferences,
        caps: ACCapabilitiesSnapshot,
        state: ACStateSnapshot?,
        watts: Double?,
        ieco: Bool,
        outSilent: Bool
    ) -> WidgetSnapshot {
        var snap = previous ?? baseSnapshot(device: device, prefs: prefs, caps: caps)
        snap.displayName = device.displayName
        snap.ip = device.ip
        snap.isPaired = true
        snap.isDemoMode = false
        snap.minTemperature = caps.minTemperature
        snap.maxTemperature = caps.maxTemperature
        snap.useFahrenheit = prefs.useFahrenheit
        snap.supportedModes = caps.supportedModes
        snap.supportsIECO = caps.supportsIECO
        snap.supportsOutSilent = caps.supportsOutSilent
        snap.ieco = ieco
        snap.outSilent = outSilent
        snap.activeWatts = watts

        if let state {
            snap.powerOn = state.powerOn
            snap.targetTemperature = state.targetTemperature
            snap.mode = state.mode
            snap.fanSpeedRaw = state.fanSpeedRaw
            snap.swingMode = state.swingMode
            snap.eco = state.eco
            snap.turbo = state.turbo
            snap.sleep = state.sleep
            if let indoor = state.indoorTemperature { snap.indoorTemperature = indoor }
            if let outdoor = state.outdoorTemperature { snap.outdoorTemperature = outdoor }
        }
        return snap
    }
}
