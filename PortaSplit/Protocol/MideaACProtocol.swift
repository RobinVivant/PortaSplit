import Foundation

enum MideaFrameType: UInt8, Sendable {
    case control = 0x02
    case query = 0x03
    case report = 0x04
}

enum MideaResponseId: UInt8, Sendable {
    case propertiesAck = 0xB0
    case properties = 0xB1
    case capabilities = 0xB5
    case state = 0xC0
    case groupData = 0xC1
}

enum OperationalMode: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case auto = 1
    case cool = 2
    case dry = 3
    case heat = 4
    case fanOnly = 5
    case smartDry = 6

    var id: UInt8 { rawValue }

    var title: String {
        switch self {
        case .auto: return "Auto"
        case .cool: return "Cool"
        case .dry: return "Dry"
        case .heat: return "Heat"
        case .fanOnly: return "Fan"
        case .smartDry: return "Smart Dry"
        }
    }

    var symbolName: String {
        switch self {
        case .auto: return "sparkles"
        case .cool: return "snowflake"
        case .dry: return "drop.fill"
        case .heat: return "flame.fill"
        case .fanOnly: return "fan.fill"
        case .smartDry: return "humidity.fill"
        }
    }
}

enum FanSpeedPreset: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case silent = 20
    case low = 40
    case medium = 60
    case high = 80
    case max = 100
    case auto = 102

    var id: UInt8 { rawValue }

    var title: String {
        switch self {
        case .silent: return "Silent"
        case .low: return "Low"
        case .medium: return "Med"
        case .high: return "High"
        case .max: return "Max"
        case .auto: return "Auto"
        }
    }

    static func nearestPreset(for raw: Int) -> FanSpeedPreset? {
        FanSpeedPreset(rawValue: UInt8(clamping: raw))
    }
}

enum SwingMode: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case off = 0x00
    case horizontal = 0x03
    case vertical = 0x0C
    case both = 0x0F

    var id: UInt8 { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .vertical: return "Vertical"
        case .horizontal: return "Horizontal"
        case .both: return "Both"
        }
    }
}

enum SwingAngle: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case off = 0
    case pos1 = 1
    case pos2 = 25
    case pos3 = 50
    case pos4 = 75
    case pos5 = 100

    var id: UInt8 { rawValue }

    var title: String {
        switch self {
        case .off: return "Auto"
        case .pos1: return "Highest"
        case .pos2: return "Upper"
        case .pos3: return "Middle"
        case .pos4: return "Lower"
        case .pos5: return "Lowest"
        }
    }
}

enum RateSelect: UInt8, CaseIterable, Codable, Sendable, Identifiable {
    case off = 100
    case gear75 = 75
    case gear50 = 50
    case level5 = 80
    case level4 = 60
    case level3 = 40
    case level2 = 20
    case level1 = 1

    var id: UInt8 { rawValue }

    var title: String {
        switch self {
        case .off: return "100%"
        case .gear75: return "75%"
        case .gear50: return "50%"
        case .level5: return "L5 (80%)"
        case .level4: return "L4 (60%)"
        case .level3: return "L3 (40%)"
        case .level2: return "L2 (20%)"
        case .level1: return "L1 (Min)"
        }
    }
}

enum MideaPropertyId: UInt16, CaseIterable, Sendable {
    case swingUDAngle = 0x0009
    case swingLRAngle = 0x000A
    case breezeless = 0x0018
    case buzzer = 0x001A
    case selfClean = 0x0039
    case breezeAway = 0x0042
    case breezeControl = 0x0043
    case rateSelect = 0x0048
    case breezeAwayDirection = 0x0058
    case cascade = 0x0059
    case flash = 0x0067
    case outSilent = 0x00CD
    case ieco = 0x00E3
    case sound = 0x022C
}

enum MideaCapabilityId: UInt16, Sendable {
    case swingUDAngle = 0x0009
    case swingLRAngle = 0x000A
    case breezeless = 0x0018
    case selfClean = 0x0039
    case breezeAway = 0x0042
    case breezeControl = 0x0043
    case rateSelect = 0x0048
    case freshAir = 0x004B
    case breezeAwayDirection = 0x0058
    case cascade = 0x0059
    case flash = 0x0067
    case outSilent = 0x00CD
    case presetIECO = 0x00E3
    case fanSpeedControl = 0x0210
    case presetECO = 0x0212
    case presetFreezeProtection = 0x0213
    case modes = 0x0214
    case swingModes = 0x0215
    case energy = 0x0216
    case filterRemind = 0x0217
    case auxElectricHeat = 0x0219
    case presetTurbo = 0x021A
    case anion = 0x021E
    case humidity = 0x021F
    case fahrenheit = 0x0222
    case displayControl = 0x0224
    case temperatures = 0x0225
    case sound = 0x022C
}

struct ACCommandState: Sendable, Equatable {
    var powerOn: Bool = false
    var targetTemperature: Double = 22.0
    var mode: OperationalMode = .cool
    var fanSpeedRaw: UInt8 = FanSpeedPreset.auto.rawValue
    var swingMode: SwingMode = .off
    var eco: Bool = false
    var turbo: Bool = false
    var sleep: Bool = false
    var freezeProtection: Bool = false
    var fahrenheit: Bool = false
    var followMe: Bool = false
    var purifier: Bool = false
    var targetHumidity: UInt8 = 45
    var beepOn: Bool = true
}

struct ACStateSnapshot: Sendable, Equatable {
    let powerOn: Bool
    let targetTemperature: Double
    let mode: OperationalMode
    let fanSpeedRaw: UInt8
    let swingMode: SwingMode
    let turbo: Bool
    let eco: Bool
    let sleep: Bool
    let fahrenheit: Bool
    let indoorTemperature: Double?
    let outdoorTemperature: Double?
    let filterAlert: Bool
    let displayOn: Bool
    let freezeProtection: Bool
    let followMe: Bool
    let purifier: Bool
    let targetHumidity: UInt8?
    let errorCode: UInt8
}

struct ACCapabilitiesSnapshot: Codable, Sendable, Equatable {
    var minTemperature: Double = 16.0
    var maxTemperature: Double = 30.0
    var supportedModes: [OperationalMode] = [.cool, .heat, .dry, .fanOnly, .auto]
    var supportedFanSpeeds: [FanSpeedPreset] = [.silent, .low, .medium, .high, .max, .auto]
    var supportsCustomFanSpeed: Bool = true
    var supportedSwingModes: [SwingMode] = [.off, .vertical]
    var supportsVerticalSwingAngle: Bool = false
    var supportsHorizontalSwingAngle: Bool = false
    var supportsECO: Bool = true
    var supportsIECOCool: Bool = false
    var supportsIECOHeat: Bool = false
    var iecoNumber: UInt8 = 1
    var supportsTurboCool: Bool = true
    var supportsTurboHeat: Bool = true
    var supportsFreezeProtection: Bool = false
    var supportsDisplayControl: Bool = true
    var supportsSound: Bool = false
    var supportsOutSilent: Bool = false
    var supportsSelfClean: Bool = false
    var supportsEnergyStats: Bool = true
    var supportsHumidity: Bool = false
    var supportsTargetHumidity: Bool = false
    var supportedRateSelects: [RateSelect] = [.off]
    var additionalCapabilitiesPending: Bool = false

    var supportsIECO: Bool { supportsIECOCool || supportsIECOHeat }
    var supportsTurbo: Bool { supportsTurboCool || supportsTurboHeat }
}

struct ACPropertiesSnapshot: Sendable, Equatable {
    var verticalSwingAngle: SwingAngle?
    var horizontalSwingAngle: SwingAngle?
    var ieco: Bool?
    var outSilent: Bool?
    var sound: Bool?
    var selfCleanActive: Bool?
    var rateSelect: RateSelect?
    var breezeless: Bool?
    var breezeAway: Bool?
    var flash: Bool?
}

struct ACGroup1Snapshot: Sendable, Equatable {
    let compressorFrequency: Int
    let targetCompressorFrequency: Int
    let compressorCurrent: Int
    let compressorVoltage: Int
    let indoorTemperature: Double
    let indoorCoilTemperature: Double
    let outdoorCoilTemperature: Double
    let outdoorTemperature: Double
    let dischargePipeTemperature: Int
}

struct ACGroup2Snapshot: Sendable, Equatable {
    let targetIndoorFanSpeed: Int
    let indoorFanSpeed: Int
    let waterPumpRunning: Bool
}

struct ACGroup4Snapshot: Sendable, Equatable {
    let totalEnergyBCD: Double?
    let currentEnergyBCD: Double?
    let realTimePowerBCD: Double?
    let totalEnergyBinary: Double?
    let currentEnergyBinary: Double?
    let realTimePowerBinary: Double?
}

struct ACGroup5Snapshot: Sendable, Equatable {
    let indoorHumidity: Int?
    let outdoorFanSpeed: Int
    let defrostActive: Bool
}

struct ACGroup7Snapshot: Sendable, Equatable {
    let outdoorUnitPower: Double
}

struct ACGroup11Snapshot: Sendable, Equatable {
    let horizontalLouversAngle: Int
    let verticalLouversAngle: Int
}

enum MideaDecodedResponse: Sendable, Equatable {
    case state(ACStateSnapshot)
    case capabilities(ACCapabilitiesSnapshot)
    case properties(ACPropertiesSnapshot)
    case group1(ACGroup1Snapshot)
    case group2(ACGroup2Snapshot)
    case group4(ACGroup4Snapshot)
    case group5(ACGroup5Snapshot)
    case group7(ACGroup7Snapshot)
    case group11(ACGroup11Snapshot)
    case unknown(UInt8)
}

enum MideaACProtocolError: Error, LocalizedError, Sendable {
    case frameTooShort
    case badFrameChecksum
    case unexpectedDeviceType(UInt8)
    case badPayloadChecksum

    var errorDescription: String? {
        switch self {
        case .frameTooShort:
            return "AC frame was too short."
        case .badFrameChecksum:
            return "AC frame failed checksum verification."
        case .unexpectedDeviceType(let found):
            return String(format: "Unexpected device type 0x%02X.", found)
        case .badPayloadChecksum:
            return "AC payload failed CRC8/checksum verification."
        }
    }
}

final class MideaACFrameBuilder: @unchecked Sendable {
    private var messageId: UInt8 = 0
    private let lock = NSLock()
    private let controlSource: UInt8 = 0x02

    private func nextMessageId() -> UInt8 {
        lock.lock()
        defer { lock.unlock() }
        messageId &+= 1
        return messageId
    }

    func wrapCommand(payload: Data, frameType: MideaFrameType) -> Data {
        var body = payload
        body.append(nextMessageId())
        body.append(MideaCrypto.crc8_854(body))

        var header = Data(count: 10)
        header[0] = 0xAA
        header[1] = UInt8(truncatingIfNeeded: body.count + 10)
        header[2] = 0xAC
        header[8] = 0x00
        header[9] = frameType.rawValue

        var frame = header + body
        let checksum = MideaCrypto.frameChecksum(Data(frame.dropFirst()))
        frame.append(checksum)
        return frame
    }

    func buildGetCapabilities(additional: Bool = false) -> Data {
        let payload = additional ? Data([0xB5, 0x01, 0x01, 0x01]) : Data([0xB5, 0x01, 0x00])
        return wrapCommand(payload: payload, frameType: .query)
    }

    func buildGetState() -> Data {
        let payload = Data([
            0x41,
            0x81, 0x00, 0xFF, 0x03, 0xFF, 0x00,
            0x02, // Indoor temperature request
            0x00, 0x00, 0x00, 0x00,
            0x00, 0x00, 0x00, 0x00,
            0x00, 0x00, 0x00, 0x00,
            0x03,
        ])
        return wrapCommand(payload: payload, frameType: .query)
    }

    func buildGetGroupData(_ group: UInt8) -> Data {
        var payload = Data(count: 20)
        payload[0] = 0x41
        payload[1] = 0x21
        payload[2] = 0x01
        payload[3] = 0x40 | group
        return wrapCommand(payload: payload, frameType: .query)
    }

    func buildToggleDisplay(beepOn: Bool) -> Data {
        let beep: UInt8 = beepOn ? 0x40 : 0x00
        let payload = Data([
            0x41,
            controlSource | beep,
            0x00, 0xFF, 0x02,
            0x00, 0x02, 0x00, 0x00,
            0x00, 0x00, 0x00, 0x00,
            0x00, 0x00, 0x00, 0x00,
            0x00, 0x00, 0x00, 0x00,
        ])
        return wrapCommand(payload: payload, frameType: .query)
    }

    func buildSetState(_ state: ACCommandState) -> Data {
        let beep: UInt8 = state.beepOn ? 0x40 : 0x00
        let power: UInt8 = state.powerOn ? 0x01 : 0x00

        let clampedTemp = max(12.0, min(31.0, state.targetTemperature))
        let integralTemp = Int(floor(clampedTemp))
        let fractionalTemp = clampedTemp - Double(integralTemp)

        var temperature: UInt8
        let temperatureAlt: UInt8
        if (17...30).contains(integralTemp) {
            temperature = UInt8((integralTemp - 16) & 0x0F)
            temperatureAlt = 0
        } else {
            temperature = 0
            temperatureAlt = UInt8((integralTemp - 12) & 0x1F)
        }

        if fractionalTemp >= 0.45 {
            temperature |= 0x10
        }

        let modeByte: UInt8 = (state.mode.rawValue & 0x07) << 5
        let swingByte: UInt8 = 0x30 | (state.swingMode.rawValue & 0x3F)
        let ecoByte: UInt8 = state.eco ? 0x80 : 0x00
        let purifierByte: UInt8 = state.purifier ? 0x20 : 0x00
        let sleepByte: UInt8 = state.sleep ? 0x01 : 0x00
        let turboByte: UInt8 = state.turbo ? 0x02 : 0x00
        let fahrenheitByte: UInt8 = state.fahrenheit ? 0x04 : 0x00
        let turboAltByte: UInt8 = state.turbo ? 0x20 : 0x00
        let followMeByte: UInt8 = state.followMe ? 0x80 : 0x00
        let humidityByte: UInt8 = state.targetHumidity & 0x7F
        let freezeProtectByte: UInt8 = state.freezeProtection ? 0x80 : 0x00

        let payload = Data([
            0x40,
            controlSource | beep | power,
            temperature | modeByte,
            state.fanSpeedRaw,
            0x7F, 0x7F, 0x00,
            swingByte,
            followMeByte | turboAltByte,
            ecoByte | purifierByte,
            sleepByte | turboByte | fahrenheitByte,
            0x00, 0x00, 0x00, 0x00,
            0x00, 0x00, 0x00,
            temperatureAlt,
            humidityByte,
            0x00,
            freezeProtectByte,
            0x00,
            0x00,
        ])

        return wrapCommand(payload: payload, frameType: .control)
    }

    func buildGetProperties(_ properties: [MideaPropertyId]) -> Data {
        var payload = Data([0xB1, UInt8(clamping: properties.count)])
        for prop in properties {
            var idLE = prop.rawValue.littleEndian
            withUnsafeBytes(of: &idLE) { payload.append(contentsOf: $0) }
        }
        return wrapCommand(payload: payload, frameType: .query)
    }

    func buildSetProperties(_ encodedProperties: [(MideaPropertyId, Data)], beepOn: Bool) -> Data {
        var allProps = encodedProperties.filter { $0.0 != .buzzer }
        allProps.append((.buzzer, Data([beepOn ? 1 : 0])))

        var payload = Data([0xB0, UInt8(clamping: allProps.count)])
        for (prop, value) in allProps {
            var idLE = prop.rawValue.littleEndian
            withUnsafeBytes(of: &idLE) { payload.append(contentsOf: $0) }
            payload.append(UInt8(clamping: value.count))
            payload.append(value)
        }
        return wrapCommand(payload: payload, frameType: .control)
    }

    static func encodeIECOProperty(iecoNumber: UInt8, enabled: Bool) -> Data {
        Data([0x00, iecoNumber, enabled ? 0x01 : 0x00]) + Data(count: 10)
    }

    static func encodeOutSilentProperty(enabled: Bool) -> Data {
        Data([enabled ? 0x03 : 0x00])
    }

    static func encodeBoolProperty(_ enabled: Bool) -> Data {
        Data([enabled ? 0x01 : 0x00])
    }

    static func encodeByteProperty(_ value: UInt8) -> Data {
        Data([value])
    }
}

enum MideaACResponseParser {
    static func decode(frame: Data) throws -> MideaDecodedResponse {
        guard frame.count >= 12 else {
            throw MideaACProtocolError.frameTooShort
        }

        let expectedFrameChecksum = MideaCrypto.frameChecksum(Data(frame[1..<(frame.count - 1)]))
        guard frame[frame.count - 1] == expectedFrameChecksum else {
            throw MideaACProtocolError.badFrameChecksum
        }

        let deviceType = frame[2]
        guard deviceType == 0xAC else {
            throw MideaACProtocolError.unexpectedDeviceType(deviceType)
        }

        let frameType = frame[9]
        let responseId = frame[10]

        let isProperties = responseId == MideaResponseId.properties.rawValue ||
            responseId == MideaResponseId.propertiesAck.rawValue

        if !isProperties {
            let payloadWithCRC = Data(frame[10..<(frame.count - 1)])
            guard payloadWithCRC.count >= 2 else {
                throw MideaACProtocolError.frameTooShort
            }
            let body = Data(payloadWithCRC.dropLast())
            let rxTail = payloadWithCRC[payloadWithCRC.count - 1]
            let crc = MideaCrypto.crc8_854(body)
            let cs = MideaCrypto.frameChecksum(body)
            guard rxTail == crc || rxTail == cs else {
                throw MideaACProtocolError.badPayloadChecksum
            }
        }

        let payload = Data(frame[10..<(frame.count - 2)])
        guard !payload.isEmpty else {
            throw MideaACProtocolError.frameTooShort
        }

        if responseId == MideaResponseId.state.rawValue {
            return .state(try parseState(payload))
        } else if responseId == MideaResponseId.capabilities.rawValue && frameType == MideaFrameType.query.rawValue {
            return .capabilities(parseCapabilities(payload))
        } else if isProperties {
            return .properties(parseProperties(payload))
        } else if responseId == MideaResponseId.groupData.rawValue, payload.count > 3 {
            let group = payload[3] & 0x0F
            switch group {
            case 1: return .group1(parseGroup1(payload))
            case 2: return .group2(parseGroup2(payload))
            case 4: return .group4(parseGroup4(payload))
            case 5: return .group5(parseGroup5(payload))
            case 7: return .group7(parseGroup7(payload))
            case 11: return .group11(parseGroup11(payload))
            default: return .unknown(responseId)
            }
        }

        return .unknown(responseId)
    }

    private static func parseTemperature(_ raw: UInt8, decimal: Double, fahrenheit: Bool) -> Double? {
        if raw == 0xFF { return nil }
        let temp = (Double(raw) - 50.0) / 2.0
        if !fahrenheit && decimal != 0 {
            let intPart = Double(Int(temp))
            return intPart + (temp >= 0 ? decimal : -decimal)
        }
        if decimal >= 0.5 {
            let intPart = Double(Int(temp))
            return intPart + (temp >= 0 ? 0.5 : -0.5)
        }
        return temp
    }

    static func parseState(_ payload: Data) throws -> ACStateSnapshot {
        guard payload.count >= 17 else {
            throw MideaACProtocolError.frameTooShort
        }

        let powerOn = (payload[1] & 0x01) != 0

        var targetTemp = Double(payload[2] & 0x0F) + 16.0
        if (payload[2] & 0x10) != 0 {
            targetTemp += 0.5
        }
        let targetAlt = payload[13] & 0x1F
        if targetAlt != 0 {
            targetTemp = Double(targetAlt) + 12.0 + ((payload[2] & 0x10) != 0 ? 0.5 : 0.0)
        }

        let modeRaw = (payload[2] >> 5) & 0x07
        let mode = OperationalMode(rawValue: modeRaw) ?? .fanOnly
        let fanSpeedRaw = payload[3] & 0x7F
        let swingRaw = payload[7] & 0x0F
        let swingMode = SwingMode(rawValue: swingRaw) ?? .off

        let turbo = (payload[8] & 0x20) != 0 || (payload[10] & 0x02) != 0
        let followMe = (payload[8] & 0x80) != 0
        let eco = (payload[9] & 0x10) != 0
        let purifier = (payload[9] & 0x20) != 0
        let sleep = (payload[10] & 0x01) != 0
        let fahrenheit = (payload[10] & 0x04) != 0

        let indoorDecimal = Double(payload[15] & 0x0F) / 10.0
        let outdoorDecimal = Double(payload[15] >> 4) / 10.0
        let indoorTemp = parseTemperature(payload[11], decimal: indoorDecimal, fahrenheit: fahrenheit)
        let outdoorTemp = parseTemperature(payload[12], decimal: outdoorDecimal, fahrenheit: fahrenheit)

        let filterAlert = (payload[13] & 0x20) != 0
        let displayOn = payload[14] != 0x70
        let errorCode = payload[16]

        let targetHumidity: UInt8? = payload.count >= 20 ? (payload[19] & 0x7F) : nil
        let freezeProtection: Bool = payload.count >= 22 ? ((payload[21] & 0x80) != 0) : false

        return ACStateSnapshot(
            powerOn: powerOn,
            targetTemperature: targetTemp,
            mode: mode,
            fanSpeedRaw: fanSpeedRaw,
            swingMode: swingMode,
            turbo: turbo,
            eco: eco,
            sleep: sleep,
            fahrenheit: fahrenheit,
            indoorTemperature: indoorTemp,
            outdoorTemperature: outdoorTemp,
            filterAlert: filterAlert,
            displayOn: displayOn,
            freezeProtection: freezeProtection,
            followMe: followMe,
            purifier: purifier,
            targetHumidity: targetHumidity,
            errorCode: errorCode
        )
    }

    static func parseCapabilities(_ payload: Data) -> ACCapabilitiesSnapshot {
        guard payload.count >= 2 else { return ACCapabilitiesSnapshot() }

        var rawCaps: [String: Any] = [:]
        let count = Int(payload[1])
        var slice = payload.dropFirst(2)

        for _ in 0..<count {
            guard slice.count >= 3 else { break }
            let size = Int(slice[slice.startIndex + 2])
            if size == 0 {
                slice = slice.dropFirst(3)
                continue
            }
            guard slice.count >= 3 + size else { break }

            let rawId = UInt16(slice[slice.startIndex]) | (UInt16(slice[slice.startIndex + 1]) << 8)
            let value = Data(slice.dropFirst(3).prefix(size))
            let v0 = value[0]

            if let capId = MideaCapabilityId(rawValue: rawId) {
                switch capId {
                case .swingUDAngle:
                    rawCaps["swing_vertical_angle"] = (v0 == 1)
                case .swingLRAngle:
                    rawCaps["swing_horizontal_angle"] = (v0 == 1)
                case .selfClean:
                    rawCaps["self_clean"] = (v0 == 1)
                case .sound:
                    rawCaps["sound"] = (v0 == 1)
                case .displayControl:
                    rawCaps["display_control"] = [1, 2, 100].contains(Int(v0))
                case .energy:
                    rawCaps["energy_stats"] = [2, 3, 4, 5].contains(Int(v0))
                case .fanSpeedControl:
                    rawCaps["fan_silent"] = [6, 9].contains(Int(v0))
                    rawCaps["fan_low"] = [3, 4, 5, 6, 7, 9].contains(Int(v0))
                    rawCaps["fan_medium"] = [5, 6, 7].contains(Int(v0))
                    rawCaps["fan_high"] = [3, 4, 5, 6, 7, 9].contains(Int(v0))
                    rawCaps["fan_auto"] = [4, 5, 6, 9].contains(Int(v0))
                    rawCaps["fan_custom"] = (v0 == 1)
                case .modes:
                    rawCaps["heat_mode"] = [1, 2, 4, 6, 7, 9, 10, 11, 12, 13].contains(Int(v0))
                    rawCaps["cool_mode"] = [0, 1, 3, 4, 5, 6, 7, 8, 9, 11, 13, 14, 15].contains(Int(v0))
                    rawCaps["dry_mode"] = [0, 1, 5, 6, 9, 11, 13, 14, 15].contains(Int(v0))
                    rawCaps["auto_mode"] = [0, 1, 2, 7, 8, 9, 13, 14].contains(Int(v0))
                case .outSilent:
                    rawCaps["out_silent"] = [1, 3].contains(Int(v0))
                case .presetECO:
                    rawCaps["eco"] = [1, 2].contains(Int(v0))
                case .presetFreezeProtection:
                    rawCaps["freeze_protection"] = (v0 == 1)
                case .presetIECO:
                    rawCaps["ieco"] = Int(v0)
                    if value.count > 1 {
                        rawCaps["ieco_end"] = Int(value[1])
                    }
                case .presetTurbo:
                    rawCaps["turbo_heat"] = [1, 3].contains(Int(v0))
                    rawCaps["turbo_cool"] = [0, 1].contains(Int(v0))
                case .rateSelect:
                    rawCaps["rate_select_2_level"] = (v0 == 1)
                    rawCaps["rate_select_5_level"] = [2, 3].contains(Int(v0))
                case .swingModes:
                    rawCaps["swing_horizontal"] = [1, 3].contains(Int(v0))
                    rawCaps["swing_vertical"] = [0, 1].contains(Int(v0))
                case .humidity:
                    rawCaps["humidity_auto_set"] = [1, 2].contains(Int(v0))
                    rawCaps["humidity_manual_set"] = [2, 3].contains(Int(v0))
                case .temperatures:
                    if size >= 6 {
                        rawCaps["cool_min"] = Double(value[0]) * 0.5
                        rawCaps["cool_max"] = Double(value[1]) * 0.5
                        rawCaps["auto_min"] = Double(value[2]) * 0.5
                        rawCaps["auto_max"] = Double(value[3]) * 0.5
                        rawCaps["heat_min"] = Double(value[4]) * 0.5
                        rawCaps["heat_max"] = Double(value[5]) * 0.5
                    }
                default:
                    break
                }
            }

            slice = slice.dropFirst(3 + size)
        }

        var snapshot = ACCapabilitiesSnapshot()
        var modes: [OperationalMode] = [.fanOnly]
        if rawCaps["dry_mode"] as? Bool == true { modes.append(.dry) }
        if rawCaps["cool_mode"] as? Bool == true { modes.append(.cool) }
        if rawCaps["heat_mode"] as? Bool == true { modes.append(.heat) }
        if rawCaps["auto_mode"] as? Bool == true { modes.append(.auto) }
        let targetHumidity = rawCaps["humidity_manual_set"] as? Bool ?? false
        if targetHumidity { modes.append(.smartDry) }
        snapshot.supportedModes = modes

        var swings: [SwingMode] = [.off]
        let horiz = rawCaps["swing_horizontal"] as? Bool ?? false
        let vert = rawCaps["swing_vertical"] as? Bool ?? false
        if horiz { swings.append(.horizontal) }
        if vert { swings.append(.vertical) }
        if horiz && vert { swings.append(.both) }
        snapshot.supportedSwingModes = swings

        let fanKeysPresent = rawCaps.keys.contains { $0.hasPrefix("fan_") }
        let fanCustom = rawCaps["fan_custom"] as? Bool ?? false
        if fanKeysPresent {
            var speeds: [FanSpeedPreset] = []
            if (rawCaps["fan_silent"] as? Bool == true) || fanCustom { speeds.append(.silent) }
            if (rawCaps["fan_low"] as? Bool == true) || fanCustom { speeds.append(.low) }
            if (rawCaps["fan_medium"] as? Bool == true) || fanCustom { speeds.append(.medium) }
            if (rawCaps["fan_high"] as? Bool == true) || fanCustom { speeds.append(.high) }
            if (rawCaps["fan_auto"] as? Bool == true) || fanCustom { speeds.append(.auto) }
            if fanCustom { speeds.append(.max) }
            snapshot.supportedFanSpeeds = speeds
        } else {
            snapshot.supportedFanSpeeds = [.low, .medium, .high, .auto]
        }
        snapshot.supportsCustomFanSpeed = fanCustom

        snapshot.supportsECO = rawCaps["eco"] as? Bool ?? false
        snapshot.supportsTurboCool = rawCaps["turbo_cool"] as? Bool ?? false
        snapshot.supportsTurboHeat = rawCaps["turbo_heat"] as? Bool ?? false
        snapshot.supportsFreezeProtection = rawCaps["freeze_protection"] as? Bool ?? false
        snapshot.supportsDisplayControl = rawCaps["display_control"] as? Bool ?? false
        snapshot.supportsEnergyStats = rawCaps["energy_stats"] as? Bool ?? false
        snapshot.supportsHumidity = (rawCaps["humidity_auto_set"] as? Bool ?? false) || targetHumidity
        snapshot.supportsTargetHumidity = targetHumidity
        snapshot.supportsVerticalSwingAngle = rawCaps["swing_vertical_angle"] as? Bool ?? false
        snapshot.supportsHorizontalSwingAngle = rawCaps["swing_horizontal_angle"] as? Bool ?? false
        snapshot.supportsSelfClean = rawCaps["self_clean"] as? Bool ?? false
        snapshot.supportsOutSilent = rawCaps["out_silent"] as? Bool ?? false
        snapshot.supportsSound = rawCaps["sound"] as? Bool ?? false

        let ieco = rawCaps["ieco"] as? Int ?? 0
        let iecoEnd = rawCaps["ieco_end"] as? Int ?? 0
        snapshot.supportsIECOCool = [1, 3, 8].contains(ieco) || [1, 2, 8].contains(iecoEnd)
        snapshot.supportsIECOHeat = [3, 4, 8].contains(ieco) || [2, 3, 8].contains(iecoEnd)
        if iecoEnd == 8 {
            snapshot.iecoNumber = 8
        } else if [1, 2, 3].contains(iecoEnd) {
            snapshot.iecoNumber = 3
        } else {
            snapshot.iecoNumber = 1
        }

        if rawCaps["rate_select_5_level"] as? Bool == true {
            snapshot.supportedRateSelects = [.off, .level5, .level4, .level3, .level2, .level1]
        } else if rawCaps["rate_select_2_level"] as? Bool == true {
            snapshot.supportedRateSelects = [.off, .gear75, .gear50]
        } else {
            snapshot.supportedRateSelects = [.off]
        }

        let mins = ["cool_min", "auto_min", "heat_min"].compactMap { rawCaps[$0] as? Double }
        let maxs = ["cool_max", "auto_max", "heat_max"].compactMap { rawCaps[$0] as? Double }
        snapshot.minTemperature = mins.min() ?? 16.0
        snapshot.maxTemperature = maxs.max() ?? 30.0

        if slice.count > 1 {
            snapshot.additionalCapabilitiesPending = slice[slice.endIndex - 2] != 0
        }

        return snapshot
    }

    static func parseProperties(_ payload: Data) -> ACPropertiesSnapshot {
        guard payload.count >= 2 else { return ACPropertiesSnapshot() }

        var propsSnapshot = ACPropertiesSnapshot()
        let count = Int(payload[1])
        var slice = payload.dropFirst(2)

        for _ in 0..<count {
            guard slice.count >= 4 else { break }
            let size = Int(slice[slice.startIndex + 3])
            if size == 0 {
                slice = slice.dropFirst(4)
                continue
            }
            guard slice.count >= 4 + size else { break }

            let rawId = UInt16(slice[slice.startIndex]) | (UInt16(slice[slice.startIndex + 1]) << 8)
            let value = Data(slice.dropFirst(4).prefix(size))

            if let propId = MideaPropertyId(rawValue: rawId) {
                switch propId {
                case .swingUDAngle:
                    propsSnapshot.verticalSwingAngle = SwingAngle(rawValue: value[0])
                case .swingLRAngle:
                    propsSnapshot.horizontalSwingAngle = SwingAngle(rawValue: value[0])
                case .ieco:
                    if value.count >= 2 {
                        propsSnapshot.ieco = value[1] != 0
                    }
                case .outSilent:
                    propsSnapshot.outSilent = value[0] == 3
                case .sound:
                    propsSnapshot.sound = value[0] != 0
                case .selfClean:
                    propsSnapshot.selfCleanActive = value[0] != 0
                case .rateSelect:
                    propsSnapshot.rateSelect = RateSelect(rawValue: value[0])
                case .breezeless:
                    propsSnapshot.breezeless = value[0] != 0
                case .breezeAway:
                    propsSnapshot.breezeAway = value[0] == 2
                case .flash:
                    propsSnapshot.flash = value[0] != 0
                default:
                    break
                }
            }

            slice = slice.dropFirst(4 + size)
        }

        return propsSnapshot
    }

    static func parseGroup1(_ payload: Data) -> ACGroup1Snapshot {
        func at(_ i: Int) -> Int { i < payload.count ? Int(payload[i]) : 0 }
        return ACGroup1Snapshot(
            compressorFrequency: at(4),
            targetCompressorFrequency: at(5),
            compressorCurrent: at(7),
            compressorVoltage: at(8),
            indoorTemperature: Double(at(10) - 30) / 2.0,
            indoorCoilTemperature: Double(at(11) - 30) / 2.0,
            outdoorCoilTemperature: Double(at(12) - 50) / 2.0,
            outdoorTemperature: Double(at(13) - 50) / 2.0,
            dischargePipeTemperature: at(14)
        )
    }

    static func parseGroup2(_ payload: Data) -> ACGroup2Snapshot {
        let targetRPM = payload.count > 4 ? Int(payload[4]) * 8 : 0
        let actualRPM = payload.count > 5 ? Int(payload[5]) * 8 : 0
        let pumpRunning = payload.count > 8 ? (payload[8] & 0x10) != 0 : false
        return ACGroup2Snapshot(
            targetIndoorFanSpeed: targetRPM,
            indoorFanSpeed: actualRPM,
            waterPumpRunning: pumpRunning
        )
    }

    static func parseGroup4(_ payload: Data) -> ACGroup4Snapshot {
        guard payload.count >= 19 else {
            return ACGroup4Snapshot(
                totalEnergyBCD: nil,
                currentEnergyBCD: nil,
                realTimePowerBCD: nil,
                totalEnergyBinary: nil,
                currentEnergyBinary: nil,
                realTimePowerBinary: nil
            )
        }

        func decodeBCD(_ b: UInt8) -> Int {
            10 * Int(b >> 4) + Int(b & 0x0F)
        }

        func parseEnergy(_ s: Int) -> (bcd: Double, binary: Double) {
            let bcd = 10000.0 * Double(decodeBCD(payload[s]))
                + 100.0 * Double(decodeBCD(payload[s + 1]))
                + 1.0 * Double(decodeBCD(payload[s + 2]))
                + 0.01 * Double(decodeBCD(payload[s + 3]))
            let binary = Double(
                (UInt32(payload[s]) << 24)
                | (UInt32(payload[s + 1]) << 16)
                | (UInt32(payload[s + 2]) << 8)
                | UInt32(payload[s + 3])
            ) / 10.0
            return (bcd, binary)
        }

        func parsePower(_ s: Int) -> (bcd: Double, binary: Double) {
            let bcd = 1000.0 * Double(decodeBCD(payload[s]))
                + 10.0 * Double(decodeBCD(payload[s + 1]))
                + 0.1 * Double(decodeBCD(payload[s + 2]))
            let binary = Double(
                (UInt32(payload[s]) << 16)
                | (UInt32(payload[s + 1]) << 8)
                | UInt32(payload[s + 2])
            ) / 10.0
            return (bcd, binary)
        }

        let total = parseEnergy(4)
        let current = parseEnergy(12)
        let power = parsePower(16)

        let valid = total.bcd != 0 || current.bcd != 0 || power.bcd != 0 ||
            total.binary != 0 || current.binary != 0 || power.binary != 0

        return ACGroup4Snapshot(
            totalEnergyBCD: valid ? total.bcd : nil,
            currentEnergyBCD: valid ? current.bcd : nil,
            realTimePowerBCD: valid ? power.bcd : nil,
            totalEnergyBinary: valid ? total.binary : nil,
            currentEnergyBinary: valid ? current.binary : nil,
            realTimePowerBinary: valid ? power.binary : nil
        )
    }

    static func parseGroup5(_ payload: Data) -> ACGroup5Snapshot {
        let humidity = (payload.count > 4 && payload[4] != 0) ? Int(payload[4]) : nil
        let outdoorFan = payload.count > 8 ? Int(payload[8]) * 8 : 0
        let defrost = payload.count > 10 ? payload[10] != 0 : false
        return ACGroup5Snapshot(
            indoorHumidity: humidity,
            outdoorFanSpeed: outdoorFan,
            defrostActive: defrost
        )
    }

    static func parseGroup7(_ payload: Data) -> ACGroup7Snapshot {
        let watts: Double
        if payload.count > 11 {
            watts = Double(Int(payload[10]) + 256 * Int(payload[11]))
        } else {
            watts = 0
        }
        return ACGroup7Snapshot(outdoorUnitPower: watts)
    }

    static func parseGroup11(_ payload: Data) -> ACGroup11Snapshot {
        let horiz = payload.count > 9 ? Int(payload[9]) : 0
        let vert = payload.count > 12 ? Int(payload[12]) : 0
        return ACGroup11Snapshot(
            horizontalLouversAngle: horiz,
            verticalLouversAngle: vert
        )
    }
}
