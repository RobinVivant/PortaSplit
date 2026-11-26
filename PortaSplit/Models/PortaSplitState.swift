import Foundation

enum ConnectionStatus: Sendable, Equatable {
    case disconnected
    case connecting
    case connected(Date)
    case reconnecting(String)
    case error(String)
    case demo

    var isConnectedOrDemo: Bool {
        switch self {
        case .connected, .demo: return true
        default: return false
        }
    }

    var badgeTitle: String {
        switch self {
        case .disconnected: return "Offline"
        case .connecting: return "Connecting"
        case .connected: return "Local LAN"
        case .reconnecting: return "Reconnecting"
        case .error: return "Unreachable"
        case .demo: return "Demo Mode"
        }
    }
}

struct ACState: Sendable, Equatable {
    var powerOn: Bool = false
    var targetTemperature: Double = 22.0
    var mode: OperationalMode = .cool
    var fanSpeedRaw: UInt8 = FanSpeedPreset.auto.rawValue
    var swingMode: SwingMode = .off
    var eco: Bool = false
    var turbo: Bool = false
    var sleep: Bool = false
    var ieco: Bool = false
    var outSilent: Bool = false
    var freezeProtection: Bool = false
    var displayOn: Bool = true
    var sound: Bool = true
    var followMe: Bool = false
    var purifier: Bool = false
    var targetHumidity: UInt8 = 45
    var rateSelect: RateSelect = .off
    var verticalSwingAngle: SwingAngle = .off
    var horizontalSwingAngle: SwingAngle = .off
    var indoorTemperature: Double?
    var outdoorTemperature: Double?
    var indoorHumidity: Int?
    var filterAlert: Bool = false
    var selfCleanActive: Bool = false
    var errorCode: UInt8 = 0

    func toCommandState() -> ACCommandState {
        ACCommandState(
            powerOn: powerOn,
            targetTemperature: targetTemperature,
            mode: mode,
            fanSpeedRaw: fanSpeedRaw,
            swingMode: swingMode,
            eco: eco,
            turbo: turbo,
            sleep: sleep,
            freezeProtection: freezeProtection,
            fahrenheit: false,
            followMe: followMe,
            purifier: purifier,
            targetHumidity: targetHumidity,
            beepOn: sound
        )
    }

    var isFanSpeedAdjustable: Bool {
        mode != .auto && mode != .dry && mode != .smartDry
    }

    var fanSpeedDescription: String {
        if let preset = FanSpeedPreset.nearestPreset(for: Int(fanSpeedRaw)) {
            if preset == .auto { return "Auto" }
            if preset == .max { return "Max (100%)" }
            return "\(preset.title) (\(fanSpeedRaw)%)"
        }
        return "\(fanSpeedRaw)%"
    }
}

struct ACTelemetry: Sendable, Equatable {
    var realTimePowerBCD: Double?
    var realTimePowerBinary: Double?
    var currentEnergyBCD: Double?
    var currentEnergyBinary: Double?
    var totalEnergyBCD: Double?
    var totalEnergyBinary: Double?
    var outdoorUnitPower: Double?

    var compressorFrequency: Int?
    var targetCompressorFrequency: Int?
    var compressorCurrent: Int?
    var compressorVoltage: Int?

    var indoorCoilTemperature: Double?
    var outdoorCoilTemperature: Double?
    var dischargePipeTemperature: Int?

    var indoorFanSpeedRPM: Int?
    var targetIndoorFanSpeedRPM: Int?
    var outdoorFanSpeedRPM: Int?

    var waterPumpRunning: Bool?
    var defrostActive: Bool?
    var horizontalLouversAngle: Int?
    var verticalLouversAngle: Int?

    func activePowerWatts(format: EnergyDataFormat) -> Double? {
        switch format {
        case .binary:
            return realTimePowerBinary ?? outdoorUnitPower ?? realTimePowerBCD
        case .bcd:
            return realTimePowerBCD ?? outdoorUnitPower ?? realTimePowerBinary
        }
    }

    func sessionEnergyKWh(format: EnergyDataFormat) -> Double? {
        switch format {
        case .binary: return currentEnergyBinary ?? currentEnergyBCD
        case .bcd: return currentEnergyBCD ?? currentEnergyBinary
        }
    }

    func totalEnergyKWh(format: EnergyDataFormat) -> Double? {
        switch format {
        case .binary: return totalEnergyBinary ?? totalEnergyBCD
        case .bcd: return totalEnergyBCD ?? totalEnergyBinary
        }
    }
}

struct TelemetrySample: Identifiable, Sendable, Equatable {
    let id: UUID
    let timestamp: Date
    let watts: Double?
    let indoorTemp: Double?
    let outdoorTemp: Double?
    let compressorHz: Int?

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        watts: Double?,
        indoorTemp: Double?,
        outdoorTemp: Double?,
        compressorHz: Int?
    ) {
        self.id = id
        self.timestamp = timestamp
        self.watts = watts
        self.indoorTemp = indoorTemp
        self.outdoorTemp = outdoorTemp
        self.compressorHz = compressorHz
    }
}

extension ACCapabilitiesSnapshot {
    var supportedPropertyIds: [MideaPropertyId] {
        var props: [MideaPropertyId] = []
        if supportsVerticalSwingAngle { props.append(.swingUDAngle) }
        if supportsHorizontalSwingAngle { props.append(.swingLRAngle) }
        if supportsIECO { props.append(.ieco) }
        if supportsOutSilent { props.append(.outSilent) }
        if supportsSound { props.append(.sound) }
        if supportsSelfClean { props.append(.selfClean) }
        if supportedRateSelects.count > 1 { props.append(.rateSelect) }
        return props
    }
}

enum TemperatureFormatter {
    static func displayValue(_ celsius: Double, useFahrenheit: Bool) -> Double {
        useFahrenheit ? (celsius * 9.0 / 5.0 + 32.0) : celsius
    }

    static func formatTarget(_ celsius: Double, useFahrenheit: Bool) -> String {
        if useFahrenheit {
            let f = Int((celsius * 9.0 / 5.0 + 32.0).rounded())
            return "\(f)°"
        }
        return String(format: "%.1f°", celsius)
    }

    static func formatSensor(_ celsius: Double?, useFahrenheit: Bool) -> String {
        guard let celsius else { return "--" }
        if useFahrenheit {
            let f = celsius * 9.0 / 5.0 + 32.0
            return String(format: "%.1f°F", f)
        }
        return String(format: "%.1f°C", celsius)
    }
}
