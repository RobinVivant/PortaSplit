import Foundation
import XCTest
@testable import PortaSplit

final class MideaProtocolTests: XCTestCase {
    private func wrapACResponseFrame(payload: Data, frameType: UInt8 = 0x03) -> Data {
        var body = payload
        body.append(0x01) // message id
        body.append(MideaCrypto.crc8_854(body))

        var header = Data(count: 10)
        header[0] = 0xAA
        header[1] = UInt8(body.count + 10)
        header[2] = 0xAC
        header[9] = frameType

        var frame = header + body
        frame.append(MideaCrypto.frameChecksum(Data(frame.dropFirst())))
        return frame
    }

    func testCRC8AndFrameChecksum() throws {
        let samplePayload = Data([0xB5, 0x01, 0x00, 0x01])
        XCTAssertEqual(MideaCrypto.crc8_854(samplePayload), 0xE5)

        let builder = MideaACFrameBuilder()
        let frame = builder.buildGetCapabilities()
        XCTAssertEqual(frame, try XCTUnwrap(Data(hexString: "aa0fac00000000000003b5010001e5a6")))
    }

    func testUDPIDMatchesCapturedPortaSplit() {
        let deviceId: UInt64 = 152_832_117_733_501
        XCTAssertEqual(
            MideaCrypto.udpid(deviceId: deviceId, endian: .little),
            "4823815b590dfb7917ca615ee7d26f7b"
        )
        XCTAssertEqual(
            MideaCrypto.udpid(deviceId: deviceId, endian: .big),
            "cb21f99e599c9898e06f5ab1efa5443c"
        )
    }

    func testRealDiscoveryResponseParsing() throws {
        let hex =
            "837000c8200f00005a5a0111b8007a80000000005381080d180b1a147d781600008b0000000000000000018000000000" +
            "f323ea192854e05422c3f2f16b75883126c0bc7ba09c8a560ede15c67725844abf653f330a795f6ac31aa8664aa1b8a8" +
            "0f183cdbbabfd2b6a8ba85fcc2cf043ec1714694a76f5d4a18e7cf16e53d767b5324d22a7c00d29cf4d1ad1aa0e4ee4c" +
            "4bdfb3e16e33d88768cc4c3d0658937d0bb19369bf0317b24d3a4de9e6a13106238ab6acb2af40ba6d120873ed65e0e3" +
            "cb21f99e599c9898e06f5ab1efa5443c"

        let packet = try XCTUnwrap(Data(hexString: hex))
        XCTAssertEqual(packet.count, 208)

        let device = try MideaDiscovery.parseDiscoveryResponse(packet, senderIP: "192.168.1.50")
        XCTAssertEqual(device.id, 152_832_117_733_501)
        XCTAssertEqual(device.ip, "192.168.1.50")
        XCTAssertEqual(device.port, 6444)
        XCTAssertEqual(device.version, 3)
        XCTAssertEqual(device.name, "net_ac_0334")
        XCTAssertEqual(device.sn, "0000AC5410A805401AB1108103340000")
        XCTAssertEqual(device.deviceType, 0xAC)
    }

    func testV2PacketEncodeDecodeAndTamperRejection() throws {
        let frame = Data([0xAA, 0x10, 0xAC, 0x00, 0x01, 0x02, 0x03, 0x04])
        let encoded = try V2PacketCodec.encode(deviceId: 152_832_117_733_501, command: frame)
        XCTAssertEqual(encoded[0], 0x5A)
        XCTAssertEqual(encoded[1], 0x5A)

        let decoded = try V2PacketCodec.decode(encoded)
        XCTAssertEqual(decoded, frame)

        var tampered = encoded
        tampered[tampered.count - 1] ^= 0xFF
        XCTAssertThrowsError(try V2PacketCodec.decode(tampered))
    }

    func testV3HandshakeKeyDerivationAndEncryptedRoundTrip() throws {
        let cloudKey = MideaCrypto.randomBytes(count: 32)
        let localSecret = MideaCrypto.randomBytes(count: 32)
        let encryptedSecret = try MideaCrypto.aesCBCEncryptNoPadding(localSecret, key: cloudKey)
        let handshakePayload = encryptedSecret + MideaCrypto.sha256(localSecret)

        let derivedKey = try V3PacketCodec.deriveLocalKey(cloudKey: cloudKey, handshakePayload: handshakePayload)
        XCTAssertEqual(derivedKey, MideaCrypto.xor(localSecret, cloudKey))

        // Test various sizes including exact 16-byte block alignment (pad == 0 when count == 14 or 30)
        for length in [1, 14, 15, 16, 30, 56] {
            let sample = Data((0..<length).map { UInt8($0 & 0xFF) })
            let reqPacket = try V3PacketCodec.encodeEncryptedRequest(packetId: 7, data: sample, localKey: derivedKey)

            // Simulate extracting from stream buffer
            var buffer = Data([0x00, 0xFF]) + reqPacket
            let extracted = V3PacketCodec.extractNextPacket(from: &buffer)
            XCTAssertEqual(extracted, reqPacket)
            XCTAssertTrue(buffer.isEmpty)

            let decoded = try V3PacketCodec.decodeEncryptedResponse(reqPacket, localKey: derivedKey)
            XCTAssertEqual(decoded, sample, "Failed round-trip for payload length \(length)")
        }
    }

    func testSetStateCommandEncodingAndAltTemperature() {
        let builder = MideaACFrameBuilder()

        // 16.0°C uses alternate temperature encoding: byte[18] = 16 - 12 = 4, byte[2] low bits = 0
        let state16 = ACCommandState(
            powerOn: true,
            targetTemperature: 16.0,
            mode: .cool,
            fanSpeedRaw: FanSpeedPreset.high.rawValue,
            swingMode: .vertical,
            eco: false,
            turbo: true,
            sleep: false,
            beepOn: true
        )
        let frame16 = builder.buildSetState(state16)
        // Frame has 10-byte header, so SetState payload[0] is at frame[10]
        XCTAssertEqual(frame16[10], 0x40)
        XCTAssertEqual(frame16[11], 0x02 | 0x40 | 0x01)
        XCTAssertEqual(frame16[12] & 0x1F, 0x00)
        XCTAssertEqual((frame16[12] >> 5) & 0x07, OperationalMode.cool.rawValue)
        XCTAssertEqual(frame16[13], FanSpeedPreset.high.rawValue)
        XCTAssertEqual(frame16[17], 0x30 | SwingMode.vertical.rawValue)
        XCTAssertEqual(frame16[20] & 0x02, 0x02) // turbo bit
        XCTAssertEqual(frame16[28], 4) // 16 - 12

        // 16.5°C sets half-degree bit 0x10 and alt temp = 4
        var state165 = state16
        state165.targetTemperature = 16.5
        let frame165 = builder.buildSetState(state165)
        XCTAssertEqual(frame165[12] & 0x10, 0x10)
        XCTAssertEqual(frame165[28], 4)

        // 22.5°C uses primary encoding: (22 - 16) | 0x10 = 0x16, alt temp = 0
        var state225 = state16
        state225.targetTemperature = 22.5
        state225.mode = .heat
        let frame225 = builder.buildSetState(state225)
        XCTAssertEqual(frame225[12] & 0x1F, 0x16)
        XCTAssertEqual((frame225[12] >> 5) & 0x07, OperationalMode.heat.rawValue)
        XCTAssertEqual(frame225[28], 0)
    }

    func testStateResponseDecodingWithPrecisionAndAltTemp() throws {
        var payload = Data(count: 22)
        payload[0] = 0xC0
        payload[1] = 0x01 // power on
        payload[2] = (OperationalMode.cool.rawValue << 5) | 0x10 // half-degree bit set
        payload[3] = 60 // Medium fan
        payload[7] = SwingMode.vertical.rawValue
        payload[8] = 0x20 // turbo
        payload[9] = 0x10 // eco
        payload[10] = 0x01 // sleep
        // Indoor temp: raw 97 -> (97 - 50)/2 = 23.5 -> decimal 4 -> 23.4
        payload[11] = 97
        // Outdoor temp: raw 106 -> (106 - 50)/2 = 28.0 -> decimal 7 -> 28.7
        payload[12] = 106
        payload[13] = 0x20 | 4 // filter alert + alt temp 16 (12 + 4) -> 16.5°C
        payload[14] = 0x70 // display off
        payload[15] = (7 << 4) | 4
        payload[16] = 0 // error code
        payload[19] = 52 // target humidity
        payload[21] = 0x80 // freeze protection

        let frame = wrapACResponseFrame(payload: payload)
        let decoded = try MideaACResponseParser.decode(frame: frame)
        guard case .state(let state) = decoded else {
            return XCTFail("Expected .state")
        }

        XCTAssertTrue(state.powerOn)
        XCTAssertEqual(state.targetTemperature, 16.5, accuracy: 0.01)
        XCTAssertEqual(state.mode, .cool)
        XCTAssertEqual(state.fanSpeedRaw, 60)
        XCTAssertEqual(state.swingMode, .vertical)
        XCTAssertTrue(state.turbo)
        XCTAssertTrue(state.eco)
        XCTAssertTrue(state.sleep)
        XCTAssertFalse(state.displayOn)
        XCTAssertTrue(state.filterAlert)
        XCTAssertTrue(state.freezeProtection)
        XCTAssertEqual(try XCTUnwrap(state.indoorTemperature), 23.4, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(state.outdoorTemperature), 28.7, accuracy: 0.01)
        XCTAssertEqual(state.targetHumidity, 52)
    }

    func testCapabilitiesPropertiesAndGroupTelemetryDecoding() throws {
        // Capabilities: modes (0x0214 -> val 1), fan custom (0x0210 -> val 1), ieco (0x00E3 -> [3, 3]), out_silent (0x00CD -> val 3), temperatures (0x0225)
        var capPayload = Data([0xB5, 5])
        capPayload.append(contentsOf: [0x14, 0x02, 0x01, 0x01]) // cool, heat, dry, auto
        capPayload.append(contentsOf: [0x10, 0x02, 0x01, 0x01]) // custom fan speed
        capPayload.append(contentsOf: [0xE3, 0x00, 0x02, 0x03, 0x03]) // iECO cool+heat, number 3
        capPayload.append(contentsOf: [0xCD, 0x00, 0x01, 0x03]) // out_silent
        capPayload.append(contentsOf: [0x25, 0x02, 0x06, 32, 60, 32, 60, 32, 60]) // 16.0 - 30.0
        capPayload.append(contentsOf: [0x00, 0x00]) // no additional

        let capFrame = wrapACResponseFrame(payload: capPayload, frameType: 0x03)
        guard case .capabilities(let caps) = try MideaACResponseParser.decode(frame: capFrame) else {
            return XCTFail("Expected .capabilities")
        }
        XCTAssertTrue(caps.supportedModes.contains(.cool))
        XCTAssertTrue(caps.supportedModes.contains(.heat))
        XCTAssertTrue(caps.supportsCustomFanSpeed)
        XCTAssertTrue(caps.supportsIECOCool)
        XCTAssertTrue(caps.supportsIECOHeat)
        XCTAssertEqual(caps.iecoNumber, 3)
        XCTAssertTrue(caps.supportsOutSilent)
        XCTAssertEqual(caps.minTemperature, 16.0)
        XCTAssertEqual(caps.maxTemperature, 30.0)

        // Properties response (skipping payload CRC check, per Midea quirk)
        var propPayload = Data([0xB1, 3])
        propPayload.append(contentsOf: [0xE3, 0x00, 0x00, 0x02, 0x03, 0x01]) // IECO on
        propPayload.append(contentsOf: [0xCD, 0x00, 0x00, 0x01, 0x03])       // OUT_SILENT on
        propPayload.append(contentsOf: [0x2C, 0x02, 0x00, 0x01, 0x00])       // SOUND off
        let propFrame = wrapACResponseFrame(payload: propPayload)
        guard case .properties(let props) = try MideaACResponseParser.decode(frame: propFrame) else {
            return XCTFail("Expected .properties")
        }
        XCTAssertEqual(props.ieco, true)
        XCTAssertEqual(props.outSilent, true)
        XCTAssertEqual(props.sound, false)

        // Group 1 (compressor + coils)
        var g1 = Data(count: 16)
        g1[0] = 0xC1; g1[3] = 0x41
        g1[4] = 45; g1[5] = 48; g1[7] = 3; g1[8] = 230
        g1[10] = 76; g1[11] = 52; g1[12] = 128; g1[13] = 96; g1[14] = 68
        guard case .group1(let g1Snap) = try MideaACResponseParser.decode(frame: wrapACResponseFrame(payload: g1)) else {
            return XCTFail("Expected .group1")
        }
        XCTAssertEqual(g1Snap.compressorFrequency, 45)
        XCTAssertEqual(g1Snap.targetCompressorFrequency, 48)
        XCTAssertEqual(g1Snap.compressorCurrent, 3)
        XCTAssertEqual(g1Snap.compressorVoltage, 230)
        XCTAssertEqual(g1Snap.indoorCoilTemperature, 11.0, accuracy: 0.01)
        XCTAssertEqual(g1Snap.outdoorCoilTemperature, 39.0, accuracy: 0.01)
        XCTAssertEqual(g1Snap.dischargePipeTemperature, 68)

        // Group 2 (fan + water pump)
        var g2 = Data(count: 10)
        g2[0] = 0xC1; g2[3] = 0x42
        g2[4] = 85; g2[5] = 82; g2[8] = 0x10
        guard case .group2(let g2Snap) = try MideaACResponseParser.decode(frame: wrapACResponseFrame(payload: g2)) else {
            return XCTFail("Expected .group2")
        }
        XCTAssertEqual(g2Snap.targetIndoorFanSpeed, 680)
        XCTAssertEqual(g2Snap.indoorFanSpeed, 656)
        XCTAssertTrue(g2Snap.waterPumpRunning)

        // Group 4 (energy BCD + binary)
        var g4 = Data(count: 20)
        g4[0] = 0xC1; g4[3] = 0x44
        // Total energy bytes 4..7 = 00 00 03 84 -> binary = 0x0384 / 10 = 90.0 kWh; bcd = 3.84 kWh
        g4[6] = 0x03; g4[7] = 0x84
        // Current energy bytes 12..15 = 00 00 00 12 -> binary = 1.8 kWh; bcd = 0.12 kWh
        g4[15] = 0x12
        // Real-time power bytes 16..18 = 00 0F 00 -> binary = 3840 / 10 = 384.0 W
        g4[17] = 0x0F; g4[18] = 0x00
        guard case .group4(let g4Snap) = try MideaACResponseParser.decode(frame: wrapACResponseFrame(payload: g4)) else {
            return XCTFail("Expected .group4")
        }
        XCTAssertEqual(try XCTUnwrap(g4Snap.totalEnergyBinary), 90.0, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(g4Snap.currentEnergyBinary), 1.8, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(g4Snap.realTimePowerBinary), 384.0, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(g4Snap.totalEnergyBCD), 3.84, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(g4Snap.currentEnergyBCD), 0.12, accuracy: 0.01)

        // Group 5 (humidity + defrost)
        var g5 = Data(count: 12)
        g5[0] = 0xC1; g5[3] = 0x45
        g5[4] = 54; g5[8] = 100; g5[10] = 1
        guard case .group5(let g5Snap) = try MideaACResponseParser.decode(frame: wrapACResponseFrame(payload: g5)) else {
            return XCTFail("Expected .group5")
        }
        XCTAssertEqual(g5Snap.indoorHumidity, 54)
        XCTAssertEqual(g5Snap.outdoorFanSpeed, 800)
        XCTAssertTrue(g5Snap.defrostActive)

        // Group 7 (outdoor unit power)
        var g7 = Data(count: 13)
        g7[0] = 0xC1; g7[3] = 0x47
        g7[10] = 0x80; g7[11] = 0x01 // 384 W
        guard case .group7(let g7Snap) = try MideaACResponseParser.decode(frame: wrapACResponseFrame(payload: g7)) else {
            return XCTFail("Expected .group7")
        }
        XCTAssertEqual(g7Snap.outdoorUnitPower, 384.0, accuracy: 0.01)

        // Group 11 (louvers angles)
        var g11 = Data(count: 14)
        g11[0] = 0xC1; g11[3] = 0x4B
        g11[9] = 15; g11[12] = 45
        guard case .group11(let g11Snap) = try MideaACResponseParser.decode(frame: wrapACResponseFrame(payload: g11)) else {
            return XCTFail("Expected .group11")
        }
        XCTAssertEqual(g11Snap.horizontalLouversAngle, 15)
        XCTAssertEqual(g11Snap.verticalLouversAngle, 45)
    }

    func testWidgetSnapshotPersistenceAndTemperatureClamping() throws {
        let original = WidgetSnapshot(
            displayName: "Living Room",
            ip: "192.168.1.50",
            isPaired: true,
            isReachable: true,
            isDemoMode: false,
            powerOn: true,
            targetTemperature: 21.5,
            minTemperature: 16.0,
            maxTemperature: 30.0,
            mode: .cool,
            fanSpeedRaw: 60,
            swingMode: .vertical,
            eco: false,
            turbo: false,
            sleep: false,
            ieco: true,
            outSilent: false,
            sound: true,
            indoorTemperature: 23.4,
            outdoorTemperature: 15.2,
            activeWatts: 412.0,
            useFahrenheit: false,
            supportedModes: [.cool, .heat, .dry, .fanOnly],
            supportsIECO: true,
            supportsOutSilent: true,
            lastUpdated: Date(timeIntervalSince1970: 1_764_000_000),
            errorMessage: nil
        )

        let encoded = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: encoded)
        XCTAssertEqual(decoded, original)

        let prior = DeviceStorage.loadWidgetSnapshot()
        defer { DeviceStorage.saveWidgetSnapshot(prior) }

        DeviceStorage.saveWidgetSnapshot(original)
        XCTAssertEqual(DeviceStorage.loadWidgetSnapshot(), original)

        XCTAssertEqual(
            PortaSplitWidgetClient.clampedTemperature(current: 21.5, delta: 0.5, minTemp: 16.0, maxTemp: 30.0),
            22.0
        )
        XCTAssertEqual(
            PortaSplitWidgetClient.clampedTemperature(current: 16.0, delta: -0.5, minTemp: 16.0, maxTemp: 30.0),
            16.0
        )
        XCTAssertEqual(
            PortaSplitWidgetClient.clampedTemperature(current: 30.0, delta: 0.5, minTemp: 16.0, maxTemp: 30.0),
            30.0
        )
        XCTAssertEqual(
            PortaSplitWidgetClient.clampedTemperature(current: 22.24, delta: 0.0, minTemp: 16.0, maxTemp: 30.0),
            22.0
        )
    }
}
