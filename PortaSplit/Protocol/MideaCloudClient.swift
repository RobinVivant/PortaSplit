import Foundation

struct CloudTokenCandidate: Sendable, Hashable {
    let token: String
    let key: String
    let endianLabel: String
    let applianceCode: String
}

enum MideaCloudError: Error, LocalizedError, Sendable {
    case invalidCredentials
    case noPermissions
    case networkError(String)
    case apiError(code: Int, message: String)
    case noTokensReturned
    case unexpectedResponse

    var errorDescription: String? {
        switch self {
        case .invalidCredentials:
            return "Incorrect MSmartHome email or password."
        case .noPermissions:
            return "Your MSmartHome account does not own this PortaSplit unit (error 3201). Sign in with the account paired in the SmartHome app."
        case .networkError(let details):
            return "Cloud connection error: \(details)"
        case .apiError(let code, let message):
            return "Midea Cloud error \(code): \(message)"
        case .noTokensReturned:
            return "Midea Cloud did not return a local token/key for this device."
        case .unexpectedResponse:
            return "Unexpected response from Midea Cloud."
        }
    }
}

actor MideaCloudClient {
    private static let appId = "1010"
    private static let appKey = "ac21b9f9cbfe4ca5a88562ef25e2b768"
    private static let iotKey = "meicloud"
    private static let hmacKey = "PROD_VnoClJI9aikS8dyy"
    private static let defaultBaseURL = "https://mp-prod.appsmb.com/mas/v5/app/proxy?alias="

    private let session: URLSession
    private var baseURL = MideaCloudClient.defaultBaseURL
    private var uid: String?
    private var accessToken: String?
    private var aesKey: Data?
    private var aesIV: Data?

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetchTokenCandidates(
        email: String,
        password: String,
        deviceId: UInt64,
        serialNumber: String?
    ) async throws -> [CloudTokenCandidate] {
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty, !password.isEmpty else {
            throw MideaCloudError.invalidCredentials
        }

        let clientDeviceId = MideaCrypto.sha256(Data("Hello, \(trimmedEmail)!".utf8))
            .hexString
            .prefix(16)
            .description

        baseURL = Self.defaultBaseURL
        uid = nil
        accessToken = nil
        aesKey = nil
        aesIV = nil

        // Step 1: Regional re-routing (best-effort)
        await reroute(email: trimmedEmail, clientDeviceId: clientDeviceId)

        // Step 2: Obtain loginId
        let loginIdPayload = makeGeneralBody(clientDeviceId: clientDeviceId).merging([
            "loginAccount": trimmedEmail
        ]) { _, new in new }
        let loginIdData = try await post(endpoint: "/v1/user/login/id/get", body: loginIdPayload)
        guard let loginId = loginIdData["loginId"] as? String, !loginId.isEmpty else {
            throw MideaCloudError.unexpectedResponse
        }

        // Step 3: Authenticate
        let pwdMD5Once = MideaCrypto.md5(Data(password.utf8)).hexString
        let pwdMD5Twice = MideaCrypto.md5(Data(pwdMD5Once.utf8)).hexString
        let iamPwd = MideaCrypto.sha256(Data((loginId + pwdMD5Twice + Self.appKey).utf8)).hexString

        let pwdSHAOnce = MideaCrypto.sha256(Data(password.utf8)).hexString
        let encPwd = MideaCrypto.sha256(Data((loginId + pwdSHAOnce + Self.appKey).utf8)).hexString

        let stamp = Self.currentTimestamp()
        var iotData = makeGeneralBody(clientDeviceId: clientDeviceId, includeUID: false)
        iotData["iampwd"] = iamPwd
        iotData["loginAccount"] = trimmedEmail
        iotData["password"] = encPwd
        iotData["stamp"] = stamp

        let loginPayload: [String: Any] = [
            "iotData": iotData,
            "data": [
                "appKey": Self.appKey,
                "deviceId": clientDeviceId,
                "platform": "2",
            ],
            "stamp": stamp,
        ]

        let loginResponse = try await post(endpoint: "/mj/user/login", body: loginPayload)
        guard
            let userId = loginResponse["uid"] as? String,
            let mdata = loginResponse["mdata"] as? [String: Any],
            let token = mdata["accessToken"] as? String
        else {
            throw MideaCloudError.unexpectedResponse
        }

        self.uid = userId
        self.accessToken = token

        if let encKey = loginResponse["accessToken"] as? String,
           let encIV = loginResponse["randomData"] as? String {
            unlockAESKeys(encryptedKeyHex: encKey, encryptedIVHex: encIV)
        }

        // Step 4: Try direct LAN deviceId first (covers most accounts)
        var candidates: [CloudTokenCandidate] = []
        var sawPermissionDenied = false

        do {
            candidates.append(contentsOf: try await queryGetToken(
                clientDeviceId: clientDeviceId,
                udpidSourceId: deviceId,
                applianceCode: String(deviceId)
            ))
        } catch MideaCloudError.noPermissions {
            sawPermissionDenied = true
        } catch {
            // Fall through to appliance list lookup
        }

        // Step 5: If direct match failed or returned nothing, look up applianceCodes on account
        if candidates.isEmpty {
            let cloudCodes = (try? await listMatchingApplianceCodes(
                clientDeviceId: clientDeviceId,
                serialNumber: serialNumber
            )) ?? []

            for code in cloudCodes {
                do {
                    candidates.append(contentsOf: try await queryGetToken(
                        clientDeviceId: clientDeviceId,
                        udpidSourceId: deviceId,
                        applianceCode: code
                    ))
                    if let numericCode = UInt64(code), numericCode != deviceId {
                        candidates.append(contentsOf: try await queryGetToken(
                            clientDeviceId: clientDeviceId,
                            udpidSourceId: numericCode,
                            applianceCode: code
                        ))
                    }
                } catch MideaCloudError.noPermissions {
                    sawPermissionDenied = true
                } catch {
                    continue
                }
            }
        }

        // Deduplicate preserving order
        var unique: [CloudTokenCandidate] = []
        var seenPairs = Set<String>()
        for candidate in candidates {
            let keyId = "\(candidate.token):\(candidate.key)"
            if seenPairs.insert(keyId).inserted {
                unique.append(candidate)
            }
        }

        if unique.isEmpty {
            throw sawPermissionDenied ? MideaCloudError.noPermissions : MideaCloudError.noTokensReturned
        }

        return unique
    }

    private func reroute(email: String, clientDeviceId: String) async {
        // Primary router endpoint (encrypted userName)
        if let encryptedAccount = encryptAccount(email) {
            var body = makeGeneralBody(clientDeviceId: clientDeviceId, includeUID: false)
            body["clientType"] = 8
            body["clientSrc"] = 8
            body["userType"] = "0"
            body["userName"] = encryptedAccount

            if let data = try? await post(endpoint: "/v1/unitcenter/router/user/name", body: body),
               let masUrl = data["masUrl"] as? String, !masUrl.isEmpty {
                baseURL = Self.normalizeMasURL(masUrl)
                return
            }
        }

        // Fallback router endpoint
        var fallbackBody = makeGeneralBody(clientDeviceId: clientDeviceId, includeUID: false)
        fallbackBody["userType"] = "0"
        fallbackBody["userName"] = email

        if let data = try? await post(endpoint: "/v1/multicloud/platform/user/route", body: fallbackBody),
           let masUrl = data["masUrl"] as? String, !masUrl.isEmpty {
            baseURL = Self.normalizeMasURL(masUrl)
        }
    }

    private func listMatchingApplianceCodes(
        clientDeviceId: String,
        serialNumber: String?
    ) async throws -> [String] {
        let body = makeGeneralBody(clientDeviceId: clientDeviceId)
        let data = try await post(endpoint: "/v1/appliance/user/list/get", body: body)
        guard let list = data["list"] as? [[String: Any]] else {
            return []
        }

        var exactSNMatches: [String] = []
        var acMatches: [String] = []

        for item in list {
            let code: String?
            if let strCode = item["applianceCode"] as? String {
                code = strCode
            } else if let intCode = item["applianceCode"] as? UInt64 {
                code = String(intCode)
            } else if let intCode = item["applianceCode"] as? Int64 {
                code = String(intCode)
            } else {
                code = nil
            }
            guard let applianceCode = code, !applianceCode.isEmpty else { continue }

            let typeStr = (item["type"] as? String)?.lowercased() ?? ""
            let isAC = typeStr == "0xac" || typeStr == "ac" || typeStr == "172"

            if let targetSN = serialNumber, !targetSN.isEmpty,
               let encSN = item["sn"] as? String, !encSN.isEmpty,
               let decryptedSN = decryptApplianceSN(encSN),
               decryptedSN == targetSN {
                exactSNMatches.append(applianceCode)
            } else if isAC {
                acMatches.append(applianceCode)
            }
        }

        return exactSNMatches + acMatches
    }

    private func queryGetToken(
        clientDeviceId: String,
        udpidSourceId: UInt64,
        applianceCode: String
    ) async throws -> [CloudTokenCandidate] {
        var found: [CloudTokenCandidate] = []
        let endians: [(MideaEndian, String)] = [(.little, "little"), (.big, "big")]

        for (endian, label) in endians {
            let udpid = MideaCrypto.udpid(deviceId: udpidSourceId, endian: endian)
            var body = makeGeneralBody(clientDeviceId: clientDeviceId)
            body["udpid"] = udpid
            body["applianceCodes"] = applianceCode

            let data = try await post(endpoint: "/v1/iot/secure/getToken", body: body)
            guard let tokenList = data["tokenlist"] as? [[String: Any]] else {
                continue
            }

            for entry in tokenList {
                guard
                    let entryUdpId = entry["udpId"] as? String,
                    entryUdpId.caseInsensitiveCompare(udpid) == .orderedSame,
                    let token = entry["token"] as? String,
                    let key = entry["key"] as? String,
                    !token.isEmpty,
                    !key.isEmpty
                else {
                    continue
                }
                found.append(
                    CloudTokenCandidate(
                        token: token.lowercased(),
                        key: key.lowercased(),
                        endianLabel: label,
                        applianceCode: applianceCode
                    )
                )
            }
        }

        return found
    }

    private func post(endpoint: String, body: [String: Any]) async throws -> [String: Any] {
        let jsonData = try JSONSerialization.data(withJSONObject: body, options: [])
        guard let jsonString = String(data: jsonData, encoding: .utf8) else {
            throw MideaCloudError.unexpectedResponse
        }

        let random = String(Int(Date().timeIntervalSince1970))
        let signaturePayload = Self.iotKey + jsonString + random
        let sign = MideaCrypto.hmacSHA256(
            key: Data(Self.hmacKey.utf8),
            message: Data(signaturePayload.utf8)
        ).hexString

        let authBase = Data("\(Self.appKey):\(Self.iotKey)".utf8).base64EncodedString()

        guard let url = URL(string: baseURL + endpoint) else {
            throw MideaCloudError.networkError("Invalid URL")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 12
        request.httpBody = jsonData
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "secretVersion")
        request.setValue(sign, forHTTPHeaderField: "sign")
        request.setValue(random, forHTTPHeaderField: "random")
        request.setValue(Self.appId, forHTTPHeaderField: "x-recipe-app")
        request.setValue("Basic \(authBase)", forHTTPHeaderField: "authorization")
        if let uid {
            request.setValue(uid, forHTTPHeaderField: "uid")
        }
        if let accessToken {
            request.setValue(accessToken, forHTTPHeaderField: "accessToken")
        }

        let responseData: Data
        let response: URLResponse
        do {
            (responseData, response) = try await session.data(for: request)
        } catch {
            throw MideaCloudError.networkError(error.localizedDescription)
        }

        if let httpResponse = response as? HTTPURLResponse,
           !(200...299).contains(httpResponse.statusCode) {
            throw MideaCloudError.networkError("HTTP \(httpResponse.statusCode)")
        }

        guard let root = try JSONSerialization.jsonObject(with: responseData) as? [String: Any] else {
            throw MideaCloudError.unexpectedResponse
        }

        let codeInt: Int
        if let num = root["code"] as? Int {
            codeInt = num
        } else if let str = root["code"] as? String, let parsed = Int(str) {
            codeInt = parsed
        } else {
            throw MideaCloudError.unexpectedResponse
        }

        if codeInt == 0 {
            return (root["data"] as? [String: Any]) ?? [:]
        }

        let message = (root["msg"] as? String) ?? "Unknown error"
        switch codeInt {
        case 3101, 3102, 3144:
            throw MideaCloudError.invalidCredentials
        case 3201:
            throw MideaCloudError.noPermissions
        default:
            throw MideaCloudError.apiError(code: codeInt, message: message)
        }
    }

    private func makeGeneralBody(clientDeviceId: String, includeUID: Bool = true) -> [String: Any] {
        var body: [String: Any] = [
            "src": Self.appId,
            "format": "2",
            "stamp": Self.currentTimestamp(),
            "platformId": "1",
            "deviceId": clientDeviceId,
            "reqId": MideaCrypto.randomBytes(count: 16).hexString,
            "clientType": "1",
            "appId": Self.appId,
            "language": "en_US",
        ]
        if includeUID, let uid {
            body["uid"] = uid
        }
        return body
    }

    private func encryptAccount(_ email: String) -> String? {
        let digest = MideaCrypto.sha256(Data(Self.appKey.utf8)).hexString
        let key = Data(digest.prefix(16).utf8)
        let iv = Data(digest.dropFirst(16).prefix(16).utf8)
        return try? MideaCrypto.aesCBCEncryptPKCS7(Data(email.utf8), key: key, iv: iv).hexString
    }

    private func unlockAESKeys(encryptedKeyHex: String, encryptedIVHex: String) {
        let digest = MideaCrypto.sha256(Data(Self.appKey.utf8)).hexString
        let tmpKey = Data(digest.prefix(16).utf8)
        let tmpIV = Data(digest.dropFirst(16).prefix(16).utf8)

        guard
            let keyCipher = Data(hexString: encryptedKeyHex),
            let ivCipher = Data(hexString: encryptedIVHex),
            let plainKeyData = try? MideaCrypto.aesCBCDecryptPKCS7(keyCipher, key: tmpKey, iv: tmpIV),
            let plainIVData = try? MideaCrypto.aesCBCDecryptPKCS7(ivCipher, key: tmpKey, iv: tmpIV)
        else {
            return
        }

        self.aesKey = plainKeyData
        self.aesIV = plainIVData
    }

    private func decryptApplianceSN(_ hexCipher: String) -> String? {
        guard let aesKey, let aesIV, let cipherData = Data(hexString: hexCipher) else {
            return nil
        }
        guard let decrypted = try? MideaCrypto.aesCBCDecryptPKCS7(cipherData, key: aesKey, iv: aesIV) else {
            return nil
        }
        return String(data: decrypted, encoding: .utf8)
    }

    private static func normalizeMasURL(_ url: String) -> String {
        if url.contains("alias=") {
            return url
        }
        let trimmed = url.hasSuffix("/") ? String(url.dropLast()) : url
        return trimmed + "/mas/v5/app/proxy?alias="
    }

    private static func currentTimestamp() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMddHHmmss"
        return formatter.string(from: Date())
    }
}
