import CommonCrypto
import CryptoKit
import Foundation

enum MideaEndian: Sendable {
    case little
    case big
}

enum MideaCryptoError: Error, LocalizedError, Sendable {
    case invalidHexString
    case invalidKeyLength(Int)
    case invalidDataLength(Int)
    case cryptoFailed(Int32)

    var errorDescription: String? {
        switch self {
        case .invalidHexString:
            return "Invalid hexadecimal string."
        case .invalidKeyLength(let length):
            return "Invalid AES key length: \(length) bytes."
        case .invalidDataLength(let length):
            return "Invalid AES input length: \(length) bytes."
        case .cryptoFailed(let status):
            return "CommonCrypto failed with status \(status)."
        }
    }
}

enum MideaCrypto {
    static let v2SignKey = Data("xhdiwjnchekd4d512chdjx5d8e4c394D2D7S".utf8)
    static let v2EncKey: Data = md5(v2SignKey)

    private static let crc8Table: [UInt8] = [
        0x00, 0x5E, 0xBC, 0xE2, 0x61, 0x3F, 0xDD, 0x83,
        0xC2, 0x9C, 0x7E, 0x20, 0xA3, 0xFD, 0x1F, 0x41,
        0x9D, 0xC3, 0x21, 0x7F, 0xFC, 0xA2, 0x40, 0x1E,
        0x5F, 0x01, 0xE3, 0xBD, 0x3E, 0x60, 0x82, 0xDC,
        0x23, 0x7D, 0x9F, 0xC1, 0x42, 0x1C, 0xFE, 0xA0,
        0xE1, 0xBF, 0x5D, 0x03, 0x80, 0xDE, 0x3C, 0x62,
        0xBE, 0xE0, 0x02, 0x5C, 0xDF, 0x81, 0x63, 0x3D,
        0x7C, 0x22, 0xC0, 0x9E, 0x1D, 0x43, 0xA1, 0xFF,
        0x46, 0x18, 0xFA, 0xA4, 0x27, 0x79, 0x9B, 0xC5,
        0x84, 0xDA, 0x38, 0x66, 0xE5, 0xBB, 0x59, 0x07,
        0xDB, 0x85, 0x67, 0x39, 0xBA, 0xE4, 0x06, 0x58,
        0x19, 0x47, 0xA5, 0xFB, 0x78, 0x26, 0xC4, 0x9A,
        0x65, 0x3B, 0xD9, 0x87, 0x04, 0x5A, 0xB8, 0xE6,
        0xA7, 0xF9, 0x1B, 0x45, 0xC6, 0x98, 0x7A, 0x24,
        0xF8, 0xA6, 0x44, 0x1A, 0x99, 0xC7, 0x25, 0x7B,
        0x3A, 0x64, 0x86, 0xD8, 0x5B, 0x05, 0xE7, 0xB9,
        0x8C, 0xD2, 0x30, 0x6E, 0xED, 0xB3, 0x51, 0x0F,
        0x4E, 0x10, 0xF2, 0xAC, 0x2F, 0x71, 0x93, 0xCD,
        0x11, 0x4F, 0xAD, 0xF3, 0x70, 0x2E, 0xCC, 0x92,
        0xD3, 0x8D, 0x6F, 0x31, 0xB2, 0xEC, 0x0E, 0x50,
        0xAF, 0xF1, 0x13, 0x4D, 0xCE, 0x90, 0x72, 0x2C,
        0x6D, 0x33, 0xD1, 0x8F, 0x0C, 0x52, 0xB0, 0xEE,
        0x32, 0x6C, 0x8E, 0xD0, 0x53, 0x0D, 0xEF, 0xB1,
        0xF0, 0xAE, 0x4C, 0x12, 0x91, 0xCF, 0x2D, 0x73,
        0xCA, 0x94, 0x76, 0x28, 0xAB, 0xF5, 0x17, 0x49,
        0x08, 0x56, 0xB4, 0xEA, 0x69, 0x37, 0xD5, 0x8B,
        0x57, 0x09, 0xEB, 0xB5, 0x36, 0x68, 0x8A, 0xD4,
        0x95, 0xCB, 0x29, 0x77, 0xF4, 0xAA, 0x48, 0x16,
        0xE9, 0xB7, 0x55, 0x0B, 0x88, 0xD6, 0x34, 0x6A,
        0x2B, 0x75, 0x97, 0xC9, 0x4A, 0x14, 0xF6, 0xA8,
        0x74, 0x2A, 0xC8, 0x96, 0x15, 0x4B, 0xA9, 0xF7,
        0xB6, 0xE8, 0x0A, 0x54, 0xD7, 0x89, 0x6B, 0x35,
    ]

    static func md5(_ data: Data) -> Data {
        Data(Insecure.MD5.hash(data: data))
    }

    static func sha256(_ data: Data) -> Data {
        Data(SHA256.hash(data: data))
    }

    static func hmacSHA256(key: Data, message: Data) -> Data {
        let symKey = SymmetricKey(data: key)
        let mac = HMAC<SHA256>.authenticationCode(for: message, using: symKey)
        return Data(mac)
    }

    static func xor(_ lhs: Data, _ rhs: Data) -> Data {
        let count = min(lhs.count, rhs.count)
        var out = Data(count: count)
        for i in 0..<count {
            out[i] = lhs[lhs.startIndex + i] ^ rhs[rhs.startIndex + i]
        }
        return out
    }

    static func crc8_854(_ data: Data) -> UInt8 {
        var crc: UInt8 = 0
        for byte in data {
            crc = crc8Table[Int(crc ^ byte)]
        }
        return crc
    }

    static func frameChecksum(_ data: Data) -> UInt8 {
        let sum = data.reduce(UInt8(0)) { $0 &+ $1 }
        return (~sum) &+ 1
    }

    static func v2Sign(_ data: Data) -> Data {
        md5(data + v2SignKey)
    }

    static func udpid(deviceId: UInt64, endian: MideaEndian) -> String {
        let bytes6: Data
        switch endian {
        case .little:
            var le = deviceId.littleEndian
            bytes6 = withUnsafeBytes(of: &le) { Data($0.prefix(6)) }
        case .big:
            var be = deviceId.bigEndian
            bytes6 = withUnsafeBytes(of: &be) { Data($0.suffix(6)) }
        }
        let hash = sha256(bytes6)
        return xor(Data(hash.prefix(16)), Data(hash.suffix(16))).hexString
    }

    static func randomBytes(count: Int) -> Data {
        guard count > 0 else { return Data() }
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        if status == errSecSuccess {
            return Data(bytes)
        }
        for i in 0..<count {
            bytes[i] = UInt8.random(in: 0...255)
        }
        return Data(bytes)
    }

    static func aesECBEncryptPKCS7(_ data: Data, key: Data = v2EncKey) throws -> Data {
        try crypt(operation: CCOperation(kCCEncrypt), options: CCOptions(kCCOptionECBMode | kCCOptionPKCS7Padding), key: key, iv: nil, data: data)
    }

    static func aesECBDecryptPKCS7(_ data: Data, key: Data = v2EncKey) throws -> Data {
        try crypt(operation: CCOperation(kCCDecrypt), options: CCOptions(kCCOptionECBMode | kCCOptionPKCS7Padding), key: key, iv: nil, data: data)
    }

    static func aesCBCEncryptNoPadding(_ data: Data, key: Data, iv: Data = Data(count: kCCBlockSizeAES128)) throws -> Data {
        guard data.count % kCCBlockSizeAES128 == 0 else {
            throw MideaCryptoError.invalidDataLength(data.count)
        }
        return try crypt(operation: CCOperation(kCCEncrypt), options: 0, key: key, iv: iv, data: data)
    }

    static func aesCBCDecryptNoPadding(_ data: Data, key: Data, iv: Data = Data(count: kCCBlockSizeAES128)) throws -> Data {
        guard data.count % kCCBlockSizeAES128 == 0 else {
            throw MideaCryptoError.invalidDataLength(data.count)
        }
        return try crypt(operation: CCOperation(kCCDecrypt), options: 0, key: key, iv: iv, data: data)
    }

    static func aesCBCEncryptPKCS7(_ data: Data, key: Data, iv: Data) throws -> Data {
        try crypt(operation: CCOperation(kCCEncrypt), options: CCOptions(kCCOptionPKCS7Padding), key: key, iv: iv, data: data)
    }

    static func aesCBCDecryptPKCS7(_ data: Data, key: Data, iv: Data) throws -> Data {
        try crypt(operation: CCOperation(kCCDecrypt), options: CCOptions(kCCOptionPKCS7Padding), key: key, iv: iv, data: data)
    }

    private static func crypt(
        operation: CCOperation,
        options: CCOptions,
        key: Data,
        iv: Data?,
        data: Data
    ) throws -> Data {
        guard key.count == kCCKeySizeAES128 || key.count == kCCKeySizeAES192 || key.count == kCCKeySizeAES256 else {
            throw MideaCryptoError.invalidKeyLength(key.count)
        }

        let bufferSize = data.count + kCCBlockSizeAES128
        var outData = Data(count: bufferSize)
        var outLength = 0

        let status = outData.withUnsafeMutableBytes { outBytes in
            data.withUnsafeBytes { inBytes in
                key.withUnsafeBytes { keyBytes in
                    if let iv {
                        return iv.withUnsafeBytes { ivBytes in
                            CCCrypt(
                                operation,
                                CCAlgorithm(kCCAlgorithmAES),
                                options,
                                keyBytes.baseAddress,
                                key.count,
                                ivBytes.baseAddress,
                                inBytes.baseAddress,
                                data.count,
                                outBytes.baseAddress,
                                bufferSize,
                                &outLength
                            )
                        }
                    } else {
                        return CCCrypt(
                            operation,
                            CCAlgorithm(kCCAlgorithmAES),
                            options,
                            keyBytes.baseAddress,
                            key.count,
                            nil,
                            inBytes.baseAddress,
                            data.count,
                            outBytes.baseAddress,
                            bufferSize,
                            &outLength
                        )
                    }
                }
            }
        }

        guard status == kCCSuccess else {
            throw MideaCryptoError.cryptoFailed(status)
        }

        outData.removeSubrange(outLength..<outData.count)
        return outData
    }
}

extension Data {
    init?(hexString: String) {
        let cleaned = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count % 2 == 0 else { return nil }
        var data = Data(capacity: cleaned.count / 2)
        var idx = cleaned.startIndex
        while idx < cleaned.endIndex {
            let next = cleaned.index(idx, offsetBy: 2)
            guard let byte = UInt8(cleaned[idx..<next], radix: 16) else { return nil }
            data.append(byte)
            idx = next
        }
        self = data
    }

    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}
