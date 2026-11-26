import Foundation
import Network
import os

enum MideaLANError: Error, LocalizedError, Sendable {
    case missingCredentials
    case invalidCredentialsFormat
    case connectFailed(String)
    case timeout
    case authenticationRejected
    case invalidHandshakePayload
    case digestMismatch
    case malformedPacket(String)
    case connectionClosed

    var errorDescription: String? {
        switch self {
        case .missingCredentials:
            return "Token and key are missing. Pair the PortaSplit first."
        case .invalidCredentialsFormat:
            return "Token or key hex format is invalid."
        case .connectFailed(let reason):
            return "Could not connect to unit: \(reason)"
        case .timeout:
            return "Timed out waiting for a response from the unit."
        case .authenticationRejected:
            return "The unit rejected the local token/key handshake."
        case .invalidHandshakePayload:
            return "Invalid V3 handshake payload length."
        case .digestMismatch:
            return "Packet integrity verification failed (SHA-256 or MD5 mismatch)."
        case .malformedPacket(let details):
            return "Malformed packet from unit: \(details)"
        case .connectionClosed:
            return "TCP connection to the unit closed."
        }
    }
}

enum V2PacketCodec {
    static func encode(deviceId: UInt64, command: Data, timestamp: Date = Date()) throws -> Data {
        let encryptedPayload = try MideaCrypto.aesECBEncryptPKCS7(command, key: MideaCrypto.v2EncKey)
        let totalLength = 40 + encryptedPayload.count + 16

        var packet = Data(capacity: totalLength)
        // Start of packet
        packet.append(contentsOf: [0x5A, 0x5A])
        // Message type
        packet.append(contentsOf: [0x01, 0x11])
        // Total length (little-endian UInt16)
        var lenLE = UInt16(totalLength).littleEndian
        withUnsafeBytes(of: &lenLE) { packet.append(contentsOf: $0) }
        // Magic bytes
        packet.append(contentsOf: [0x20, 0x00])
        // Message ID (4 bytes)
        packet.append(contentsOf: [0, 0, 0, 0])
        // Timestamp (8 bytes)
        packet.append(encodeTimestamp(timestamp))
        // Device ID (8 bytes LE)
        var idLE = deviceId.littleEndian
        withUnsafeBytes(of: &idLE) { packet.append(contentsOf: $0) }
        // Trailing header padding (12 bytes)
        packet.append(Data(count: 12))
        // Encrypted frame
        packet.append(encryptedPayload)
        // MD5 signature
        packet.append(MideaCrypto.v2Sign(packet))

        return packet
    }

    static func decode(_ data: Data) throws -> Data {
        guard data.count >= 56 else {
            throw MideaLANError.malformedPacket("V2 packet too short (\(data.count) bytes)")
        }
        guard data[data.startIndex] == 0x5A && data[data.startIndex + 1] == 0x5A else {
            throw MideaLANError.malformedPacket("Missing 0x5A5A header")
        }

        let length = Int(data[data.startIndex + 4]) | (Int(data[data.startIndex + 5]) << 8)
        guard length >= 56, data.count >= length else {
            throw MideaLANError.malformedPacket("Truncated V2 packet (expected \(length), got \(data.count))")
        }

        let sliced = Data(data.prefix(length))
        let bodyWithoutSign = Data(sliced.dropLast(16))
        let rxSign = Data(sliced.suffix(16))

        guard MideaCrypto.v2Sign(bodyWithoutSign) == rxSign else {
            throw MideaLANError.digestMismatch
        }

        let encryptedFrame = Data(sliced[40..<(length - 16)])
        return try MideaCrypto.aesECBDecryptPKCS7(encryptedFrame, key: MideaCrypto.v2EncKey)
    }

    static func encodeTimestamp(_ date: Date) -> Data {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second, .nanosecond], from: date)

        let centisec = UInt8(min(99, max(0, (comps.nanosecond ?? 0) / 10_000_000)))
        let second = UInt8(comps.second ?? 0)
        let minute = UInt8(comps.minute ?? 0)
        let hour = UInt8(comps.hour ?? 0)
        let day = UInt8(comps.day ?? 1)
        let month = UInt8(comps.month ?? 1)
        let year = comps.year ?? 2026
        let yearLow = UInt8(year % 100)
        let yearHigh = UInt8(year / 100)

        return Data([centisec, second, minute, hour, day, month, yearLow, yearHigh])
    }
}

enum V3PacketType: UInt8, Sendable {
    case handshakeRequest = 0x0
    case handshakeResponse = 0x1
    case encryptedResponse = 0x3
    case encryptedRequest = 0x6
    case error = 0xF
}

enum V3PacketCodec {
    static func buildHeader(length: Int, padAndType: UInt8) -> Data {
        var header = Data(capacity: 6)
        header.append(contentsOf: [0x83, 0x70])
        var lenBE = UInt16(length).bigEndian
        withUnsafeBytes(of: &lenBE) { header.append(contentsOf: $0) }
        header.append(0x20)
        header.append(padAndType)
        return header
    }

    static func encodeHandshakeRequest(packetId: UInt16, token: Data) -> Data {
        let header = buildHeader(length: token.count, padAndType: V3PacketType.handshakeRequest.rawValue)
        var idBE = packetId.bigEndian
        var payload = Data(capacity: 2 + token.count)
        withUnsafeBytes(of: &idBE) { payload.append(contentsOf: $0) }
        payload.append(token)
        return header + payload
    }

    static func encodeEncryptedRequest(packetId: UInt16, data: Data, localKey: Data) throws -> Data {
        let remainder = (data.count + 2) % 16
        let pad = remainder == 0 ? 0 : (16 - remainder)
        let length = data.count + pad + 32
        let padAndType = UInt8((pad << 4) | Int(V3PacketType.encryptedRequest.rawValue))
        let header = buildHeader(length: length, padAndType: padAndType)

        var idBE = packetId.bigEndian
        var plaintext = Data(capacity: 2 + data.count + pad)
        withUnsafeBytes(of: &idBE) { plaintext.append(contentsOf: $0) }
        plaintext.append(data)
        plaintext.append(MideaCrypto.randomBytes(count: pad))

        let hash = MideaCrypto.sha256(header + plaintext)
        let encrypted = try MideaCrypto.aesCBCEncryptNoPadding(plaintext, key: localKey)
        return header + encrypted + hash
    }

    static func decodeHandshakeResponse(_ packet: Data) throws -> Data {
        guard packet.count >= 8 else {
            throw MideaLANError.malformedPacket("V3 handshake packet too short")
        }
        return Data(packet.dropFirst(8))
    }

    static func deriveLocalKey(cloudKey: Data, handshakePayload: Data) throws -> Data {
        guard handshakePayload.count == 64 else {
            throw MideaLANError.invalidHandshakePayload
        }
        let encryptedPart = Data(handshakePayload.prefix(32))
        let rxHash = Data(handshakePayload.suffix(32))

        let decrypted = try MideaCrypto.aesCBCDecryptNoPadding(encryptedPart, key: cloudKey)
        guard MideaCrypto.sha256(decrypted) == rxHash else {
            throw MideaLANError.digestMismatch
        }
        return MideaCrypto.xor(decrypted, cloudKey)
    }

    static func decodeEncryptedResponse(_ packet: Data, localKey: Data) throws -> Data {
        guard packet.count >= 38 else {
            throw MideaLANError.malformedPacket("V3 encrypted packet too short")
        }
        let header = Data(packet.prefix(6))
        let encryptedPayload = Data(packet[6..<(packet.count - 32)])
        let rxHash = Data(packet.suffix(32))

        let decrypted = try MideaCrypto.aesCBCDecryptNoPadding(encryptedPayload, key: localKey)
        guard MideaCrypto.sha256(header + decrypted) == rxHash else {
            throw MideaLANError.digestMismatch
        }

        let pad = Int(header[5] >> 4)
        guard decrypted.count >= 2 + pad else {
            throw MideaLANError.malformedPacket("Invalid padding count \(pad) for \(decrypted.count) bytes")
        }
        let end = decrypted.count - pad
        return Data(decrypted[2..<end])
    }

    static func extractNextPacket(from buffer: inout Data) -> Data? {
        while !buffer.isEmpty {
            guard let magicRange = buffer.range(of: Data([0x83, 0x70])) else {
                buffer.removeAll(keepingCapacity: false)
                return nil
            }
            if magicRange.lowerBound > buffer.startIndex {
                buffer.removeSubrange(buffer.startIndex..<magicRange.lowerBound)
            }
            guard buffer.count >= 6 else {
                return nil
            }
            let payloadSize = (Int(buffer[buffer.startIndex + 2]) << 8) | Int(buffer[buffer.startIndex + 3])
            let totalSize = payloadSize + 8
            guard buffer.count >= totalSize else {
                return nil
            }
            let packet = Data(buffer.prefix(totalSize))
            buffer.removeFirst(totalSize)
            return packet
        }
        return nil
    }
}

private final class OneShotContinuation<T: Sendable>: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<CheckedContinuation<T, Error>?>(initialState: nil)

    init(_ continuation: CheckedContinuation<T, Error>) {
        lock.withLock { $0 = continuation }
    }

    func resume(returning value: T) {
        let cont = lock.withLock { state -> CheckedContinuation<T, Error>? in
            let current = state
            state = nil
            return current
        }
        cont?.resume(returning: value)
    }

    func resume(throwing error: Error) {
        let cont = lock.withLock { state -> CheckedContinuation<T, Error>? in
            let current = state
            state = nil
            return current
        }
        cont?.resume(throwing: error)
    }
}

actor MideaLANConnection {
    private static let authExpirationInterval: TimeInterval = 12 * 3600
    private static let connectTimeout: TimeInterval = 5.0
    private static let readTimeout: TimeInterval = 3.0

    private let host: String
    private let port: UInt16
    private let deviceId: UInt64
    private let protocolVersion: Int
    private let postHandshakeDelayMs: Int
    private let queue = DispatchQueue(label: "com.robinvivant.portasplit.lan", qos: .userInitiated)

    private var token: Data?
    private var cloudKey: Data?
    private var localKey: Data?
    private var localKeyExpiration: Date?
    private var packetId: UInt16 = 0

    private var connection: NWConnection?
    private var receiveBuffer = Data()

    init(
        host: String,
        port: UInt16,
        deviceId: UInt64,
        version: Int = 3,
        tokenHex: String? = nil,
        keyHex: String? = nil,
        postHandshakeDelayMs: Int = 500
    ) {
        self.host = host
        self.port = port
        self.deviceId = deviceId
        self.protocolVersion = version
        self.postHandshakeDelayMs = postHandshakeDelayMs
        if let tokenHex { self.token = Data(hexString: tokenHex) }
        if let keyHex { self.cloudKey = Data(hexString: keyHex) }
    }

    var isConnectedAndAuthenticated: Bool {
        guard connection != nil else { return false }
        if protocolVersion == 3 {
            guard let exp = localKeyExpiration, localKey != nil else { return false }
            return Date() < exp
        }
        return true
    }

    func updateCredentials(tokenHex: String, keyHex: String) throws {
        guard let tokenData = Data(hexString: tokenHex), let keyData = Data(hexString: keyHex) else {
            throw MideaLANError.invalidCredentialsFormat
        }
        self.token = tokenData
        self.cloudKey = keyData
        self.localKey = nil
        self.localKeyExpiration = nil
    }

    func disconnect() {
        connection?.stateUpdateHandler = nil
        connection?.cancel()
        connection = nil
        localKey = nil
        localKeyExpiration = nil
        receiveBuffer.removeAll(keepingCapacity: false)
    }

    func authenticate(retries: Int = 3) async throws {
        if protocolVersion != 3 {
            try await ensureConnected()
            return
        }

        guard let token, let cloudKey, !token.isEmpty, !cloudKey.isEmpty else {
            throw MideaLANError.missingCredentials
        }

        var remaining = max(1, retries)
        while remaining > 0 {
            disconnect()
            try await ensureConnected()

            let currentPacketId = nextPacketId()
            let request = V3PacketCodec.encodeHandshakeRequest(packetId: currentPacketId, token: token)

            do {
                try await writeRaw(request)
                let packet = try await readV3Packet(timeout: Self.readTimeout)
                let type = try inspectV3Type(packet)
                if type == .error {
                    throw MideaLANError.authenticationRejected
                }
                guard type == .handshakeResponse else {
                    throw MideaLANError.malformedPacket("Expected handshake response, got \(type.rawValue)")
                }

                let payload = try V3PacketCodec.decodeHandshakeResponse(packet)
                let derived = try V3PacketCodec.deriveLocalKey(cloudKey: cloudKey, handshakePayload: payload)
                self.localKey = derived
                self.localKeyExpiration = Date().addingTimeInterval(Self.authExpirationInterval)
                // Brief settle delay expected by Midea V3 Wi-Fi firmware after handshake
                if postHandshakeDelayMs > 0 {
                    try await Task.sleep(for: .milliseconds(postHandshakeDelayMs))
                }
                return
            } catch MideaLANError.authenticationRejected, MideaLANError.digestMismatch, MideaLANError.invalidHandshakePayload {
                disconnect()
                throw MideaLANError.authenticationRejected
            } catch {
                remaining -= 1
                if remaining == 0 {
                    disconnect()
                    throw error
                }
            }
        }
    }

    func send(frame: Data, retries: Int = 2) async throws -> [Data] {
        var remaining = max(1, retries)
        while true {
            do {
                return try await sendOnce(frame: frame)
            } catch MideaLANError.authenticationRejected {
                throw MideaLANError.authenticationRejected
            } catch {
                disconnect()
                remaining -= 1
                if remaining <= 0 {
                    throw error
                }
            }
        }
    }

    static func verifyCredentials(
        ip: String,
        port: UInt16,
        deviceId: UInt64,
        version: Int,
        tokenHex: String,
        keyHex: String
    ) async throws {
        let client = MideaLANConnection(
            host: ip,
            port: port,
            deviceId: deviceId,
            version: version,
            tokenHex: tokenHex,
            keyHex: keyHex
        )
        try await client.authenticate(retries: 2)
        await client.disconnect()
    }

    private func sendOnce(frame: Data) async throws -> [Data] {
        if protocolVersion == 3 {
            if !isConnectedAndAuthenticated {
                try await authenticate(retries: 2)
            }
        } else if connection == nil {
            try await ensureConnected()
        }

        let v2Packet = try V2PacketCodec.encode(deviceId: deviceId, command: frame)
        let wireData: Data
        if protocolVersion == 3 {
            guard let localKey else {
                throw MideaLANError.missingCredentials
            }
            wireData = try V3PacketCodec.encodeEncryptedRequest(
                packetId: nextPacketId(),
                data: v2Packet,
                localKey: localKey
            )
        } else {
            wireData = v2Packet
        }

        // Discard stale unsolicited frames already sitting in buffer before command
        if protocolVersion == 3 {
            while V3PacketCodec.extractNextPacket(from: &receiveBuffer) != nil {}
        } else {
            receiveBuffer.removeAll(keepingCapacity: true)
        }

        try await writeRaw(wireData)

        var decodedFrames: [Data] = []
        if protocolVersion == 3 {
            let firstPacket = try await readV3Packet(timeout: Self.readTimeout)
            try decodedFrames.append(contentsOf: decodeV3PacketToFrames(firstPacket))

            while let extraPacket = V3PacketCodec.extractNextPacket(from: &receiveBuffer) {
                if let extraFrames = try? decodeV3PacketToFrames(extraPacket) {
                    decodedFrames.append(contentsOf: extraFrames)
                }
            }
        } else {
            let v2Reply = try await readV2Packet(timeout: Self.readTimeout)
            decodedFrames.append(try V2PacketCodec.decode(v2Reply))
        }

        return decodedFrames
    }

    private func decodeV3PacketToFrames(_ packet: Data) throws -> [Data] {
        let type = try inspectV3Type(packet)
        if type == .error {
            throw MideaLANError.authenticationRejected
        }
        guard type == .encryptedResponse else {
            throw MideaLANError.malformedPacket("Unexpected V3 response type \(type.rawValue)")
        }
        guard let localKey else {
            throw MideaLANError.missingCredentials
        }
        let innerV2 = try V3PacketCodec.decodeEncryptedResponse(packet, localKey: localKey)
        return [try V2PacketCodec.decode(innerV2)]
    }

    private func inspectV3Type(_ packet: Data) throws -> V3PacketType {
        guard packet.count >= 6, packet[0] == 0x83, packet[1] == 0x70, packet[4] == 0x20 else {
            throw MideaLANError.malformedPacket("Invalid V3 packet header")
        }
        let rawType = packet[5] & 0x0F
        guard let type = V3PacketType(rawValue: rawType) else {
            throw MideaLANError.malformedPacket("Unknown V3 packet type \(rawType)")
        }
        return type
    }

    private func ensureConnected() async throws {
        if connection != nil {
            return
        }

        let endpointHost = NWEndpoint.Host(host)
        guard let endpointPort = NWEndpoint.Port(rawValue: port) else {
            throw MideaLANError.connectFailed("Invalid port \(port)")
        }

        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.noDelay = true
        tcpOptions.connectionTimeout = Int(Self.connectTimeout)
        let params = NWParameters(tls: nil, tcp: tcpOptions)

        let conn = NWConnection(host: endpointHost, port: endpointPort, using: params)
        self.connection = conn
        self.receiveBuffer.removeAll(keepingCapacity: true)

        try await withTimeout(seconds: Self.connectTimeout) {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                let guardCont = OneShotContinuation(cont)
                conn.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        guardCont.resume(returning: ())
                    case .failed(let error):
                        guardCont.resume(throwing: MideaLANError.connectFailed(error.localizedDescription))
                    case .cancelled:
                        guardCont.resume(throwing: MideaLANError.connectionClosed)
                    default:
                        break
                    }
                }
                conn.start(queue: self.queue)
            }
        }
    }

    private func writeRaw(_ data: Data) async throws {
        guard let conn = connection else {
            throw MideaLANError.connectionClosed
        }
        try await withTimeout(seconds: Self.readTimeout) {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                let guardCont = OneShotContinuation(cont)
                conn.send(content: data, completion: .contentProcessed { error in
                    if let error {
                        guardCont.resume(throwing: MideaLANError.connectFailed(error.localizedDescription))
                    } else {
                        guardCont.resume(returning: ())
                    }
                })
            }
        }
    }

    private func readV3Packet(timeout: TimeInterval) async throws -> Data {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if let packet = V3PacketCodec.extractNextPacket(from: &receiveBuffer) {
                return packet
            }
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 {
                throw MideaLANError.timeout
            }
            let chunk = try await receiveChunk(timeout: remaining)
            receiveBuffer.append(chunk)
        }
    }

    private func readV2Packet(timeout: TimeInterval) async throws -> Data {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if let magicRange = receiveBuffer.range(of: Data([0x5A, 0x5A])) {
                if magicRange.lowerBound > receiveBuffer.startIndex {
                    receiveBuffer.removeSubrange(receiveBuffer.startIndex..<magicRange.lowerBound)
                }
                if receiveBuffer.count >= 6 {
                    let length = Int(receiveBuffer[receiveBuffer.startIndex + 4]) |
                        (Int(receiveBuffer[receiveBuffer.startIndex + 5]) << 8)
                    if receiveBuffer.count >= length {
                        let packet = Data(receiveBuffer.prefix(length))
                        receiveBuffer.removeFirst(length)
                        return packet
                    }
                }
            } else {
                receiveBuffer.removeAll(keepingCapacity: true)
            }

            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 {
                throw MideaLANError.timeout
            }
            let chunk = try await receiveChunk(timeout: remaining)
            receiveBuffer.append(chunk)
        }
    }

    private func receiveChunk(timeout: TimeInterval) async throws -> Data {
        guard let conn = connection else {
            throw MideaLANError.connectionClosed
        }
        return try await withTimeout(seconds: timeout) {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
                let guardCont = OneShotContinuation(cont)
                conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isComplete, error in
                    if let data, !data.isEmpty {
                        guardCont.resume(returning: data)
                    } else if let error {
                        guardCont.resume(throwing: MideaLANError.connectFailed(error.localizedDescription))
                    } else if isComplete {
                        guardCont.resume(throwing: MideaLANError.connectionClosed)
                    } else {
                        guardCont.resume(throwing: MideaLANError.connectionClosed)
                    }
                }
            }
        }
    }

    private func withTimeout<T: Sendable>(
        seconds: TimeInterval,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            group.addTask {
                try await Task.sleep(for: .seconds(max(0.05, seconds)))
                throw MideaLANError.timeout
            }
            guard let first = try await group.next() else {
                throw MideaLANError.timeout
            }
            group.cancelAll()
            return first
        }
    }

    private func nextPacketId() -> UInt16 {
        let current = packetId
        packetId = (packetId &+ 1) & 0x0FFF
        return current
    }
}
