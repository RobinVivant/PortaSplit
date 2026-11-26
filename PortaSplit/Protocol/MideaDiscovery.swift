import Darwin
import Foundation

struct DiscoveredDevice: Identifiable, Codable, Sendable, Hashable {
    let id: UInt64
    let ip: String
    let port: UInt16
    let version: Int
    let name: String
    let sn: String
    let deviceType: UInt8

    var isAirConditioner: Bool {
        deviceType == 0xAC
    }

    var displaySubtitle: String {
        "\(ip):\(port) • V\(version) • ID \(id)"
    }
}

enum MideaDiscoveryError: Error, LocalizedError, Sendable {
    case packetTooShort
    case unknownProtocol
    case malformedPayload

    var errorDescription: String? {
        switch self {
        case .packetTooShort:
            return "Discovery response was too short."
        case .unknownProtocol:
            return "Unrecognized Midea discovery packet header."
        case .malformedPayload:
            return "Could not decode Midea discovery payload."
        }
    }
}

enum MideaDiscovery {
    static let discoveryMessage = Data([
        0x5A, 0x5A, 0x01, 0x11, 0x48, 0x00, 0x92, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0x7F, 0x75, 0xBD, 0x6B, 0x3E, 0x4F, 0x8B, 0x76,
        0x2E, 0x84, 0x9C, 0x6E, 0x57, 0x8D, 0x65, 0x90,
        0x03, 0x6E, 0x9D, 0x43, 0x42, 0xA5, 0x0F, 0x1F,
        0x56, 0x9E, 0xB8, 0xEC, 0x91, 0x8E, 0x92, 0xE5,
    ])

    static let discoveryPorts: [UInt16] = [6445, 20086]

    static func parseDiscoveryResponse(_ data: Data, senderIP: String) throws -> DiscoveredDevice {
        guard data.count >= 56 else {
            throw MideaDiscoveryError.packetTooShort
        }

        let b0 = data[data.startIndex]
        let b1 = data[data.startIndex + 1]

        let version: Int
        let inner: Data
        if b0 == 0x5A && b1 == 0x5A {
            version = 2
            inner = data
        } else if b0 == 0x83 && b1 == 0x70 {
            version = 3
            guard data.count > 24 else {
                throw MideaDiscoveryError.packetTooShort
            }
            inner = Data(data.dropFirst(8).dropLast(16))
        } else {
            throw MideaDiscoveryError.unknownProtocol
        }

        guard inner.count > 56 else {
            throw MideaDiscoveryError.packetTooShort
        }

        // Device ID is 6 bytes little-endian at inner[20..<26]
        var deviceId: UInt64 = 0
        for i in 0..<6 {
            deviceId |= UInt64(inner[inner.startIndex + 20 + i]) << (8 * i)
        }

        let encrypted = Data(inner[(inner.startIndex + 40)..<(inner.endIndex - 16)])
        let decrypted = try MideaCrypto.aesECBDecryptPKCS7(encrypted, key: MideaCrypto.v2EncKey)

        guard decrypted.count >= 42 else {
            throw MideaDiscoveryError.malformedPayload
        }

        let reportedIP = "\(decrypted[3]).\(decrypted[2]).\(decrypted[1]).\(decrypted[0])"
        let finalIP = senderIP.isEmpty ? reportedIP : senderIP

        let port = UInt16(decrypted[4]) | (UInt16(decrypted[5]) << 8)

        let snSlice = decrypted[8..<40]
        let sn = String(decoding: snSlice, as: UTF8.self)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\0 \r\n"))

        let nameLength = Int(decrypted[40])
        guard 41 + nameLength <= decrypted.count else {
            throw MideaDiscoveryError.malformedPayload
        }
        let name = String(decoding: decrypted[41..<(41 + nameLength)], as: UTF8.self)

        var deviceType: UInt8 = 0xAC
        let parts = name.split(separator: "_")
        if parts.count >= 2, let parsed = UInt8(parts[1], radix: 16) {
            deviceType = parsed
        }

        return DiscoveredDevice(
            id: deviceId,
            ip: finalIP,
            port: port == 0 ? 6444 : port,
            version: version,
            name: name,
            sn: sn,
            deviceType: deviceType
        )
    }

    /// Scans the local IPv4 Wi-Fi /24 subnet using unicast UDP packets (plus best-effort broadcast)
    /// so discovery works on iOS without the restricted com.apple.developer.networking.multicast entitlement.
    static func discoverSubnet(timeout: TimeInterval = 2.8) async -> [DiscoveredDevice] {
        let targets = subnetTargetIPs()
        return await runUDPScan(targets: targets, timeout: timeout)
    }

    static func discoverSingle(ip: String, timeout: TimeInterval = 2.0) async -> DiscoveredDevice? {
        let cleaned = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        let found = await runUDPScan(targets: [cleaned], timeout: timeout)
        return found.first
    }

    private static func runUDPScan(targets: [String], timeout: TimeInterval) async -> [DiscoveredDevice] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let devices = blockingUDPScan(targets: targets, timeout: timeout)
                continuation.resume(returning: devices)
            }
        }
    }

    private static func blockingUDPScan(targets: [String], timeout: TimeInterval) -> [DiscoveredDevice] {
        let fd = Darwin.socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return [] }
        defer { Darwin.close(fd) }

        var broadcastEnable: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &broadcastEnable, socklen_t(MemoryLayout<Int32>.size))

        let flags = fcntl(fd, F_GETFL, 0)
        if flags >= 0 {
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        }

        var localAddr = sockaddr_in()
        localAddr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        localAddr.sin_family = sa_family_t(AF_INET)
        localAddr.sin_port = 0
        localAddr.sin_addr = in_addr(s_addr: INADDR_ANY)

        let bindResult = withUnsafePointer(to: &localAddr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                Darwin.bind(fd, saPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else { return [] }

        func sendDiscoveryWave() {
            for targetIP in targets {
                var inAddr = in_addr()
                guard inet_pton(AF_INET, targetIP, &inAddr) == 1 else { continue }
                for port in discoveryPorts {
                    var dest = sockaddr_in()
                    dest.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                    dest.sin_family = sa_family_t(AF_INET)
                    dest.sin_port = port.bigEndian
                    dest.sin_addr = inAddr

                    _ = discoveryMessage.withUnsafeBytes { msgBytes in
                        withUnsafePointer(to: &dest) { destPtr in
                            destPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                                Darwin.sendto(
                                    fd,
                                    msgBytes.baseAddress,
                                    discoveryMessage.count,
                                    0,
                                    saPtr,
                                    socklen_t(MemoryLayout<sockaddr_in>.size)
                                )
                            }
                        }
                    }
                }
            }
        }

        let start = Date()
        var secondWaveSent = false
        sendDiscoveryWave()

        var discoveredById: [UInt64: DiscoveredDevice] = [:]
        var recvBuffer = [UInt8](repeating: 0, count: 2048)

        while true {
            let elapsed = Date().timeIntervalSince(start)
            if elapsed >= timeout {
                break
            }
            if !secondWaveSent && elapsed >= 0.55 {
                secondWaveSent = true
                sendDiscoveryWave()
            }

            let remainingMs = max(25, min(150, Int32((timeout - elapsed) * 1000)))
            var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = Darwin.poll(&pfd, 1, remainingMs)
            if ready > 0 && (pfd.revents & Int16(POLLIN)) != 0 {
                while true {
                    var srcAddr = sockaddr_in()
                    var srcLen = socklen_t(MemoryLayout<sockaddr_in>.size)
                    let receivedCount = withUnsafeMutablePointer(to: &srcAddr) { srcPtr in
                        srcPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                            Darwin.recvfrom(fd, &recvBuffer, recvBuffer.count, 0, saPtr, &srcLen)
                        }
                    }
                    if receivedCount <= 0 {
                        break
                    }

                    var ipCString = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                    var addrCopy = srcAddr.sin_addr
                    inet_ntop(AF_INET, &addrCopy, &ipCString, socklen_t(INET_ADDRSTRLEN))
                    let senderIP = String(decoding: ipCString.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)

                    let packet = Data(recvBuffer.prefix(receivedCount))
                    if let device = try? parseDiscoveryResponse(packet, senderIP: senderIP) {
                        discoveredById[device.id] = device
                    }
                }
            }
        }

        return discoveredById.values.sorted {
            if $0.isAirConditioner != $1.isAirConditioner {
                return $0.isAirConditioner && !$1.isAirConditioner
            }
            return $0.ip < $1.ip
        }
    }

    private static func subnetTargetIPs() -> [String] {
        var targets: [String] = []
        var seen = Set<String>()

        func add(_ ip: String) {
            if seen.insert(ip).inserted {
                targets.append(ip)
            }
        }

        var ifaddrPtr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddrPtr) == 0, let firstAddr = ifaddrPtr else {
            return ["255.255.255.255"]
        }
        defer { freeifaddrs(ifaddrPtr) }

        struct CandidateNet {
            let name: String
            let ipHostOrder: UInt32
            let maskHostOrder: UInt32
        }

        var candidates: [CandidateNet] = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = cursor {
            defer { cursor = current.pointee.ifa_next }

            let flags = Int32(current.pointee.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 else { continue }
            guard let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            guard let netmask = current.pointee.ifa_netmask else { continue }

            let name = String(cString: current.pointee.ifa_name)
            let ipStruct = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
            let maskStruct = netmask.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }

            let ipHost = UInt32(bigEndian: ipStruct.s_addr)
            let maskHost = UInt32(bigEndian: maskStruct.s_addr)
            // Skip link-local 169.254.0.0/16
            if (ipHost & 0xFFFF0000) == 0xA9FE0000 { continue }

            candidates.append(CandidateNet(name: name, ipHostOrder: ipHost, maskHostOrder: maskHost))
        }

        // Prefer en0 (iOS Wi-Fi) first
        candidates.sort { lhs, rhs in
            if lhs.name == "en0" && rhs.name != "en0" { return true }
            if lhs.name != "en0" && rhs.name == "en0" { return false }
            return lhs.name < rhs.name
        }

        if let primary = candidates.first {
            // Restrict to /24 around primary.ipHostOrder if subnet is larger than /24
            let effectiveMask = (primary.maskHostOrder & 0xFFFFFF00) == 0xFFFFFF00 ? primary.maskHostOrder : 0xFFFFFF00
            let network = primary.ipHostOrder & effectiveMask
            let broadcast = network | ~effectiveMask

            if broadcast > network + 1 {
                for host in (network + 1)..<broadcast {
                    if host == primary.ipHostOrder { continue }
                    add(ipv4String(host))
                }
            }
            add(ipv4String(broadcast))
        }

        add("255.255.255.255")
        return targets
    }

    private static func ipv4String(_ hostOrder: UInt32) -> String {
        let a = (hostOrder >> 24) & 0xFF
        let b = (hostOrder >> 16) & 0xFF
        let c = (hostOrder >> 8) & 0xFF
        let d = hostOrder & 0xFF
        return "\(a).\(b).\(c).\(d)"
    }
}
